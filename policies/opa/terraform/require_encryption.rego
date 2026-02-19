package terraform

import rego.v1

# =============================================================================
# Require encryption on all storage resources
# =============================================================================

# EBS volumes must be encrypted
deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "aws_ebs_volume"
    resource.change.after.encrypted == false
    msg := sprintf(
        "DENY: EBS volume '%s' must have encryption enabled",
        [resource.address],
    )
}

# S3 buckets must have server-side encryption
deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "aws_s3_bucket"
    not _has_encryption(resource)
    msg := sprintf(
        "DENY: S3 bucket '%s' should have server-side encryption configured",
        [resource.address],
    )
}

_has_encryption(resource) if {
    resource.change.after.server_side_encryption_configuration
}
