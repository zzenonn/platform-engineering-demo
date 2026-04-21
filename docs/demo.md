# Platform Engineering IDP Demo Walkthrough

This guide walks you through a hands-on demonstration of the Internal Developer Platform (IDP). Each step explains what's happening under the hood so you understand the platform engineering concepts in action.

## Prerequisites

- Docker and Docker Compose
- Go 1.22+ (for the CLI)
- Terraform 1.0+
- AWS CLI configured with credentials (for provisioning steps)
- go-task (`task`) installed

---

## Step 1: Start the Platform

```bash
docker-compose up -d
```

This starts three services:

| Service | Port | Purpose |
|---------|------|---------|
| **Backstage** | 3000 | Developer portal — the self-service UI where developers browse blueprints and provision infrastructure |
| **PostgreSQL** | 5432 | Backstage's backend database — stores catalog entities, user data, and scaffolder state |
| **OPA** | 8181 | Open Policy Agent — evaluates governance policies (tagging, security, compute guardrails) as a REST API |

**What's happening:** Backstage reads `catalog-info.yaml` from each blueprint directory and registers them as catalog entities. The OPA server loads the `.rego` policy files from `policies/opa/` and makes them queryable via HTTP.

---

## Step 2: Browse the Catalog in Backstage

Open http://localhost:3000 in your browser.

1. Click **Catalog** in the sidebar
2. You'll see 7 infrastructure blueprints registered as components:
   - **bastion** — VPC with bastion host (networking)
   - **ecs** — ECS on EC2 with blue-green deploys (containers)
   - **ecs-fargate** — Serverless ECS Fargate (containers)
   - **eks** — Managed Kubernetes with Karpenter (kubernetes)
   - **eks-auto** — Advanced EKS with native compute (kubernetes)
   - **elasticache** — Redis caching cluster (caching)
   - **webapp** — Traditional EC2 web app with ASG (compute)

3. Click any blueprint to see its metadata, owner, tags, and links

**What's happening:** Backstage's software catalog aggregates all `catalog-info.yaml` files into a searchable, filterable registry. Each blueprint is a `Component` of type `infrastructure-blueprint` owned by `platform-team`. This is the **Developer Interface Layer** from the platform engineering architecture — a single pane of glass for all available infrastructure.

---

## Step 3: Self-Service Provision via the Portal

1. Click **Create** in the Backstage sidebar
2. Choose a template, e.g., **Provision Containers Infrastructure**
3. Fill in the form:
   - **Blueprint**: `ecs-fargate`
   - **Project Name**: `my-api`
   - **Environment**: `dev`
   - **Region**: `us-east-1`
   - **Owner**: `team-alpha`
   - **Cost Center**: `CC-100`

4. Click **Create** to submit

**What's happening:** The Backstage scaffolder template collects inputs and validates them against the blueprint's `input-schema.json`. It then:
1. Fetches the Terraform blueprint from the catalog
2. Generates a `terraform.tfvars` file with your inputs
3. Creates a GitHub repository with the Terraform config + CI/CD pipeline
4. Triggers `terraform plan` and `terraform apply` against your AWS account
5. Registers the new infrastructure as a catalog entity

This is the **Platform Core** layer in action — blueprints + scaffolder + pipeline orchestration, all triggered by a form submission.

---

## Step 4: Use the CLI to Browse Blueprints

Build and run the CLI:

```bash
cd cli
task build
```

List all available blueprints:

```bash
./platform catalog list --catalog-path ../catalog
```

```
NAME         CATEGORY    DESCRIPTION                                         VERSION
----         --------    -----------                                         -------
bastion      networking  Bastion host environment with full VPC networki...  1.0.0
ecs          containers  ECS on EC2 with CI/CD pipeline, CodeDeploy blue...  1.0.0
ecs-fargate  containers  Serverless ECS Fargate with ALB, CI/CD pipeline...  1.0.0
eks          kubernetes  Managed Kubernetes (EKS) with Karpenter auto-sc...  1.0.0
eks-auto     kubernetes  Advanced EKS with Auto Mode compute, native ela...  1.0.0
elasticache  caching     Redis caching with both single-node and cluster...  1.0.0
webapp       compute     Traditional EC2 web application with Auto Scali...  1.0.0
```

Describe a specific blueprint:

```bash
./platform catalog describe eks --catalog-path ../catalog
```

This shows all inputs, outputs, tags, and Terraform source details.

**What's happening:** The CLI reads `blueprint.yaml` from each subdirectory under `catalog/`. These YAML files are the metadata layer that makes raw Terraform modules discoverable and self-documenting. The CLI is part of the **Developer Interface Layer** — same catalog, different interface (terminal vs browser).

---

## Step 5: Provision Infrastructure via CLI

```bash
./platform provision ecs-fargate \
  --env dev \
  --region us-east-1 \
  --owner team-alpha \
  --cost-center CC-100 \
  --catalog-path ../catalog
```

The CLI will:
1. Look up the `ecs-fargate` blueprint from the catalog
2. Run `terraform init` with the S3 backend configuration
3. Run `terraform plan` showing what will be created
4. Prompt you: `Apply this plan? (yes/no)`
5. On confirmation, run `terraform apply`

Add `--plan-only` to see the plan without applying:

```bash
./platform provision eks \
  --env staging \
  --region us-west-2 \
  --owner platform-team \
  --cost-center CC-200 \
  --plan-only \
  --catalog-path ../catalog
```

**What's happening:** The CLI wraps Terraform but adds platform engineering guardrails:
- Mandatory tagging (cost-center, environment, owner, managed-by) is enforced via `provider.default_tags` — every resource gets tagged automatically
- The S3 backend ensures state is stored centrally, not locally
- The approval step prevents accidental infrastructure changes

This is the **Provisioning & Runtime Layer** — Terraform does the heavy lifting, but the platform enforces consistency.

---

## Step 6: Run Policy Validation

Validate a blueprint against all policy scanners:

```bash
./platform validate ../catalog/eks --catalog-path ../catalog
```

Or run specific scanners:

```bash
# OPA policies only (tagging, security, compute, networking)
./platform validate ../catalog/eks --opa --catalog-path ../catalog

# Checkov only (CIS benchmarks, AWS best practices)
./platform validate ../catalog/eks --checkov --catalog-path ../catalog

# TFSec only (security-focused static analysis)
./platform validate ../catalog/eks --tfsec --catalog-path ../catalog
```

You can also use the Makefile from the project root:

```bash
cd ..  # back to project root
make scan-all       # Run Checkov + TFSec + OPA across all blueprints
make scan-checkov   # Checkov only
make scan-tfsec     # TFSec only
make scan-opa       # OPA only
make validate       # terraform fmt + validate
```

**What's happening:** Three different policy engines evaluate the Terraform code:

| Engine | What It Checks | How It Works |
|--------|---------------|--------------|
| **OPA** | Custom organizational policies (tagging, approved regions/instances, encryption) | Evaluates Rego rules in `policies/opa/` against Terraform plan JSON |
| **Checkov** | CIS benchmarks, AWS security best practices (200+ built-in checks) | Static analysis of `.tf` files using `policies/checkov/.checkov.yaml` config |
| **TFSec** | Security-focused checks (encryption, public access, IAM) | Static analysis with custom rules from `policies/tfsec/platform_rules.yaml` |

This is the **Policy & Compliance Layer** — governance-as-code that runs automatically, not manual reviews. Policies are versioned alongside the code they govern.

---

## Step 7: Query OPA Policies Directly

With the OPA server running (from docker-compose), you can query policies via REST:

```bash
# Check tagging policy
curl -s localhost:8181/v1/data/platform/tagging | jq .

# Check security policy
curl -s localhost:8181/v1/data/platform/security | jq .

# Check compute guardrails
curl -s localhost:8181/v1/data/platform/compute | jq .

# Evaluate a specific input against tagging policy
curl -s -X POST localhost:8181/v1/data/platform/tagging/deny \
  -d '{"input": {"resource": {"tags": {"environment": "dev"}}}}' | jq .
```

**What's happening:** OPA runs as a sidecar service, exposing policies as a REST API. This means any tool — the CLI, CI/CD pipelines, Backstage, or custom scripts — can evaluate policies consistently. The Rego files in `policies/opa/` define the rules:

- `tagging.rego` — Requires cost-center, environment, owner, managed-by tags
- `security.rego` — No public S3, encrypted EBS/RDS, HTTPS on ALBs, no SSH from 0.0.0.0/0
- `compute.rego` — Approved instance types and regions only
- `networking.rego` — DNS support enabled, NAT gateways for private subnets

---

## Step 8: Examine CI/CD Pipelines

### GitHub Actions (primary)

The `pipelines/github-actions/` directory contains reusable workflows:

- **`terraform-plan.yml`** — Runs on every PR: fmt check, validate, Checkov, TFSec, terraform plan. Posts the plan as a PR comment.
- **`terraform-apply.yml`** — Runs on merge to main: plan, manual approval (via GitHub environment protection), then apply.
- **`blueprint-validate.yml`** — Matrix job that validates all 7 blueprints in parallel on any PR touching `catalog/`.

All workflows use **OIDC authentication** — no static AWS keys. The workflow assumes a role via `aws-actions/configure-aws-credentials`.

### AWS CodePipeline (alternative)

The `pipelines/codepipeline/` directory contains Terraform to provision a CodePipeline:

- **Source stage** — GitHub v2 connection (CodePipeline has no built-in SCM)
- **Plan stage** — CodeBuild runs terraform plan + security scans
- **Approval stage** — SNS notification for manual approval
- **Deploy stage** — CodeBuild runs terraform apply

**What's happening:** The CI/CD templates are the **Pipeline Orchestrator** from the platform architecture. They embed policy checks directly into the deployment flow — security scanning happens automatically on every PR, not as an afterthought.

---

## Step 9: Tear Down

```bash
# Stop all services
docker-compose down -v

# Clean up CLI binary
cd cli && task clean
```

If you provisioned real AWS infrastructure in Steps 5, destroy it:

```bash
cd catalog/ecs-fargate
terraform destroy
```

---

## Architecture Recap

What you just walked through maps to the 5-layer platform engineering architecture:

```
┌─────────────────────────────────────────────────┐
│  1. Developer Interface                         │
│     Backstage Portal (Step 2-3)                 │
│     Platform CLI (Step 4-5)                     │
├─────────────────────────────────────────────────┤
│  2. Platform Core                               │
│     Blueprint Catalog (7 blueprints)            │
│     Scaffolder Templates (4 categories)         │
│     Pipeline Templates (GitHub Actions/CodePipeline) │
├─────────────────────────────────────────────────┤
│  3. Policy & Compliance                         │
│     OPA Policies (Step 6-7)                     │
│     Checkov Scans (Step 6)                      │
│     TFSec Scans (Step 6)                        │
│     Input Validation (JSON Schema)              │
├─────────────────────────────────────────────────┤
│  4. Provisioning & Runtime                      │
│     Terraform Init/Plan/Apply (Step 5)          │
│     S3 State Backend + DynamoDB Lock            │
│     Provider Default Tags (auto-tagging)        │
├─────────────────────────────────────────────────┤
│  5. Observability & Audit                       │
│     Cost Tagging (cost-center, owner, env)      │
│     OPA Audit Trail (Step 7)                    │
│     Pipeline Logs (Step 8)                      │
└─────────────────────────────────────────────────┘
```

The key insight: **developers interact with layers 1-2 (portal and catalog), while layers 3-5 operate transparently.** Policy checks, state management, and tagging happen automatically — no manual gates, no tribal knowledge.
