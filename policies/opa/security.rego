package platform.security

# Security guardrails for AWS resources.
# - S3 buckets must not be public
# - EBS volumes must be encrypted
# - RDS instances must have encryption enabled
# - ALBs must use HTTPS listeners
# - Security groups must not allow 0.0.0.0/0 on port 22

# Deny S3 buckets with public ACL.
deny[msg] {
	bucket := input.resource.aws_s3_bucket[name]
	acl := object.get(bucket.values, "acl", "private")
	acl != "private"
	msg := sprintf("aws_s3_bucket.%s has public ACL '%s'; S3 buckets must not be public", [name, acl])
}

# Deny S3 bucket public access block that does not block public access.
deny[msg] {
	block := input.resource.aws_s3_bucket_public_access_block[name]
	vals := block.values
	not vals.block_public_acls
	msg := sprintf("aws_s3_bucket_public_access_block.%s must have block_public_acls set to true", [name])
}

deny[msg] {
	block := input.resource.aws_s3_bucket_public_access_block[name]
	vals := block.values
	not vals.block_public_policy
	msg := sprintf("aws_s3_bucket_public_access_block.%s must have block_public_policy set to true", [name])
}

deny[msg] {
	block := input.resource.aws_s3_bucket_public_access_block[name]
	vals := block.values
	not vals.restrict_public_buckets
	msg := sprintf("aws_s3_bucket_public_access_block.%s must have restrict_public_buckets set to true", [name])
}

deny[msg] {
	block := input.resource.aws_s3_bucket_public_access_block[name]
	vals := block.values
	not vals.ignore_public_acls
	msg := sprintf("aws_s3_bucket_public_access_block.%s must have ignore_public_acls set to true", [name])
}

# Deny unencrypted EBS volumes.
deny[msg] {
	volume := input.resource.aws_ebs_volume[name]
	not volume.values.encrypted
	msg := sprintf("aws_ebs_volume.%s must have encryption enabled", [name])
}

# Deny unencrypted RDS instances.
deny[msg] {
	rds := input.resource.aws_db_instance[name]
	not rds.values.storage_encrypted
	msg := sprintf("aws_db_instance.%s must have storage_encrypted set to true", [name])
}

# Deny ALB listeners that do not use HTTPS.
deny[msg] {
	listener := input.resource.aws_lb_listener[name]
	listener.values.protocol != "HTTPS"
	msg := sprintf("aws_lb_listener.%s must use HTTPS protocol, got '%s'", [name, listener.values.protocol])
}

# Deny security groups that allow SSH (port 22) from 0.0.0.0/0.
deny[msg] {
	sg := input.resource.aws_security_group[name]
	rule := sg.values.ingress[_]
	rule.from_port <= 22
	rule.to_port >= 22
	cidr := rule.cidr_blocks[_]
	cidr == "0.0.0.0/0"
	msg := sprintf("aws_security_group.%s allows SSH (port 22) from 0.0.0.0/0; restrict access to specific CIDRs", [name])
}

# Deny security groups that allow SSH (port 22) from ::/0 (IPv6).
deny[msg] {
	sg := input.resource.aws_security_group[name]
	rule := sg.values.ingress[_]
	rule.from_port <= 22
	rule.to_port >= 22
	cidr := rule.ipv6_cidr_blocks[_]
	cidr == "::/0"
	msg := sprintf("aws_security_group.%s allows SSH (port 22) from ::/0; restrict access to specific CIDRs", [name])
}
