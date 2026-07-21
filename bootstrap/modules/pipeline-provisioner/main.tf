# Pipeline factory (U6 Q1=3): a CodePipeline that creates per-workload pipelines.
#
# Flow: Backstage publishes a workload spec (one commit) to the requests CodeCommit
# repo -> that commit auto-triggers this factory CodePipeline -> its CodeBuild stage
# runs `terraform apply` on the workload-pipeline module (reading the spec from the
# source artifact) -> which creates that workload's own pipeline. Backstage runs no
# Terraform and needs no custom action: it uses only the official aws:codecommit:publish.
#
# NOTE: this IS a pipeline (accurate name: "pipeline factory"), sourced from the
# requests repo. It is created once by the L0 bootstrap terraform apply.

data "aws_caller_identity" "current" {}

# --- Source bundles: the factory build has none of the repo's files on disk, so
# the workload-pipeline module, the blueprint catalog, and the vendored modules are
# zipped here and uploaded to the artifact bucket. The factory fetches + unzips them
# at build time (RM-013). `.terraform` dirs are excluded so bundles stay clean.
locals {
  # Never bundle local Terraform working dirs / lockfiles / state (provider binaries
  # bloat the zip and leak the operator's machine state into workload repos).
  bundle_excludes = [
    "**/.terraform/**", "**/.terraform", "**/.terraform.lock.hcl",
    "**/*.tfstate", "**/*.tfstate.*",
  ]
}

data "archive_file" "pipeline_module" {
  type        = "zip"
  source_dir  = var.pipeline_module_source
  output_path = "${path.module}/.bundles/workload-pipeline.zip"
  excludes    = local.bundle_excludes
}

data "archive_file" "catalog" {
  type        = "zip"
  source_dir  = var.catalog_source
  output_path = "${path.module}/.bundles/catalog.zip"
  excludes    = local.bundle_excludes
}

data "archive_file" "modules" {
  type        = "zip"
  source_dir  = var.modules_source
  output_path = "${path.module}/.bundles/modules.zip"
  excludes    = local.bundle_excludes
}

resource "aws_s3_object" "pipeline_module" {
  bucket = var.artifact_bucket
  key    = "factory/workload-pipeline.zip"
  source = data.archive_file.pipeline_module.output_path
  etag   = data.archive_file.pipeline_module.output_md5
}

resource "aws_s3_object" "catalog" {
  bucket = var.artifact_bucket
  key    = "factory/catalog.zip"
  source = data.archive_file.catalog.output_path
  etag   = data.archive_file.catalog.output_md5
}

resource "aws_s3_object" "modules" {
  bucket = var.artifact_bucket
  key    = "factory/modules.zip"
  source = data.archive_file.modules.output_path
  etag   = data.archive_file.modules.output_md5
}

# --- Requests repo: Backstage commits workload specs here --------------------
resource "aws_codecommit_repository" "requests" {
  repository_name = "${var.name}-provisioning-requests"
  description     = "Workload provisioning requests (spec files). A commit here triggers the pipeline factory."
  tags            = var.tags
}

resource "aws_cloudwatch_log_group" "this" {
  name              = "/platform/${var.name}-factory"
  retention_in_days = var.log_retention_days
  tags              = var.tags
}

# --- Factory CodeBuild: applies the workload-pipeline module from a spec ------
resource "aws_codebuild_project" "factory" {
  name          = "${var.name}-factory"
  service_role  = var.provisioner_role_arn
  build_timeout = 30

  artifacts { type = "CODEPIPELINE" }

  environment {
    compute_type                = "BUILD_GENERAL1_SMALL"
    image                       = var.codebuild_image
    type                        = "LINUX_CONTAINER"
    image_pull_credentials_type = "CODEBUILD"

    environment_variable {
      name  = "STATE_BUCKET"
      value = var.state_bucket
    }
    environment_variable {
      name  = "ARTIFACT_BUCKET"
      value = var.artifact_bucket
    }
    environment_variable {
      name  = "POLICY_BUCKET"
      value = var.policy_bucket
    }
    # NOTE: the CODEBUILD_ prefix is reserved by CodeBuild for its own injected
    # variables; a user variable starting with it is rejected at CreateProject.
    environment_variable {
      name  = "WORKLOAD_CODEBUILD_ROLE_ARN"
      value = var.codebuild_role_arn
    }
    environment_variable {
      name  = "CODEPIPELINE_ROLE_ARN"
      value = var.codepipeline_role_arn
    }
    # S3 bundle locations the factory fetches (see aws_s3_object.* above).
    environment_variable {
      name  = "PIPELINE_MODULE_BUNDLE"
      value = "s3://${var.artifact_bucket}/${aws_s3_object.pipeline_module.key}"
    }
    environment_variable {
      name  = "CATALOG_BUNDLE"
      value = "s3://${var.artifact_bucket}/${aws_s3_object.catalog.key}"
    }
    environment_variable {
      name  = "MODULES_BUNDLE"
      value = "s3://${var.artifact_bucket}/${aws_s3_object.modules.key}"
    }
    environment_variable {
      name  = "REGION"
      value = var.region
    }
    environment_variable {
      name  = "REQUESTS_REPO"
      value = aws_codecommit_repository.requests.repository_name
    }
    environment_variable {
      name  = "PLATFORM_ACCOUNT_ID"
      value = data.aws_caller_identity.current.account_id
    }
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = file("${path.module}/buildspec.yml")
  }

  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.this.name
    }
  }

  tags = var.tags
}

# --- Factory CodePipeline: requests-repo commit -> factory build -------------
resource "aws_codepipeline" "factory" {
  name     = "${var.name}-factory"
  role_arn = var.codepipeline_role_arn

  artifact_store {
    type     = "S3"
    location = var.artifact_bucket
  }

  stage {
    name = "Source"
    action {
      name             = "Requests"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeCommit"
      version          = "1"
      output_artifacts = ["spec"]
      configuration = {
        RepositoryName = aws_codecommit_repository.requests.repository_name
        BranchName     = "main"
      }
    }
  }

  stage {
    name = "CreateWorkloadPipeline"
    action {
      name            = "Factory"
      category        = "Build"
      owner           = "AWS"
      provider        = "CodeBuild"
      version         = "1"
      input_artifacts = ["spec"]
      configuration = {
        ProjectName = aws_codebuild_project.factory.name
      }
    }
  }

  tags = var.tags
}
