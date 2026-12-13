#!/bin/bash
set -euxo pipefail

# Update packages and install Docker and AWS CLI.
dnf update -y
dnf install -y docker awscli-2

# Enable and start Docker.
systemctl enable --now docker

# Authenticate with Amazon ECR.
aws ecr get-login-password --region "${aws_region}" \
  | docker login --username AWS --password-stdin \
    "$(echo "${ecr_image_uri}" | cut -d/ -f1)"

# Pull the application image.
docker pull "${ecr_image_uri}"

# Run the FastAPI container.
docker run -d \
  --name devops-task-service \
  --restart unless-stopped \
  -p "${app_port}:${app_port}" \
  --log-driver=awslogs \
  --log-opt "awslogs-region=${aws_region}" \
  --log-opt "awslogs-group=${log_group_name}" \
  --log-opt "awslogs-stream=fastapi-application" \
  --log-opt awslogs-create-group=false \
  "${ecr_image_uri}"
