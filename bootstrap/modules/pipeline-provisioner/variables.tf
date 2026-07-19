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
  description = "Path/source of the workload-pipeline Terraform module the provisioner applies"
  type        = string
  default     = "/opt/workload-pipeline"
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
