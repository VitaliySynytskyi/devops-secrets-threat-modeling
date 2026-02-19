variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
}

variable "oidc_provider_arn" {
  description = "EKS OIDC provider ARN"
  type        = string
}

variable "vault_namespace" {
  description = "Kubernetes namespace for Vault"
  type        = string
  default     = "vault"
}

variable "vault_service_account" {
  description = "Kubernetes service account name for Vault"
  type        = string
  default     = "vault"
}

variable "kms_key_arn" {
  description = "KMS key ARN for Vault auto-unseal"
  type        = string
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}
