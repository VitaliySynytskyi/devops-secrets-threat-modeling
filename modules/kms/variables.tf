variable "alias_name" {
  description = "KMS key alias"
  type        = string
  default     = "alias/vault-unseal"
}

variable "description" {
  description = "KMS key description"
  type        = string
  default     = "Vault auto-unseal key"
}

variable "vault_role_arns" {
  description = "IAM role ARNs allowed to use this key for Vault unseal"
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}
