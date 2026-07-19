provider "aws" {
  # No profile: in the governed pipeline, credentials come from the assumed
  # platform-deploy role via the environment (STS). A local profile would override that.
  region = var.region
  default_tags {
    tags = local.common_tags
  }
}

module "network" {
  source       = "../../modules/infrastructure/network"
  project_name = var.project_name
  environment  = var.environment
  db_port      = var.db_port
  networks     = var.networks
}

module "webapp" {
  source          = "../../modules/infrastructure/asg_and_alb"
  project_name    = module.network.project_name
  environment     = module.network.environment
  vpc             = module.network.vpc
  private_subnets = module.network.private_subnets
  public_subnets  = module.network.public_subnets
  # alb_healthcheck   = "ELB"
  # Amazon Linux 2023 (current); the module resolves this SSM parameter to an AMI id.
  base_ami          = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
  target_group_arns = [aws_lb_target_group.app.arn]
  iam_policies      = local.ssm_policy
  userdata          = <<-EOF
      #!/bin/bash -ex

      # Update packages (AL2023 uses dnf)
      dnf -y update

      # Install Node.js 20 (current LTS) from NodeSource
      curl -fsSL https://rpm.nodesource.com/setup_20.x | bash -
      dnf -y install nodejs

      # Install stress tool (for load-balancing / autoscaling demos)
      dnf -y install stress unzip

      # Create a dedicated directory for the application
      mkdir -p /var/app

      # Get the sample app
      wget https://aws-tc-largeobjects.s3-us-west-2.amazonaws.com/ILT-TF-100-TECESS-5/app/app.zip
      unzip app.zip -d /var/app/
      cd /var/app/

      # App configuration (photos_bucket is a blueprint input; region from var.region)
      export PHOTOS_BUCKET=${var.photos_bucket}
      export DEFAULT_AWS_REGION=${var.region}
      export SHOW_ADMIN_TOOLS=1

      # Install dependencies and start
      npm install
      npm start
    EOF
}
