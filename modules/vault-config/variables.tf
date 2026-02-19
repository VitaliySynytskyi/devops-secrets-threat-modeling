variable "vault_address" {
  description = "Vault cluster address"
  type        = string
}

variable "vault_token" {
  description = "Vault root/admin token for initial configuration"
  type        = string
  sensitive   = true
}

variable "eks_cluster_endpoint" {
  description = "EKS cluster API endpoint"
  type        = string
}

variable "eks_ca_cert" {
  description = "EKS cluster CA certificate (base64 encoded)"
  type        = string
}

variable "rds_address" {
  description = "RDS instance address (host only, no port)"
  type        = string
}

variable "rds_db_name" {
  description = "RDS database name"
  type        = string
  default     = "appdb"
}

variable "rds_admin_user" {
  description = "RDS admin username (for Vault to create dynamic roles)"
  type        = string
  sensitive   = true
}

variable "rds_admin_password" {
  description = "RDS admin password"
  type        = string
  sensitive   = true
}

variable "db_credential_ttl" {
  description = "Default TTL for dynamic DB credentials (seconds)"
  type        = number
  default     = 3600 # 1 hour
}

variable "db_credential_max_ttl" {
  description = "Max TTL for dynamic DB credentials (seconds)"
  type        = number
  default     = 86400 # 24 hours
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}
