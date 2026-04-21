# AWS CodePipeline Setup

Alternative CI/CD pipeline using native AWS services, per [ADR-004](../../plan/adrs/ADR-004-cicd-platform.md).

## Architecture

```
GitHub (v2 Connection) --> CodePipeline --> CodeBuild (Plan) --> Manual Approval (SNS) --> CodeBuild (Apply)
```

**Key limitation:** CodePipeline has no built-in source code management. It requires an external source provider such as a GitHub connection (via CodeStar Connections) or an S3 bucket containing a zip artifact.

## Files

| File | Purpose |
|------|---------|
| `pipeline.tf` | Terraform config to provision the full CodePipeline, CodeBuild projects, IAM roles, S3 artifact bucket, and SNS approval topic |
| `buildspec-plan.yml` | CodeBuild buildspec for the Plan stage (fmt, init, validate, Checkov, TFSec, plan) |
| `buildspec-apply.yml` | CodeBuild buildspec for the Deploy stage (init, apply) |

## Usage

1. Configure variables in a `terraform.tfvars` file:

```hcl
project_name      = "platform-terraform"
repository_name   = "my-org/platform-engineering"
branch_name       = "main"
working_directory = "catalog/webapp"
approval_email    = "platform-team@example.com"
```

2. Apply:

```bash
terraform init
terraform apply
```

3. After apply, go to the AWS Console under Developer Tools > Connections and manually confirm the GitHub connection.

## When to Use CodePipeline vs GitHub Actions

| Consideration | GitHub Actions | CodePipeline |
|---------------|---------------|--------------|
| Primary recommendation | Yes (ADR-004) | Alternative |
| SCM integration | Native (GitHub) | External only (no built-in SCM) |
| Setup complexity | Low (YAML in repo) | Higher (Terraform + Console steps) |
| AWS-native | No (uses OIDC) | Yes |
| Cost | Free tier generous | Pay per pipeline + CodeBuild minutes |
| Best for | Teams using GitHub | Environments requiring all-AWS tooling or restricted internet access |

**Default choice:** Use GitHub Actions unless your organization requires all infrastructure to run within AWS boundaries.
