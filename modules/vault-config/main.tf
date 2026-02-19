# =============================================================================
# Vault Configuration Module
# Database Secrets Engine, K8s Auth, Policies, Audit
# =============================================================================

# ---------------------------------------------------------------------------
# Vault provider configuration
# ---------------------------------------------------------------------------
provider "vault" {
  address = var.vault_address

  # In production: use approle or K8s auth
  # For initial setup: VAULT_TOKEN env var or var.vault_token
  token = var.vault_token
}

# ═══════════════════════════════════════════════════════════════════════════
# 1. AUDIT BACKEND
# ═══════════════════════════════════════════════════════════════════════════
resource "vault_audit" "stdout" {
  type = "file"

  options = {
    file_path = "stdout"
    log_raw   = "false"
  }
}

# ═══════════════════════════════════════════════════════════════════════════
# 2. KUBERNETES AUTH BACKEND
# ═══════════════════════════════════════════════════════════════════════════
resource "vault_auth_backend" "kubernetes" {
  type = "kubernetes"
}

resource "vault_kubernetes_auth_backend_config" "eks" {
  backend            = vault_auth_backend.kubernetes.path
  kubernetes_host    = var.eks_cluster_endpoint
  kubernetes_ca_cert = base64decode(var.eks_ca_cert)
}

# K8s auth role for the Flask app
resource "vault_kubernetes_auth_backend_role" "flask_app" {
  backend                          = vault_auth_backend.kubernetes.path
  role_name                        = "flask-app"
  bound_service_account_names      = ["flask-app"]
  bound_service_account_namespaces = ["flask-app"]
  token_policies                   = ["flask-app"]
  token_ttl                        = 3600
  token_max_ttl                    = 86400
}

# K8s auth role for CI/CD
resource "vault_kubernetes_auth_backend_role" "ci_cd" {
  backend                          = vault_auth_backend.kubernetes.path
  role_name                        = "ci-cd"
  bound_service_account_names      = ["ci-cd-runner"]
  bound_service_account_namespaces = ["ci-cd"]
  token_policies                   = ["ci-cd"]
  token_ttl                        = 1800
  token_max_ttl                    = 3600
}

# ═══════════════════════════════════════════════════════════════════════════
# 3. DATABASE SECRETS ENGINE — Dynamic credentials for RDS PostgreSQL
# ═══════════════════════════════════════════════════════════════════════════
resource "vault_mount" "database" {
  path = "database"
  type = "database"

  description = "Dynamic database credentials engine"
}

resource "vault_database_secret_backend_connection" "rds" {
  backend       = vault_mount.database.path
  name          = "rds-postgres"
  allowed_roles = ["flask-app-role"]

  postgresql {
    connection_url = "postgresql://{{username}}:{{password}}@${var.rds_address}:5432/${var.rds_db_name}?sslmode=require"
    username       = var.rds_admin_user
    password       = var.rds_admin_password
  }
}

resource "vault_database_secret_backend_role" "flask_app" {
  backend             = vault_mount.database.path
  name                = "flask-app-role"
  db_name             = vault_database_secret_backend_connection.rds.name
  default_ttl         = var.db_credential_ttl
  max_ttl             = var.db_credential_max_ttl

  creation_statements = [
    <<-SQL
      CREATE ROLE "{{name}}" WITH LOGIN PASSWORD '{{password}}' VALID UNTIL '{{expiration}}';
      GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO "{{name}}";
      ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO "{{name}}";
    SQL
  ]

  revocation_statements = [
    <<-SQL
      REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM "{{name}}";
      DROP ROLE IF EXISTS "{{name}}";
    SQL
  ]
}

# ═══════════════════════════════════════════════════════════════════════════
# 4. VAULT POLICIES — Least privilege
# ═══════════════════════════════════════════════════════════════════════════
resource "vault_policy" "flask_app" {
  name   = "flask-app"
  policy = file("${path.module}/policies/flask-app.hcl")
}

resource "vault_policy" "admin" {
  name   = "admin"
  policy = file("${path.module}/policies/admin.hcl")
}

resource "vault_policy" "ci_cd" {
  name   = "ci-cd"
  policy = file("${path.module}/policies/ci-cd.hcl")
}
