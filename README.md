# Platform Engineering IDP Demo

A fully functional Internal Developer Platform (IDP) built on AWS, demonstrating
how platform engineering teams can provide self-service infrastructure provisioning
through a developer portal, CLI tooling, policy guardrails, and CI/CD pipelines.

This project accompanies a three-part blog series on building a platform
engineering practice with AWS services.

---

## Architecture Overview

The platform follows the five-layer IDP reference architecture:

```
 +-----------------------------------------------------------------------+
 |                    Layer 5: Developer Portal                          |
 |                                                                       |
 |   Backstage UI  -->  Catalog  -->  Scaffolder Templates               |
 |   (backstage/)       Browse blueprints    Guided provisioning forms   |
 +-----------------------------------------------------------------------+
          |                                          |
 +--------v------+                          +--------v------------------+
 | Layer 4: CLI  |                          | Layer 3: CI/CD Pipelines  |
 |               |                          |                           |
 | Go CLI tool   |                          | GitHub Actions            |
 | (cli/)        |                          | AWS CodePipeline          |
 | list, describe|                          | (pipelines/)              |
 | provision     |                          | plan -> policy -> apply   |
 +-------+-------+                          +--------+------------------+
         |                                           |
 +-------v-------------------------------------------v------------------+
 |                   Layer 2: Policy & Governance                       |
 |                                                                       |
 |   OPA (Rego)    |    Checkov    |    TFSec                           |
 |   (policies/)   Custom rules     Custom rules                       |
 |   Security, tagging, networking, compute guardrails                  |
 +-----------------------------------------------------------------------+
          |
 +--------v--------------------------------------------------------------+
 |                Layer 1: Infrastructure Blueprints                     |
 |                                                                       |
 |   Terraform modules in catalog/                                       |
 |   bastion | ecs | ecs-fargate | eks | eks-auto | elasticache | webapp |
 +-----------------------------------------------------------------------+
```

### Directory-to-layer mapping

| Layer | Directory     | Purpose                                          |
|-------|---------------|--------------------------------------------------|
| 5     | `backstage/`  | Backstage developer portal with catalog and scaffolder |
| 4     | `cli/`        | Go CLI for listing, describing, and provisioning blueprints |
| 3     | `pipelines/`  | GitHub Actions workflows and AWS CodePipeline definitions |
| 2     | `policies/`   | OPA Rego policies, Checkov config, TFSec custom rules |
| 1     | `catalog/`    | Terraform infrastructure blueprints                |

---

## Product Catalog

The platform ships with 7 production-ready infrastructure blueprints:

| Blueprint      | Description                                                                                 | Tags                  |
|----------------|---------------------------------------------------------------------------------------------|-----------------------|
| `bastion`      | Bastion host with full VPC networking, public/private/DB subnets, NAT gateways, and security groups | compute, networking   |
| `ecs`          | ECS on EC2 with CI/CD pipeline, CodeDeploy blue-green deployments, ALB routing, and auto-scaling | containers, compute   |
| `ecs-fargate`  | Serverless ECS Fargate with ALB, CI/CD pipeline, CodeDeploy blue-green deployments, and auto-scaling | containers, compute   |
| `eks`          | Managed EKS with Karpenter auto-scaling, KMS-encrypted secrets, Fargate profiles, and IRSA | kubernetes, containers |
| `eks-auto`     | Advanced EKS with Auto Mode compute, native elastic load balancing, block storage, and OIDC/IRSA | kubernetes, containers |
| `elasticache`  | Redis caching with single-node and cluster-mode replication group, VPC networking, and bastion access | caching, database     |
| `webapp`       | Traditional EC2 web application with Auto Scaling Group, ALB, and CPU-based target tracking | compute, networking   |

---

## Quick Start

### Prerequisites

| Tool        | Version | Install                                |
|-------------|---------|----------------------------------------|
| Terraform   | 1.5+    | https://developer.hashicorp.com/terraform/install |
| Docker      | 24+     | https://docs.docker.com/get-docker/    |
| Go          | 1.21+   | https://go.dev/dl/                     |
| Node.js     | 18+     | https://nodejs.org/                    |
| Yarn        | 4.x     | Bundled in `backstage/.yarn/releases/` |
| OPA         | 0.60+   | https://www.openpolicyagent.org/docs/latest/#running-opa |

### 1. Clone and configure

```bash
git clone <repository-url>
cd platform-engineering

cp .env.example .env
# Edit .env and set POSTGRES_PASSWORD, GITHUB_TOKEN, and AWS credentials
```

### 2. Start the platform

```bash
docker compose up -d
```

This starts three services:

- **Backstage** portal on http://localhost:3000
- **PostgreSQL** database on localhost:5432
- **OPA** policy server on http://localhost:8181

Wait for all services to become healthy:

```bash
docker compose ps
```

### 3. Access the Backstage portal

Open http://localhost:3000 in your browser. You will see:

- The **catalog** listing all 7 infrastructure blueprints
- The **Create** page with scaffolder templates for provisioning
- **TechDocs** for each blueprint

### 4. Use the CLI

```bash
cd cli
go build -o platform-cli ./cmd/...

# List all available blueprints
./platform-cli catalog list

# Describe a specific blueprint
./platform-cli catalog describe ecs-fargate

# Provision infrastructure
./platform-cli provision --blueprint ecs-fargate --env dev --name my-service
```

### 5. Run policy scans

```bash
# From the project root
make scan-all
```

---

## Directory Structure

```
platform-engineering/
|-- backstage/              Backstage developer portal (Node.js/TypeScript)
|   |-- app-config.yaml     Application configuration
|   |-- all-catalog.yaml    Aggregated catalog locations
|   |-- templates/          Scaffolder templates for provisioning workflows
|   +-- packages/           Frontend and backend Backstage packages
|-- catalog/                Infrastructure blueprints (Terraform)
|   |-- bastion/            Bastion host + VPC
|   |-- ecs/                ECS on EC2
|   |-- ecs-fargate/        ECS Fargate (serverless)
|   |-- eks/                EKS with Karpenter
|   |-- eks-auto/           EKS Auto Mode
|   |-- elasticache/        Redis ElastiCache
|   +-- webapp/             EC2 Auto Scaling web app
|-- cli/                    Go CLI tool
|   |-- cmd/                CLI entry points
|   +-- internal/           Business logic (catalog, config, output, runner)
|-- docs/                   Documentation and demo walkthroughs
|-- pipelines/              CI/CD pipeline definitions
|   |-- codepipeline/       AWS CodePipeline Terraform + buildspecs
|   +-- github-actions/     GitHub Actions workflow files
|-- plan/                   Project planning artifacts
|   +-- adrs/               Architecture Decision Records (ADR-001 through ADR-006)
|-- policies/               Policy-as-code guardrails
|   |-- checkov/            Checkov configuration
|   |-- opa/                OPA Rego policies (security, tagging, networking, compute)
|   +-- tfsec/              TFSec custom rules
|-- scripts/                Utility scripts
|-- docker-compose.yml      Local development orchestration
|-- .env.example            Environment variable reference
|-- Makefile                Policy scanning and validation targets
+-- .gitignore              Git ignore rules
```

---

## Blog Series

This project is the companion code for a three-part blog series on platform
engineering:

1. **Part 1: Foundation and Blueprints** - Setting up the infrastructure layer
   with Terraform modules, blueprint metadata, and the product catalog. Covers
   ADR-001 (blueprint modification strategy) and ADR-003 (provisioning scope).

2. **Part 2: Developer Portal and Self-Service** - Building the Backstage
   developer portal, scaffolder templates, and the Go CLI tool. Covers ADR-002
   (developer portal technology), ADR-005 (CLI language), and ADR-006 (Go CLI
   architecture).

3. **Part 3: Governance, Pipelines, and Production** - Adding policy guardrails
   with OPA/Checkov/TFSec, CI/CD pipelines with GitHub Actions and CodePipeline,
   and production deployment patterns. Covers ADR-004 (CI/CD platform).

---

## CI/CD

The platform supports two CI/CD options (see ADR-004):

### GitHub Actions (recommended for open-source / GitHub-hosted repos)

Workflow files in `pipelines/github-actions/`:

- **`blueprint-validate.yml`** - Runs `terraform fmt`, `terraform validate`,
  Checkov, and TFSec on every pull request
- **`terraform-plan.yml`** - Generates and posts Terraform plan on PRs
- **`terraform-apply.yml`** - Applies Terraform after merge to main

### AWS CodePipeline (recommended for AWS-native / enterprise)

Terraform and buildspec files in `pipelines/codepipeline/`:

- Source stage from CodeCommit or GitHub via CodeStar connection
- Plan stage using CodeBuild (`buildspec-plan.yml`)
- Manual approval gate
- Apply stage using CodeBuild (`buildspec-apply.yml`)

---

## Policy and Governance

Infrastructure provisioning is governed by three policy engines:

### OPA (Open Policy Agent)

Custom Rego policies in `policies/opa/` enforce:

- **Security** (`security.rego`): Encryption at rest, no public S3 buckets,
  security group restrictions, IMDSv2 enforcement
- **Tagging** (`tagging.rego`): Required tags (Environment, Owner, Project,
  ManagedBy)
- **Networking** (`networking.rego`): CIDR range validation, no overly permissive
  ingress rules, VPC flow log requirements
- **Compute** (`compute.rego`): Instance type allow-lists, EBS volume limits,
  auto-scaling constraints

### Checkov

Configuration in `policies/checkov/.checkov.yaml` runs 100+ built-in checks
against Terraform code for CIS benchmarks, AWS best practices, and common
misconfigurations.

### TFSec

Custom rules in `policies/tfsec/platform_rules.yaml` provide additional
security scanning with platform-specific checks.

### Running policy scans

```bash
make scan-all       # Run all scanners
make scan-opa       # OPA only
make scan-checkov   # Checkov only
make scan-tfsec     # TFSec only
make validate       # Terraform fmt + validate only
```

### Customizing policies

- Add new OPA rules by creating `.rego` files in `policies/opa/`
- Add Checkov skip rules in `policies/checkov/.checkov.yaml`
- Add TFSec custom checks in `policies/tfsec/platform_rules.yaml`

All policies are automatically loaded when running `make scan-all` or when the
OPA container starts via docker-compose.

---

## License

This project is provided as a demonstration for educational purposes alongside
the accompanying blog series.
