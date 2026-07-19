# 2. Recursion levels: where does `terraform apply` run?

The single most confusing thing about this platform, the first time you see it, is that
there are pipelines that create pipelines, and Terraform that creates the thing that runs
Terraform. This chapter untangles it with one model: **four levels**, and at each level a
clear answer to "who runs `terraform apply` here, and what does it create?"

```mermaid
flowchart TD
    L0["L0 Bootstrap<br/>human runs terraform apply"] -->|creates| L1["L1 Pipeline factory<br/>+ requests repo, IAM, OPA bucket"]
    L1 -->|"reads a spec, runs terraform apply"| L2["L2 Workload pipeline<br/>(one per product)"]
    L2 -->|"runs terraform apply (gated)"| L3["L3 Workload infrastructure<br/>(the developer's actual resources)"]
```

## L0: Bootstrap

- **Who runs `terraform apply`:** you, a human on the platform team, once.
- **Where:** the `bootstrap/` directory, from your laptop or a CI job you control.
- **What it creates:** the platform itself. The VPC, the artifact and OPA-policy S3
  buckets, the IAM roles, the ECR repo, the **pipeline factory**, and the
  `provisioning-requests` CodeCommit repo. Optionally the hosted Backstage (ECS + RDS +
  ALB).
- **Governance:** this is the trusted root. A human with admin runs it deliberately. There
  is no pipeline above it, and there does not need to be.

After L0, the platform team is largely done. They do not run Terraform per workload.

## L1: The pipeline factory

- **What it is:** a CodePipeline created by L0. Its source is the `provisioning-requests`
  repo; a commit there triggers it.
- **Who runs `terraform apply`:** the factory's CodeBuild job, automatically, when a spec
  is committed.
- **What it creates:** for a provision spec, it seeds the workload's CodeCommit repo (from
  the bundled blueprint + modules) and then `terraform apply`s the **workload-pipeline
  module** to create that workload's own L2 pipeline. For a destroy spec, it tears the
  workload down.
- **Governance:** the factory apply is **automatic but controlled**. It runs an approved,
  versioned module (the workload-pipeline template) with constrained inputs derived from
  the spec, from a known source (a commit to a repo only Backstage can write to), with a
  least-privilege role, and it is auditable in CodePipeline history. It is *not* gated by
  OPA or a human, because what it produces (a pipeline) is itself constrained. Whether the
  factory should also be policy-checked or approved is a noted next step (see the roadmap
  reference in [04-extending.md](04-extending.md)).

This is the level people find surprising: a pipeline whose product is another pipeline.
The payoff is that one bootstrap supports any number of workloads with no per-workload
work by the platform team.

## L2: The workload pipeline

- **What it is:** a CodePipeline created by L1, one per provisioned workload. Its source
  is the workload's own seeded CodeCommit repo.
- **Who runs `terraform apply`:** the workload pipeline's apply stage.
- **What it creates:** the developer's actual infrastructure (L3), in the **target account**,
  by assuming that account's `platform-deploy` role.
- **Governance:** this is the **fully governed** path, and the reason the whole structure
  exists:
  - **Source:** the seeded repo (known origin).
  - **Plan:** `terraform plan` produces a reviewable plan.
  - **Policy gate:** OPA evaluates the plan JSON against tagging/security/compute/networking
    rules and **blocks apply** on any deny.
  - **Manual approval:** a human approves before apply.
  - **Apply:** runs with the scoped cross-account deploy role.

## L3: The workload infrastructure

- **Who runs `terraform apply`:** nobody new. This is the *output* of L2's apply.
- **What it is:** the running resources the developer asked for, a bastion, a web app, an
  EKS cluster, tagged and compliant.
- **Governance:** inherited from the L2 pipeline that created it. Changes go back through
  L2 (commit to the workload repo, plan, gate, approve, apply).

## The one-sentence summary

A human applies **once** at L0 to build the factory; the factory applies **automatically
but under tight constraints** at L1 to build each workload's pipeline; and each workload
pipeline applies **under policy and human approval** at L2 to build the developer's actual
infrastructure at L3.

## Why not "just run Terraform directly"?

You could. But then every apply that touches real infrastructure would be a human running
Terraform with broad credentials on their laptop, with no enforced plan review, no policy
gate, and no audit trail. The levels exist so that the *only* thing that touches workload
infrastructure is a pipeline with the guardrails baked in, while the humans stay at the
edges: setting up the platform (L0) and approving individual changes (L2).
