package platform.tagging

# Enforce mandatory tagging on all AWS resources.
# Evaluates against Terraform plan JSON (resource_changes[].change.after.tags_all).
# Required tags: cost-center, environment, owner, managed-by
# Environment must be one of: dev, staging, prod
# managed-by must be "platform-engineering"

required_tags := {"cost-center", "environment", "owner", "managed-by"}

allowed_environments := {"dev", "staging", "prod"}

# Deny taggable resources missing any required tag.
# Only checks resources where tags_all is present in the plan (i.e., resource supports tags).
deny contains msg if {
	rc := input.resource_changes[_]
	rc.change.actions[_] == "create"
	rc.change.after.tags_all
	tags := rc.change.after.tags_all
	missing := required_tags - {key | tags[key]}
	count(missing) > 0
	msg := sprintf("%s is missing required tags: %v", [rc.address, missing])
}

# Deny resources where "environment" tag has an invalid value.
deny contains msg if {
	rc := input.resource_changes[_]
	rc.change.actions[_] == "create"
	rc.change.after.tags_all
	tags := rc.change.after.tags_all
	tags.environment
	not allowed_environments[tags.environment]
	msg := sprintf("%s has invalid environment tag '%s'; must be one of %v", [rc.address, tags.environment, allowed_environments])
}

# Deny resources where "managed-by" tag is not "platform-engineering".
deny contains msg if {
	rc := input.resource_changes[_]
	rc.change.actions[_] == "create"
	rc.change.after.tags_all
	tags := rc.change.after.tags_all
	tags["managed-by"]
	tags["managed-by"] != "platform-engineering"
	msg := sprintf("%s has invalid managed-by tag '%s'; must be 'platform-engineering'", [rc.address, tags["managed-by"]])
}
