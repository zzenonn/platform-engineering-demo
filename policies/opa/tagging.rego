package platform.tagging

# Enforce mandatory tagging on all AWS resources.
# Required tags: cost-center, environment, owner, managed-by
# Environment must be one of: dev, staging, prod
# managed-by must be "platform-engineering"

required_tags := {"cost-center", "environment", "owner", "managed-by"}

allowed_environments := {"dev", "staging", "prod"}

# Deny resources missing any required tag.
deny[msg] {
	resource := input.resource[resource_type][name]
	tags := object.get(resource.values, "tags", {})
	missing := required_tags - {key | tags[key]}
	count(missing) > 0
	msg := sprintf("%s.%s is missing required tags: %v", [resource_type, name, missing])
}

# Deny resources where "environment" tag has an invalid value.
deny[msg] {
	resource := input.resource[resource_type][name]
	tags := object.get(resource.values, "tags", {})
	tags.environment
	not allowed_environments[tags.environment]
	msg := sprintf("%s.%s has invalid environment tag '%s'; must be one of %v", [resource_type, name, tags.environment, allowed_environments])
}

# Deny resources where "managed-by" tag is not "platform-engineering".
deny[msg] {
	resource := input.resource[resource_type][name]
	tags := object.get(resource.values, "tags", {})
	tags["managed-by"]
	tags["managed-by"] != "platform-engineering"
	msg := sprintf("%s.%s has invalid managed-by tag '%s'; must be 'platform-engineering'", [resource_type, name, tags["managed-by"]])
}
