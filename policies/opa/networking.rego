package platform.networking

# Networking guardrails for AWS resources.
# Evaluates against Terraform plan JSON (resource_changes[].change.after).

# Deny VPCs without DNS support enabled.
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_vpc"
	rc.change.actions[_] == "create"
	not rc.change.after.enable_dns_support
	msg := sprintf("%s must have enable_dns_support set to true", [rc.address])
}

# Deny VPCs without DNS hostnames enabled.
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_vpc"
	rc.change.actions[_] == "create"
	not rc.change.after.enable_dns_hostnames
	msg := sprintf("%s must have enable_dns_hostnames set to true", [rc.address])
}

# Deny VPCs with overly broad CIDR blocks (larger than /16).
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_vpc"
	rc.change.actions[_] == "create"
	cidr := rc.change.after.cidr_block
	prefix_len := to_number(split(cidr, "/")[1])
	prefix_len < 16
	msg := sprintf("%s has CIDR block '%s' which is larger than /16", [rc.address, cidr])
}
