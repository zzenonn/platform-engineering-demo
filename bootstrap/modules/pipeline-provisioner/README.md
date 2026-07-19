# `pipeline-provisioner`: the pipeline factory

This module is the **pipeline factory**: it creates the per-workload pipelines that
actually provision infrastructure. It is created once by the bootstrap
`terraform apply` and then runs on its own whenever a developer provisions.

## What it creates

| Resource | Role |
|----------|------|
| `<name>-provisioning-requests` CodeCommit repo | Where Backstage commits a workload **spec** file. Nothing else writes here. |
| `<name>-factory` CodePipeline | Source = the requests repo. A commit auto-triggers it. |
| `<name>-factory` CodeBuild | The factory build: reads each spec and `terraform apply`s the `workload-pipeline` module for it. |
| CloudWatch log group | Factory build logs (retention per `log_retention_days`). |

## How it works (the flow)

```mermaid
flowchart TD
    BS["Backstage"] -->|"aws:codecommit:publish<br/>requests/&lt;workload&gt;.json"| REQ["provisioning-requests<br/>CodeCommit repo"]
    REQ -->|"commit auto-triggers"| FP["factory CodePipeline"]
    FP --> FB["factory CodeBuild<br/>for each spec:<br/>terraform apply ../workload-pipeline<br/>(state key pipelines/&lt;workload&gt;)"]
    FB --> WP["the workload's own<br/>CodePipeline exists"]
```

The spec file is small and non-sensitive, for example:

```json
{
  "workload": "webapp-team-a-dev",
  "repository_name": "webapp-team-a-dev",
  "target_role_arn": "arn:aws:iam::<account_id>:role/platform-deploy"
}
```

## Why it is a factory, and why that is not the governed step

- Backstage **runs no Terraform** and has **no build-trigger permission**. Its only
  AWS write is a CodeCommit push to the requests repo. That commit is the trigger.
- The factory's `terraform apply` (creating a workload's pipeline) is **automatic,
  not manually gated**. It applies a **platform-authored, versioned module** with
  schema-constrained inputs under a least-privilege role, and is audited (CloudTrail
  + CodeBuild logs). It is controlled, just not approval-gated.
- The **governed** step (plan → OPA policy gate → manual approval → apply) lives in
  the **workload pipeline** the factory creates, because that is where real
  infrastructure is provisioned. Governance sits where the resources are created.
- Pipeline-stack policy checks on the factory apply (deny wildcard IAM/PassRole,
  require artifact encryption, etc.) and risk-based approval are a **deferred**
  hardening item, not done in the demo. See the private roadmap (RM-012).

## Inputs / outputs

See `variables.tf` and `outputs.tf`. Key outputs: `requests_repo_name`,
`requests_repo_clone_url_http`, `factory_pipeline_name`. The `workload-pipeline`
module it applies is documented in `../workload-pipeline/`.

## Terminology

Call this the **pipeline factory** (a CodePipeline that builds workload pipelines).
Do not call it a "pipeline-of-pipelines"; it is one pipeline that creates others.
