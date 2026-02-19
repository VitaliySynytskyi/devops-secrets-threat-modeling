package terraform

import rego.v1

# =============================================================================
# Deny IAM policies with wildcard actions
# =============================================================================
deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "aws_iam_policy"
    policy := json.unmarshal(resource.change.after.policy)
    statement := policy.Statement[_]
    action := statement.Action[_]
    action == "*"
    msg := sprintf(
        "DENY: IAM policy '%s' must not use wildcard (*) actions — violates least privilege",
        [resource.address],
    )
}

# Deny IAM policies with wildcard resources and broad actions
deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "aws_iam_policy"
    policy := json.unmarshal(resource.change.after.policy)
    statement := policy.Statement[_]
    statement.Effect == "Allow"
    resource_val := statement.Resource[_]
    resource_val == "*"
    action := statement.Action[_]
    action == "*"
    msg := sprintf(
        "DENY: IAM policy '%s' grants * actions on * resources — extremely dangerous",
        [resource.address],
    )
}
