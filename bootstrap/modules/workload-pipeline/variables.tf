variable "workload_name" {
  description = "Unique workload name (used in pipeline/project naming and state key)"
  type        = string
}

variable "repository_name" {
  description = "CodeCommit repository name holding the workload Terraform"
  type        = string
}

variable "target_role_arn" {
  description = "platform-deploy role ARN in the target account (assumed for plan/apply)"
  type        = string
}

variable "state_bucket" {
  description = "Terraform state bucket (workload infra state key workloads/<workload>)"
  type        = string
}

variable "artifact_bucket" {
  description = "CI/CD artifact bucket name"
  type        = string
}

variable "policy_bucket" {
  description = "OPA policy bucket name (gate fetches policies from here)"
  type        = string
}

variable "codebuild_role_arn" {
  description = "CodeBuild service role ARN"
  type        = string
}

variable "codepipeline_role_arn" {
  description = "CodePipeline service role ARN"
  type        = string
}

variable "codebuild_image" {
  description = "CodeBuild container image (pinned; includes terraform + opa)"
  type        = string
  default     = "hashicorp/terraform:1.9"
}

variable "log_retention_days" {
  description = "CloudWatch log retention (days)"
  type        = number
  default     = 90
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}
