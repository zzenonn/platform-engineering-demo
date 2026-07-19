variable "bucket_name" {
  description = "Name of the S3 bucket holding the OPA policy bundle"
  type        = string
}

variable "policy_dir" {
  description = "Local path to the OPA policy directory (*.rego files) to publish"
  type        = string
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}
