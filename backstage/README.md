# Backstage Developer Portal - Platform Engineering IDP

This directory contains the Backstage application that serves as the self-service
developer portal for the Platform Engineering IDP. It provides a web-based catalog
of infrastructure blueprints and scaffolder templates that allow developers to
provision AWS infrastructure through guided forms.

Backstage was chosen as the portal because it is the de facto open-source developer
portal, with a mature scaffolder and catalog. The rationale is explained for learners
in `../docs/01-concepts.md`.

---

## Provisioning model (how the portal actually works)

Backstage is a **thin spec submitter**. It never runs Terraform and holds no
build-trigger permission. When a developer fills a provisioning form, Backstage does
exactly one AWS write: it **commits a small spec file** to the
`platform-engineering-provisioning-requests` CodeCommit repo (via the official
`aws:codecommit:publish` scaffolder action). That commit auto-triggers the **pipeline
factory**, which creates the workload's own pipeline; that pipeline provisions the
infrastructure through the governed flow (plan, OPA policy gate, manual approval, apply).

```mermaid
flowchart TD
    Dev["Developer fills form"] --> BS["Backstage"]
    BS -->|"aws:codecommit:publish (spec)"| REQ["provisioning-requests repo"]
    REQ -->|"commit auto-triggers"| FACT["pipeline factory"]
    FACT --> WP["workload pipeline"]
    WP --> INFRA["plan > OPA gate > approval > apply > AWS infra"]
```

**Templates shipped** (only wired blueprints have provisioning forms; see roadmap RM-004):

| Template | Blueprints | Notes |
|----------|-----------|-------|
| `provision-compute` | bastion, webapp | |
| `provision-kubernetes` | eks | |
| `deprovision` | any workload | commits a `<workload>.destroy.json` to tear down |

Other blueprints (ecs, ecs-fargate, eks-auto, elasticache) are **browse-only** in the
catalog (annotation `platform.aws/provisionable: "false"`), no provisioning form yet.

### Adding a product (platform engineer)

1. Add/harden the blueprint under `../catalog/<name>/` (Terraform + `blueprint.yaml`
   with `provisionable: true` + `input-schema.json` + `catalog-info.yaml`).
2. Add it to a scaffolder template's blueprint enum (or add a new `provision-*` template)
   under `templates/`, and register the template location in `app-config.yaml` +
   `all-catalog.yaml`.
3. If it introduces new resource types, extend the OPA policies + `opa test`
   (`../policies/opa/`).
That's the full "add a product" path; no pipeline wiring per product, the factory
builds each workload's pipeline automatically from the committed spec.

### Config

`platform.region`, `platform.requestsRepo`, and `platform.accounts` in `app-config.yaml`
drive the account picker and the requests-repo target. In AWS-hosted mode these come
from task env vars (`AWS_REGION`, `PLATFORM_REQUESTS_REPO`); locally they come from your
`.env` / mounted `~/.aws`.

---

## Prerequisites

| Tool           | Version   | Purpose                                      |
|----------------|-----------|----------------------------------------------|
| Node.js        | 18+       | Runtime for Backstage                        |
| Yarn           | 4.x       | Package manager (bundled in `.yarn/releases`) |
| PostgreSQL     | 15+       | Backend database for catalog and scaffolder  |
| Docker         | 24+       | Containerized deployment                     |
| Docker Compose | 2.20+     | Multi-service orchestration                  |
| AWS CLI        | 2.x       | Auth to the platform (`aws sso login`) + `~/.aws` credentials |

---

## Local Development

### 1. Install dependencies

```bash
cd backstage
yarn install
```

Yarn 4 is bundled in `.yarn/releases/` and configured via `.yarnrc.yml`. The
system-installed `yarn` command will automatically delegate to the bundled version
when run inside this directory.

### 2. Configure the application

Copy and edit the environment variables:

```bash
cp ../.env.example ../.env
```

At minimum, set the following for local development:

```
POSTGRES_HOST=localhost
POSTGRES_PORT=5432
POSTGRES_USER=backstage
POSTGRES_PASSWORD=backstage
AWS_REGION=us-east-1
PLATFORM_REQUESTS_REPO=platform-engineering-provisioning-requests
# AWS_PROFILE=my-sso-profile   # if you use named profiles / SSO
```

The portal authenticates to AWS as **your own identity** via your mounted
`~/.aws` credentials (D12). Log in first (e.g. `aws sso login`) and make sure
you can push to the requests repo. The portal never runs Terraform; it commits
a provisioning spec, and the remote pipeline factory does the rest.

If you want to use SQLite instead of PostgreSQL for local development, the
scaffolded default in `app-config.yaml` can be switched to:

```yaml
backend:
  database:
    client: better-sqlite3
    connection: ':memory:'
```

### 3. Start in development mode

```bash
yarn dev
```

This starts both the frontend (port 3000) and backend (port 7007) in watch mode.
Changes to source files are automatically reloaded.

### 4. Access the portal

- **Frontend:** http://localhost:3000
- **Backend API:** http://localhost:7007

The catalog page is mounted at `/` (the root). From there you can:

- Browse the 7 infrastructure blueprints under the catalog
- Use "Create" to run scaffolder templates for provisioning
- View TechDocs for each blueprint

---

## Docker Deployment

### Building the Docker image

`packages/backend/Dockerfile` is **multi-stage**: `yarn install`, `yarn tsc`, and
`yarn build:backend` all run inside the build, so `docker build` is self-contained
(no host Node/yarn toolchain required). Build from the repo root as the context:

```bash
# From the backstage/ directory
docker image build . -f packages/backend/Dockerfile --tag backstage:latest
```

### Running with docker-compose (local mode)

Local mode is a **two-step** flow: stand up the platform on AWS once, then run
the portal locally against it.

```bash
# 1. Stand up the remote platform (once), WITHOUT hosting the portal on AWS
cd ../bootstrap
export TF_VAR_deploy_backstage="false"
terraform apply          # creates the requests repo, pipeline factory, IAM, OPA artifacts

# 2. Run the portal on your machine against that platform
cd ..
cp .env.example .env     # set POSTGRES_PASSWORD, AWS_REGION, PLATFORM_REQUESTS_REPO
docker compose up -d
```

This starts Backstage and PostgreSQL. There is **no local OPA server**: policy
evaluation runs inside the remote workload pipeline's CodeBuild plan stage. See
the root `docker-compose.yml` for the full service definition.

> **`deploy_backstage=true` instead?** Then AWS hosts the identical portal on ECS
> and you skip docker-compose entirely: just open the `portal_url` output.

### Environment variables reference

| Variable                 | Description                                        | Default           |
|--------------------------|----------------------------------------------------|--------------------|
| `POSTGRES_HOST`          | PostgreSQL hostname                                | `postgres`         |
| `POSTGRES_PORT`          | PostgreSQL port                                    | `5432`             |
| `POSTGRES_USER`          | PostgreSQL username                                | `backstage`        |
| `POSTGRES_PASSWORD`      | PostgreSQL password                                | (required)         |
| `AWS_REGION`             | Region the platform lives in                       | `us-east-1`        |
| `PLATFORM_REQUESTS_REPO` | CodeCommit repo the scaffolder commits specs to    | `platform-engineering-provisioning-requests` |
| `AWS_PROFILE`            | Named `~/.aws` profile to use (SSO friendly)       | (default profile)  |
| `APP_BASE_URL`           | Frontend URL                                       | `http://localhost:3000` |
| `BACKEND_BASE_URL`       | Backend URL                                        | `http://localhost:3000` |

AWS credentials are not env vars here: docker-compose mounts your `~/.aws` into
the container (D12), so the portal acts as your own identity. Log in first
(e.g. `aws sso login`).

---

## Production Deployment (AWS)

### Architecture

In production the Backstage application runs on AWS with the following components:

```
                    Internet
                       |
                   [ALB + HTTPS]
                       |
              [ECS Fargate Service]
               backstage:latest
                       |
              [RDS PostgreSQL 15]
                       |
              [S3 / TechDocs storage]
```

### ECS Fargate deployment

1. **Build and push the container image:**

   ```bash
   aws ecr get-login-password --region us-east-1 | \
     docker login --username AWS --password-stdin <account>.dkr.ecr.us-east-1.amazonaws.com

   docker build -t backstage:latest -f packages/backend/Dockerfile .
   docker tag backstage:latest <account>.dkr.ecr.us-east-1.amazonaws.com/backstage:latest
   docker push <account>.dkr.ecr.us-east-1.amazonaws.com/backstage:latest
   ```

2. **Create the ECS task definition** with the following container configuration:

   - Image: `<account>.dkr.ecr.<region>.amazonaws.com/backstage:latest`
   - Port mappings: 7007 (backend serves both frontend and API in production)
   - CPU: 1024 (1 vCPU)
   - Memory: 2048 (2 GB)
   - Environment variables: see the table above
   - Secrets from AWS Secrets Manager or SSM Parameter Store

3. **Create the ECS service** in a private subnet behind the ALB.

### RDS PostgreSQL backend

- Engine: PostgreSQL 15
- Instance class: `db.t4g.medium` (or larger for production)
- Multi-AZ: enabled for production
- Storage: 20 GB gp3, encrypted with KMS
- Security group: allow inbound 5432 from the ECS task security group only

### ALB with HTTPS

- Listener on port 443 with ACM certificate
- HTTP-to-HTTPS redirect on port 80
- Target group pointing to ECS service port 7007
- Health check path: `/healthcheck`

### IAM roles needed

| Role                        | Purpose                                           |
|-----------------------------|---------------------------------------------------|
| ECS Task Execution Role     | Pull ECR images, read SSM/Secrets Manager         |
| ECS Task Role               | Access S3 (TechDocs), invoke Terraform pipelines  |
| CodePipeline Service Role   | Trigger infrastructure provisioning pipelines     |

Example trust policy for the ECS Task Role:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "ecs-tasks.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
```

### Environment variable configuration

In production, sensitive values should be stored in AWS Secrets Manager or SSM
Parameter Store and injected as ECS task definition secrets:

```json
{
  "secrets": [
    {
      "name": "POSTGRES_PASSWORD",
      "valueFrom": "arn:aws:secretsmanager:<region>:<account>:secret:backstage/db-password"
    }
  ]
}
```

The hosted task needs no static tokens for provisioning: it authenticates to AWS via
its ECS task role and commits specs to CodeCommit. The only secret is the database
password. Non-sensitive values are set as plain environment variables in the task
definition.

---

## Registering Catalog Entities

### Adding new blueprints

Each infrastructure blueprint lives in `catalog/<blueprint-name>/` and requires:

1. **`catalog-info.yaml`** - Backstage catalog entity descriptor:

   ```yaml
   apiVersion: backstage.io/v1alpha1
   kind: Component
   metadata:
     name: my-blueprint
     description: Short description of the blueprint
     annotations:
       backstage.io/techdocs-ref: dir:.
     tags:
       - compute
       - aws
   spec:
     type: infrastructure
     lifecycle: production
     owner: platform-team
   ```

2. **`blueprint.yaml`** - Platform-specific blueprint metadata with input schema.

3. **Terraform files** (`main.tf`, `variables.tf`, `outputs.tf`) implementing the
   infrastructure.

4. Register the new blueprint in two places:
   - `backstage/app-config.yaml` under `catalog.locations`
   - `backstage/all-catalog.yaml` under `spec.targets`

### Creating new scaffolder templates

Scaffolder templates live in `backstage/templates/<template-name>/` and define the
guided provisioning workflow. Each template requires a `template.yaml`:

```yaml
apiVersion: scaffolder.backstage.io/v1beta3
kind: Template
metadata:
  name: provision-my-service
  title: Provision My Service
  description: Set up a new instance of My Service on AWS
  tags:
    - aws
    - infrastructure
spec:
  owner: platform-team
  type: infrastructure
  parameters:
    - title: Service Configuration
      required:
        - name
        - environment
      properties:
        name:
          title: Service Name
          type: string
        environment:
          title: Environment
          type: string
          enum: [dev, staging, prod]
  steps:
    - id: terraform-apply
      name: Apply Terraform
      action: terraform:apply
      input:
        blueprint: my-blueprint
        vars:
          name: ${{ parameters.name }}
          environment: ${{ parameters.environment }}
  output:
    links:
      - title: View in AWS Console
        url: ${{ steps['terraform-apply'].output.consoleUrl }}
```

Register the new template in:
- `backstage/app-config.yaml` under `catalog.locations` with `allow: [Template]`
- `backstage/all-catalog.yaml` under `spec.targets`

---

## Troubleshooting

| Issue                                  | Solution                                               |
|----------------------------------------|--------------------------------------------------------|
| `yarn install` fails                   | Ensure Node.js 18+ is installed; delete `.yarn/cache` and retry |
| Database connection refused             | Verify PostgreSQL is running and env vars are correct   |
| Catalog entities not appearing          | Check file paths in `app-config.yaml` are correct relative to `packages/backend` |
| `aws:codecommit:publish` access denied  | Ensure your `~/.aws` identity (local) or the task role (hosted) can push to the requests repo; run `aws sso login` locally |
| TechDocs not rendering                  | Install `mkdocs` and `mkdocs-techdocs-core` for local generation |
