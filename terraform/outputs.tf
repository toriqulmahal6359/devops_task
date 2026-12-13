output "ec2_instance_id" {
  description = "EC2 instance ID"
  value       = aws_instance.app.id
}

output "ec2_public_ip" {
  description = "Public IPv4 address of the EC2 instance"
  value       = aws_instance.app.public_ip
}

output "application_url" {
  description = "FastAPI application URL"
  value       = "http://${aws_instance.app.public_ip}:${var.app_port}"
}

output "cloudwatch_log_group" {
  description = "CloudWatch application log group"
  value       = aws_cloudwatch_log_group.app.name
}

output "ecr_image" {
  description = "Container image deployed on EC2"
  value       = var.ecr_image_uri
}
