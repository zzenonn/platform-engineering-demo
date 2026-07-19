variable "name" {
  description = "Name prefix for IAM roles/policies"
  type        = string
}

variable "region" {
  description = "AWS region (for scoping ARNs)"
  type        = string
}

variable "platform_account_id" {
  description = "Platform AWS account ID (for scoping ARNs)"
  type        = string
}

variable "state_bucket" {
  description = "Terraform state bucket name (scoped in policies)"
  type        = string
}

variable "artifact_bucket_arn" {
  description = "ARN of the CI/CD artifact bucket"
  type        = string
}

variable "policy_bucket_arn" {
  description = "ARN of the OPA policy bucket"
  type        = string
}

variable "target_accounts" {
  description = "Map of target account name -> id (to scope cross-account platform-deploy AssumeRole)"
  type        = map(string)
  default     = {}
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}
