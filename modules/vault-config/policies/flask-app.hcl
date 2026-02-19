# =============================================================================
# Flask App Policy — LEAST PRIVILEGE
# Can only read its own dynamic database credentials and manage its own token
# =============================================================================

# Allow reading dynamic database credentials
path "database/creds/flask-app-role" {
  capabilities = ["read"]
}

# Allow renewing its own token (needed by Vault Agent)
path "auth/token/renew-self" {
  capabilities = ["update"]
}

# Allow looking up its own token info
path "auth/token/lookup-self" {
  capabilities = ["read"]
}

# ─── Explicit denials ────────────────────────────────────────────────────
# Deny access to database engine configuration
path "database/config/*" {
  capabilities = ["deny"]
}

# Deny access to role definitions
path "database/roles/*" {
  capabilities = ["deny"]
}

# Deny access to sys endpoints
path "sys/*" {
  capabilities = ["deny"]
}

# Deny access to other secret engines
path "secret/*" {
  capabilities = ["deny"]
}
