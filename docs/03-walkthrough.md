# 3. Walkthrough: bootstrap to teardown

This is the end-to-end path. It works as a first run-through and as a presenter script.
Each step has three parts: **Do** (the commands), **Under the hood** (what actually
happens), and **Why it matters**.

For the concepts behind any of this, see [01-concepts.md](01-concepts.md); for the level
model, [02-recursion-levels.md](02-recursion-levels.md).

## Prerequisites

Before you start, you need:

1. **An AWS account you can deploy into**, with credentials configured. Run
   `aws sts get-caller-identity` and confirm it returns your account. Identity Center /
   SSO is fine (`aws sso login`).
2. **An S3 bucket for Terraform state**, created out of band. Terraform cannot store the
   state for the bucket that holds its own state, so this one bucket is a manual
   prerequisite (the standard "bootstrap the backend" pattern). Enable versioning on it.
3. **A target account convention.** Each account you provision *into* is expected to have
   a `platform-deploy` IAM role that the pipelines assume. For a single-account demo, the
   platform account can also be the target: create a `platform-deploy` role there that the
   pipeline's CodeBuild role can assume. Account discovery is a static map for the demo
   (see [01-concepts.md](01-concepts.md)).
4. **Tools:** Terraform 1.5+, AWS CLI v2. Docker 24+ only if you run the portal locally.

## Step 1: Bootstrap the platform (L0)

**Do:**

```bash
cd bootstrap

export AWS_REGION="us-east-1"
export TF_STATE_BUCKET="my-tfstate-bucket"       # the bucket you pre-created
export TF_VAR_state_bucket="$TF_STATE_BUCKET"
export TF_VAR_region="$AWS_REGION"
export TF_VAR_platform_account_id="$(aws sts get-caller-identity --query Account --output text)"
export TF_VAR_deploy_backstage="false"           # start local; hosted mode is Step 2b

terraform init \
  -backend-config="bucket=$TF_STATE_BUCKET" \
  -backend-config="key=bootstrap/terraform.tfstate" \
  -backend-config="region=$AWS_REGION"

terraform apply
```

**Under the hood:** this one apply creates the whole platform: the VPC, the artifact and
OPA-policy S3 buckets (the OPA `.rego` files are uploaded so pipelines fetch a consistent
copy), the least-privilege IAM roles, the ECR repo, the **pipeline factory**, and the
`provisioning-requests` CodeCommit repo. It also bundles the catalog, the vendored
modules, and the workload-pipeline module to S3 so the factory can seed workloads later.

**Why it matters:** this is level L0, the trusted root. A human runs it once. Note the
outputs, especially `provisioning_requests_repo` and `pipeline_factory_name`.

## Step 2: Start the portal

### 2a: Local (recommended for a first run)

**Do:**

```bash
cd ..
cp .env.example .env
# set POSTGRES_PASSWORD, AWS_REGION, PLATFORM_REQUESTS_REPO (= the requests repo output)
docker compose up -d
# open http://localhost:3000
```

**Under the hood:** Backstage and PostgreSQL run on your machine. The portal authenticates
to AWS as **your own identity** through your mounted `~/.aws` (so `aws sso login` first).
The platform it talks to is the remote one you just bootstrapped.

**Why it matters:** local mode is the fastest way to see the flow, and it proves the portal
holds no special power: it just needs push access to one repo.

### 2b: Hosted (portal on AWS)

Hosted mode runs the identical container on ECS Fargate with RDS behind an ALB. Because the
ECS service pulls the image from ECR, you push the image once after the ECR repo exists:

**Do:**

```bash
# after Step 1 created the ECR repo (see the ecr_repository_url output)
cd backstage
aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "$(dirname "$(terraform -chdir=../bootstrap output -raw ecr_repository_url)")"
# The Dockerfile is multi-stage (install + build happen inside docker), so no host yarn build is needed.
docker image build . -f packages/backend/Dockerfile --tag "$(terraform -chdir=../bootstrap output -raw ecr_repository_url):latest"
docker push "$(terraform -chdir=../bootstrap output -raw ecr_repository_url):latest"

# then re-apply bootstrap with hosting on
cd ../bootstrap
export TF_VAR_deploy_backstage="true"
export TF_VAR_backstage_allowed_ingress_cidrs='["203.0.113.0/24"]'   # your CIDR; no allow-all default
terraform apply
# open the portal_url output
```

**Why it matters:** hosted mode is the "real" operating posture. The portal has its own
scoped task role instead of your credentials, and the whole platform is one `terraform apply`
away once the image exists.

## Step 3: Provision a blueprint

**Do:** in Backstage, open **Create**, choose **Provision Compute Infrastructure**, pick
`webapp`, and fill the form: project name, environment (`dev`), target account, owner, cost
center. Submit.

**Under the hood:** Backstage renders a spec file and commits `requests/<project>-dev.json`
to the provisioning-requests repo (via the official `aws:codecommit:publish` action). That
is the only AWS write the portal makes.

**Why it matters:** this is the whole self-service surface. No Terraform, no ticket.

## Step 4: The factory creates the workload's pipeline (L1)

**Under the hood:** the commit auto-triggers the pipeline factory. It reads the spec,
creates a new CodeCommit repo named after the workload, seeds it with the `webapp`
blueprint's Terraform + the vendored modules + a generated `backend.tf` and
`terraform.tfvars.json` from your form inputs, then `terraform apply`s the workload-pipeline
module to create the workload's own pipeline.

**Do:** watch the factory run in the CodePipeline console (`pipeline_factory_name` output).
When it finishes, a new pipeline named `platform-<workload>` exists.

**Why it matters:** this is the "pipeline that creates pipelines" level. It is automatic but
constrained (see [02-recursion-levels.md](02-recursion-levels.md)).

## Step 5: Observe the governed pipeline (L2)

**Do:** open the `platform-<workload>` pipeline. Watch it run: **Source**, **Plan and Gate**,
**Approval**, **Apply**.

**Under the hood:** the plan stage runs `terraform plan`, converts it to JSON, and evaluates
it with OPA. If any `deny` fires (missing tags, a public bucket, an open SSH rule, a
disallowed instance type or region), the build fails and apply never happens. If the gate
passes, the pipeline waits at a **manual approval**. When you approve, the apply stage
assumes the target account's `platform-deploy` role and applies the plan.

**Do:** review the plan and OPA output in the build logs, then approve the manual gate.

**Why it matters:** this is governance-as-code in action. Compliance is enforced mechanically
before anything is created, and a human still signs off on the actual change.

## Step 6: Verify the resources

**Do:** in the target account, confirm the resources exist (for `webapp`: an Auto Scaling
Group, an ALB, security groups). The workload's outputs (for example the ALB DNS name) are
captured by the apply stage.

**Why it matters:** the developer now has working, tagged, policy-compliant infrastructure
they never had to write Terraform for.

## Step 7: Tear it down

**Per workload (Do):** in Backstage, run the **Deprovision a Workload** template: enter the
workload name and target account, tick the confirmation, submit.

**Under the hood:** Backstage commits `<workload>.destroy.json`. The factory routes on the
`destroy` action: it clones the seeded repo and `terraform destroy`s the infrastructure,
destroys the workload's pipeline, deletes the workload repo, and removes the spec files
(which drops the catalog entry).

**Full reset (Do):** to remove everything, use the sweeper rather than a bare destroy:

```bash
cd bootstrap
export AWS_REGION=... TF_STATE_BUCKET=...
./sweep.sh --dry-run    # see what would go
./sweep.sh              # destroy all workloads, then the platform
```

**Why it matters:** ordering is load-bearing. The platform holds the pipelines and roles
that destroy workloads, so destroying the platform first would strand workload resources.
The sweeper enforces workloads-before-platform; see [05-cost-and-teardown.md](05-cost-and-teardown.md).

## Known limitation

Per-workload teardown runs in the factory build, gated only by the Backstage confirmation,
not in each workload's own pipeline with its own approval. For a demo that is acceptable;
making teardown as governed as provisioning is a documented next step in
[04-extending.md](04-extending.md).
