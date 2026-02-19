variable "project" {
  description = "Project name prefix"
  type        = string
  default     = "diploma-secrets"
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-central-1"
}

variable "db_username" {
  description = "Database username to manage via Secrets Manager"
  type        = string
}

variable "db_initial_password" {
  description = "Initial database password"
  type        = string
  sensitive   = true
}

variable "rds_address" {
  description = "RDS instance address"
  type        = string
}

variable "db_name" {
  description = "Database name"
  type        = string
  default     = "appdb"
}

variable "rotation_days" {
  description = "Rotation interval in days"
  type        = number
  default     = 1
}

variable "vpc_id" {
  description = "VPC ID for Lambda"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for Lambda"
  type        = list(string)
}

variable "database_subnet_cidrs" {
  description = "Database subnet CIDRs for Lambda security group"
  type        = list(string)
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}
