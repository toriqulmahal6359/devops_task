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

## Run Locally

Create and activate a virtual environment:

```bash
python -m venv venv
```

Linux/macOS:

```bash
source venv/bin/activate
```

Windows:

```powershell
.\venv\Scripts\Activate.ps1
```

Install dependencies:

```bash
pip install -r requirements.txt
```

Start the application:

```bash
uvicorn app.main:app --host 0.0.0.0 --port 8080
```

## API Endpoints

### GET /

Returns:

```json
{
  "message": "Hello from DevOps Task!",
  "status": "running",
  "version": "1.0.0"
}
```

### GET /health

Returns:

```json
{
  "status": "healthy"
}
```

### GET /metrics

Exposes Prometheus-format metrics, including:

- `http_requests_total`
- `http_errors_total`
- `http_request_duration_seconds`

## Run Unit Tests

```bash
pytest -v
```

## Docker Build

```bash
docker build -t devops-task-service:1.0.0 .
```

## Run Docker Container

```bash
docker run -d \
  --name devops-task-app \
  -p 8080:8080 \
  -e PORT=8080 \
  -e LOG_LEVEL=INFO \
  -e ENVIRONMENT=production \
  devops-task-service:1.0.0
```

## Run with Docker Compose

```bash
docker compose up --build -d
```

Check container status:

```bash
docker compose ps
```

View application logs:

```bash
docker compose logs -f app
```

Stop the application:

```bash
docker compose down
```

## Verify Endpoints

```bash
curl http://localhost:8080/
curl http://localhost:8080/health
curl http://localhost:8080/metrics
```

## Docker Image Size

The final image uses a multi-stage build with Alpine Linux.

To obtain the actual image size after building:

```bash
docker image inspect devops-task-service:1.0.0 --format='{{.Size}} bytes'
```

On Linux, the size can also be displayed in a human-readable format:

```bash
docker image inspect devops-task-service:1.0.0 --format='{{.Size}}' | numfmt --to=iec
```

**Final Docker image size:** Replace this line with the measured image size.

## Container Security and Reliability

- Base image uses a specific Python and Alpine version.
- Multi-stage build separates dependency installation from runtime.
- Application runs as a non-root user.
- Docker HEALTHCHECK monitors application health.
- OCI labels provide image metadata.
- `.dockerignore` excludes unnecessary files.
- Docker Compose defines restart policy and resource limits.
- Uvicorn handles SIGTERM and application shutdown lifecycle events.

---

# Step 2: CI/CD Pipeline – GitHub Actions

The CI/CD pipeline is implemented in `.github/workflows/ci.yml` and automates code validation, testing, container image building, vulnerability scanning, publishing, and deployment.

## 2.1 Workflow Triggers

The workflow supports:

- Pushes to the `main` branch.
- Pull requests targeting `main`.
- Manual execution using `workflow_dispatch`, with an optional version input.

## 2.2 Continuous Integration

The workflow performs the following checks:

1. Sets up the Python environment and installs dependencies.
2. Runs Ruff for Python code linting.
3. Runs Hadolint for Dockerfile validation.
4. Executes unit tests using pytest and generates a coverage report.
5. Builds the Docker image.
6. Scans the image using Trivy and fails the workflow when CRITICAL vulnerabilities are detected.

## 2.3 Continuous Deployment

The AWS deployment workflow:

1. Authenticates with AWS using GitHub Actions OpenID Connect (OIDC).
2. Builds a multi-platform Docker image for `linux/amd64` and `linux/arm64`.
3. Tags the image using the Git commit SHA or a manually supplied semantic version.
4. Pushes the image to Amazon Elastic Container Registry (ECR).
5. Uses AWS Systems Manager (SSM) Run Command to execute the EC2 deployment script.
6. Waits for the remote command to finish and reports deployment errors.
7. Uploads the test coverage report as a workflow artifact.

## 2.4 GitHub Actions Configuration

Configure the following repository variables:

| Variable | Description |
|---|---|
| `AWS_REGION` | AWS deployment region |
| `ECR_REPOSITORY` | Amazon ECR repository name |
| `EC2_INSTANCE_ID` | Target EC2 instance ID |

The AWS IAM role ARN is configured in the workflow. Its trust policy should restrict OIDC access to the intended GitHub repository and branch.

AWS authentication uses OIDC rather than long-lived access keys.

---

# Step 3: AWS Infrastructure – Terraform

Terraform is used to provision the AWS infrastructure required to run the application.

## 3.1 AWS Resources

The Terraform configuration provisions:

- An Amazon Linux 2023 EC2 instance.
- A security group with application-port ingress and outbound access.
- An IAM role and instance profile for the EC2 instance.
- Scoped Amazon ECR image-pull permissions.
- AWS Systems Manager permissions for remote management.
- A CloudWatch log group and permissions for application log delivery.
- An encrypted 8 GB gp3 EBS volume.
- An S3 remote backend configured with state locking through S3 lockfiles.

## 3.2 EC2 Bootstrap

The EC2 user-data script automates initial server setup:

1. Updates the operating system and installs Docker and AWS CLI.
2. Enables and starts the Docker service.
3. Authenticates with Amazon ECR using the EC2 instance role.
4. Pulls the configured application image.
5. Starts the application container with a restart policy.
6. Sends container logs to CloudWatch Logs.

## 3.3 Terraform Configuration

The configuration supports `staging` and `production` Terraform workspaces. Instance type, application port, environment, image URI, ingress CIDR, and CloudWatch retention are configurable through Terraform variables.

Initialize Terraform:

```bash
cd terraform
terraform init
```

Select an existing staging workspace:

```bash
terraform workspace select staging
```

If it does not exist:

```bash
terraform workspace new staging
```

Plan and apply:

```bash
terraform plan -var="environment=staging" -out=tfplan
terraform apply tfplan
```

For production, select or create the `production` workspace:

```bash
terraform workspace select production
```

If it does not exist:

```bash
terraform workspace new production
```

Generate and review the production plan:

```bash
terraform plan -var="environment=production"
```

Use the appropriate environment-specific variable values before provisioning.

Terraform state files, plan files, credentials, and local provider data must not be committed to source control. Commit `.terraform.lock.hcl` to preserve provider dependency selections.

---

# Step 4: Kubernetes Deployment

## 4.1 Local Kubernetes Environment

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

## 4.2 Kubernetes Resources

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

## 4.3 Configuration and Secrets

Non-sensitive application settings are stored in the `devops-task-config` ConfigMap.

Sensitive configuration is stored in the Kubernetes Secret `devops-task-secret`.

The secret was generated locally using PowerShell's cryptographic random number generator and applied using:

```powershell
kubectl create secret generic devops-task-secret --from-env-file=.\.k8s-secret.env --dry-run=client -o yaml | kubectl apply -f -
```

The temporary environment file was deleted after applying the Secret and is excluded through `.gitignore`.

No actual secret values should be committed to source control.

Note: Kubernetes Secret values are base64-encoded, not automatically encrypted. Production deployments should use a dedicated secrets manager and encryption at rest.

## 4.4 Service Access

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

## 4.5 Horizontal Pod Autoscaling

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

## 4.6 Rolling Update and Rollback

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

## 4.7 Production Considerations for Amazon EKS

For a production EKS deployment:

- **Ingress:** Use AWS Load Balancer Controller to provision Application Load Balancers, with TLS certificates managed through AWS Certificate Manager.
- **Secrets:** Integrate AWS Secrets Manager using External Secrets Operator or Secrets Store CSI Driver. Enable encryption at rest using AWS KMS.
- **Node autoscaling:** Use EKS Managed Node Groups with Karpenter or Cluster Autoscaler.
- **Pod identity:** Use IAM Roles for Service Accounts (IRSA) or EKS Pod Identity to grant workloads least-privilege AWS permissions.
- **Monitoring:** Use Metrics Server for HPA and consider Amazon CloudWatch Container Insights or Prometheus for broader observability.

The current deployment is a local kind implementation. An EKS cluster has not been provisioned as part of this step.

---

# Step 5: Observability Stack

## 5.1 Architecture

The monitoring stack is defined in `docker-compose.monitoring.yml`.

It includes all six required components:

- **Prometheus:** Collects application, host and container metrics.
- **Grafana:** Provides dashboards and visualization.
- **Loki:** Centralized log aggregation.
- **Grafana Alloy:** Discovers Docker containers and collects their logs.
- **Node Exporter:** Exposes host resource metrics.
- **cAdvisor:** Exposes container resource metrics.

Prometheus retention is configured for 15 days. Loki retention is configured for 7 days.

## 5.2 Metrics Collection

Prometheus scrapes:

- Application `/metrics` endpoint.
- Node Exporter for host metrics.
- cAdvisor for container metrics.

The configuration is maintained in `monitoring/prometheus/prometheus.yml`.

## 5.3 Log Collection and Cardinality

Grafana Alloy discovers Docker containers through Docker service discovery and forwards their logs to Loki.

The Alloy pipeline parses structured JSON fields, including `level`, `message` and `path`. The `container` and `level` fields are retained as indexed Loki labels for stream identification and severity filtering.

The request `path` is stored as structured metadata rather than an indexed label, so it remains available for query-time filtering without creating high-cardinality index entries from dynamic URL values.

## 5.4 Starting the Monitoring Stack

Start the complete monitoring stack, including Grafana:

```powershell
docker compose --env-file .env.monitoring -f docker-compose.yml -f docker-compose.monitoring.yml up -d
```

Check the status of the monitoring services:

```powershell
docker compose --env-file .env.monitoring -f docker-compose.yml -f docker-compose.monitoring.yml ps
```

### Accessing Grafana

- **URL:** http://localhost:3000
- **Username:** `admin`
- **Password:** The value configured through `GF_SECURITY_ADMIN_PASSWORD` in `.env.monitoring`.

Grafana dashboards and data sources are provisioned through the repository configuration.

To view Grafana logs:

```powershell
docker compose --env-file .env.monitoring -f docker-compose.yml -f docker-compose.monitoring.yml logs -f grafana
```

To stop the monitoring stack:

```powershell
docker compose --env-file .env.monitoring -f docker-compose.yml -f docker-compose.monitoring.yml down
```

Keep `.env.monitoring` out of source control because it contains monitoring credentials.

## 5.5 Grafana Dashboards

Data sources and dashboard provisioning are maintained as repository configuration files.

Dashboard JSON files are located in `monitoring/grafana/dashboards/`.

| Dashboard | Included metrics |
|---|---|
| Application | Request rate, error rate, p50/p95/p99 latency and Loki logs |
| Host | CPU, memory, disk and network usage |
| Containers | Per-container CPU, memory and memory usage relative to configured limits |

Data sources are provisioned from `monitoring/grafana/provisioning/datasources/`.

Dashboard provisioning is configured in `monitoring/grafana/provisioning/dashboards/`.

## 5.6 Alerting

Four Prometheus alert rules are defined in `monitoring/prometheus/rules/alerts.yml`.

| Alert | Threshold | Duration | Reason |
|---|---|---|---|
| ApplicationDown | Application scrape unavailable | 1 minute | Detects sustained application unavailability. |
| ApplicationHighErrorRate | Error rate above 5% | 2 minutes | Avoids reacting to brief error spikes. |
| HostDiskUsageHigh | Disk usage above 80% | 5 minutes | Provides time to investigate disk growth before capacity becomes critical. |
| ContainerMemoryNearLimit | Memory above 90% of configured limit | 2 minutes | Warns before a container reaches its memory limit. |

## 5.7 Security and Host Resource Access

Grafana administrator credentials are supplied through environment variables in `.env.monitoring`. This file must not be committed to source control.

Only Grafana exposes a monitoring port to the host. The other monitoring components communicate over the Docker network.

All monitoring images use explicit version tags.

Host resource mounts and privileges:

- **Node Exporter:** Mounts `/` at `/host` as read-only and uses `--path.rootfs=/host` to access filesystem metrics. On Docker Desktop, this represents the Docker Linux environment rather than necessarily the native Windows host.
- **cAdvisor:** Runs with `privileged: true`, accesses `/dev/kmsg`, and mounts `/`, `/var/run`, `/sys`, `/var/lib/docker` and `/dev/disk` read-only. These provide visibility into host and container resource usage.
- **Grafana Alloy:** Mounts `/var/run/docker.sock` read-only for Docker discovery and log collection.

Privileged container access and Docker socket access should be restricted to trusted environments.

## 5.8 Error-Spike Investigation Walkthrough

When an error spike appears on the Application dashboard:

1. Identify when the error rate increased.
2. Compare request rate and p50/p95/p99 latency over the same time range.
3. Inspect the Loki logs panel for application errors.
4. Filter logs by severity and inspect the relevant request paths and error messages.
5. Compare the affected time range with container CPU and memory usage.
6. Review Prometheus alert states for application availability, error rate and resource pressure.
7. Identify the likely cause, apply a corrective action and confirm that the error rate and latency return to normal.

## 5.9 Dashboard Screenshots

Screenshots are stored in `docs/screenshots/`.

- `application.png` — Application dashboard.
- `host.png` — Host dashboard.
- `containers.png` — Containers dashboard.

![Application dashboard](docs/screenshots/application.png)

![Host dashboard](docs/screenshots/host.png)

![Containers dashboard](docs/screenshots/containers.png)

---

# Step 6: System Health Monitoring

Implemented `scripts/system_health.sh`.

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

- Configuration: `scripts/system_health.cron`
- Frequency: Every 5 minutes.
- Install on Linux using `crontab -e` after updating the example path.

---

# Step 7: Final Documentation and Design Decisions

## 7.1 Overall Architecture

The solution consists of three main workflows: automated CI/CD deployment, Kubernetes deployment, and centralized observability.

### CI/CD and AWS Deployment

```mermaid
flowchart TD
    A[Developer Commit] --> B[GitHub Repository]
    B --> C[GitHub Actions]
    C --> D[Linting and Unit Tests]
    D --> E[Dockerfile Validation]
    E --> F[Trivy Security Scan]
    F --> G[Multi-platform Docker Build]
    G --> H[Amazon ECR]
    H --> I[AWS Systems Manager]
    I --> J[EC2 Deployment]
    J --> K[FastAPI Application]
    K --> L[CloudWatch Logs]
```

### Kubernetes Deployment

```mermaid
flowchart TD
    A[Application Image] --> B[kind Cluster]
    B --> C[Kubernetes Deployment]
    C --> D[Application Replicas]
    D --> E[ClusterIP Service]
    C --> F[Horizontal Pod Autoscaler]
    C --> G[Liveness and Readiness Probes]
```

### Observability

```mermaid
flowchart TD
    A[FastAPI Application] --> B[Prometheus]
    C[Node Exporter] --> B
    D[cAdvisor] --> B
    B --> E[Grafana]
    A --> F[Grafana Alloy]
    G[Docker Container Logs] --> F
    F --> H[Loki]
    H --> E
```

## 7.2 Design Decisions

**Container image:** A multi-stage Docker build with Alpine Linux reduces the final image size while keeping the runtime environment lightweight.

**Deployment platform:** EC2 provides a straightforward cloud-hosting environment for the application. ECS or EKS could be considered for larger deployments requiring managed container orchestration.

**Image versioning:** Git commit SHA tags provide traceability between deployed images and source code. Semantic version tags support controlled releases.

**Authentication and secrets:** GitHub Actions uses OIDC for AWS authentication, avoiding long-lived AWS access keys. Application and monitoring secrets are supplied through environment-specific configuration and are excluded from source control.

**Logging cardinality:** Frequently changing request paths are stored as structured metadata rather than indexed Loki labels. This helps avoid unnecessary high-cardinality log streams.

## 7.3 Deployment and Rollback Strategy

The CI/CD workflow validates the application, runs tests, scans the container image, publishes the image to Amazon ECR, and initiates deployment on EC2 through AWS Systems Manager.

Commit-based image tags make deployments traceable and allow a previously published image to be selected for recovery.

For Kubernetes, rolling updates use the configured `RollingUpdate` strategy. A previous revision can be restored using:

```bash
kubectl rollout undo deployment/devops-task
kubectl rollout status deployment/devops-task
```

The EC2 deployment script is responsible for the remote deployment procedure. Health-check validation and automatic rollback should be documented as implemented only after confirming that behavior in `scripts/deploy_ec2.sh`.

## 7.4 Security Considerations

- Containers run as non-root users.
- Docker images use a multi-stage build.
- Trivy scans images for vulnerabilities and blocks CRITICAL findings.
- GitHub Actions authenticates to AWS using OIDC.
- EC2 uses an IAM instance profile with scoped permissions.
- EBS storage is encrypted.
- Monitoring credentials are excluded from Git.
- Kubernetes workloads use restricted security contexts, including read-only root filesystems and dropped Linux capabilities.
- Terraform state, plan files, and sensitive configuration files are excluded from version control.

## 7.5 AWS Cost Considerations

The main AWS cost components for this deployment are:

| Service | Cost factor |
|---|---|
| EC2 | Instance type and running hours |
| EBS | Provisioned gp3 storage |
| Public IPv4 | Public IPv4 address usage |
| ECR | Container image storage |
| CloudWatch Logs | Log ingestion and retention |
| Data transfer | Outbound network traffic |

A preliminary planning allowance for a small single-instance deployment is approximately USD 15–30 per month. This is an estimate, not a verified AWS bill. Actual costs depend on the region, instance usage, public IPv4 charges, log volume, data transfer, and applicable discounts or free-tier benefits. Use the AWS Pricing Calculator for a deployment-specific estimate.

## 7.6 Future Improvements

With additional development time, the following improvements could be introduced:

- Add Alertmanager with Slack or email notifications.
- Deploy monitoring components to Kubernetes using Helm.
- Introduce distributed tracing with OpenTelemetry and Grafana Tempo.
- Package Kubernetes manifests into a reusable Helm chart.
- Add image signing and Software Bill of Materials (SBOM) generation.
- Improve automated deployment health checks and rollback validation.
- Introduce Ansible for server configuration and hardening.
- Expand integration and deployment test coverage.

## 7.7 AI Tool Usage

AI tools were used as development assistance for troubleshooting, reviewing implementation approaches, understanding configuration issues, and improving technical documentation.

The application, infrastructure configurations, deployment workflows, and monitoring components were executed and tested during implementation. The author remains responsible for understanding and maintaining the submitted solution.