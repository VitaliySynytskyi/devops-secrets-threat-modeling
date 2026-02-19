package terraform

import rego.v1

# =============================================================================
# Deny publicly accessible RDS instances
# =============================================================================
deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "aws_db_instance"
    resource.change.after.publicly_accessible == true
    msg := sprintf(
        "DENY: RDS instance '%s' must not be publicly accessible (publicly_accessible = true)",
        [resource.address],
    )
}

# =============================================================================
# Require storage encryption on RDS instances
# =============================================================================
deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "aws_db_instance"
    resource.change.after.storage_encrypted == false
    msg := sprintf(
        "DENY: RDS instance '%s' must have storage encryption enabled",
        [resource.address],
    )
}
