# `pipeline-provisioner`: the pipeline factory

This module is the **pipeline factory**: it creates the per-workload pipelines that
actually provision infrastructure. It is created once by the bootstrap
`terraform apply` and then runs on its own whenever a developer provisions.

## What it creates

| Resource | Role |
|----------|------|
| `<name>-provisioning-requests` CodeCommit repo | Where Backstage commits a workload **spec** file. Nothing else writes here. |
| `<name>-factory` CodePipeline | Source = the requests repo. A commit auto-triggers it. |
| `<name>-factory` CodeBuild | The factory build: reads each spec, seeds the workload repo, and `terraform apply`s (or destroys) the `workload-pipeline` module for it. |
| `factory/*.zip` S3 objects | Bundled copies of the `workload-pipeline` module, the blueprint `catalog/`, and the vendored `modules/`, uploaded so the factory build can seed workloads (it has no repo files on disk otherwise). |
| CloudWatch log group | Factory build logs (retention per `log_retention_days`). |

## How it works (the flow)

The factory routes on the spec's `action` field.

```mermaid
flowchart TD
    BS["Backstage"] -->|"aws:codecommit:publish<br/>requests/&lt;workload&gt;.json"| REQ["provisioning-requests<br/>CodeCommit repo"]
    REQ -->|"commit auto-triggers"| FP["factory CodePipeline"]
    FP --> FB["factory CodeBuild<br/>(routes on .action)"]
    FB -->|"provision"| SEED["seed workload repo<br/>(blueprint + modules + backend + tfvars)<br/>then terraform apply ../workload-pipeline"]
    FB -->|"destroy"| DESTROY["terraform destroy workload infra + pipeline<br/>delete repo, remove spec"]
    SEED --> WP["the workload's own<br/>CodePipeline exists + repo seeded"]
```

On **provision**, the factory creates the workload's CodeCommit repo (if absent), seeds it
from the bundled blueprint (copies `catalog/<blueprint>`, rewrites `../../modules` to a local
`./modules`, injects an `s3` `backend.tf` and a `terraform.tfvars.json` from the spec), pushes
it, then applies the `workload-pipeline` module (state key `pipelines/<workload>`). On
**destroy**, it clones the seeded repo, `terraform destroy`s the infra and the pipeline stack,
deletes the repo, and removes the spec files. The **target deploy role is derived** from the
spec's `account` (the `platform-deploy` convention); the spec does not carry a role ARN.

The spec file is small and non-sensitive, for example:

```json
{
  "workload": "webapp-team-a-dev",
  "action": "provision",
  "blueprint": "webapp",
  "repository_name": "webapp-team-a-dev",
  "account": "<account_id>",
  "region": "us-east-1",
  "tfvars": { "project_name": "webapp-team-a", "environment": "dev", "region": "us-east-1", "owner": "team-a", "cost_center": "CC-100" }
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
  hardening item, not done in the demo.
- **Teardown** also runs factory-side (a `<workload>.destroy.json` triggers the destroy
  branch), gated only by the Backstage confirmation, not by an approval in the workload's
  own pipeline. Making teardown as governed as provisioning is a documented next step
  (see `../../docs/04-extending.md`).

## Inputs / outputs

See `variables.tf` and `outputs.tf`. Key outputs: `requests_repo_name`,
`requests_repo_clone_url_http`, `factory_pipeline_name`. The `workload-pipeline`
module it applies is documented in `../workload-pipeline/`.

## Terminology

Call this the **pipeline factory** (a CodePipeline that builds workload pipelines).
Do not call it a "pipeline-of-pipelines"; it is one pipeline that creates others.
