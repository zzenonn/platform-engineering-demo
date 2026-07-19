# 5. Cost and teardown

A demo you can't cheaply turn off is a demo that quietly bills you. This chapter gives a
rough cost picture and the safe way to tear everything down.

## Rough running cost

These are order-of-magnitude figures to set expectations, not a quote. Prices vary by
region; check the AWS pricing pages for your region. Assume us-east-1.

### The platform itself (what `bootstrap/` creates)

| Piece | Sizing | Rough cost |
|-------|--------|-----------|
| NAT gateway | 1 (single, shared) | ~$32/mo + data processing |
| S3 buckets (artifacts, OPA policies) | small | cents/mo |
| CodePipeline (the factory) | 1 active pipeline | first pipeline free tier, then ~$1/mo |
| CodeBuild | per build minute | pennies per provision; ~$0 idle |
| CodeCommit | requests repo + per-workload repos | free tier covers small demos |
| ECR | one small image | cents/mo |

Idle, the platform is dominated by the **NAT gateway** (roughly $30 to $35/mo). Almost
everything else is pay-per-use and near zero when nothing is provisioning.

### Hosted Backstage (only if `deploy_backstage = true`)

| Piece | Sizing | Rough cost |
|-------|--------|-----------|
| ECS Fargate | 1 task, 1 vCPU / 2 GB, always on | ~$35 to $40/mo |
| RDS PostgreSQL | db.t4g.small, 20 GB, single-AZ | ~$25 to $30/mo |
| ALB | 1 | ~$16/mo + LCUs |

Hosted mode adds roughly **$75 to $90/mo** on top of the platform. **Local mode
(`deploy_backstage = false`) avoids all of it** by running the portal on your laptop, so it
is the cheaper way to explore. That is why the walkthrough starts local.

### Provisioned workloads

Each workload costs whatever its blueprint deploys (a `webapp` ASG + ALB, an `eks` cluster,
etc.). An EKS cluster in particular is not cheap to leave running. Provision what you need
for the demo and tear it down after.

## Teardown

There are two scopes, matching the two teardown paths in the walkthrough.

### One workload

Use the **Deprovision** action in Backstage (or commit a `<workload>.destroy.json` to the
requests repo). The factory destroys that workload's infrastructure, its pipeline, and its
repo. The rest of the platform and other workloads keep running.

### The whole demo

Use the sweeper. **Do not** just `terraform destroy` the platform first.

```bash
cd bootstrap
export AWS_REGION=us-east-1
export TF_STATE_BUCKET=my-tfstate-bucket
./sweep.sh --dry-run    # list what would be destroyed
./sweep.sh              # destroy all workloads, then the platform
```

The sweeper discovers workloads by their `platform-*` pipeline names, destroys each
(infrastructure, then pipeline, then repo), and only then destroys the platform.

### Why ordering matters (known limitation)

The platform holds the pipelines, roles, and state the workloads depend on for their own
teardown. If you destroy the platform first, you strand the workload resources: their
infrastructure keeps billing, and the machinery to remove it is gone.

**This ordering is not enforced by a guard.** A bare `terraform destroy` in `bootstrap/`
will happily remove the platform out of order. The sweeper is the safe path precisely
because it enforces workloads-before-platform. This is a deliberate accepted risk for a
demo; a production platform would add a pre-destroy check that refuses to proceed while
workloads still exist.

### The state bucket

The out-of-band S3 state bucket you created as a prerequisite is **not** removed by the
sweeper (Terraform cannot delete the bucket holding its own state). After a full sweep, you
can empty and delete it manually if you are done:

```bash
aws s3 rm "s3://$TF_STATE_BUCKET" --recursive
aws s3api delete-bucket --bucket "$TF_STATE_BUCKET" --region "$AWS_REGION"
```
