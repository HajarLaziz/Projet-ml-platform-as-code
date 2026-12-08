
# ML Platform as Code

A reproducible, automated and GitOps-driven Machine
Learning platform built on Kubernetes.

## Project Overview

The objective is to build an ML platform that can be
provisioned, destroyed and reconstructed from source code.

The platform follows Infrastructure as Code, GitOps,
Policy as Code and self-service provisioning principles.

## Project Team

- Hajar Laziz — Infrastructure, GitOps, Security,
  CI and Automation.
- Jihane Hamouchi — ML Services, Monitoring
  and Self-Service Helm Chart.

## Architecture

```mermaid
flowchart TD
    A[GitHub Repository] --> B[GitHub Actions CI]
    A --> C[OpenTofu]
    C --> D[Kind Kubernetes Cluster]
    C --> E[Argo CD]
    E --> F[Root Application]
    F --> G[Sealed Secrets]
    F --> H[Kyverno]
    F --> I[ML Services]
    F --> J[Monitoring]
    F --> K[ApplicationSet]
    K --> L[Team Helm Template]
    L --> M[Team Namespace]
    L --> N[Storage and RBAC]
    L --> O[MLflow Experiment]
```

ML services, monitoring and team provisioning are
target architecture components pending integration.

## Technology Stack

| Component | Technology |
|---|---|
| Infrastructure as Code | OpenTofu |
| Container Runtime | Docker |
| Kubernetes | kind / Kubernetes 1.34 |
| GitOps | Argo CD |
| Package Management | Helm |
| Secret Management | Sealed Secrets |
| Policy as Code | Kyverno |
| CI | GitHub Actions |
| Automation | PowerShell / GNU Make |
| Object Storage | MinIO - Planned |
| Database | PostgreSQL - Planned |
| Experiment Tracking | MLflow - Planned |
| ML Pipelines | Argo Workflows - Planned |
| Model Serving | KServe - Planned |
| Monitoring | Prometheus / Grafana - Planned |

## Repository Structure

```text
MLops/
├── .github/
│   └── workflows/
│       └── ci.yaml
├── charts/
│   └── team-template/
├── docs/
│   └── team-example.yaml
├── infra/
├── platform/
│   ├── apps/
│   ├── policies/
│   ├── secrets/
│   └── root-app.yaml
├── scripts/
│   ├── up.ps1
│   ├── destroy.ps1
│   ├── rebuild.ps1
│   ├── repair-network.ps1
│   └── test.ps1
├── teams/
├── tests/
│   └── kyverno/
├── .gitignore
├── Makefile
└── README.md
```

Empty directories may not appear in Git until populated.

## Prerequisites

The following tools are required:

- Docker Desktop
- OpenTofu
- kubectl
- kind
- Helm
- Git
- Windows PowerShell
- GNU Make 4.4.1
- kubeseal for secret recovery and management

Docker Desktop must be running before provisioning.

## Getting Started

Clone the repository:

```bash
git clone https://github.com/HajarLaziz/Projet-ml-platform-as-code.git
cd Projet-ml-platform-as-code
```

Display available commands:

```bash
make help
```

Bootstrap the platform:

```bash
make up
```

Check platform status:

```bash
make status
```

Run automated baseline tests:

```bash
make test
```

## Platform Lifecycle

| Command | Description |
|---|---|
| make up | Provision and bootstrap |
| make status | Display platform status |
| make test | Run baseline platform tests |
| make test-full | Include ApplicationSet verification |
| make repair | Perform network recovery |
| make destroy | Preview infrastructure destruction |
| make rebuild | Preview platform reconstruction |

Destruction and reconstruction commands use preview
mode by default.

Actual destruction requires explicit confirmation.
Full reconstruction is pending final validation.

## GitOps Workflow

Argo CD manages platform components through the
App-of-Apps pattern.

The root application monitors the platform/apps
directory on the main branch.

Changes are version-controlled and integrated
through GitHub Pull Requests.

## Security

The platform implements four Kyverno policies:

1. Disallow privileged containers.
2. Disallow latest image tags.
3. Require CPU and memory limits.
4. Require team identification labels.

Policies operate in Deny mode for namespaces
explicitly enabled for security enforcement.

Sealed Secrets enables encrypted secret management.

Private keys, kubeconfig files and OpenTofu state
must never be committed to Git.

Secret recovery backups must be stored securely
outside the repository.

## Self-Service Onboarding

The ApplicationSet configuration detects team
configuration files matching:

    teams/team-*.yaml

Each team will receive its own Kubernetes namespace,
resource quota, storage configuration, RBAC permissions
and MLflow experiment.

The configuration contract is available in:

    docs/team-example.yaml

The onboarding workflow requires the team Helm chart
and ML services before end-to-end validation.

## Continuous Integration

GitHub Actions validates:

- OpenTofu configuration
- YAML syntax
- Kubernetes manifests
- Kyverno policy tests
- Helm chart validation when charts are available

The main branch is protected and changes are
integrated through Pull Requests.

## Validation Results

Results obtained on the existing local platform:

| Test | Result |
|---|---|
| Kubernetes Nodes | 2/2 Ready |
| Argo CD Applications | 4/4 Synced and Healthy |
| Automated Platform Tests | 19/19 Passed |
| Baseline Test Duration | 5.92 seconds |
| Existing Platform Bootstrap | 56.13 seconds |
| Offline Secret Recovery | Passed |
| Destruction Preview | Passed |
| Reconstruction Preview | Passed |

The bootstrap duration is not a clean reconstruction
benchmark.

## Remaining Integration

- Validate ApplicationSet deployment after merge.
- Validate key restoration on a newly created cluster.
- Complete and measure full reconstruction tests.
- Integrate ML platform services.
- Implement the self-service Helm chart.
- Integrate monitoring and model serving.
- Demonstrate end-to-end team onboarding.

## Academic Context

Master's Degree in Artificial Intelligence

Module: AI Project Deployment and MLOps

Supervisor: Prof. Fahd Kalloubi

Academic Year: 2026-2027
