# GitHub Actions Workflows

Reusable CI/CD pipeline templates for Terraform-based infrastructure, per [ADR-004](../../plan/adrs/ADR-004-cicd-platform.md).

## Workflows

### terraform-plan.yml

Reusable workflow for pull request validation. Call it from a consuming workflow:

```yaml
name: PR Plan
on:
  pull_request:
    paths: ["infra/**"]

jobs:
  plan:
    uses: ./.github/workflows/terraform-plan.yml  # or org/repo path
    with:
      working_directory: infra/
      terraform_version: "1.9.0"
      aws_region: us-east-1
      aws_role_arn: arn:aws:iam::123456789012:role/github-oidc-role
```

Steps: checkout, OIDC auth, fmt check, init, validate, Checkov, TFSec, plan, PR comment.

### terraform-apply.yml

Reusable workflow for applying changes on merge to main. Runs plan, then waits for manual approval (via GitHub environment protection rules) before apply.

```yaml
name: Deploy
on:
  push:
    branches: [main]
    paths: ["infra/**"]

jobs:
  deploy:
    uses: ./.github/workflows/terraform-apply.yml
    with:
      working_directory: infra/
      aws_role_arn: arn:aws:iam::123456789012:role/github-oidc-role
      environment: production
```

**Prerequisite:** Create a GitHub environment (e.g., `production`) with required reviewers enabled.

### blueprint-validate.yml

Runs automatically on PRs that modify `catalog/` files. Validates all 7 blueprints in parallel using a matrix strategy:

- bastion, ecs, ecs-fargate, eks, eks-auto, elasticache, webapp

Each blueprint goes through: fmt, validate, Checkov, TFSec, and OPA policy evaluation.

## Authentication

All workflows use GitHub OIDC to assume an AWS IAM role. No static access keys are stored in secrets. To set this up:

1. Create an OIDC identity provider in AWS IAM for `token.actions.githubusercontent.com`.
2. Create an IAM role with a trust policy scoped to your GitHub org/repo.
3. Pass the role ARN as `aws_role_arn` input.

See [AWS docs on GitHub OIDC](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_create_oidc.html).
