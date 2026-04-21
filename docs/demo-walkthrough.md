# Platform Engineering IDP - Demo Walkthrough

This document provides a step-by-step script for demonstrating the Platform
Engineering IDP. Follow each step in order to showcase the full self-service
infrastructure provisioning workflow.

**Estimated time:** 20-30 minutes

**Prerequisites:**
- Docker and Docker Compose installed
- Go 1.21+ installed (for CLI steps)
- A GitHub Personal Access Token (for catalog imports)
- AWS credentials configured (for actual Terraform provisioning)
- `.env` file configured (copy from `.env.example`)

---

## Step 1: Start the Platform

Launch all platform services using docker-compose:

```bash
cd platform-engineering
docker compose up -d
```

Wait for all services to become healthy:

```bash
docker compose ps
```

**Expected output:**

```
NAME                 IMAGE                              STATUS                   PORTS
backstage            platform-engineering-backstage      Up (healthy)             0.0.0.0:3000->7007/tcp
backstage-postgres   postgres:15-alpine                  Up (healthy)             0.0.0.0:5432->5432/tcp
backstage-opa        openpolicyagent/opa:latest-static    Up (healthy)             0.0.0.0:8181->8181/tcp
```

All three services should show `Up (healthy)`. The Backstage portal typically
takes 30-60 seconds to fully initialize on first start.

---

## Step 2: Browse the Catalog in Backstage UI

Open your browser to **http://localhost:3000**.

### What you will see

The catalog page loads as the home page, displaying all 7 infrastructure
blueprints as catalog entities:

| Component     | Type           | Owner          |
|---------------|----------------|----------------|
| bastion       | infrastructure | platform-team  |
| ecs           | infrastructure | platform-team  |
| ecs-fargate   | infrastructure | platform-team  |
| eks           | infrastructure | platform-team  |
| eks-auto      | infrastructure | platform-team  |
| elasticache   | infrastructure | platform-team  |
| webapp        | infrastructure | platform-team  |

### Explore a blueprint

1. Click on **ecs-fargate** to open its detail page
2. You will see the component metadata, owner, tags, and lifecycle status
3. The **TechDocs** tab (if configured) shows the blueprint's README
4. The **Dependencies** tab shows related components

---

## Step 3: Self-Service Provision an ECS Fargate Service via the Portal

This step demonstrates the scaffolder workflow for provisioning infrastructure
through the Backstage UI.

### Navigate to the scaffolder

1. Click **Create** in the sidebar (or navigate to http://localhost:3000/create)
2. You will see the available scaffolder templates:
   - Provision Compute Resources (EC2/ASG)
   - Provision Container Services (ECS)
   - Provision Kubernetes Cluster (EKS)
   - Provision Caching Layer (ElastiCache)

### Fill out the provisioning form

1. Click **Choose** on the "Provision Container Services" template
2. Fill in the form fields:
   - **Service Name:** `demo-api`
   - **Environment:** `dev`
   - **Launch Type:** `FARGATE`
   - **Container Image:** `nginx:latest`
   - **Container Port:** `80`
   - **Desired Count:** `2`
   - **CPU:** `256`
   - **Memory:** `512`
3. Click **Next** to review the configuration
4. Click **Create** to start the provisioning workflow

### What happens behind the scenes

The scaffolder template triggers the following steps:

1. Generates Terraform variable files from the form inputs
2. Initializes a Terraform workspace
3. Runs `terraform plan` to preview changes
4. Evaluates OPA policies against the plan
5. If policies pass, runs `terraform apply`
6. Registers the new service in the Backstage catalog

**Expected output panel:**

```
Step 1: Generate Terraform Configuration    [COMPLETED]
Step 2: Initialize Terraform Workspace      [COMPLETED]
Step 3: Run Terraform Plan                  [COMPLETED]
Step 4: Evaluate OPA Policies               [COMPLETED]
Step 5: Apply Terraform                     [COMPLETED]
Step 6: Register Catalog Entity             [COMPLETED]
```

> **Note:** Without valid AWS credentials, steps 3-5 will show simulated output
> or fail gracefully. The form and workflow structure still demonstrate the
> self-service experience.

---

## Step 4: Use the CLI to List and Describe Blueprints

Build the CLI tool:

```bash
cd cli
go build -o platform-cli ./cmd/...
```

### List all blueprints

```bash
./platform-cli catalog list
```

**Expected output:**

```
BLUEPRINT       VERSION   DESCRIPTION                                               TAGS
bastion         1.0.0     Bastion host with VPC networking                          compute, networking
ecs             1.0.0     ECS on EC2 with CI/CD and blue-green deployments          containers, compute
ecs-fargate     1.0.0     Serverless ECS Fargate with ALB and auto-scaling          containers, compute
eks             1.0.0     Managed EKS with Karpenter and IRSA                       kubernetes, containers
eks-auto        1.0.0     EKS Auto Mode with native load balancing                  kubernetes, containers
elasticache     1.0.0     Redis caching with cluster-mode replication               caching, database
webapp          1.0.0     EC2 web app with ASG and ALB                              compute, networking
```

### Describe a specific blueprint

```bash
./platform-cli catalog describe ecs-fargate
```

**Expected output:**

```
Name:         ecs-fargate
Version:      1.0.0
Owner:        platform-team
Description:  Serverless ECS Fargate with ALB, CI/CD pipeline, CodeDeploy
              blue-green deployments, and auto-scaling
Tags:         containers, compute

Input Parameters:
  service_name     (string, required)   Name of the ECS service
  environment      (string, required)   Target environment (dev/staging/prod)
  container_image  (string, required)   Docker image URI
  container_port   (number, required)   Container port to expose
  desired_count    (number, optional)   Number of running tasks (default: 2)
  cpu              (number, optional)   CPU units (default: 256)
  memory           (number, optional)   Memory in MB (default: 512)

Outputs:
  service_url      ALB DNS name for the service
  cluster_arn      ECS cluster ARN
  service_arn      ECS service ARN
```

---

## Step 5: Use the CLI to Provision Infrastructure

```bash
./platform-cli provision \
  --blueprint ecs-fargate \
  --env dev \
  --name demo-api \
  --var container_image=nginx:latest \
  --var container_port=80 \
  --var desired_count=2
```

**Expected output:**

```
Provisioning blueprint: ecs-fargate
Environment: dev
Service name: demo-api

[1/5] Loading blueprint configuration...          OK
[2/5] Validating input parameters...               OK
[3/5] Running policy checks...                     OK
[4/5] Generating Terraform workspace...            OK
[5/5] Executing Terraform plan...

Terraform Plan Output:
  + aws_ecs_cluster.main
  + aws_ecs_service.main
  + aws_ecs_task_definition.main
  + aws_lb.main
  + aws_lb_target_group.main
  + aws_lb_listener.http
  + aws_security_group.ecs_tasks
  + aws_security_group.alb

Plan: 8 to add, 0 to change, 0 to destroy.

Proceed with apply? [y/N]: y

Applying... (this may take 3-5 minutes)

Apply complete! Resources: 8 added, 0 changed, 0 destroyed.

Outputs:
  service_url = "demo-api-dev-123456789.us-east-1.elb.amazonaws.com"
  cluster_arn = "arn:aws:ecs:us-east-1:123456789:cluster/demo-api-dev"
  service_arn = "arn:aws:ecs:us-east-1:123456789:service/demo-api-dev/demo-api"
```

> **Note:** Without AWS credentials, the CLI will fail at the Terraform execution
> step. You can add `--dry-run` to see the generated configuration without
> executing it.

---

## Step 6: Run Policy Validation via CLI

Demonstrate the policy guardrails by validating blueprints:

### Run all policy scans

```bash
# From the project root
make scan-all
```

**Expected output (abbreviated):**

```
=== Running Terraform Validation ===
--- Checking catalog/bastion ---
  Checking format...
  Initializing...
  Validating...
--- Checking catalog/ecs ---
  ...
=== All blueprints passed validation ===

=== Running Checkov Policy Scan ===
--- Scanning catalog/bastion ---
Passed checks: 12, Failed checks: 0, Skipped checks: 2
--- Scanning catalog/ecs ---
Passed checks: 18, Failed checks: 0, Skipped checks: 3
  ...
=== Checkov scan complete ===

=== Running TFSec Security Scan ===
  ...
=== TFSec scan complete ===

=== Running OPA Policy Evaluation ===
  ...
=== OPA evaluation complete ===
```

### Query the OPA server directly

The OPA server exposes a REST API for policy evaluation:

```bash
# Check if a policy allows a specific instance type
curl -s http://localhost:8181/v1/data/platform/deny \
  -d '{"input": {"resource_changes": [{"type": "aws_instance", "change": {"after": {"instance_type": "m5.xlarge"}}}]}}' \
  | jq .
```

**Expected output (allowed instance type):**

```json
{
  "result": []
}
```

An empty `result` array means no policy violations. Try with a disallowed type:

```bash
curl -s http://localhost:8181/v1/data/platform/deny \
  -d '{"input": {"resource_changes": [{"type": "aws_instance", "change": {"after": {"instance_type": "x1e.32xlarge"}}}]}}' \
  | jq .
```

**Expected output (denied):**

```json
{
  "result": [
    "Instance type x1e.32xlarge is not in the allowed list for aws_instance"
  ]
}
```

---

## Step 7: See the Generated Terraform and Pipeline

After provisioning (or using `--dry-run`), examine the generated workspace:

```bash
ls /tmp/terraform-workspaces/demo-api-dev/
```

**Expected contents:**

```
main.tf               # Generated from the ecs-fargate blueprint
variables.tf          # Blueprint variable definitions
outputs.tf            # Blueprint output definitions
terraform.tfvars.json # Values from the provisioning form/CLI
backend.tf            # S3 backend configuration
```

View the generated variable values:

```bash
cat /tmp/terraform-workspaces/demo-api-dev/terraform.tfvars.json
```

**Expected output:**

```json
{
  "service_name": "demo-api",
  "environment": "dev",
  "container_image": "nginx:latest",
  "container_port": 80,
  "desired_count": 2,
  "cpu": 256,
  "memory": 512
}
```

---

## Step 8: View the CI/CD Pipeline Execution

### GitHub Actions

If using GitHub Actions, push a change to a blueprint and observe:

1. Navigate to the repository's **Actions** tab
2. The **Blueprint Validation** workflow triggers on the pull request
3. It runs `terraform fmt`, `terraform validate`, Checkov, and TFSec
4. Results are posted as PR comments
5. After merge, the **Terraform Apply** workflow executes the changes

### AWS CodePipeline

If using CodePipeline:

1. Open the AWS Console and navigate to **CodePipeline**
2. Find the pipeline named `platform-<blueprint>-<env>`
3. Observe the stages:
   - **Source:** Code pulled from the repository
   - **Plan:** CodeBuild runs `terraform plan` and policy checks
   - **Approve:** Manual approval gate (review the plan)
   - **Apply:** CodeBuild runs `terraform apply`

Each stage shows execution logs, duration, and status.

---

## Step 9: Tear Down

### Stop the platform services

```bash
docker compose down
```

This stops and removes the containers but preserves the PostgreSQL data volume.

### Remove all data (full cleanup)

```bash
docker compose down -v
```

The `-v` flag removes the named volumes (`postgres-data` and
`backstage-workdir`), deleting all stored data.

### Destroy provisioned infrastructure

If you applied Terraform in previous steps:

```bash
cd /tmp/terraform-workspaces/demo-api-dev
terraform destroy -auto-approve
```

Repeat for each workspace that was created during the demo.

### Verify cleanup

```bash
docker compose ps       # Should show no containers
docker volume ls        # Verify volumes are removed
```

---

## Troubleshooting During the Demo

| Symptom                                | Likely Cause                              | Fix                                          |
|----------------------------------------|-------------------------------------------|----------------------------------------------|
| Backstage shows "Loading..." forever   | Backend not ready yet                     | Wait 60s, check `docker compose logs backstage` |
| Catalog is empty                       | Catalog file paths incorrect              | Check `app-config.yaml` paths are correct    |
| OPA returns connection refused         | OPA container not running                 | Run `docker compose up -d opa`               |
| Terraform fails with credentials error | AWS credentials not configured            | Set `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` in `.env` |
| CLI build fails                        | Go not installed or wrong version         | Install Go 1.21+                             |
| `yarn install` fails in backstage      | Node.js version too old                   | Upgrade to Node.js 18+                       |
| Policy scan shows no results           | OPA policies not mounted                  | Verify `policies/opa/` has `.rego` files     |
