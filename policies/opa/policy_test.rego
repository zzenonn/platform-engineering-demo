package platform.tagging_test

import data.platform.compute
import data.platform.networking
import data.platform.security
import data.platform.tagging

# Helper: wrap a resource in the resource_changes plan JSON format.
mock_resource_change(type, address, after) := {"resource_changes": [{
	"address": address,
	"type": type,
	"change": {"actions": ["create"], "after": after},
}]}

# Helper: valid standard tag set (reused across fixtures).
_valid_tags := {
	"cost-center": "eng-123",
	"environment": "prod",
	"owner": "team-platform",
	"managed-by": "platform-engineering",
}

# Helper: wrap an AWS provider region into the configuration block compute.rego reads.
mock_provider_region(region) := {"configuration": {"provider_config": {"aws": {"expressions": {"region": {"constant_value": region}}}}}}

# ---------------------------------------------------------------------------
# Tagging policy tests
# ---------------------------------------------------------------------------

test_valid_tags if {
	count(tagging.deny) == 0 with input as mock_resource_change("aws_instance", "aws_instance.web", {
		"tags_all": {
			"cost-center": "eng-123",
			"environment": "prod",
			"owner": "team-platform",
			"managed-by": "platform-engineering",
		},
	})
}

test_missing_tags if {
	count(tagging.deny) > 0 with input as mock_resource_change("aws_instance", "aws_instance.web", {
		"tags_all": {"environment": "prod"},
	})
}

test_no_tags if {
	count(tagging.deny) > 0 with input as mock_resource_change("aws_instance", "aws_instance.web", {
		"tags_all": {},
	})
}

test_invalid_environment if {
	count(tagging.deny) > 0 with input as mock_resource_change("aws_instance", "aws_instance.web", {
		"tags_all": {
			"cost-center": "eng-123",
			"environment": "production",
			"owner": "team-platform",
			"managed-by": "platform-engineering",
		},
	})
}

test_invalid_managed_by if {
	count(tagging.deny) > 0 with input as mock_resource_change("aws_instance", "aws_instance.web", {
		"tags_all": {
			"cost-center": "eng-123",
			"environment": "dev",
			"owner": "team-platform",
			"managed-by": "terraform",
		},
	})
}

# ---------------------------------------------------------------------------
# Security policy tests
# ---------------------------------------------------------------------------

test_s3_private_acl if {
	count(security.deny) == 0 with input as mock_resource_change("aws_s3_bucket", "aws_s3_bucket.data", {
		"acl": "private",
	})
}

test_s3_public_acl if {
	count(security.deny) > 0 with input as mock_resource_change("aws_s3_bucket", "aws_s3_bucket.data", {
		"acl": "public-read",
	})
}

test_ebs_encrypted if {
	count(security.deny) == 0 with input as mock_resource_change("aws_ebs_volume", "aws_ebs_volume.vol", {
		"encrypted": true,
	})
}

test_ebs_unencrypted if {
	count(security.deny) > 0 with input as mock_resource_change("aws_ebs_volume", "aws_ebs_volume.vol", {
		"encrypted": false,
	})
}

test_rds_encrypted if {
	count(security.deny) == 0 with input as mock_resource_change("aws_db_instance", "aws_db_instance.db", {
		"storage_encrypted": true,
	})
}

test_rds_unencrypted if {
	count(security.deny) > 0 with input as mock_resource_change("aws_db_instance", "aws_db_instance.db", {
		"storage_encrypted": false,
	})
}

# ALB HTTP is ADVISORY (warn), not blocking (deny) — see security.rego / roadmap RM-010.
test_alb_https_no_warn if {
	count(security.warn) == 0 with input as mock_resource_change("aws_lb_listener", "aws_lb_listener.https", {
		"protocol": "HTTPS",
	})
}

test_alb_http_warns if {
	count(security.warn) > 0 with input as mock_resource_change("aws_lb_listener", "aws_lb_listener.http", {
		"protocol": "HTTP",
	})
}

# HTTP listener must NOT block the gate (deny stays empty).
test_alb_http_not_denied if {
	count(security.deny) == 0 with input as mock_resource_change("aws_lb_listener", "aws_lb_listener.http", {
		"protocol": "HTTP",
	})
}

test_sg_ssh_restricted if {
	count(security.deny) == 0 with input as mock_resource_change("aws_security_group", "aws_security_group.ssh", {
		"ingress": [{"from_port": 22, "to_port": 22, "cidr_blocks": ["10.0.0.0/8"]}],
	})
}

test_sg_ssh_open if {
	count(security.deny) > 0 with input as mock_resource_change("aws_security_group", "aws_security_group.ssh", {
		"ingress": [{"from_port": 22, "to_port": 22, "cidr_blocks": ["0.0.0.0/0"]}],
	})
}

# ---------------------------------------------------------------------------
# Security: S3 public access block + IPv6 SSH (previously untested)
# ---------------------------------------------------------------------------

test_s3_block_public_acls_true if {
	count(security.deny) == 0 with input as mock_resource_change("aws_s3_bucket_public_access_block", "aws_s3_bucket_public_access_block.b", {
		"block_public_acls": true,
		"block_public_policy": true,
	})
}

test_s3_block_public_acls_false if {
	count(security.deny) > 0 with input as mock_resource_change("aws_s3_bucket_public_access_block", "aws_s3_bucket_public_access_block.b", {
		"block_public_acls": false,
		"block_public_policy": true,
	})
}

test_s3_block_public_policy_false if {
	count(security.deny) > 0 with input as mock_resource_change("aws_s3_bucket_public_access_block", "aws_s3_bucket_public_access_block.b", {
		"block_public_acls": true,
		"block_public_policy": false,
	})
}

test_sg_ssh_open_ipv6 if {
	count(security.deny) > 0 with input as mock_resource_change("aws_security_group", "aws_security_group.ssh", {
		"ingress": [{"from_port": 22, "to_port": 22, "ipv6_cidr_blocks": ["::/0"]}],
	})
}

# ---------------------------------------------------------------------------
# Compute policy tests (EC2, EKS node group, launch template, region)
# ---------------------------------------------------------------------------

test_ec2_approved_instance_type if {
	count(compute.deny) == 0 with input as mock_resource_change("aws_instance", "aws_instance.web", {"instance_type": "t3.micro"})
}

test_ec2_unapproved_instance_type if {
	count(compute.deny) > 0 with input as mock_resource_change("aws_instance", "aws_instance.web", {"instance_type": "r5.4xlarge"})
}

test_eks_node_group_approved_instance_type if {
	count(compute.deny) == 0 with input as mock_resource_change("aws_eks_node_group", "aws_eks_node_group.workers", {"instance_types": ["t3.medium"]})
}

test_eks_node_group_unapproved_instance_type if {
	count(compute.deny) > 0 with input as mock_resource_change("aws_eks_node_group", "aws_eks_node_group.workers", {"instance_types": ["r5.4xlarge"]})
}

test_launch_template_approved_instance_type if {
	count(compute.deny) == 0 with input as mock_resource_change("aws_launch_template", "aws_launch_template.eks", {"instance_type": "t3.large"})
}

test_launch_template_unapproved_instance_type if {
	count(compute.deny) > 0 with input as mock_resource_change("aws_launch_template", "aws_launch_template.eks", {"instance_type": "p3.2xlarge"})
}

test_region_approved if {
	count(compute.deny) == 0 with input as mock_provider_region("us-east-1")
}

test_region_unapproved if {
	count(compute.deny) > 0 with input as mock_provider_region("ap-south-1")
}

# ---------------------------------------------------------------------------
# Networking policy tests (VPC DNS + CIDR size)
# ---------------------------------------------------------------------------

test_vpc_dns_enabled_valid_cidr if {
	count(networking.deny) == 0 with input as mock_resource_change("aws_vpc", "aws_vpc.main", {
		"enable_dns_support": true,
		"enable_dns_hostnames": true,
		"cidr_block": "10.0.0.0/16",
	})
}

test_vpc_dns_support_disabled if {
	count(networking.deny) > 0 with input as mock_resource_change("aws_vpc", "aws_vpc.main", {
		"enable_dns_support": false,
		"enable_dns_hostnames": true,
		"cidr_block": "10.0.0.0/16",
	})
}

test_vpc_dns_hostnames_disabled if {
	count(networking.deny) > 0 with input as mock_resource_change("aws_vpc", "aws_vpc.main", {
		"enable_dns_support": true,
		"enable_dns_hostnames": false,
		"cidr_block": "10.0.0.0/16",
	})
}

test_vpc_cidr_too_large if {
	count(networking.deny) > 0 with input as mock_resource_change("aws_vpc", "aws_vpc.main", {
		"enable_dns_support": true,
		"enable_dns_hostnames": true,
		"cidr_block": "10.0.0.0/12",
	})
}

# ---------------------------------------------------------------------------
# EKS resource fixtures (wired blueprint; verify gate fires on EKS plans)
# ---------------------------------------------------------------------------

test_eks_cluster_valid_tags if {
	count(tagging.deny) == 0 with input as mock_resource_change("aws_eks_cluster", "aws_eks_cluster.main", {"tags_all": _valid_tags})
}

test_eks_cluster_missing_tags if {
	count(tagging.deny) > 0 with input as mock_resource_change("aws_eks_cluster", "aws_eks_cluster.main", {"tags_all": {"environment": "prod"}})
}

test_eks_launch_template_open_ssh if {
	count(security.deny) > 0 with input as mock_resource_change("aws_security_group", "aws_security_group.eks_nodes", {
		"ingress": [{"from_port": 22, "to_port": 22, "cidr_blocks": ["0.0.0.0/0"]}],
	})
}

# ALB redirect-only HTTP listener is allowed (no deny, no advisory warn).
test_alb_http_redirect_allowed if {
	count(security.deny) == 0 with input as mock_resource_change("aws_lb_listener", "aws_lb_listener.redirect", {
		"protocol": "HTTP",
		"default_action": [{"type": "redirect"}],
	})
	count(security.warn) == 0 with input as mock_resource_change("aws_lb_listener", "aws_lb_listener.redirect", {
		"protocol": "HTTP",
		"default_action": [{"type": "redirect"}],
	})
}
