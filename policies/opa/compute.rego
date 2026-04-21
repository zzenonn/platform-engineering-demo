package platform.compute

# Compute guardrails for AWS resources.
# Evaluates against Terraform plan JSON (resource_changes[].change.after).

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
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_instance"
	rc.change.actions[_] == "create"
	instance_type := rc.change.after.instance_type
	not approved_instance_types[instance_type]
	msg := sprintf("%s uses unapproved instance type '%s'; approved types: %v", [rc.address, instance_type, approved_instance_types])
}

# Deny EKS node groups with unapproved instance types.
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_eks_node_group"
	rc.change.actions[_] == "create"
	instance_type := rc.change.after.instance_types[_]
	not approved_instance_types[instance_type]
	msg := sprintf("%s uses unapproved instance type '%s'; approved types: %v", [rc.address, instance_type, approved_instance_types])
}

# Deny launch templates with unapproved instance types.
deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_launch_template"
	rc.change.actions[_] == "create"
	instance_type := rc.change.after.instance_type
	instance_type != null
	not approved_instance_types[instance_type]
	msg := sprintf("%s uses unapproved instance type '%s'; approved types: %v", [rc.address, instance_type, approved_instance_types])
}

# Deny resources provisioned in unapproved regions.
deny contains msg if {
	provider := input.configuration.provider_config.aws
	region := provider.expressions.region.constant_value
	not approved_regions[region]
	msg := sprintf("AWS provider uses unapproved region '%s'; approved regions: %v", [region, approved_regions])
}
