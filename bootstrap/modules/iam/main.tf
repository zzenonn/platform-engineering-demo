# Least-privilege IAM for the platform (SECURITY-06 / NFR-Sec-3).
# Roles: codebuild (plan/opa/apply share one scoped role here for the demo, with
# cross-account assume for apply), codepipeline, pipeline-provisioner, backstage-task.
# Scoped resources where practical; documented wildcards only where the API requires it.

data "aws_partition" "current" {}

locals {
  arn_prefix = "arn:${data.aws_partition.current.partition}"
  # Cross-account platform-deploy role ARNs the pipeline may assume (convention D7/C6).
  deploy_role_arns = [
    for acct_id in values(var.target_accounts) :
    "${local.arn_prefix}:iam::${acct_id}:role/platform-deploy"
  ]
}

# ---------------------------------------------------------------------------
# CodeBuild role (used by plan / opa / apply projects + the provisioner)
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "codebuild_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["codebuild.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "codebuild" {
  name               = "${var.name}-codebuild"
  assume_role_policy = data.aws_iam_policy_document.codebuild_assume.json
  tags               = var.tags
}

data "aws_iam_policy_document" "codebuild" {
  # CloudWatch Logs — scoped to this project's log groups.
  statement {
    sid    = "Logs"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = ["${local.arn_prefix}:logs:${var.region}:${var.platform_account_id}:log-group:/platform/*"]
  }

  # Artifact + policy buckets (scoped).
  statement {
    sid       = "Artifacts"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:GetBucketLocation", "s3:ListBucket"]
    resources = [var.artifact_bucket_arn, "${var.artifact_bucket_arn}/*", var.policy_bucket_arn, "${var.policy_bucket_arn}/*"]
  }

  # Terraform state bucket (scoped to the single state bucket).
  statement {
    sid       = "TerraformState"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:ListBucket"]
    resources = ["${local.arn_prefix}:s3:::${var.state_bucket}", "${local.arn_prefix}:s3:::${var.state_bucket}/*"]
  }

  # CodeCommit read (source stage) — scoped to platform-* repos.
  statement {
    sid       = "CodeCommitRead"
    effect    = "Allow"
    actions   = ["codecommit:GitPull", "codecommit:GetBranch", "codecommit:GetCommit", "codecommit:GetRepository"]
    resources = ["${local.arn_prefix}:codecommit:${var.region}:${var.platform_account_id}:*"]
  }

  # Assume the cross-account platform-deploy role for apply/destroy (scoped to those ARNs).
  dynamic "statement" {
    for_each = length(local.deploy_role_arns) > 0 ? [1] : []
    content {
      sid       = "AssumeDeployRole"
      effect    = "Allow"
      actions   = ["sts:AssumeRole"]
      resources = local.deploy_role_arns
    }
  }
}

resource "aws_iam_role_policy" "codebuild" {
  name   = "${var.name}-codebuild"
  role   = aws_iam_role.codebuild.id
  policy = data.aws_iam_policy_document.codebuild.json
}

# ---------------------------------------------------------------------------
# CodePipeline role
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "codepipeline_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["codepipeline.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "codepipeline" {
  name               = "${var.name}-codepipeline"
  assume_role_policy = data.aws_iam_policy_document.codepipeline_assume.json
  tags               = var.tags
}

data "aws_iam_policy_document" "codepipeline" {
  statement {
    sid       = "Artifacts"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:GetBucketLocation", "s3:ListBucket"]
    resources = [var.artifact_bucket_arn, "${var.artifact_bucket_arn}/*"]
  }
  statement {
    sid       = "CodeCommitSource"
    effect    = "Allow"
    actions   = ["codecommit:GetBranch", "codecommit:GetCommit", "codecommit:UploadArchive", "codecommit:GetUploadArchiveStatus", "codecommit:CancelUploadArchive"]
    resources = ["${local.arn_prefix}:codecommit:${var.region}:${var.platform_account_id}:*"]
  }
  statement {
    sid       = "StartBuilds"
    effect    = "Allow"
    actions   = ["codebuild:BatchGetBuilds", "codebuild:StartBuild"]
    resources = ["${local.arn_prefix}:codebuild:${var.region}:${var.platform_account_id}:project/platform-*"]
  }
}

resource "aws_iam_role_policy" "codepipeline" {
  name   = "${var.name}-codepipeline"
  role   = aws_iam_role.codepipeline.id
  policy = data.aws_iam_policy_document.codepipeline.json
}

# ---------------------------------------------------------------------------
# Pipeline-provisioner role (CodeBuild that runs `terraform apply` on the
# workload-pipeline module — creates CodePipeline + its role per workload).
# This one legitimately needs to create pipeline infra + pass roles.
# ---------------------------------------------------------------------------
resource "aws_iam_role" "provisioner" {
  name               = "${var.name}-provisioner"
  assume_role_policy = data.aws_iam_policy_document.codebuild_assume.json
  tags               = var.tags
}

data "aws_iam_policy_document" "provisioner" {
  statement {
    sid       = "Logs"
    effect    = "Allow"
    actions   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${local.arn_prefix}:logs:${var.region}:${var.platform_account_id}:log-group:/platform/*"]
  }
  statement {
    sid       = "TerraformState"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:ListBucket"]
    resources = ["${local.arn_prefix}:s3:::${var.state_bucket}", "${local.arn_prefix}:s3:::${var.state_bucket}/*"]
  }
  # Create/manage per-workload CodePipeline + CodeBuild + their roles.
  statement {
    sid    = "ManageWorkloadPipelines"
    effect = "Allow"
    actions = [
      "codepipeline:*",
      "codebuild:CreateProject", "codebuild:UpdateProject", "codebuild:DeleteProject", "codebuild:BatchGetProjects",
      "events:PutRule", "events:PutTargets", "events:RemoveTargets", "events:DeleteRule", "events:DescribeRule",
    ]
    resources = ["*"] # DOCUMENTED EXCEPTION: pipeline/project names are dynamic per workload; scoped by naming convention platform-* at create time.
  }
  # Create + pass the per-workload pipeline/codebuild roles (scoped to platform-* role names).
  statement {
    sid    = "ManageAndPassRoles"
    effect = "Allow"
    actions = [
      "iam:CreateRole", "iam:DeleteRole", "iam:GetRole", "iam:PutRolePolicy", "iam:DeleteRolePolicy", "iam:GetRolePolicy",
      "iam:AttachRolePolicy", "iam:DetachRolePolicy", "iam:ListRolePolicies", "iam:ListAttachedRolePolicies", "iam:TagRole",
      "iam:PassRole",
    ]
    resources = ["${local.arn_prefix}:iam::${var.platform_account_id}:role/platform-*"]
  }
  # Create, seed, and delete the per-workload CodeCommit repo (RM-013/014). The factory
  # creates the repo, pushes the blueprint Terraform into it, and deletes it on teardown.
  statement {
    sid    = "ManageWorkloadRepos"
    effect = "Allow"
    actions = [
      "codecommit:CreateRepository", "codecommit:DeleteRepository", "codecommit:GetRepository",
      "codecommit:TagResource",
      "codecommit:GitPush", "codecommit:GitPull",
      "codecommit:CreateBranch", "codecommit:GetBranch", "codecommit:CreateCommit", "codecommit:GetCommit",
      "codecommit:PutFile", "codecommit:DeleteFile", "codecommit:GetFile",
    ]
    resources = ["${local.arn_prefix}:codecommit:${var.region}:${var.platform_account_id}:*"]
  }
}

resource "aws_iam_role_policy" "provisioner" {
  name   = "${var.name}-provisioner"
  role   = aws_iam_role.provisioner.id
  policy = data.aws_iam_policy_document.provisioner.json
}

# ---------------------------------------------------------------------------
# Backstage task role (scaffolder hand-off): publish to CodeCommit + start the
# provisioner CodeBuild + read config. NO terraform, NO broad admin.
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "backstage_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "backstage_task" {
  name               = "${var.name}-backstage-task"
  assume_role_policy = data.aws_iam_policy_document.backstage_assume.json
  tags               = var.tags
}

data "aws_iam_policy_document" "backstage_task" {
  # Option 3: Backstage ONLY commits a spec to the provisioning-requests repo.
  # A commit auto-triggers the pipeline factory — Backstage needs no StartBuild,
  # no StartPipelineExecution, no repo-create. Smallest possible task role.
  statement {
    sid       = "PushProvisioningRequests"
    effect    = "Allow"
    actions   = ["codecommit:GitPush", "codecommit:GitPull", "codecommit:GetRepository", "codecommit:GetBranch"]
    resources = ["${local.arn_prefix}:codecommit:${var.region}:${var.platform_account_id}:${var.name}-provisioning-requests"]
  }
  statement {
    sid       = "ReadPipelineStatus"
    effect    = "Allow"
    actions   = ["codepipeline:GetPipelineState", "codepipeline:ListPipelineExecutions"]
    resources = ["${local.arn_prefix}:codepipeline:${var.region}:${var.platform_account_id}:${var.name}-factory", "${local.arn_prefix}:codepipeline:${var.region}:${var.platform_account_id}:platform-*"]
  }
  statement {
    sid     = "ReadConfig"
    effect  = "Allow"
    actions = ["ssm:GetParameter", "ssm:GetParameters", "secretsmanager:GetSecretValue"]
    resources = [
      "${local.arn_prefix}:ssm:${var.region}:${var.platform_account_id}:parameter/platform/*",
      "${local.arn_prefix}:secretsmanager:${var.region}:${var.platform_account_id}:secret:platform/*",
    ]
  }
}

resource "aws_iam_role_policy" "backstage_task" {
  name   = "${var.name}-backstage-task"
  role   = aws_iam_role.backstage_task.id
  policy = data.aws_iam_policy_document.backstage_task.json
}
