output "vault_namespace" {
  description = "Vault Kubernetes namespace"
  value       = kubernetes_namespace.vault.metadata[0].name
}

output "vault_address" {
  description = "Vault internal address"
  value       = "https://vault.${kubernetes_namespace.vault.metadata[0].name}.svc.cluster.local:8200"
}

output "vault_helm_release_name" {
  description = "Vault Helm release name"
  value       = helm_release.vault.name
}
