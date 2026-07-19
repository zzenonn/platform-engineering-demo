# Bootstrap composition — the single `terraform apply` that stands up the platform.
# All Terraform (this root, per-workload pipelines, workload infra) uses the
# externally-provisioned S3 state bucket passed via -backend-config (see backend.tf).

provider "aws" {
  region = var.region

  default_tags {
    tags = local.common_tags
  }
}

data "aws_caller_identity" "current" {}

locals {
  name = var.project_name

  common_tags = {
    "owner"       = var.owner
    "cost-center" = var.cost_center
    "environment" = "platform"
    "managed-by"  = "platform-engineering"
    "project"     = var.project_name
  }

  # Repo-relative paths bundled into the factory (policies, the workload-pipeline
  # module, the blueprint catalog, and the vendored infra modules).
  policy_dir             = "${path.module}/../policies/opa"
  pipeline_module_source = "${path.module}/modules/workload-pipeline"
  catalog_source         = "${path.module}/../catalog"
  modules_source         = "${path.module}/../modules"
}

# --- Networking (shared with U5 Backstage hosting) ---------------------------
module "network" {
  source     = "./modules/network"
  name       = local.name
  cidr_block = "10.20.0.0/16"
  tags       = local.common_tags
}

# --- CI/CD artifact bucket ---------------------------------------------------
module "artifacts" {
  source      = "./modules/artifacts"
  bucket_name = "${local.name}-artifacts-${data.aws_caller_identity.current.account_id}"
  tags        = local.common_tags
}

# --- OPA policy bundle (published for pipeline gates) ------------------------
module "opa_artifacts" {
  source      = "./modules/opa-artifacts"
  bucket_name = "${local.name}-opa-${data.aws_caller_identity.current.account_id}"
  policy_dir  = local.policy_dir
  tags        = local.common_tags
}

# --- IAM (least-privilege roles) ---------------------------------------------
module "iam" {
  source              = "./modules/iam"
  name                = local.name
  region              = var.region
  platform_account_id = var.platform_account_id
  state_bucket        = var.state_bucket
  artifact_bucket_arn = module.artifacts.bucket_arn
  policy_bucket_arn   = module.opa_artifacts.bucket_arn
  target_accounts     = var.target_accounts
  tags                = local.common_tags
}

# --- ECR + Backstage image ---------------------------------------------------
module "ecr" {
  source          = "./modules/ecr"
  repository_name = "${local.name}-backstage"
  tags            = local.common_tags
}

# --- Pipeline provisioner (creates per-workload pipelines; triggered by Backstage)
module "pipeline_provisioner" {
  source                 = "./modules/pipeline-provisioner"
  name                   = local.name
  provisioner_role_arn   = module.iam.provisioner_role_arn
  state_bucket           = var.state_bucket
  artifact_bucket        = module.artifacts.bucket_name
  policy_bucket          = module.opa_artifacts.bucket_name
  codebuild_role_arn     = module.iam.codebuild_role_arn
  codepipeline_role_arn  = module.iam.codepipeline_role_arn
  pipeline_module_source = local.pipeline_module_source
  catalog_source         = local.catalog_source
  modules_source         = local.modules_source
  region                 = var.region
  tags                   = local.common_tags
}

# --- CodeCommit --------------------------------------------------------------
# No shared CodeCommit resources are needed at bootstrap: workload repos are
# created per-provision by the Backstage scaffolder (aws:codecommit:publish, U6).
# Access is granted via the scoped codecommit statements in module.iam.

# --- Backstage on AWS (optional; U5 implements the module body) --------------
module "backstage" {
  source = "./modules/backstage"
  count  = var.deploy_backstage ? 1 : 0

  name                  = "${local.name}-backstage"
  image_url             = module.ecr.repository_url
  vpc_id                = module.network.vpc_id
  public_subnet_ids     = module.network.public_subnet_ids
  private_subnet_ids    = module.network.private_subnet_ids
  task_role_arn         = module.iam.backstage_task_role_arn
  requests_repo_name    = module.pipeline_provisioner.requests_repo_name
  acm_certificate_arn   = var.acm_certificate_arn
  allowed_ingress_cidrs = var.backstage_allowed_ingress_cidrs
  log_retention_days    = var.log_retention_days
  tags                  = local.common_tags
}
