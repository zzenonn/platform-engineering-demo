package platform.security

# Security guardrails for AWS resources.
# Evaluates against Terraform plan JSON (resource_changes[].change.after).

# Deny S3 buckets with public ACL.
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_s3_bucket"
	rc.change.actions[_] == "create"
	acl := object.get(rc.change.after, "acl", "private")
	acl != "private"
	acl != null
	msg := sprintf("%s has public ACL '%s'; S3 buckets must not be public", [rc.address, acl])
}

# Deny S3 bucket public access block that does not block public access.
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_s3_bucket_public_access_block"
	rc.change.actions[_] == "create"
	not rc.change.after.block_public_acls
	msg := sprintf("%s must have block_public_acls set to true", [rc.address])
}

deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_s3_bucket_public_access_block"
	rc.change.actions[_] == "create"
	not rc.change.after.block_public_policy
	msg := sprintf("%s must have block_public_policy set to true", [rc.address])
}

# Deny unencrypted EBS volumes.
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_ebs_volume"
	rc.change.actions[_] == "create"
	not rc.change.after.encrypted
	msg := sprintf("%s must have encryption enabled", [rc.address])
}

# Deny unencrypted RDS instances.
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_db_instance"
	rc.change.actions[_] == "create"
	not rc.change.after.storage_encrypted
	msg := sprintf("%s must have storage_encrypted set to true", [rc.address])
}

# Deny ALB listeners that do not use HTTPS.
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_lb_listener"
	rc.change.actions[_] == "create"
	rc.change.after.protocol != "HTTPS"
	msg := sprintf("%s must use HTTPS protocol, got '%s'", [rc.address, rc.change.after.protocol])
}

# Deny security groups that allow SSH (port 22) from 0.0.0.0/0.
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_security_group"
	rc.change.actions[_] == "create"
	rule := rc.change.after.ingress[_]
	rule.from_port <= 22
	rule.to_port >= 22
	cidr := rule.cidr_blocks[_]
	cidr == "0.0.0.0/0"
	msg := sprintf("%s allows SSH (port 22) from 0.0.0.0/0", [rc.address])
}

# Deny security groups that allow SSH (port 22) from ::/0 (IPv6).
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_security_group"
	rc.change.actions[_] == "create"
	rule := rc.change.after.ingress[_]
	rule.from_port <= 22
	rule.to_port >= 22
	cidr := rule.ipv6_cidr_blocks[_]
	cidr == "::/0"
	msg := sprintf("%s allows SSH (port 22) from ::/0", [rc.address])
}
