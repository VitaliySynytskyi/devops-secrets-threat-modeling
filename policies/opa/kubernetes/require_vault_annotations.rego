package kubernetes

import rego.v1

# =============================================================================
# Require Vault Agent injection annotations on Deployments
# Ensures all apps use the Vault sidecar pattern for secret delivery
# =============================================================================
deny contains msg if {
    input.kind == "Deployment"
    not input.spec.template.metadata.annotations["vault.hashicorp.com/agent-inject"]
    input.metadata.namespace != "vault"
    input.metadata.namespace != "monitoring"
    input.metadata.namespace != "kube-system"
    input.metadata.namespace != "pentest"
    msg := sprintf(
        "DENY: Deployment '%s' must use Vault Agent injection (missing vault.hashicorp.com/agent-inject annotation)",
        [input.metadata.name],
    )
}
