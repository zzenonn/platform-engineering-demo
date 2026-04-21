# AWS CodePipeline - Terraform CI/CD Pipeline
#
# Alternative CI/CD option per ADR-004.
#
# IMPORTANT: CodePipeline has no built-in SCM - requires external source provider.
# This configuration uses a GitHub (v2) connection via AWS CodeStar Connections.
# You could also use S3 as a source (e.g., from a zip artifact).
#
# Pipeline stages:
#   1. Source  - Pull code from GitHub via CodeStar Connection
#   2. Build   - CodeBuild: terraform init, validate, plan + security scans
#   3. Approve - Manual approval via SNS notification
#   4. Deploy  - CodeBuild: terraform apply

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# -----------------------------------------------------------------------------
# Variables
# -----------------------------------------------------------------------------

variable "project_name" {
  description = "Name prefix for all pipeline resources"
  type        = string
  default     = "platform-terraform"
}

variable "repository_name" {
  description = "GitHub repository in org/repo format"
  type        = string
}

variable "branch_name" {
  description = "Branch to track for deployments"
  type        = string
  default     = "main"
}

variable "terraform_version" {
  description = "Terraform version for CodeBuild"
  type        = string
  default     = "1.9.0"
}

variable "working_directory" {
  description = "Path to the Terraform root module within the repo"
  type        = string
  default     = "."
}

variable "approval_email" {
  description = "Email address for manual approval notifications"
  type        = string
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}

# -----------------------------------------------------------------------------
# CodeStar Connection (GitHub v2)
# NOTE: After terraform apply, the connection must be manually confirmed
# in the AWS Console (Developer Tools > Connections).
# -----------------------------------------------------------------------------

resource "aws_codestarconnections_connection" "github" {
  name          = "${var.project_name}-github"
  provider_type = "GitHub"

  tags = var.tags
}

# -----------------------------------------------------------------------------
# S3 Artifact Bucket
# -----------------------------------------------------------------------------

resource "aws_s3_bucket" "artifacts" {
  bucket        = "${var.project_name}-pipeline-artifacts-${data.aws_caller_identity.current.account_id}"
  force_destroy = true

  tags = var.tags
}

resource "aws_s3_bucket_versioning" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# -----------------------------------------------------------------------------
# SNS Topic for Manual Approval
# -----------------------------------------------------------------------------

resource "aws_sns_topic" "approval" {
  name = "${var.project_name}-approval"
  tags = var.tags
}

resource "aws_sns_topic_subscription" "approval_email" {
  topic_arn = aws_sns_topic.approval.arn
  protocol  = "email"
  endpoint  = var.approval_email
}

# -----------------------------------------------------------------------------
# IAM Role - CodePipeline
# -----------------------------------------------------------------------------

resource "aws_iam_role" "codepipeline" {
  name = "${var.project_name}-codepipeline-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "codepipeline.amazonaws.com" }
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "codepipeline" {
  name = "${var.project_name}-codepipeline-policy"
  role = aws_iam_role.codepipeline.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion",
          "s3:PutObject",
        ]
        Resource = "${aws_s3_bucket.artifacts.arn}/*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetBucketVersioning",
        ]
        Resource = aws_s3_bucket.artifacts.arn
      },
      {
        Effect   = "Allow"
        Action   = ["codestar-connections:UseConnection"]
        Resource = aws_codestarconnections_connection.github.arn
      },
      {
        Effect = "Allow"
        Action = [
          "codebuild:BatchGetBuilds",
          "codebuild:StartBuild",
        ]
        Resource = [
          aws_codebuild_project.plan.arn,
          aws_codebuild_project.apply.arn,
        ]
      },
      {
        Effect   = "Allow"
        Action   = ["sns:Publish"]
        Resource = aws_sns_topic.approval.arn
      },
    ]
  })
}

# -----------------------------------------------------------------------------
# IAM Role - CodeBuild
# -----------------------------------------------------------------------------

resource "aws_iam_role" "codebuild" {
  name = "${var.project_name}-codebuild-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "codebuild.amazonaws.com" }
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "codebuild" {
  name = "${var.project_name}-codebuild-policy"
  role = aws_iam_role.codebuild.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
        ]
        Resource = "arn:aws:logs:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
        ]
        Resource = "${aws_s3_bucket.artifacts.arn}/*"
      },
      # Add additional permissions for the Terraform resources being managed.
      # In production, scope this to the specific resources/services needed.
      {
        Effect   = "Allow"
        Action   = ["sts:AssumeRole"]
        Resource = "*"
        # TODO: Restrict to a specific Terraform execution role ARN
      },
    ]
  })
}

# -----------------------------------------------------------------------------
# CodeBuild Projects
# -----------------------------------------------------------------------------

resource "aws_codebuild_project" "plan" {
  name          = "${var.project_name}-plan"
  description   = "Terraform plan + security scans"
  build_timeout = 30
  service_role  = aws_iam_role.codebuild.arn

  artifacts {
    type = "CODEPIPELINE"
  }

  environment {
    compute_type    = "BUILD_GENERAL1_SMALL"
    image           = "aws/codebuild/amazonlinux2-x86_64-standard:5.0"
    type            = "LINUX_CONTAINER"
    privileged_mode = false

    environment_variable {
      name  = "TF_VERSION"
      value = var.terraform_version
    }

    environment_variable {
      name  = "WORKING_DIR"
      value = var.working_directory
    }
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = "pipelines/codepipeline/buildspec-plan.yml"
  }

  tags = var.tags
}

resource "aws_codebuild_project" "apply" {
  name          = "${var.project_name}-apply"
  description   = "Terraform apply"
  build_timeout = 60
  service_role  = aws_iam_role.codebuild.arn

  artifacts {
    type = "CODEPIPELINE"
  }

  environment {
    compute_type    = "BUILD_GENERAL1_SMALL"
    image           = "aws/codebuild/amazonlinux2-x86_64-standard:5.0"
    type            = "LINUX_CONTAINER"
    privileged_mode = false

    environment_variable {
      name  = "TF_VERSION"
      value = var.terraform_version
    }

    environment_variable {
      name  = "WORKING_DIR"
      value = var.working_directory
    }
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = "pipelines/codepipeline/buildspec-apply.yml"
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# CodePipeline
# CodePipeline has no built-in SCM - requires external source provider.
# This uses GitHub v2 (CodeStar Connections). Alternative: use S3 source.
# -----------------------------------------------------------------------------

resource "aws_codepipeline" "this" {
  name     = var.project_name
  role_arn = aws_iam_role.codepipeline.arn

  artifact_store {
    location = aws_s3_bucket.artifacts.bucket
    type     = "S3"
  }

  # Stage 1: Source - Pull code from GitHub
  # CodePipeline has no built-in SCM - this external connection is required.
  stage {
    name = "Source"

    action {
      name             = "GitHub"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeStarSourceConnection"
      version          = "1"
      output_artifacts = ["source_output"]

      configuration = {
        ConnectionArn    = aws_codestarconnections_connection.github.arn
        FullRepositoryId = var.repository_name
        BranchName       = var.branch_name
      }
    }
  }

  # Stage 2: Build - Terraform plan + security scans
  stage {
    name = "Plan"

    action {
      name             = "TerraformPlan"
      category         = "Build"
      owner            = "AWS"
      provider         = "CodeBuild"
      version          = "1"
      input_artifacts  = ["source_output"]
      output_artifacts = ["plan_output"]

      configuration = {
        ProjectName = aws_codebuild_project.plan.name
      }
    }
  }

  # Stage 3: Manual Approval via SNS
  stage {
    name = "Approval"

    action {
      name     = "ManualApproval"
      category = "Approval"
      owner    = "AWS"
      provider = "Manual"
      version  = "1"

      configuration = {
        NotificationArn = aws_sns_topic.approval.arn
        CustomData      = "Review the Terraform plan output in the Plan stage before approving."
      }
    }
  }

  # Stage 4: Deploy - Terraform apply
  stage {
    name = "Deploy"

    action {
      name            = "TerraformApply"
      category        = "Build"
      owner           = "AWS"
      provider        = "CodeBuild"
      version         = "1"
      input_artifacts = ["source_output"]

      configuration = {
        ProjectName = aws_codebuild_project.apply.name
      }
    }
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Outputs
# -----------------------------------------------------------------------------

output "pipeline_name" {
  description = "Name of the CodePipeline"
  value       = aws_codepipeline.this.name
}

output "pipeline_arn" {
  description = "ARN of the CodePipeline"
  value       = aws_codepipeline.this.arn
}

output "artifact_bucket" {
  description = "S3 bucket for pipeline artifacts"
  value       = aws_s3_bucket.artifacts.bucket
}

output "codestar_connection_arn" {
  description = "CodeStar connection ARN (must be confirmed manually in Console)"
  value       = aws_codestarconnections_connection.github.arn
}
