
# Technical Handover - ML Services

## Infrastructure Provided by Hajar

- OpenTofu infrastructure
- Kubernetes cluster
- Argo CD App-of-Apps
- Sealed Secrets
- Kyverno security policies
- GitHub Actions CI
- ApplicationSet configuration
- PowerShell automation scripts
- Makefile
- Automated baseline validation

## Jihane's Responsibilities

### 1. ML Platform Services

Deploy and configure:

- MinIO
- PostgreSQL
- MLflow
- Argo Workflows
- cert-manager
- KServe

### 2. Monitoring

Deploy and configure:

- Prometheus
- Grafana

### 3. Self-Service Helm Chart

Implement the chart in:

    charts/team-template/

The chart must support the configuration contract:

    docs/team-example.yaml

Required resources:

- ResourceQuota
- LimitRange
- ServiceAccount and RBAC
- PersistentVolumeClaim
- Team object storage bucket
- MLflow experiment

The namespace is managed by Argo CD ApplicationSet
through CreateNamespace.

MLflow experiment and bucket creation must be
idempotent and use the deployed service endpoints.

### 4. Security Requirements

Team workloads must comply with Kyverno policies:

- No privileged containers.
- Explicit image tags other than latest.
- CPU and memory limits.
- Team labels.

Do not commit plaintext credentials.

### 5. Git Workflow

After Hajar's branch is merged:

    git switch main
    git pull origin main
    git switch -c feature/ml-services

Create Argo CD applications under:

    platform/apps/

Commit each completed component separately.

Submit changes through a Pull Request.

## Final Integration Tests

- All Argo CD applications Synced and Healthy.
- Helm chart lint and rendering.
- Automatic team namespace provisioning.
- Functional object storage and database.
- MLflow experiment creation.
- Model training and serving demonstration.
- Monitoring dashboard.
- Complete platform reconstruction.
- End-to-end onboarding through a Pull Request.
