#!/usr/bin/env bash
# sweep.sh — full-demo reset (FR-13.3).
#
# Destroys every provisioned workload, THEN the platform itself. This is the SAFE
# teardown path: it enforces the workloads-before-platform ordering (FR-13.4) that a
# bare `terraform destroy` of bootstrap/ does NOT (accepted risk RM-005). Destroying
# the platform first would strand the pipelines/roles needed to destroy workloads.
#
# Workloads are discovered by the naming convention the factory uses: each workload
# has a CodeCommit repo (name == workload) and a pipeline `platform-<workload>`, both
# tagged managed-by=platform-engineering.
#
# Usage:
#   export AWS_REGION=us-east-1
#   export TF_STATE_BUCKET=my-tfstate-bucket
#   ./sweep.sh --dry-run     # list what would be destroyed, change nothing
#   ./sweep.sh               # do it (prompts once)
#
# Requires: aws CLI v2, terraform, jq. Run from the bootstrap/ directory.

set -euo pipefail

DRY_RUN=0
[ "${1:-}" = "--dry-run" ] && DRY_RUN=1

: "${AWS_REGION:?set AWS_REGION}"
: "${TF_STATE_BUCKET:?set TF_STATE_BUCKET}"

REQUESTS_REPO="${PLATFORM_REQUESTS_REPO:-platform-engineering-provisioning-requests}"
PLATFORM_ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"

echo "== Discovering workloads (pipelines named platform-*, excluding the factory) =="
# The factory pipeline is <name>-factory; everything else platform-* is a workload pipeline.
WORKLOADS=$(aws codepipeline list-pipelines --region "$AWS_REGION" \
  --query "pipelines[?starts_with(name, 'platform-') && !ends_with(name, '-factory')].name" \
  --output text 2>/dev/null | tr '\t' '\n' | sed 's/^platform-//' || true)

if [ -z "$WORKLOADS" ]; then
  echo "No workload pipelines found."
else
  echo "Workloads to destroy (in order):"
  echo "$WORKLOADS" | sed 's/^/  - /'
fi

echo
echo "== After workloads, the PLATFORM (bootstrap/) will be destroyed. =="

if [ "$DRY_RUN" = "1" ]; then
  echo "[dry-run] Nothing was changed."
  exit 0
fi

read -r -p "Destroy ALL of the above? This is irreversible. Type 'yes': " CONFIRM
[ "$CONFIRM" = "yes" ] || { echo "Aborted."; exit 1; }

# --- 1. Destroy each workload (infra state then pipeline state) ---------------
for WORKLOAD in $WORKLOADS; do
  echo "== Destroying workload: $WORKLOAD =="
  TMP=$(mktemp -d)

  # Infra: the workload repo holds the seeded tree; destroy against workloads/<workload>.
  if git clone "https://git-codecommit.$AWS_REGION.amazonaws.com/v1/repos/$WORKLOAD" "$TMP/infra" 2>/dev/null && [ -f "$TMP/infra/backend.tf" ]; then
    ( cd "$TMP/infra" \
      && terraform init -input=false \
           -backend-config="bucket=$TF_STATE_BUCKET" \
           -backend-config="key=workloads/$WORKLOAD/terraform.tfstate" \
           -backend-config="region=$AWS_REGION" \
      && terraform destroy -input=false -auto-approve ) || echo "  (infra destroy skipped/failed for $WORKLOAD)"
  else
    echo "  (no seeded repo for $WORKLOAD; skipping infra destroy)"
  fi

  # Pipeline stack: destroy via the bundled module against pipelines/<workload>.
  ( cd modules/workload-pipeline \
    && terraform init -input=false -reconfigure \
         -backend-config="bucket=$TF_STATE_BUCKET" \
         -backend-config="key=pipelines/$WORKLOAD/terraform.tfstate" \
         -backend-config="region=$AWS_REGION" \
    && terraform destroy -input=false -auto-approve \
         -var="workload_name=$WORKLOAD" -var="repository_name=$WORKLOAD" \
         -var="target_role_arn=arn:aws:iam::$PLATFORM_ACCOUNT_ID:role/platform-deploy" \
         -var="state_bucket=$TF_STATE_BUCKET" -var="artifact_bucket=unused-on-destroy" \
         -var="policy_bucket=unused-on-destroy" -var="codebuild_role_arn=unused" \
         -var="codepipeline_role_arn=unused" ) || echo "  (pipeline destroy skipped/failed for $WORKLOAD)"

  # Delete the workload repo.
  aws codecommit delete-repository --repository-name "$WORKLOAD" --region "$AWS_REGION" || true
  rm -rf "$TMP"
done

# --- 2. Destroy the platform --------------------------------------------------
echo "== Destroying the platform (bootstrap/) =="
terraform init -input=false -reconfigure \
  -backend-config="bucket=$TF_STATE_BUCKET" \
  -backend-config="key=bootstrap/terraform.tfstate" \
  -backend-config="region=$AWS_REGION"
terraform destroy -input=false -auto-approve

echo "== Sweep complete. =="
