output "secret_arn" {
  description = "Secrets Manager secret ARN"
  value       = aws_secretsmanager_secret.rds_creds.arn
}

output "secret_name" {
  description = "Secrets Manager secret name"
  value       = aws_secretsmanager_secret.rds_creds.name
}

output "rotation_lambda_arn" {
  description = "Lambda rotation function ARN"
  value       = aws_lambda_function.rotation.arn
}
