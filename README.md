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


## Step 4: Kubernetes Deployment

### 1. Local Kubernetes Environment

Deployed the application to a local Kubernetes cluster using kind.

Prerequisites:
- Docker Desktop
- kubectl
- kind

Create the cluster:

```powershell
kind create cluster --name devops-task
```

Load the application image:

```powershell
kind load docker-image devops-task-service:1.0.0 --name devops-task
```

Apply Kubernetes manifests:

```powershell
kubectl apply -f ./k8s/
kubectl rollout status deployment/devops-task
```

### 2. Kubernetes Resources

All Kubernetes manifests are maintained in the `k8s/` directory.

| Resource | Implementation |
|---|---|
| Deployment | 2 replicas |
| Update strategy | RollingUpdate |
| Max surge | 1 |
| Max unavailable | 0 |
| Service | ClusterIP, port 80 |
| ConfigMap | Application configuration |
| Secret | Sensitive application configuration |
| HPA | CPU-based autoscaling |
| Metrics Server | CPU and memory metrics |

The Deployment includes:
- Liveness and readiness probes using `/health`.
- CPU requests: 100m; limits: 500m.
- Memory requests: 128Mi; limits: 256Mi.
- Non-root execution.
- Read-only root filesystem.
- Privilege escalation disabled.
- All Linux capabilities dropped.
- Writable temporary storage mounted at `/tmp`.

### 3. Configuration and Secrets

Non-sensitive application settings are stored in `devops-task-config` ConfigMap.

Sensitive configuration is stored in the Kubernetes Secret `devops-task-secret`.

The secret was generated locally using PowerShell's cryptographic random number generator and applied using:

```powershell
kubectl create secret generic devops-task-secret --from-env-file=.\.k8s-secret.env --dry-run=client -o yaml | kubectl apply -f -
```

The temporary environment file was deleted after applying the Secret and is excluded through `.gitignore`.

No actual secret values should be committed to source control.

Note: Kubernetes Secret values are base64-encoded, not automatically encrypted. Production deployments should use a dedicated secrets manager and encryption at rest.

### 4. Service Access

The application is exposed through a ClusterIP Service.

For local access, use port-forwarding:

```powershell
kubectl port-forward service/devops-task-service 8080:80
```

Keep this command running in a separate terminal.

Test the endpoints:

```powershell
Invoke-RestMethod http://localhost:8080/
Invoke-RestMethod http://localhost:8080/health
```

Verified application response:

- Message: Hello from DevOps Task!
- Status: running
- Version: 1.0.0
- Health endpoint: healthy

Port-forwarding is the documented local alternative to Ingress.

### 5. Horizontal Pod Autoscaling

Configured Horizontal Pod Autoscaler with:

- Minimum replicas: 2
- Maximum replicas: 5
- Target CPU utilization: 70%

Metrics Server provides the resource metrics required by HPA.

For the local kind cluster, Metrics Server uses `--kubelet-insecure-tls` to accommodate the local kubelet certificate configuration. This is a local development workaround, not a production recommendation.

Verification:

```powershell
kubectl top nodes
kubectl top pods
kubectl get hpa devops-task
```

Verified CPU utilization: 4% / 70%.

### 6. Rolling Update and Rollback

The Deployment uses:

```yaml
strategy:
  type: RollingUpdate
  rollingUpdate:
    maxSurge: 1
    maxUnavailable: 0
```

Loaded the updated image tag:

```powershell
docker tag devops-task-service:1.0.0 devops-task-service:1.0.1
kind load docker-image devops-task-service:1.0.1 --name devops-task
```

Updated the Deployment:

```powershell
kubectl set image deployment/devops-task app=devops-task-service:1.0.1
kubectl set env deployment/devops-task APP_VERSION=1.0.1
kubectl rollout status deployment/devops-task
```

The rolling update completed successfully, with the replacement pods becoming Ready before the old pods were removed.

Rollback command:

```powershell
kubectl rollout undo deployment/devops-task
kubectl rollout status deployment/devops-task
```

The original image version, `devops-task-service:1.0.0`, was subsequently confirmed active with 2/2 replicas Ready and Available.

Rollout history can be inspected using:

```powershell
kubectl rollout history deployment/devops-task
```

Note: Version 1.0.1 was created by retagging the existing image; it demonstrates an image-tag rollout, not a new application code build.

### 7. Production Considerations for Amazon EKS

For a production EKS deployment:

- **Ingress:** Use AWS Load Balancer Controller to provision Application Load Balancers, with TLS certificates managed through AWS Certificate Manager.
- **Secrets:** Integrate AWS Secrets Manager using External Secrets Operator or Secrets Store CSI Driver. Enable encryption at rest using AWS KMS.
- **Node autoscaling:** Use EKS Managed Node Groups with Karpenter or Cluster Autoscaler.
- **Pod identity:** Use IAM Roles for Service Accounts (IRSA) or EKS Pod Identity to grant workloads least-privilege AWS permissions.
- **Monitoring:** Use Metrics Server for HPA and consider Amazon CloudWatch Container Insights or Prometheus for broader observability.

The current deployment is a local kind implementation. An EKS cluster has not been provisioned as part of this step.
## Step 5: Observability Stack

### 1. Architecture

The monitoring stack is defined in `docker-compose.monitoring.yml`.

It includes all six required components:

- **Prometheus:** Collects application, host and container metrics.
- **Grafana:** Provides dashboards and visualization.
- **Loki:** Centralized log aggregation.
- **Grafana Alloy:** Discovers Docker containers and collects their logs.
- **Node Exporter:** Exposes host resource metrics.
- **cAdvisor:** Exposes container resource metrics.

Prometheus retention is configured for 15 days. Loki retention is configured for 7 days.

### 2. Metrics collection

Prometheus scrapes:

- Application `/metrics` endpoint.
- Node Exporter for host metrics.
- cAdvisor for container metrics.

The configuration is maintained in `monitoring/prometheus/prometheus.yml`.

### 3. Log collection and cardinality

Grafana Alloy discovers Docker containers through Docker service discovery and forwards their logs to Loki.

The Alloy pipeline parses structured JSON fields, including `level`, `message` and `path`. The `container` and `level` fields are retained as indexed Loki labels for stream identification and severity filtering. The request `path` is stored as structured metadata rather than an indexed label, so it remains available for query-time filtering without creating high-cardinality index entries from dynamic URL values.

### 4. Grafana dashboards

Data sources and dashboard provisioning are maintained as repository configuration files.

Dashboard JSON files are located in `monitoring/grafana/dashboards/`.

| Dashboard | Included metrics |
|---|---|
| Application | Request rate, error rate, p50/p95/p99 latency and Loki logs |
| Host | CPU, memory, disk and network usage |
| Containers | Per-container CPU, memory and memory usage relative to configured limits |

Data sources are provisioned from `monitoring/grafana/provisioning/datasources/`.

Dashboard provisioning is configured in `monitoring/grafana/provisioning/dashboards/`.

### 5. Alerting

Four Prometheus alert rules are defined in `monitoring/prometheus/rules/alerts.yml`.

| Alert | Threshold | Duration | Reason |
|---|---|---|---|
| ApplicationDown | Application scrape unavailable | 1 minute | Detects sustained application unavailability. |
| ApplicationHighErrorRate | Error rate above 5% | 2 minutes | Avoids reacting to brief error spikes. |
| HostDiskUsageHigh | Disk usage above 80% | 5 minutes | Provides time to investigate disk growth before capacity becomes critical. |
| ContainerMemoryNearLimit | Memory above 90% of configured limit | 2 minutes | Warns before a container reaches its memory limit. |

### 6. Security and host resource access

Grafana administrator credentials are supplied through environment variables in `.env.monitoring`. This file must not be committed to source control.

Only Grafana exposes a monitoring port to the host. The other monitoring components communicate over the Docker network.

All monitoring images use explicit version tags.

Host resource mounts and privileges:

- **Node Exporter:** Mounts `/` at `/host` as read-only and uses `--path.rootfs=/host` to access filesystem metrics. On Docker Desktop, this represents the Docker Linux environment rather than necessarily the native Windows host.
- **cAdvisor:** Runs with `privileged: true`, accesses `/dev/kmsg`, and mounts `/`, `/var/run`, `/sys`, `/var/lib/docker` and `/dev/disk` read-only. These provide visibility into host and container resource usage.
- **Grafana Alloy:** Mounts `/var/run/docker.sock` read-only for Docker discovery and log collection.

Privileged container access and Docker socket access should be restricted to trusted environments.

### 7. Error-spike investigation walkthrough

When an error spike appears on the Application dashboard:

1. Identify when the error rate increased.
2. Compare request rate and p50/p95/p99 latency over the same time range.
3. Inspect the Loki logs panel for application errors.
4. Filter logs by severity and inspect the relevant request paths and error messages.
5. Compare the affected time range with container CPU and memory usage.
6. Review Prometheus alert states for application availability, error rate and resource pressure.
7. Identify the likely cause, apply a corrective action and confirm that the error rate and latency return to normal.

### 8. Dashboard screenshots

Screenshots are stored in `docs/screenshots/`.

- `application.png` — Application dashboard.
- `host.png` — Host dashboard.
- `containers.png` — Containers dashboard.

![Application dashboard](docs/screenshots/application.png)

![Host dashboard](docs/screenshots/host.png)

![Containers dashboard](docs/screenshots/containers.png)
## Step 6: System Health Monitoring

Implemented scripts/system_health.sh.

Features:
- CPU, memory and disk monitoring.
- System load averages.
- Top 5 memory-consuming processes.
- HEALTHY, WARNING and CRITICAL status.
- JSON output.
- Timestamped logging and 5 MB log rotation.
- Exit codes: 0 healthy, 1 warning, 2 critical/error.

Validation:
- Bash syntax: PASSED
- ShellCheck: PASSED
- Healthy runtime test: PASSED
- Warning runtime test: PASSED

Automated schedule:
- Configuration: scripts/system_health.cron
- Frequency: Every 5 minutes.
- Install on Linux using crontab -e after updating the example path.
