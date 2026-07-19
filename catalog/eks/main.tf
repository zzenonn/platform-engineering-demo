provider "aws" {
  # No profile: in the governed pipeline, credentials come from the assumed
  # platform-deploy role via the environment (STS). A local profile would override that.
  region = var.region
  default_tags {
    tags = merge(var.default_tags, local.common_tags)
  }
}

module "network" {
  source       = "../../modules/infrastructure/network"
  project_name = var.project_name
  environment  = var.environment
  db_port      = var.db_port
  networks     = var.networks
  eks_cluster  = "${local.name_tag_prefix}-Cluster"
}