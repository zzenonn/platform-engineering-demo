output "bucket_name" {
  description = "Name of the OPA policy bucket"
  value       = aws_s3_bucket.policies.bucket
}

output "bucket_arn" {
  description = "ARN of the OPA policy bucket"
  value       = aws_s3_bucket.policies.arn
}

output "policy_prefix" {
  description = "S3 key prefix under which policies are published"
  value       = "opa/"
}
