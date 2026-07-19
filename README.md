# Platform Engineering IDP Demo

A fully functional Internal Developer Platform (IDP) built on AWS, demonstrating
how platform engineering teams can provide self-service infrastructure provisioning
through a developer portal, policy guardrails, and CI/CD pipelines.

This project accompanies a three-part blog series on building a platform
engineering practice with AWS services.

---

## Architecture Overview

The platform follows the five-layer IDP reference architecture. Both the Backstage
portal and the CLI converge on the same governed provisioning pipeline — no local
Terraform execution.

```
 +-----------------------------------------------------------------------+
 |                    Layer 5: Developer Interface                       |
 |                                                                       |
 |   Backstage UI (backstage/)         Go CLI (cli/)                    |
 |   Browse catalog, fill forms        catalog list/describe/provision  |
 +------------------+----------------------------+-----------------------+
                    |                            |
                    v                            v
 +-----------------------------------------------------------------------+
 |                    Layer 4: Provisioning Pipeline                     |
 |                                                                       |
 |   GitHub Actions (triggered via GitHub API)                          |
 |   1. OIDC auth → assume AWS role                                     |
 |   2. terraform init (S3 backend with native file locking)            |
 |   3. terraform plan                                                  |
 |   4. terraform show -json → OPA eval ─── POLICY GATE                |
 |   5. approval (GitHub environment protection)                        |
 |   6. terraform apply                                                 |
 +-----------------------------------------------------------------------+
                    |
 +------------------v----------------------------------------------------+
 |                   Layer 3: Policy & Governance                       |
 |                                                                       |
 |   OPA (Rego)    |    Checkov (CI advisory)  |  TFSec (CI advisory)  |
 |   (policies/)        (policies/checkov/)       (policies/tfsec/)    |
 |   Tagging, security, compute, networking guardrails                  |
 |   OPA is the runtime gate — Checkov/TFSec are CI-only advisories    |
 +-----------------------------------------------------------------------+
                    |
 +------------------v----------------------------------------------------+
 |                Layer 2: Platform Core                                 |
 |                                                                       |
 |   Blueprint catalog (catalog/)      Pipeline templates (pipelines/)  |
 |   Scaffolder templates (backstage/templates/)                        |
 +-----------------------------------------------------------------------+
                    |
 +------------------v----------------------------------------------------+
 |                Layer 1: Infrastructure Blueprints                     |
 |                                                                       |
 |   Terraform modules in catalog/                                       |
 |   bastion | ecs | ecs-fargate | eks | eks-auto | elasticache | webapp |
 +-----------------------------------------------------------------------+
```

---

## Product Catalog

The platform ships with 7 infrastructure blueprints:

| Blueprint      | Description                                                          | Category   |
|----------------|----------------------------------------------------------------------|------------|
| `bastion`      | Bastion host with full VPC networking, subnets, NAT gateways         | networking |
| `ecs`          | ECS on EC2 with CodeDeploy blue-green, ALB, auto-scaling             | containers |
| `ecs-fargate`  | Serverless ECS Fargate with ALB, CodeDeploy blue-green               | containers |
| `eks`          | Managed EKS with Karpenter auto-scaling, KMS, Fargate, IRSA         | kubernetes |
| `eks-auto`     | EKS Auto Mode with native compute, ELB, block storage               | kubernetes |
| `elasticache`  | Redis single-node and cluster-mode with VPC and bastion access       | caching    |
| `webapp`       | EC2 web app with Auto Scaling Group, ALB, CPU target tracking        | compute    |

---

## Prerequisites

| Tool        | Version | Purpose                                |
|-------------|---------|----------------------------------------|
| Terraform   | 1.5+    | Infrastructure provisioning            |
| Docker      | 24+     | Local Backstage deployment             |
| Go          | 1.22+   | Building the CLI                       |
| Node.js     | 18+     | Backstage portal                       |
| go-task     | 3+      | CLI build tasks                        |
| AWS CLI     | 2.x     | AWS setup                              |
| GitHub CLI  | 2.x     | Repo and secrets management            |

---

## AWS Setup

The platform uses GitHub Actions with OIDC authentication — no static AWS keys.

### 1. Create the GitHub Actions OIDC provider

```bash
aws iam create-open-id-connect-provider \
  --url "https://token.actions.githubusercontent.com" \
  --client-id-list "sts.amazonaws.com" \
  --thumbprint-list "6938fd4d98bab03faadb97b34396831e3780aea1"
```

### 2. Create the IAM role

Create a trust policy file (`trust-policy.json`). Replace `<ACCOUNT_ID>` and `<GITHUB_ORG>/<REPO>` with your values:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::<ACCOUNT_ID>:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
        },
        "StringLike": {
          "token.actions.githubusercontent.com:sub": "repo:<GITHUB_ORG>/<REPO>:*"
        }
      }
    }
  ]
}
```

```bash
aws iam create-role \
  --role-name platform-engineering-github-actions \
  --assume-role-policy-document file://trust-policy.json \
  --description "IAM role for Platform Engineering GitHub Actions workflows"

# Attach permissions (scope down for production use)
aws iam attach-role-policy \
  --role-name platform-engineering-github-actions \
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
```

### 3. Create the S3 state bucket

```bash
BUCKET="platform-engineering-tfstate-$(aws sts get-caller-identity --query Account --output text)"

aws s3api create-bucket --bucket "$BUCKET" --region us-east-1

aws s3api put-bucket-versioning \
  --bucket "$BUCKET" \
  --versioning-configuration Status=Enabled

aws s3api put-public-access-block \
  --bucket "$BUCKET" \
  --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
```

> **Note:** No DynamoDB table needed. Terraform's S3 backend supports native file locking via `use_lockfile = true` (DynamoDB-based locking is deprecated).

### 4. Set GitHub secrets

```bash
ROLE_ARN="arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):role/platform-engineering-github-actions"

gh secret set AWS_ROLE_ARN --repo <owner>/<repo> --body "$ROLE_ARN"
gh secret set TF_STATE_BUCKET --repo <owner>/<repo> --body "$BUCKET"
```

Only two secrets are needed. The AWS region is specified per-blueprint in Terraform (`var.region`), not as a GitHub secret.

### 5. Create GitHub environment with approval gate

```bash
gh api repos/<owner>/<repo>/environments/production \
  --method PUT \
  --field 'wait_timer=0' \
  --field 'reviewers[][type]=User' \
  --field "reviewers[][id]=$(gh api user --jq '.id')"
```

---

## Quick Start

### 1. Clone and configure

```bash
git clone https://github.com/zzenonn/platform-engineering-demo.git
cd platform-engineering-demo

cp .env.example .env
# Edit .env and set POSTGRES_PASSWORD and GITHUB_TOKEN
```

### 2. Start the platform

```bash
docker compose up -d
```

This starts:
- **Backstage** portal on http://localhost:3000
- **PostgreSQL** database on localhost:5432
- **OPA** policy server on http://localhost:8181

### 3. Access the Backstage portal

Open http://localhost:3000. You will see:
- The **Catalog** listing all 7 infrastructure blueprints
- The **Create** page with scaffolder templates for provisioning

### 4. Use the CLI

```bash
cd cli
task build

# List all available blueprints
./platform catalog list --catalog-path ../catalog

# Describe a specific blueprint
./platform catalog describe eks --catalog-path ../catalog

# Provision infrastructure (triggers GitHub Actions pipeline)
./platform provision ecs-fargate \
  --env dev \
  --region us-east-1 \
  --owner team-alpha \
  --cost-center CC-100
```

### 5. Run policy scans

```bash
# From the project root
make scan-all
```

A detailed, learner-oriented walkthrough (with the "recursion levels" model and the end-to-end demo script) is being authored as part of the docs unit and will live under `docs/`.

---

## Directory Structure

```
platform-engineering-demo/
├── backstage/              Backstage developer portal (Node.js/TypeScript)
│   ├── app-config.yaml     Application configuration
│   ├── all-catalog.yaml    Aggregated catalog locations
│   ├── templates/          Scaffolder templates for provisioning workflows
│   └── packages/           Frontend and backend Backstage packages
├── catalog/                Infrastructure blueprints (Terraform)
│   ├── bastion/            Bastion host + VPC
│   ├── ecs/                ECS on EC2
│   ├── ecs-fargate/        ECS Fargate (serverless)
│   ├── eks/                EKS with Karpenter
│   ├── eks-auto/           EKS Auto Mode
│   ├── elasticache/        Redis ElastiCache
│   └── webapp/             EC2 Auto Scaling web app
├── cli/                    Go CLI tool
│   ├── cmd/                CLI commands (Cobra)
│   ├── internal/           Business logic (catalog, config, output, runner)
│   └── Taskfile.yaml       go-task build tasks
├── docs/                   Documentation and demo walkthroughs
├── pipelines/              CI/CD pipeline definitions
│   ├── codepipeline/       AWS CodePipeline (alternative)
│   └── github-actions/     GitHub Actions workflows (primary)
├── policies/               Policy-as-code guardrails
│   ├── opa/                OPA Rego policies (runtime gate)
│   ├── checkov/            Checkov configuration (CI advisory)
│   └── tfsec/              TFSec custom rules (CI advisory)
├── docker-compose.yml      Local development orchestration
├── .env.example            Environment variable reference
└── Makefile                Policy scanning and validation targets
```

---

## Provisioning Flow

Both the portal and CLI trigger the same governed pipeline:

1. **Developer** fills a form (Backstage) or runs a command (CLI)
2. A **GitHub repo** is created with the blueprint Terraform code, tfvars, and workflows
3. A **GitHub Actions workflow** is dispatched automatically
4. The workflow runs:
   - **OIDC auth** — assumes the AWS IAM role (no static keys)
   - **terraform init** — configures S3 backend with file locking
   - **terraform plan** — generates the execution plan
   - **OPA policy gate** — evaluates plan JSON against tagging, security, compute, and networking policies. **Blocks apply if any policy denies.**
   - **Approval** — requires manual approval via GitHub environment protection
   - **terraform apply** — provisions the infrastructure

---

## Policy & Governance

### OPA (Runtime Gate)

OPA policies in `policies/opa/` are the **enforcement layer** — they evaluate Terraform plan JSON and block provisioning if violations are found:

- **Tagging** (`tagging.rego`): Required tags — cost-center, environment, owner, managed-by
- **Security** (`security.rego`): No public S3, encrypted EBS/RDS, no open SSH
- **Compute** (`compute.rego`): Approved instance types and regions
- **Networking** (`networking.rego`): VPC DNS, CIDR limits

### Checkov & TFSec (CI Advisory)

Checkov and TFSec run in CI/CD pipelines as advisory checks. They don't block provisioning — they flag issues on PRs for developer awareness.

### Running policy scans locally

```bash
make scan-all       # Run all scanners
make scan-opa       # OPA only
make scan-checkov   # Checkov only
make scan-tfsec     # TFSec only
make validate       # Terraform fmt + validate
```

---

## Blog Series

This project accompanies a three-part blog series on platform engineering:

1. **Why Platform Engineering Matters** — The case for treating infrastructure as a product
2. **Architecture, Operating Model, and Governance** — The five-layer architecture and governance-as-code
3. **The Maturity Roadmap and Tech Stack** — Phased evolution from bootstrap to AI-assisted

---

## License

This project is provided as a demonstration for educational purposes alongside
the accompanying blog series.
