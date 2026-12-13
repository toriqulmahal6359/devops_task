
#!/bin/bash
set -Eeuo pipefail

CONTAINER_NAME="devops-task-service"
BACKUP_NAME="devops-task-service-rollback"
CONTAINER_PORT="8080"
LOG_GROUP="/devops-task/application"
LOG_STREAM="fastapi-application"

: "${ECR_IMAGE:?ECR_IMAGE is required}"
: "${AWS_REGION:?AWS_REGION is required}"
: "${APP_VERSION:?APP_VERSION is required}"

ECR_REGISTRY="${ECR_IMAGE%%/*}"
BACKUP_CREATED=false

echo "Starting deployment of ${ECR_IMAGE}"

# Prevent overwriting an existing rollback container.
if docker container inspect "$BACKUP_NAME" >/dev/null 2>&1; then
    echo "ERROR: Existing rollback container found: $BACKUP_NAME"
    exit 1
fi

# Authenticate to ECR.
aws ecr get-login-password --region "$AWS_REGION" |
    docker login --username AWS --password-stdin "$ECR_REGISTRY"

# Pull before interrupting the running application.
docker pull "$ECR_IMAGE"

if ! docker container inspect "$CONTAINER_NAME" >/dev/null 2>&1; then
    echo "ERROR: Existing application container was not found."
    exit 1
fi

rollback() {
    echo "Deployment failed. Starting rollback..."

    docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true

    if [[ "$BACKUP_CREATED" == "true" ]] &&
       docker container inspect "$BACKUP_NAME" >/dev/null 2>&1; then

        docker rename "$BACKUP_NAME" "$CONTAINER_NAME"
        docker start "$CONTAINER_NAME"

        echo "Previous application restored."
    else
        echo "ERROR: Previous container is unavailable."
        exit 1
    fi
}

# Preserve the previous application.
docker rename "$CONTAINER_NAME" "$BACKUP_NAME"
BACKUP_CREATED=true

if ! docker stop "$BACKUP_NAME"; then
    rollback
    exit 1
fi

# Start the new application.
if ! docker run -d \
    --name "$CONTAINER_NAME" \
    --restart unless-stopped \
    -p "${CONTAINER_PORT}:${CONTAINER_PORT}" \
    -e PORT="$CONTAINER_PORT" \
    -e LOG_LEVEL="INFO" \
    -e ENVIRONMENT="production" \
    -e APP_VERSION="$APP_VERSION" \
    --log-driver awslogs \
    --log-opt awslogs-create-group=false \
    --log-opt "awslogs-group=${LOG_GROUP}" \
    --log-opt "awslogs-region=${AWS_REGION}" \
    --log-opt "awslogs-stream=${LOG_STREAM}" \
    "$ECR_IMAGE"; then
    rollback
    exit 1
fi

# Wait for Docker health check.
HEALTHY=false

for attempt in $(seq 1 30); do
    STATUS=$(docker inspect \
        --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}missing{{end}}' \
        "$CONTAINER_NAME" 2>/dev/null || echo "missing")

    echo "Docker health check ${attempt}/30: ${STATUS}"

    if [[ "$STATUS" == "healthy" ]]; then
        HEALTHY=true
        break
    fi

    if [[ "$STATUS" == "unhealthy" || "$STATUS" == "missing" ]]; then
        break
    fi

    sleep 5
done

if [[ "$HEALTHY" != "true" ]]; then
    echo "ERROR: Docker health check failed."
    rollback
    exit 1
fi

# Independently verify the HTTP health endpoint.
HTTP_HEALTHY=false

for attempt in $(seq 1 5); do
    if python3 -c \
        "import urllib.request; urllib.request.urlopen('http://127.0.0.1:${CONTAINER_PORT}/health', timeout=5)" \
        >/dev/null 2>&1; then
        HTTP_HEALTHY=true
        break
    fi

    echo "HTTP health check ${attempt}/5 failed."
    sleep 3
done

if [[ "$HTTP_HEALTHY" != "true" ]]; then
    echo "ERROR: HTTP /health endpoint verification failed."
    rollback
    exit 1
fi

echo "HTTP /health endpoint verified successfully."

# Remove the previous application only after both checks pass.
docker rm "$BACKUP_NAME"
BACKUP_CREATED=false

echo "Deployment successful."
echo "Image: ${ECR_IMAGE}"
echo "Version: ${APP_VERSION}"
