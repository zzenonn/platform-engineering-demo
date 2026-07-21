# Platform Engineering IDP Demo

A working Internal Developer Platform (IDP) on AWS. It shows how a platform team can
give application developers **self-service infrastructure** through a portal, guarded
by policy, delivered by pipelines, without anyone writing Terraform by hand or filing
a ticket.

It is also a **learning artifact**: if you are new to platform engineering, start with
the guided walkthrough in [`docs/`](docs/README.md), which explains the *why* before
the *how* and doubles as a presenter script.

Everything is **AWS-native** (CodeCommit, CodePipeline, CodeBuild) and **all Terraform**.
There is no GitHub, no hand-run CLI, and no ClickOps.

---

## The 60-second mental model

An IDP lets a developer go from "I need a Kubernetes cluster" to a running,
policy-compliant cluster through a **golden path**: an opinionated, governed route they
can self-serve. The platform team stands the machinery up once; developers use the
portal and never touch the plumbing.

```mermaid
flowchart TD
    Dev["Developer"] --> BS["Backstage portal"]
    BS -->|"commits a spec file"| REQ["provisioning-requests repo (CodeCommit)"]
    REQ -->|"commit auto-triggers"| FACT["Pipeline factory (CodePipeline)"]
    FACT -->|"seeds repo + terraform apply"| WP["Workload pipeline (one per product)"]
    WP --> PLAN["plan"] --> GATE["OPA policy gate"] --> APPROVE["manual approval"] --> APPLY["apply"] --> INFRA["AWS infrastructure"]
```

Backstage never runs Terraform and holds no build-trigger permission. It does exactly
one thing: **commits a small spec file** to a requests repo. That commit triggers the
**pipeline factory**, which creates the workload's own governed pipeline. That pipeline
runs plan, the OPA policy gate, a manual approval, and apply.

The full model (the "recursion levels" from bootstrap to workload infra, and where
`terraform apply` runs at each) is in [`docs/02-recursion-levels.md`](docs/02-recursion-levels.md).

---

## The five-layer architecture, mapped to this repo

```text
+-----------------------------------------------------------------------+
| Layer 5: Developer Interface                                          |
|   Backstage portal (backstage/): browse the catalog, fill a form      |
+-----------------------------------------------------------------------+
                     |
+-----------------------------------------------------------------------+
| Layer 4: Provisioning Pipeline (bootstrap/)                           |
|   Pipeline factory + per-workload CodePipeline:                       |
|   Source -> Plan -> OPA gate -> Manual approval -> Apply              |
|   Cross-account apply via the assumed platform-deploy role            |
+-----------------------------------------------------------------------+
                     |
+-----------------------------------------------------------------------+
| Layer 3: Policy and Governance (policies/)                            |
|   OPA (Rego) is the runtime gate (blocks apply).                      |
|   Checkov and TFSec run as CI advisories (non-blocking).              |
+-----------------------------------------------------------------------+
                     |
+-----------------------------------------------------------------------+
| Layer 2: Platform Core                                                |
|   Blueprint catalog (catalog/), scaffolder templates                  |
|   (backstage/templates/), the workload-pipeline template (bootstrap/) |
+-----------------------------------------------------------------------+
                     |
+-----------------------------------------------------------------------+
| Layer 1: Infrastructure Blueprints                                    |
|   Terraform in catalog/ + vendored modules in modules/                |
|   bastion, ecs, ecs-fargate, eks, eks-auto, elasticache, webapp       |
+-----------------------------------------------------------------------+
```

---

## Product catalog

Seven blueprints ship in `catalog/`. Three are wired for self-service provisioning
today; the rest are browse-only in the catalog until wired (see the extension guide).

| Blueprint     | Description                                                   | Provisionable |
|---------------|---------------------------------------------------------------|---------------|
| `bastion`     | Bastion host with full VPC networking                         | Yes           |
| `webapp`      | EC2 web app with Auto Scaling Group, ALB, CPU target tracking | Yes           |
| `eks`         | Managed EKS with Karpenter, KMS, Fargate, IRSA                | Yes           |
| `ecs`         | ECS on EC2 with CodeDeploy blue-green                         | Browse-only   |
| `ecs-fargate` | Serverless ECS Fargate with ALB                               | Browse-only   |
| `eks-auto`    | EKS Auto Mode                                                 | Browse-only   |
| `elasticache` | Redis single-node and cluster-mode                            | Browse-only   |

Wiring the remaining blueprints is a documented extension path (see
[`docs/04-extending.md`](docs/04-extending.md)).

---

## Prerequisites

| Tool      | Version | Purpose                                        |
|-----------|---------|------------------------------------------------|
| Terraform | 1.5+    | The whole platform + workloads are Terraform   |
| AWS CLI   | 2.x     | Credentials, bootstrap helpers, teardown       |
| Docker    | 24+     | Running Backstage locally (optional)           |

You also need an AWS account you can deploy into, and an S3 bucket for Terraform state
that you create out of band (the platform cannot store the state for the bucket that
holds its own state). Full prerequisites, including the multi-account conventions, are
in [`docs/03-walkthrough.md`](docs/03-walkthrough.md).

---

## Quick start

There are two ways to run the portal. Both drive the same remote AWS platform, and both
start from the **same configuration block**. Set these once; every command below inherits
them. Terraform reads `TF_VAR_*` automatically, so there are no inline `-var` flags.

```bash
# --- configuration (set these once) ---
export AWS_PROFILE="my-aws-profile"                  # omit if you use default creds/env keys
export AWS_REGION="us-east-1"                        # deploy region (e.g. ap-southeast-1 for Singapore)
export TF_STATE_BUCKET="my-unique-tfstate-bucket"    # must be globally unique; you create it below

export TF_VAR_state_bucket="$TF_STATE_BUCKET"        # state bucket (Terraform backend)
export TF_VAR_region="$AWS_REGION"                   # provider region (var.region)
export TF_VAR_platform_account_id="$(aws sts get-caller-identity --query Account --output text)"

# --- one-time state bucket (Terraform cannot store the state for its own state bucket) ---
# us-east-1: omit the LocationConstraint line. Every other region requires it.
aws s3api create-bucket --bucket "$TF_STATE_BUCKET" --region "$AWS_REGION" \
  --create-bucket-configuration LocationConstraint="$AWS_REGION"
aws s3api put-bucket-versioning --bucket "$TF_STATE_BUCKET" \
  --versioning-configuration Status=Enabled
```

**Hosted:** Backstage runs on AWS (ECS + RDS + ALB) behind an IP-restricted load balancer.
Because ECS pulls the portal image from ECR, and ECR does not exist until the first apply,
hosted mode is a three-move sequence: bootstrap with the portal off, push the image, then
re-apply with it on.

```bash
cd bootstrap

# The ALB is locked to the source IP you browse from (no allow-all default).
# This captures your current public IP; re-run it and re-apply if your IP changes.
export TF_VAR_backstage_allowed_ingress_cidrs="[\"$(curl -s https://checkip.amazonaws.com)/32\"]"

# 1. bootstrap with the portal OFF (creates the ECR repo, factory, requests repo, etc.)
export TF_VAR_deploy_backstage="false"
terraform init \
  -backend-config="bucket=$TF_STATE_BUCKET" \
  -backend-config="key=bootstrap/terraform.tfstate" \
  -backend-config="region=$AWS_REGION"
terraform apply

# 2. build and push the Backstage image to the ECR repo just created
cd ../backstage
ECR_URL="$(terraform -chdir=../bootstrap output -raw ecr_repository_url)"
aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "$(dirname "$ECR_URL")"
# The Dockerfile is multi-stage: yarn install + build run inside docker,
# so no host Node/yarn toolchain is needed.
docker image build . -f packages/backend/Dockerfile --tag "${ECR_URL}:latest"
docker push "${ECR_URL}:latest"

# 3. re-apply with the portal ON
cd ../bootstrap
export TF_VAR_deploy_backstage="true"
terraform apply
terraform output -raw portal_url    # open this in the browser
```

**Local:** the platform runs on AWS, the portal runs on your laptop. No public ALB, so no
IP whitelist needed.

```bash
cd bootstrap
export TF_VAR_deploy_backstage="false"
terraform init \
  -backend-config="bucket=$TF_STATE_BUCKET" \
  -backend-config="key=bootstrap/terraform.tfstate" \
  -backend-config="region=$AWS_REGION"
terraform apply

cd ..
cp .env.example .env    # set POSTGRES_PASSWORD, AWS_REGION, PLATFORM_REQUESTS_REPO (= requests-repo output)
docker compose up -d
# open http://localhost:3000
```

See [`bootstrap/README.md`](bootstrap/README.md) for the full platform inputs and
[`backstage/README.md`](backstage/README.md) for the portal.

---

## Provisioning and teardown flow

**Provision.** A developer fills a form in Backstage and submits. Backstage commits a
spec (`requests/<workload>.json`) to the provisioning-requests repo. That commit triggers
the pipeline factory, which **seeds the workload's own CodeCommit repo** with the
blueprint Terraform and the developer's inputs, then creates the workload's pipeline.
That pipeline runs plan, the OPA gate, a manual approval, and apply, in the target
account via the assumed `platform-deploy` role.

**Deprovision.** The "Deprovision" action commits a `<workload>.destroy.json`; the
factory tears the workload down (destroy its infra, destroy its pipeline, delete its
repo). For a full demo reset, `bootstrap/sweep.sh` destroys all workloads and then the
platform, in the safe order. See [`docs/05-cost-and-teardown.md`](docs/05-cost-and-teardown.md).

---

## Policy and governance

- **OPA (`policies/opa/`)** is the **runtime gate**. Each workload pipeline evaluates the
  Terraform plan against tagging, security, compute, and networking policies and **blocks
  apply** on any deny. Run the policy unit tests with `make test-opa`.
- **Checkov and TFSec** run as **CI advisories** only; they surface issues but do not block.

```bash
make scan-all       # validate + opa tests + checkov + tfsec + opa eval
make test-opa       # OPA policy unit tests
make validate       # terraform fmt + validate
```

---

## Directory structure

```text
platform-engineering-demo/
  backstage/     Developer portal (Node.js/TypeScript): catalog + scaffolder templates
  bootstrap/     The single terraform apply that stands up the platform
    modules/     network, artifacts, opa-artifacts, iam, ecr,
                 workload-pipeline (the golden-path template),
                 pipeline-provisioner (the factory), backstage (hosted mode)
    sweep.sh     Full-demo teardown (workloads then platform)
  catalog/       Seven infrastructure blueprints (Terraform + Backstage metadata)
  modules/       Vendored infrastructure modules the blueprints depend on
  policies/      OPA (runtime gate), Checkov + TFSec (CI advisories)
  docs/          Learner walkthrough, concepts, recursion model, extension guides
  docker-compose.yml   Local portal (Backstage + PostgreSQL)
  Makefile       Policy scanning and validation targets
```

---

## Learn more

The [`docs/`](docs/README.md) directory is the guided path:

1. [`01-concepts.md`](docs/01-concepts.md): platform engineering and IDP concepts, and why this demo is built the way it is
2. [`02-recursion-levels.md`](docs/02-recursion-levels.md): the bootstrap-to-workload model and where `terraform apply` runs
3. [`03-walkthrough.md`](docs/03-walkthrough.md): the end-to-end walkthrough (also a presenter script)
4. [`04-extending.md`](docs/04-extending.md): add a product, add a guardrail, wire a blueprint
5. [`05-cost-and-teardown.md`](docs/05-cost-and-teardown.md): running cost and how to tear it all down

---

## License

Provided as an educational demonstration of platform engineering on AWS.
