package kubernetes

import rego.v1

# =============================================================================
# Deny privileged containers — primary container escape vector
# =============================================================================
deny contains msg if {
    input.kind == "Deployment"
    container := input.spec.template.spec.containers[_]
    container.securityContext.privileged == true
    msg := sprintf(
        "DENY: Container '%s' must not run in privileged mode (container escape risk)",
        [container.name],
    )
}

deny contains msg if {
    input.kind == "Pod"
    container := input.spec.containers[_]
    container.securityContext.privileged == true
    msg := sprintf(
        "DENY: Container '%s' must not run in privileged mode (container escape risk)",
        [container.name],
    )
}

# =============================================================================
# Deny hostPID, hostNetwork, hostIPC
# =============================================================================
deny contains msg if {
    input.kind in {"Deployment", "Pod"}
    spec := _pod_spec(input)
    spec.hostPID == true
    msg := "DENY: hostPID must not be enabled (host namespace escape)"
}

deny contains msg if {
    input.kind in {"Deployment", "Pod"}
    spec := _pod_spec(input)
    spec.hostNetwork == true
    msg := "DENY: hostNetwork must not be enabled (network sniffing risk)"
}

# =============================================================================
# Deny hostPath volume mounts
# =============================================================================
deny contains msg if {
    input.kind in {"Deployment", "Pod"}
    spec := _pod_spec(input)
    volume := spec.volumes[_]
    volume.hostPath
    msg := sprintf(
        "DENY: Volume '%s' uses hostPath mount (host filesystem escape)",
        [volume.name],
    )
}

# Helper: get pod spec from Deployment or Pod
_pod_spec(resource) := resource.spec.template.spec if {
    resource.kind == "Deployment"
}

_pod_spec(resource) := resource.spec if {
    resource.kind == "Pod"
}
