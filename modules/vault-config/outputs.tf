output "database_mount_path" {
  description = "Vault database secrets engine mount path"
  value       = vault_mount.database.path
}

output "flask_app_role_name" {
  description = "Vault database role for Flask app"
  value       = vault_database_secret_backend_role.flask_app.name
}

output "kubernetes_auth_path" {
  description = "Vault Kubernetes auth backend path"
  value       = vault_auth_backend.kubernetes.path
}
