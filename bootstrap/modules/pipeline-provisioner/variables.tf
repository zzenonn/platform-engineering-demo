variable "name" {
  description = "Name prefix (project becomes <name>-provisioner)"
  type        = string
}

variable "provisioner_role_arn" {
  description = "IAM role ARN for the provisioner CodeBuild project"
  type        = string
}

variable "state_bucket" {
  description = "Terraform state bucket (pipeline state key pipelines/<workload>)"
  type        = string
}

variable "artifact_bucket" {
  description = "CI/CD artifact bucket name (passed through to workload pipelines)"
  type        = string
}

variable "policy_bucket" {
  description = "OPA policy bucket name (passed through to workload pipelines)"
  type        = string
}

variable "codebuild_role_arn" {
  description = "CodeBuild role ARN passed to created workload pipelines"
  type        = string
}

variable "codepipeline_role_arn" {
  description = "CodePipeline role ARN passed to created workload pipelines"
  type        = string
}

variable "pipeline_module_source" {
  description = "Local path to the workload-pipeline Terraform module (bundled to S3 for the factory)"
  type        = string
}

variable "catalog_source" {
  description = "Local path to the blueprint catalog dir (bundled to S3; factory seeds workload repos from catalog/<blueprint>)"
  type        = string
}

variable "modules_source" {
  description = "Local path to the vendored infrastructure modules dir (bundled to S3; blueprints reference ../../modules)"
  type        = string
}

variable "region" {
  description = "AWS region (for CodeCommit git-remote-codecommit + workload repo ARNs)"
  type        = string
}

variable "codebuild_image" {
  description = "Pinned CodeBuild image (includes terraform)"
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
