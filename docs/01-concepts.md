# 1. Concepts: what this is and why

## The problem an IDP solves

In many organisations, when a developer needs infrastructure (a database, a cluster, a
load balancer) they file a ticket and wait, or they learn Terraform and the cloud
account's conventions themselves. The first is slow. The second is error-prone and
doesn't scale: every team reinvents networking, tagging, and security, usually with
subtle mistakes.

An **Internal Developer Platform (IDP)** is the middle path. A small **platform team**
builds a set of paved, opinionated routes ("golden paths") and exposes them through
self-service. A developer picks a product, fills a short form, and gets compliant
infrastructure. They do not write Terraform, and they cannot accidentally skip the
guardrails.

## The vocabulary

- **Self-service.** Developers get what they need without a human in the loop for the
  common cases. Here, that is the Backstage portal plus the automated pipeline.
- **Golden path.** An opinionated, supported way to do a common thing. In this repo a
  golden path is a **blueprint** (the Terraform for, say, a web app) plus the pipeline
  that provisions it safely.
- **Governance-as-code.** The rules ("every resource must be tagged", "no public SSH")
  are written as code and enforced automatically, not in a wiki that people forget. Here
  that is the OPA policies, evaluated as a hard gate in every pipeline.
- **Platform as a product.** The platform team treats the platform like a product with
  users (developers), not a one-off project. It grows: new blueprints, new guardrails.

## The five layers

This demo follows a common five-layer reference model. Each layer maps to a directory.

| Layer | What it is | Where in the repo |
|-------|-----------|-------------------|
| 5. Developer interface | The portal a developer actually uses | `backstage/` |
| 4. Provisioning pipeline | The CI/CD that turns a request into governed infra | `bootstrap/` (factory + workload pipelines) |
| 3. Policy and governance | The rules every change is checked against | `policies/` |
| 2. Platform core | Catalog, scaffolder templates, the pipeline template | `catalog/`, `backstage/templates/`, `bootstrap/modules/workload-pipeline/` |
| 1. Infrastructure blueprints | The actual Terraform for each product | `catalog/` + `modules/` |

## How a request flows

1. A developer opens **Backstage**, picks a blueprint, fills a form (project name,
   environment, target account, owner, cost center), and submits.
2. Backstage commits a small **spec file** to the `provisioning-requests` CodeCommit
   repo. That is the *only* thing Backstage does. It runs no Terraform.
3. The commit auto-triggers the **pipeline factory**. The factory reads the spec,
   **seeds a new CodeCommit repo** for that workload with the blueprint's Terraform and
   the developer's inputs, and creates the workload's own **pipeline**.
4. The workload pipeline runs: **plan**, then the **OPA policy gate** (which blocks on
   any violation), then a **manual approval**, then **apply**, deploying into the target
   account through an assumed cross-account role.

The next chapter ([02-recursion-levels.md](02-recursion-levels.md)) makes the "factory
creates a pipeline that creates infrastructure" idea precise.

## Why this demo is built the way it is

These are the decisions that shape the repo, and the reasoning, so you can judge whether
they fit your own context.

### Why AWS-native CI/CD (CodeCommit, CodePipeline, CodeBuild)

The goal was a demo you can stand up with **one `terraform apply` and an AWS account**,
no external accounts or tokens to wire. Keeping CI/CD inside AWS means the pipelines, the
source repos, and the deploy credentials all live in one trust boundary, and cross-account
deploys use plain IAM role assumption. The trade-off is that these services are less
feature-rich than some external CI systems, which is fine for a teaching platform.

### Why Backstage as the portal

Backstage is the de facto open-source developer portal. Its **software catalog** and
**scaffolder** (form-driven templates) map directly onto "browse products, fill a form to
provision". Using it means the self-service surface is realistic rather than a bespoke UI.

### Why Backstage only commits a spec (the "spec-commit + factory" model)

The portal deliberately has almost no power. It cannot run Terraform and cannot start a
pipeline. It can only **commit a file** to one repo. Everything else is triggered by that
commit. This keeps the portal's blast radius tiny (a compromised portal can at most
propose a change, which still has to pass the policy gate and a human approval) and keeps
the portal stateless and easy to run locally or on ECS.

The component that reacts to the commit is the **pipeline factory**: a pipeline whose job
is to create other pipelines. That indirection is what lets one bootstrap create an
open-ended number of workloads without the platform team touching anything per workload.

### Why the factory bundles the catalog and seeds a repo

The workload pipeline needs the blueprint's Terraform in a source repo. Rather than have
developers copy Terraform around, the factory carries a **bundled copy of the catalog and
modules** (packaged at bootstrap time) and seeds each new workload repo from it. This makes
provisioning fully hands-off and pins every workload to the blueprint version the platform
shipped. The trade-off: changing a blueprint means re-running bootstrap to refresh the
bundle. For a demo that is the right simplicity.

### Why Backstage is hosted on ECS + RDS (in hosted mode)

When you choose to host the portal on AWS, it runs as a container on **ECS Fargate** with
a **managed PostgreSQL (RDS)** backend behind an **ALB**. Fargate avoids managing servers;
RDS avoids managing a database. This is the boring, well-understood way to run a stateless
web app plus a database on AWS. You can also skip hosting entirely and run the portal
locally with docker-compose against the same platform.

### Why account selection is a static list (for now)

A developer picks a **target account by name**. In this demo the account list is a static
map you pass in. In production you would discover accounts automatically (for example via
AWS Config) and present them as catalog entities, so the list stays current without edits.
The demo keeps it static to avoid a dependency you'd have to set up first.

### Governance is about controls, not about "running in a pipeline"

A change is governed when it has the right **controls around it**: it came from a known
source, uses an approved and versioned module, has constrained inputs, is planned, is
checked against policy, is auditable, and runs with least-privilege credentials. "It ran
in a pipeline" is not the same thing. This distinction matters in the next chapter, where
one step (the factory creating a pipeline) is automatic-but-controlled, while another (a
workload apply) is gated by policy and a human.

## Known limitation

Four of the seven blueprints are browse-only today (not yet wired for self-service), and
per-workload teardown runs in the factory rather than in each workload's own pipeline.
These are called out where relevant and listed as next steps in
[04-extending.md](04-extending.md).
