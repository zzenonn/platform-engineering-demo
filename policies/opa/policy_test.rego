package platform.tagging_test

import data.platform.tagging
import data.platform.security

# Helper: wrap a resource in the resource_changes plan JSON format.
mock_resource_change(type, address, after) := {"resource_changes": [{
	"address": address,
	"type": type,
	"change": {"actions": ["create"], "after": after},
}]}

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

test_alb_https if {
	count(security.deny) == 0 with input as mock_resource_change("aws_lb_listener", "aws_lb_listener.https", {
		"protocol": "HTTPS",
	})
}

test_alb_http if {
	count(security.deny) > 0 with input as mock_resource_change("aws_lb_listener", "aws_lb_listener.http", {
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
