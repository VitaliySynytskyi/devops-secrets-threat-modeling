output "key_id" {
  description = "KMS key ID"
  value       = aws_kms_key.vault_unseal.key_id
}

output "key_arn" {
  description = "KMS key ARN"
  value       = aws_kms_key.vault_unseal.arn
}

output "alias_name" {
  description = "KMS key alias"
  value       = aws_kms_alias.vault_unseal.name
}
