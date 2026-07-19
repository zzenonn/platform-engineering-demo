variable "state_bucket" {
  description = "Name of the pre-existing S3 bucket used for all Terraform remote state (bootstrap, per-workload pipelines, and workload infra). Provisioned out of band; passed to `terraform init -backend-config` and reused by generated workloads."
  type        = string

  validation {
    condition     = length(var.state_bucket) > 0
    error_message = "state_bucket must be set to the name of an existing S3 state bucket."
  }
}

variable "region" {
  description = "AWS region for the platform (CodeCommit, CodePipeline/CodeBuild, ECR, networking, and — if enabled — Backstage hosting)."
  type        = string
  default     = "us-east-1"
}

variable "platform_account_id" {
  description = "AWS account ID hosting the platform (where CodeCommit, pipelines, and Backstage run). Used to scope IAM trust and PassRole."
  type        = string
}

variable "project_name" {
  description = "Platform project name, used for resource naming and tagging."
  type        = string
  default     = "platform-engineering"
}

variable "deploy_backstage" {
  description = "When true, also deploy Backstage on AWS (ECS Fargate + RDS + ALB — implemented in unit U5). When false, deploy the platform only and run Backstage locally against it."
  type        = bool
  default     = false
}

variable "owner" {
  description = "Owning team for the `owner` tag (cost attribution)."
  type        = string
  default     = "platform-team"
}

variable "cost_center" {
  description = "Cost center for the `cost-center` tag (billing/cost attribution)."
  type        = string
  default     = "platform"
}

variable "backstage_image_tag" {
  description = "Image tag to build/push for the Backstage container image in ECR (consumed by U5)."
  type        = string
  default     = "latest"
}

variable "acm_certificate_arn" {
  description = "Optional ACM certificate ARN for the Backstage ALB. When set, the portal serves HTTPS (443) and redirects HTTP->HTTPS. Empty = HTTP-only demo (see roadmap RM-010)."
  type        = string
  default     = ""
}

variable "backstage_allowed_ingress_cidrs" {
  description = "CIDR blocks allowed to reach the AWS-hosted Backstage ALB. Only used when deploy_backstage = true. No allow-all default (SECURITY-07): set to your office/VPN CIDRs, or [\"0.0.0.0/0\"] for a deliberately public demo."
  type        = list(string)
  default     = []
}

variable "target_accounts" {
  description = <<-EOT
    Map of deployable target accounts (account name -> account id) that workloads can be provisioned into.
    Convention (D7/C6): each target account has a `platform-deploy` role and a `platform-tfstate-<account_id>` state bucket.
    For the demo this is a static map; the production path replaces it with AWS Config account discovery (see docs/01-concepts.md).
  EOT
  type        = map(string)
  default     = {}
}

variable "log_retention_days" {
  description = "CloudWatch log retention (days) for platform CodeBuild/pipeline logs. >= 90 per security baseline (SECURITY-14)."
  type        = number
  default     = 90

  validation {
    condition     = var.log_retention_days >= 90
    error_message = "log_retention_days must be >= 90 (security baseline SECURITY-14)."
  }
}
