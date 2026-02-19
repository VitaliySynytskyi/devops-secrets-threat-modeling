package kubernetes

import rego.v1

# =============================================================================
# Deny password/secret values in environment variables
# Secrets must come from Vault Agent sidecar (file), not env vars
# =============================================================================
deny contains msg if {
    input.kind == "Deployment"
    container := input.spec.template.spec.containers[_]
    env := container.env[_]
    _is_sensitive_env_name(env.name)
    env.value != null
    msg := sprintf(
        "DENY: Container '%s' has sensitive env var '%s' with inline value — use Vault Agent sidecar instead",
        [container.name, env.name],
    )
}

deny contains msg if {
    input.kind == "Pod"
    container := input.spec.containers[_]
    env := container.env[_]
    _is_sensitive_env_name(env.name)
    env.value != null
    msg := sprintf(
        "DENY: Container '%s' has sensitive env var '%s' with inline value — use Vault Agent sidecar instead",
        [container.name, env.name],
    )
}

_is_sensitive_env_name(name) if {
    sensitive_patterns := ["PASSWORD", "SECRET", "DB_PASS", "CREDENTIAL", "API_KEY", "TOKEN"]
    some pattern in sensitive_patterns
    contains(upper(name), pattern)
}
