variable "project_name" {
  type        = string
  default     = "Demo"
  description = "Project name for tagging purposes"
}

variable "profile" {
  type        = string
  default     = "default"
  description = "AWS profile to use"
}

variable "region" {
  type        = string
  default     = "ap-southeast-1"
  description = "AWS region to deploy resources"
}

variable "environment" {
  type        = string
  default     = "Dev"
  description = "Environment name for tagging purposes"
}

variable "db_port" {
  type        = number
  default     = 5432
  description = "Port of the database being used"
}

# NOTE: THERE IS AN ASSUMPTION THAT PUBLIC SUBNETS ARE SMALLER THAN ALL OTHERS
variable "networks" {
  type = object({
    cidr_block        = string
    public_subnets    = number
    private_subnets   = number
    db_subnets        = number
    public_cidr_bits  = number
    private_cidr_bits = number
    db_cidr_bits      = number
    nat_gateways      = number
  })
  default = {
    cidr_block        = "10.0.0.0/16"
    public_subnets    = 3
    private_subnets   = 3
    db_subnets        = 3
    private_cidr_bits = 8
    public_cidr_bits  = 8
    db_cidr_bits      = 8
    nat_gateways      = 3
  }
  description = "All information regarding network configuration is stored in this object. NOTE: THERE IS AN ASSUMPTION THAT PUBLIC SUBNETS ARE SMALLER THAN ALL OTHERS"
  #  validation {
  #    condition     = can(regex("((\\d\\d\\d)\\.){4}/\\d\\d", var.networks.cidr_block))
  #    error_message = "The cidr block must be a valid cidr."
  #  }
}


variable "cost_center" {
  description = "Cost center for billing allocation"
  type        = string
}

variable "owner" {
  description = "Team or individual owning this infrastructure"
  type        = string
}

locals {
  total_subnets   = var.networks.public_subnets + var.networks.private_subnets + var.networks.db_subnets
  name_tag_prefix = "${var.project_name}-${var.environment}"
  common_tags = {
    "cost-center" = var.cost_center
    "environment" = var.environment
    "owner"       = var.owner
    "managed-by"  = "platform-engineering"
    "project"     = var.project_name
  }
  ssm_policy = {
    "SSMPolicy" = <<-EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "ssm:UpdateInstanceInformation",
                "ssmmessages:CreateControlChannel",
                "ssmmessages:CreateDataChannel",
                "ssmmessages:OpenControlChannel",
                "ssmmessages:OpenDataChannel"
            ],
            "Resource": "*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetEncryptionConfiguration"
            ],
            "Resource": "*"
        }
    ]
}
  EOF
  }
}


variable "photos_bucket" {
  type        = string
  description = "S3 bucket name the sample app reads photos from"
  default     = "aws-tc-largeobjects"
}
