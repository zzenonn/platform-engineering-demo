package platform.tagging_test

import data.platform.tagging
import data.platform.security

# ---------------------------------------------------------------------------
# Tagging policy tests
# ---------------------------------------------------------------------------

# Test: resource with all required tags and valid values passes.
test_valid_tags {
	count(tagging.deny) == 0 with input as {
		"resource": {"aws_instance": {"web": {"values": {"tags": {
			"cost-center": "eng-123",
			"environment": "prod",
			"owner": "team-platform",
			"managed-by": "platform-engineering",
		}}}}},
	}
}

# Test: resource missing tags is denied.
test_missing_tags {
	count(tagging.deny) > 0 with input as {
		"resource": {"aws_instance": {"web": {"values": {"tags": {
			"environment": "prod",
		}}}}},
	}
}

# Test: resource with no tags at all is denied.
test_no_tags {
	count(tagging.deny) > 0 with input as {
		"resource": {"aws_instance": {"web": {"values": {}}}},
	}
}

# Test: invalid environment value is denied.
test_invalid_environment {
	count(tagging.deny) > 0 with input as {
		"resource": {"aws_instance": {"web": {"values": {"tags": {
			"cost-center": "eng-123",
			"environment": "production",
			"owner": "team-platform",
			"managed-by": "platform-engineering",
		}}}}},
	}
}

# Test: wrong managed-by value is denied.
test_invalid_managed_by {
	count(tagging.deny) > 0 with input as {
		"resource": {"aws_instance": {"web": {"values": {"tags": {
			"cost-center": "eng-123",
			"environment": "dev",
			"owner": "team-platform",
			"managed-by": "terraform",
		}}}}},
	}
}

# ---------------------------------------------------------------------------
# Security policy tests
# ---------------------------------------------------------------------------

# Test: S3 bucket with private ACL passes.
test_s3_private_acl {
	count(security.deny) == 0 with input as {
		"resource": {"aws_s3_bucket": {"data": {"values": {"acl": "private"}}}},
	}
}

# Test: S3 bucket with public-read ACL is denied.
test_s3_public_acl {
	count(security.deny) > 0 with input as {
		"resource": {"aws_s3_bucket": {"data": {"values": {"acl": "public-read"}}}},
	}
}

# Test: encrypted EBS volume passes.
test_ebs_encrypted {
	count(security.deny) == 0 with input as {
		"resource": {"aws_ebs_volume": {"vol": {"values": {"encrypted": true}}}},
	}
}

# Test: unencrypted EBS volume is denied.
test_ebs_unencrypted {
	count(security.deny) > 0 with input as {
		"resource": {"aws_ebs_volume": {"vol": {"values": {"encrypted": false}}}},
	}
}

# Test: encrypted RDS instance passes.
test_rds_encrypted {
	count(security.deny) == 0 with input as {
		"resource": {"aws_db_instance": {"db": {"values": {"storage_encrypted": true}}}},
	}
}

# Test: unencrypted RDS instance is denied.
test_rds_unencrypted {
	count(security.deny) > 0 with input as {
		"resource": {"aws_db_instance": {"db": {"values": {"storage_encrypted": false}}}},
	}
}

# Test: HTTPS ALB listener passes.
test_alb_https {
	count(security.deny) == 0 with input as {
		"resource": {"aws_lb_listener": {"https": {"values": {"protocol": "HTTPS"}}}},
	}
}

# Test: HTTP ALB listener is denied.
test_alb_http {
	count(security.deny) > 0 with input as {
		"resource": {"aws_lb_listener": {"http": {"values": {"protocol": "HTTP"}}}},
	}
}

# Test: security group allowing SSH from specific CIDR passes.
test_sg_ssh_restricted {
	count(security.deny) == 0 with input as {
		"resource": {"aws_security_group": {"ssh": {"values": {"ingress": [
			{
				"from_port": 22,
				"to_port": 22,
				"cidr_blocks": ["10.0.0.0/8"],
			},
		]}}}},
	}
}

# Test: security group allowing SSH from 0.0.0.0/0 is denied.
test_sg_ssh_open {
	count(security.deny) > 0 with input as {
		"resource": {"aws_security_group": {"ssh": {"values": {"ingress": [
			{
				"from_port": 22,
				"to_port": 22,
				"cidr_blocks": ["0.0.0.0/0"],
			},
		]}}}},
	}
}
