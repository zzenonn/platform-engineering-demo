package platform.compute

# Compute guardrails for AWS resources.
# - EC2 instances restricted to approved instance types
# - EKS node groups restricted to approved instance types
# - Resources must be in approved regions

approved_instance_types := {
	"t3.micro",
	"t3.small",
	"t3.medium",
	"t3.large",
	"t3.xlarge",
	"m5.large",
	"m5.xlarge",
	"c5.large",
	"c5.xlarge",
}

approved_regions := {
	"us-east-1",
	"us-west-2",
	"eu-west-1",
}

# Deny EC2 instances with unapproved instance types.
deny[msg] {
	instance := input.resource.aws_instance[name]
	instance_type := instance.values.instance_type
	not approved_instance_types[instance_type]
	msg := sprintf("aws_instance.%s uses unapproved instance type '%s'; approved types: %v", [name, instance_type, approved_instance_types])
}

# Deny EKS node groups with unapproved instance types.
deny[msg] {
	node_group := input.resource.aws_eks_node_group[name]
	instance_type := node_group.values.instance_types[_]
	not approved_instance_types[instance_type]
	msg := sprintf("aws_eks_node_group.%s uses unapproved instance type '%s'; approved types: %v", [name, instance_type, approved_instance_types])
}

# Deny launch templates with unapproved instance types.
deny[msg] {
	template := input.resource.aws_launch_template[name]
	instance_type := template.values.instance_type
	not approved_instance_types[instance_type]
	msg := sprintf("aws_launch_template.%s uses unapproved instance type '%s'; approved types: %v", [name, instance_type, approved_instance_types])
}

# Deny resources provisioned in unapproved regions.
deny[msg] {
	provider := input.configuration.provider_config.aws
	region := provider.expressions.region.constant_value
	not approved_regions[region]
	msg := sprintf("AWS provider uses unapproved region '%s'; approved regions: %v", [region, approved_regions])
}
