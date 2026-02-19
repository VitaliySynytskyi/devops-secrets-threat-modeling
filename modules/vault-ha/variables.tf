variable "eks_cluster_name" {
  description = "EKS cluster name"
  type        = string
}

variable "vault_namespace" {
  description = "Kubernetes namespace for Vault"
  type        = string
  default     = "vault"
}

variable "helm_chart_version" {
  description = "Vault Helm chart version"
  type        = string
  default     = "0.28.1"
}

variable "vault_image_tag" {
  description = "Vault Docker image tag"
  type        = string
  default     = "1.17.6"
}

variable "replicas" {
  description = "Number of Vault HA replicas"
  type        = number
  default     = 3
}

variable "kms_key_id" {
  description = "AWS KMS key ID for auto-unseal"
  type        = string
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-central-1"
}

variable "vault_irsa_role_arn" {
  description = "IAM role ARN for Vault IRSA (KMS access)"
  type        = string
}

variable "storage_class" {
  description = "Kubernetes storage class for Vault data"
  type        = string
  default     = "gp3"
}

variable "storage_size" {
  description = "Vault data volume size"
  type        = string
  default     = "10Gi"
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}
