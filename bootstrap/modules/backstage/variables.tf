variable "name" {
  description = "Name prefix for Backstage hosting resources"
  type        = string
  default     = "platform-backstage"
}

variable "image_url" {
  description = "ECR image URL for the Backstage container (from the ecr module)"
  type        = string
}

variable "vpc_id" {
  description = "Platform VPC id"
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnets for the ALB"
  type        = list(string)
}

variable "private_subnet_ids" {
  description = "Private subnets for the ECS service and RDS"
  type        = list(string)
}

variable "task_role_arn" {
  description = "Backstage ECS task role ARN (scaffolder hand-off; from the iam module)"
  type        = string
}

variable "container_port" {
  description = "Port the Backstage container listens on"
  type        = number
  default     = 7007
}

variable "task_cpu" {
  description = "Fargate task CPU units"
  type        = number
  default     = 1024
}

variable "task_memory" {
  description = "Fargate task memory (MiB)"
  type        = number
  default     = 2048
}

variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t4g.small"
}

variable "postgres_version" {
  description = "RDS PostgreSQL engine version"
  type        = string
  default     = "16"
}

variable "acm_certificate_arn" {
  description = "Optional ACM certificate ARN. When set, the ALB serves HTTPS on 443 and redirects HTTP->HTTPS. Empty = HTTP-only demo."
  type        = string
  default     = ""
}

variable "allowed_ingress_cidrs" {
  description = "CIDR blocks permitted to reach the Backstage ALB (HTTP/HTTPS). No default: the operator must supply an allowlist (e.g. office/VPN egress IPs). Use [\"0.0.0.0/0\"] only for a deliberately public demo."
  type        = list(string)

  validation {
    condition     = length(var.allowed_ingress_cidrs) > 0
    error_message = "allowed_ingress_cidrs must list at least one CIDR; do not leave the ALB open by omission."
  }
}

variable "requests_repo_name" {
  description = "CodeCommit repo Backstage publishes workload specs to (commit triggers the pipeline factory). Passed to Backstage config."
  type        = string
  default     = ""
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
