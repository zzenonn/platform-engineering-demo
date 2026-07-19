# Reusable per-workload pipeline template. The pipeline-provisioner CodeBuild job
# runs `terraform apply` on THIS module once per provisioned workload, with a
# distinct S3 state key (pipelines/<workload>). It creates the workload's
# CodePipeline: source (CodeCommit) -> plan -> OPA gate -> manual approval -> apply.
#
# This module is NOT instantiated by the bootstrap composition directly; it is the
# template the provisioner applies. Bootstrap only publishes/validates it.

locals {
  name = "platform-${var.workload_name}"
}

# --- Plan stage: terraform init/plan + OPA gate in one CodeBuild project -----
resource "aws_codebuild_project" "plan" {
  name          = "${local.name}-plan"
  service_role  = var.codebuild_role_arn
  build_timeout = 30

  artifacts { type = "CODEPIPELINE" }

  environment {
    compute_type                = "BUILD_GENERAL1_SMALL"
    image                       = var.codebuild_image
    type                        = "LINUX_CONTAINER"
    image_pull_credentials_type = "CODEBUILD"

    environment_variable {
      name  = "TARGET_ROLE_ARN"
      value = var.target_role_arn
    }
    environment_variable {
      name  = "STATE_BUCKET"
      value = var.state_bucket
    }
    environment_variable {
      name  = "WORKLOAD"
      value = var.workload_name
    }
    environment_variable {
      name  = "POLICY_BUCKET"
      value = var.policy_bucket
    }
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = file("${path.module}/buildspecs/plan.yml")
  }

  logs_config {
    cloudwatch_logs {
      group_name = "/platform/${local.name}"
    }
  }

  tags = var.tags
}

# --- Apply stage: terraform apply of the approved plan -----------------------
resource "aws_codebuild_project" "apply" {
  name          = "${local.name}-apply"
  service_role  = var.codebuild_role_arn
  build_timeout = 60

  artifacts { type = "CODEPIPELINE" }

  environment {
    compute_type                = "BUILD_GENERAL1_SMALL"
    image                       = var.codebuild_image
    type                        = "LINUX_CONTAINER"
    image_pull_credentials_type = "CODEBUILD"

    environment_variable {
      name  = "TARGET_ROLE_ARN"
      value = var.target_role_arn
    }
    environment_variable {
      name  = "STATE_BUCKET"
      value = var.state_bucket
    }
    environment_variable {
      name  = "WORKLOAD"
      value = var.workload_name
    }
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = file("${path.module}/buildspecs/apply.yml")
  }

  logs_config {
    cloudwatch_logs {
      group_name = "/platform/${local.name}"
    }
  }

  tags = var.tags
}

resource "aws_cloudwatch_log_group" "pipeline" {
  name              = "/platform/${local.name}"
  retention_in_days = var.log_retention_days
  tags              = var.tags
}

# --- The pipeline: source -> plan+OPA -> approve -> apply --------------------
resource "aws_codepipeline" "this" {
  name     = local.name
  role_arn = var.codepipeline_role_arn

  artifact_store {
    type     = "S3"
    location = var.artifact_bucket
  }

  stage {
    name = "Source"
    action {
      name             = "Source"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeCommit"
      version          = "1"
      output_artifacts = ["source"]
      configuration = {
        RepositoryName = var.repository_name
        BranchName     = "main"
      }
    }
  }

  stage {
    name = "Plan-and-Gate"
    action {
      name             = "TerraformPlanAndOPA"
      category         = "Build"
      owner            = "AWS"
      provider         = "CodeBuild"
      version          = "1"
      input_artifacts  = ["source"]
      output_artifacts = ["plan"]
      configuration = {
        ProjectName = aws_codebuild_project.plan.name
      }
    }
  }

  stage {
    name = "Approval"
    action {
      name     = "ManualApproval"
      category = "Approval"
      owner    = "AWS"
      provider = "Manual"
      version  = "1"
      configuration = {
        CustomData = "Review the Terraform plan and OPA results for ${var.workload_name} before applying."
      }
    }
  }

  stage {
    name = "Apply"
    action {
      name            = "TerraformApply"
      category        = "Build"
      owner           = "AWS"
      provider        = "CodeBuild"
      version         = "1"
      input_artifacts = ["plan"]
      configuration = {
        ProjectName = aws_codebuild_project.apply.name
      }
    }
  }

  tags = var.tags
}
