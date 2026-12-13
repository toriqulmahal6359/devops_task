# Use the existing default VPC and one of its subnets.
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# Find the latest Amazon Linux 2023 AMI.
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Environment-specific resource naming.
locals {
  environment_suffix = var.environment == "default" ? "" : "-${var.environment}"

  resource_prefix = "${var.project_name}${local.environment_suffix}"

  log_group_name = var.environment == "default" ? (
    "/${var.project_name}/application"
    ) : (
    "/${var.project_name}/${var.environment}/application"
  )
}

# Security group: expose only the application port.
resource "aws_security_group" "app" {
  name        = "${local.resource_prefix}-sg"
  description = "Allow application traffic"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "FastAPI application"
    from_port   = var.app_port
    to_port     = var.app_port
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ingress_cidr]
  }

  egress {
    description = "Allow outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.resource_prefix}-sg"
  }
}

# EC2 instance IAM role.
resource "aws_iam_role" "ec2" {
  name                 = "${local.resource_prefix}-ec2-role"
  permissions_boundary = "arn:aws:iam::726309413839:policy/DevOpsTaskEC2RoleBoundary"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

# Minimum ECR permissions for pulling the application image.
resource "aws_iam_role_policy" "ecr_pull" {
  name = "${local.resource_prefix}-ecr-pull"
  role = aws_iam_role.ec2.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]
        Resource = "arn:aws:ecr:${var.aws_region}:726309413839:repository/devops-task-service"
      }
    ]
  })
}

# Allow the instance to register with Systems Manager.
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Instance profile attaches the role to EC2.
resource "aws_iam_instance_profile" "ec2" {
  name = "${local.resource_prefix}-instance-profile"
  role = aws_iam_role.ec2.name
}

# CloudWatch log group.
resource "aws_cloudwatch_log_group" "app" {
  name              = local.log_group_name
  retention_in_days = var.log_retention_days
}

# Allow the EC2 instance to write to its application log group.
resource "aws_iam_role_policy" "cloudwatch_logs" {
  name = "${local.resource_prefix}-cloudwatch-logs"
  role = aws_iam_role.ec2.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "logs:CreateLogStream",
        "logs:PutLogEvents",
        "logs:DescribeLogStreams"
      ]
      Resource = "${aws_cloudwatch_log_group.app.arn}:*"
    }]
  })
}

# EC2 deployment target.
resource "aws_instance" "app" {
  ami                         = data.aws_ami.amazon_linux.id
  instance_type               = var.instance_type
  subnet_id                   = data.aws_subnets.default.ids[0]
  vpc_security_group_ids      = [aws_security_group.app.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2.name
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/user_data.sh", {
    aws_region     = var.aws_region
    ecr_image_uri  = var.ecr_image_uri
    log_group_name = aws_cloudwatch_log_group.app.name
    app_port       = var.app_port
  })

  user_data_replace_on_change = true

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 8
    encrypted             = true
    delete_on_termination = true
  }

  tags = {
    Name = "${local.resource_prefix}-ec2"
  }

  depends_on = [
    aws_iam_role_policy.ecr_pull,
    aws_iam_role_policy.cloudwatch_logs,
    aws_iam_role_policy_attachment.ssm
  ]
}