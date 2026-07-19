# Remote state in S3 (the canonical "bootstrap the backend" pattern).
# The state bucket is provisioned OUT OF BAND and passed at init time:
#
#   terraform init \
#     -backend-config="bucket=$TF_STATE_BUCKET" \
#     -backend-config="key=bootstrap/terraform.tfstate" \
#     -backend-config="region=$AWS_REGION"
#
# Native S3 state locking (use_lockfile) — no DynamoDB. encrypt is always on.
terraform {
  backend "s3" {
    key          = "bootstrap/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}
