# 4. Extending the platform

This chapter is for the platform engineer (the "Priya" persona): how to grow the platform
without reverse-engineering it. Three common tasks, plus the honest list of what is not
wired yet.

## Where things live

| You want to... | Touch these |
|----------------|-------------|
| Add or change a product | `catalog/<name>/`, `backstage/templates/`, `backstage/app-config.yaml` |
| Add or change a guardrail | `policies/opa/*.rego` + `policies/opa/policy_test.rego` |
| Change the pipeline shape | `bootstrap/modules/workload-pipeline/` |
| Change how workloads are created | `bootstrap/modules/pipeline-provisioner/buildspec.yml` |

## Add a new product (end to end)

A "product" is a blueprint plus the form that provisions it. To make a new blueprint
self-service:

1. **Create the blueprint** under `catalog/<name>/`:
   - `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf` (the Terraform). If it reuses
     the vendored modules, reference them as `../../modules/...`; the factory rewrites those
     to a local path when it seeds the workload repo.
   - `blueprint.yaml` with `provisionable: true` and the input list.
   - `input-schema.json` (the JSON Schema for the form inputs).
   - `catalog-info.yaml` with the annotation `platform.aws/provisionable: "true"`.
   - Make sure the provider block does **not** set `profile`; in the pipeline, credentials
     come from the assumed `platform-deploy` role via the environment. Make sure the
     resources get the four required tags (`owner`, `cost-center`, `environment`,
     `managed-by=platform-engineering`), usually via `default_tags` fed from the inputs, or
     the OPA gate will block the apply.

2. **Expose it in a scaffolder template.** Either add the blueprint to an existing
   `provision-*` template's blueprint enum (`backstage/templates/<template>/template.yaml`),
   or add a new `provision-<category>` template. The template's `skeleton` must render a spec
   with `action: "provision"`, `blueprint`, `repository_name`, `account`, `region`, and a
   `tfvars` object matching the blueprint's variables.

3. **Register the location.** Add the template (and the blueprint's `catalog-info.yaml`) to
   `backstage/app-config.yaml` and `all-catalog.yaml` (and `app-config.production.yaml` for
   hosted mode).

4. **If it introduces new resource types**, extend the OPA policies and their tests (below)
   so the new resources are governed.

That is the whole path. There is **no per-product pipeline wiring**: the factory builds each
workload's pipeline automatically from the committed spec.

## Add or change an OPA guardrail

The policies live in `policies/opa/` (`tagging`, `security`, `compute`, `networking`), plus
`policy_test.rego`. They evaluate the Terraform **plan JSON**.

1. Add or edit a rule. A blocking rule is `deny contains msg if { ... }`; an advisory is
   `warn contains msg if { ... }` (printed but non-blocking).
2. Add unit tests to `policy_test.rego` covering both the deny and the allow case.
3. Run `make test-opa`. All tests must pass.

At the next provision, the workload pipeline fetches the updated policy bundle from the
OPA S3 bucket and enforces it. (The bucket is refreshed when you re-run bootstrap.)

## Wire a currently browse-only blueprint

Four blueprints (`ecs`, `ecs-fargate`, `eks-auto`, `elasticache`) ship as **browse-only**:
they appear in the catalog but have no provisioning form. To wire one, follow "Add a new
product" for the parts it is missing: flip `provisionable` to `true` in its `blueprint.yaml`
and its `catalog-info.yaml` annotation, add it to a `provision-*` template's enum (or add a
new template), register the location, and extend OPA if it introduces new resource types.

## Known limitations and next steps

These are deliberate stopping points for a teaching demo. They are tracked in the private
planning repo's roadmap; summarised here so you are not misled:

- **Only three of seven blueprints are wired** (bastion, webapp, eks). The others are
  browse-only until wired as above.
- **Per-workload teardown runs in the factory**, gated only by the Backstage confirmation,
  not in each workload's own pipeline with its own approval. Making teardown as governed as
  provisioning (a destroy stage + approval in the workload pipeline) is the natural next step.
- **The factory apply itself is not policy-checked or approval-gated.** It runs an approved,
  versioned module with constrained inputs, but a production platform would likely add a
  policy check on the pipeline stack it creates (for example, deny wildcard IAM) and a
  risk-based approval.
- **State is centralised in one bucket.** Workload and pipeline state live in the single
  platform state bucket rather than per-target-account buckets. For real multi-account
  isolation you would move workload state into the target account.
- **Blueprint versions are pinned to the bundle.** The factory seeds from the catalog copy
  bundled at bootstrap time, so changing a blueprint means re-running bootstrap to refresh
  the bundle.
