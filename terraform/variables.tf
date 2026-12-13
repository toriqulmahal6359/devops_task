variable "aws_region" {
  description = "AWS deployment region"
  type        = string
  default     = "eu-north-1"
}

variable "project_name" {
  description = "Project name used for AWS resource naming"
  type        = string
  default     = "devops-task"
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

variable "app_port" {
  description = "FastAPI application port"
  type        = number
  default     = 8080
}

variable "ecr_image_uri" {
  description = "Docker image URI in Amazon ECR"
  type        = string
  default     = "726309413839.dkr.ecr.eu-north-1.amazonaws.com/devops-task-service:1.0.0"
}

variable "allowed_ingress_cidr" {
  description = "CIDR allowed to access the application"
  type        = string
  default     = "0.0.0.0/0"
}

variable "log_retention_days" {
  description = "CloudWatch log retention period"
  type        = number
  default     = 7
}

variable "environment" {
  description = "Deployment environment (default, staging, production)"
  type        = string
  default     = "default"

  validation {
    condition = contains(
      ["default", "staging", "production"],
      var.environment
    )
    error_message = "Environment must be default, staging, or production."
  }
}
