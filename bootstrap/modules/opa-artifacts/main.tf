# Publishes the OPA policy bundle to S3 so each workload pipeline's OPA stage
# fetches a consistent, versioned copy at gate time.

resource "aws_s3_bucket" "policies" {
  bucket = var.bucket_name
  tags   = var.tags
}

resource "aws_s3_bucket_versioning" "policies" {
  bucket = aws_s3_bucket.policies.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "policies" {
  bucket = aws_s3_bucket.policies.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "policies" {
  bucket = aws_s3_bucket.policies.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Upload each .rego policy from the repo's policies/opa directory.
resource "aws_s3_object" "policy" {
  for_each = fileset(var.policy_dir, "*.rego")

  bucket       = aws_s3_bucket.policies.id
  key          = "opa/${each.value}"
  source       = "${var.policy_dir}/${each.value}"
  etag         = filemd5("${var.policy_dir}/${each.value}")
  content_type = "text/plain"
}
