output "vault_role_arn" {
  description = "IAM role ARN for Vault service account (IRSA)"
  value       = module.vault_irsa.iam_role_arn
}

output "vault_role_name" {
  description = "IAM role name for Vault service account"
  value       = module.vault_irsa.iam_role_name
}
