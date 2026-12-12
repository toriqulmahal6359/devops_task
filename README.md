# DevOps Assessment – Application & Containerization

## Overview

A small REST API built with Python FastAPI.

The application provides:
- A root endpoint.
- A health-check endpoint.
- A Prometheus metrics endpoint.
- Structured JSON logging.
- Environment-based configuration.
- Graceful shutdown on SIGTERM.

## Requirements

- Python 3.12+
- Docker
- Docker Compose

## Configuration

The application reads configuration from environment variables.

| Variable | Default | Description |
|---|---|---|
| PORT | 8080 | Application listening port |
| LOG_LEVEL | INFO | Logging level |
| ENVIRONMENT | development | Environment name |
| APP_VERSION | 1.0.0 | Application version |

## Run locally

Create and activate a virtual environment:

    python -m venv venv

Linux/macOS:

    source venv/bin/activate

Windows:

    venv\Scripts\activate

Install dependencies:

    pip install -r requirements.txt

Start the application:

    uvicorn app.main:app --host 0.0.0.0 --port 8080

## API endpoints

### GET /

Returns:

    {
      "message": "Hello from DevOps Task!",
      "status": "running",
      "version": "1.0.0"
    }

### GET /health

Returns:

    {
      "status": "healthy"
    }

### GET /metrics

Exposes Prometheus-format metrics, including:

- http_requests_total
- http_errors_total
- http_request_duration_seconds

## Run unit tests

    pytest -v

## Docker build

    docker build -t devops-task-service:1.0.0 .

## Run Docker container

    docker run -d \
      --name devops-task-app \
      -p 8080:8080 \
      -e PORT=8080 \
      -e LOG_LEVEL=INFO \
      -e ENVIRONMENT=production \
      devops-task-service:1.0.0

## Run with Docker Compose

    docker compose up --build -d

Check container status:

    docker compose ps

View application logs:

    docker compose logs -f app

Stop the application:

    docker compose down

## Verify endpoints

    curl http://localhost:8080/

    curl http://localhost:8080/health

    curl http://localhost:8080/metrics

## Docker image size

The final image uses a multi-stage build with Alpine Linux.

To obtain the actual image size after building:

    docker image inspect devops-task-service:1.0.0 --format='{{.Size}} bytes'

On Linux, the size can also be displayed in a human-readable format:

    docker image inspect devops-task-service:1.0.0 --format='{{.Size}}' | numfmt --to=iec

Record the measured image size here after building:

**Final Docker image size:** To be measured after build.

## Container security and reliability

- Base image uses a specific Python and Alpine version.
- Multi-stage build separates dependency installation from runtime.
- Application runs as a non-root user.
- Docker HEALTHCHECK monitors application health.
- OCI labels provide image metadata.
- `.dockerignore` excludes unnecessary files.
- Docker Compose defines restart policy and resource limits.
- Uvicorn handles SIGTERM and application shutdown lifecycle events.