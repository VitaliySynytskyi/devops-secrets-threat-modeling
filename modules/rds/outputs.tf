output "endpoint" {
  description = "RDS instance endpoint (host:port)"
  value       = module.rds.db_instance_endpoint
}

output "address" {
  description = "RDS instance address (host only)"
  value       = module.rds.db_instance_address
}

output "port" {
  description = "RDS instance port"
  value       = module.rds.db_instance_port
}

output "db_name" {
  description = "Database name"
  value       = module.rds.db_instance_name
}

output "master_username" {
  description = "Master username"
  value       = module.rds.db_instance_username
  sensitive   = true
}

output "master_password" {
  description = "Master password (auto-generated)"
  value       = module.rds.db_instance_master_user_secret_arn
  sensitive   = true
}

output "db_instance_arn" {
  description = "RDS instance ARN"
  value       = module.rds.db_instance_arn
}
