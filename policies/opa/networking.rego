package platform.networking

# Networking guardrails for AWS resources.
# - VPCs must have DNS support enabled
# - Subnets must have proper tagging
# - NAT gateways required for private subnets with internet access

required_subnet_tags := {"Name", "environment", "visibility"}

# Deny VPCs without DNS support enabled.
deny[msg] {
	vpc := input.resource.aws_vpc[name]
	not vpc.values.enable_dns_support
	msg := sprintf("aws_vpc.%s must have enable_dns_support set to true", [name])
}

# Deny VPCs without DNS hostnames enabled.
deny[msg] {
	vpc := input.resource.aws_vpc[name]
	not vpc.values.enable_dns_hostnames
	msg := sprintf("aws_vpc.%s must have enable_dns_hostnames set to true for proper DNS resolution", [name])
}

# Deny subnets missing required tags.
deny[msg] {
	subnet := input.resource.aws_subnet[name]
	tags := object.get(subnet.values, "tags", {})
	missing := required_subnet_tags - {key | tags[key]}
	count(missing) > 0
	msg := sprintf("aws_subnet.%s is missing required tags: %v", [name, missing])
}

# Deny subnets tagged as private that have a route to an internet gateway
# without a corresponding NAT gateway.
# This checks that private route tables use NAT gateways, not IGWs directly.
deny[msg] {
	route := input.resource.aws_route[name]
	route.values.destination_cidr_block == "0.0.0.0/0"
	route.values.gateway_id
	not route.values.nat_gateway_id
	# Check if the route table is associated with a private subnet
	assoc := input.resource.aws_route_table_association[assoc_name]
	assoc.values.route_table_id == route.values.route_table_id
	subnet := input.resource.aws_subnet[subnet_name]
	assoc.values.subnet_id == subnet.values.id
	tags := object.get(subnet.values, "tags", {})
	tags.visibility == "private"
	msg := sprintf("aws_route.%s routes private subnet traffic to an internet gateway; private subnets must use a NAT gateway for outbound internet access", [name])
}

# Deny VPCs with overly broad CIDR blocks (larger than /16).
deny[msg] {
	vpc := input.resource.aws_vpc[name]
	cidr := vpc.values.cidr_block
	prefix_len := to_number(split(cidr, "/")[1])
	prefix_len < 16
	msg := sprintf("aws_vpc.%s has CIDR block '%s' which is larger than /16; use a more specific range", [name, cidr])
}
