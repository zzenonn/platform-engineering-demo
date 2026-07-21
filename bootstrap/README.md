# `bootstrap/`: stand up the platform with one `terraform apply`

This directory is the **entry point** to the whole demo. Running it creates the AWS
"platform" that the Internal Developer Platform (IDP) runs on: the CI/CD machinery
that turns a developer's request into real, governed infrastructure.

> **New to platform engineering?** Read the "What is this?" section first; it explains
> the *why* before the *how*. (A fuller, guided walkthrough is forthcoming under `../docs/`.)

## What is this? (the 60-second mental model)

An **Internal Developer Platform** lets application developers self-service
infrastructure through a **golden path**: an opinionated, governed route from
"I need an EKS cluster" to a running, policy-compliant cluster, without them
writing Terraform or filing a ticket.

For that to work, a **platform team** stands up the machinery once. That is
what `bootstrap/` does. After it runs, developers use **Backstage** (the portal) and
never touch this directory again.

The platform this creates:

```mermaid
flowchart TD
    Dev["Developer"] --> BS["Backstage"]
    BS -->|"commits a spec"| REQ["provisioning-requests repo"]
    REQ -->|"commit auto-triggers"| FACT["Pipeline factory<br/>(CodePipeline)"]
    FACT -->|"terraform apply"| WP["Workload pipeline<br/>(one per product)"]
    WP --> PLAN["plan"] --> GATE["OPA policy gate"] --> APPROVE["manual approval"] --> APPLY["apply"] --> INFRA["AWS infra"]
```

Backstage never runs Terraform and holds no build-trigger permission: it just
**commits a small spec file** to a requests repo. That commit auto-triggers the
**pipeline factory**, which creates the workload's own pipeline; that pipeline then
provisions the infrastructure through the governed flow (plan, policy gate, approval,
apply). Everything is **AWS-native** (CodeCommit, CodePipeline, CodeBuild) and **all
Terraform**. There is no GitHub and no ClickOps.

> The two-pipeline design (why the factory apply is automatic but the workload apply
> is policy-gated) is documented in **[`modules/pipeline-provisioner/README.md`](modules/pipeline-provisioner/README.md)**.
> The forthcoming learner docs (under `../docs/`) will explain the full "recursion levels" model.

## What `terraform apply` here creates

| Piece | What it is | Why it exists |
|-------|-----------|---------------|
| `network` | A VPC (2 AZs, public plus private subnets) | Where CodeBuild (and optionally Backstage) run |
| `artifacts` | An encrypted S3 bucket | CI/CD pipeline artifacts |
| `opa-artifacts` | S3 bucket of the OPA `.rego` policies | The **governance rules** every deploy is checked against |
| `iam` | Least-privilege roles | So each piece can do exactly its job, no more |
| `ecr` | A container registry | Holds the Backstage image |
| `workload-pipeline` | A **reusable pipeline template** | The golden path each workload gets its own copy of |
| `pipeline-provisioner` | The **provisioning-requests repo + pipeline factory** (a CodePipeline) | Backstage commits a spec here; the commit auto-triggers the factory, which creates the workload's own pipeline. Backstage runs no Terraform and cannot start builds directly. |
| `backstage` | Backstage on ECS (optional) | The developer portal, when `deploy_backstage = true` |

## Prerequisites (read before running)

1. **An AWS account you can deploy into**, with credentials configured
   (`aws sts get-caller-identity` should work). Identity Center / SSO is fine.
2. **An S3 state bucket you create yourself**, passed in at init time. Terraform
   needs somewhere to store its state, and it cannot store the state for the bucket
   that holds its state, so the bucket is a one-time prerequisite (this is the
   standard "bootstrap the backend" pattern).
3. **A multi-account landing zone** *(only if you provision into other accounts)*.
   Each target account is expected to have a `platform-deploy` IAM role and a
   `platform-tfstate-<account_id>` bucket (convention). For a single-account demo you
   can point workloads at this same account. See `../docs/01-concepts.md` (account discovery).
4. Tools: Terraform >= 1.0, AWS CLI v2.

## How to run it

Set the inputs once as environment variables, then the commands stay clean and
copy-pasteable. Terraform reads `TF_VAR_*` automatically, so no inline `-var` flags.

```bash
cd bootstrap

# --- 1. Configuration (edit these) ---
export AWS_REGION="us-east-1"
export TF_STATE_BUCKET="my-tfstate-bucket"          # the bucket you pre-created

# Terraform input variables (TF_VAR_ prefix maps to variables.tf)
export TF_VAR_state_bucket="$TF_STATE_BUCKET"
export TF_VAR_region="$AWS_REGION"
export TF_VAR_platform_account_id="$(aws sts get-caller-identity --query Account --output text)"
export TF_VAR_deploy_backstage="false"              # true = also host Backstage on AWS

# When deploy_backstage=true, you MUST restrict who can reach the portal ALB.
# No allow-all default (SECURITY-07). Set your office/VPN CIDRs, or 0.0.0.0/0
# for a deliberately public demo. (JSON list syntax.)
export TF_VAR_backstage_allowed_ingress_cidrs='["203.0.113.0/24"]'

# --- 2. Create the state bucket if it does not exist yet (one-time) ---
# us-east-1: drop the LocationConstraint line (it errors there). Every other
# region (including ap-southeast-1) requires it.
aws s3api create-bucket --bucket "$TF_STATE_BUCKET" --region "$AWS_REGION" \
  --create-bucket-configuration LocationConstraint="$AWS_REGION"
aws s3api put-bucket-versioning --bucket "$TF_STATE_BUCKET" \
  --versioning-configuration Status=Enabled

# --- 3. Init (state bucket wired via backend-config) ---
terraform init \
  -backend-config="bucket=$TF_STATE_BUCKET" \
  -backend-config="key=bootstrap/terraform.tfstate" \
  -backend-config="region=$AWS_REGION"

# --- 4. Apply ---
terraform apply
```

Key inputs (see `variables.tf` for all):

| Variable (`TF_VAR_...`) | Meaning |
|-------------------------|---------|
| `state_bucket` *(required)* | The S3 bucket you pre-created for Terraform state |
| `platform_account_id` *(required)* | Account hosting the platform |
| `deploy_backstage` | `true` hosts Backstage on AWS (ECS, RDS, ALB); `false` runs it locally |
| `target_accounts` | Map of account name to id that workloads can deploy into |
| `region` | AWS region (default `us-east-1`) |

Outputs include the artifact and policy bucket names, the ECR image URL, the
provisioning-requests repo name + clone URL, the pipeline-factory name, and (when
hosted) the Backstage `portal_url`.

## Two ways to run Backstage

- **`deploy_backstage = true`**: one `terraform apply` also stands up Backstage on
  AWS. You get a portal URL. *(Hosting is implemented in the U5 work unit.)*
- **`deploy_backstage = false`**: the platform is created, but you run Backstage
  locally via `../docker-compose.yml` against this AWS platform (auth via your
  mounted `~/.aws`). Good for iterating.

## Tearing it down

```bash
# Same environment variables as above must be set.
terraform destroy
```

> **Order matters:** destroy any **provisioned workloads first**, then this
> platform. The platform holds the pipelines and roles that destroy the workloads,
> so removing it first can strand billing resources. A reset helper and the full
> teardown story come with the U8 docs.

## How this fits the bigger picture

This is **Layer 4 (Provisioning Pipeline)** of the five-layer IDP architecture. The
blueprints developers pick from live in `../catalog/`, the guardrails live in
`../policies/opa/`, and the portal lives in `../backstage/`. See the top-level
`../README.md` for the whole map.
