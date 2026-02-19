# =============================================================================
# CI/CD Policy — Minimal access for pipeline operations
# =============================================================================

# Read-only access to CI/CD-specific KV secrets
path "secret/data/ci-cd/*" {
  capabilities = ["read", "list"]
}

path "secret/metadata/ci-cd/*" {
  capabilities = ["list"]
}

# Token self-management
path "auth/token/renew-self" {
  capabilities = ["update"]
}

path "auth/token/lookup-self" {
  capabilities = ["read"]
}

# ─── Explicit denials ────────────────────────────────────────────────────
# Cannot access database engine
path "database/*" {
  capabilities = ["deny"]
}

# Cannot access sys endpoints
path "sys/*" {
  capabilities = ["deny"]
}

# Cannot access other namespaces' secrets
path "secret/data/flask-app/*" {
  capabilities = ["deny"]
}
