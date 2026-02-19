# =============================================================================
# RDS Module — PostgreSQL database for dynamic secrets demonstration
# Uses terraform-aws-modules/rds/aws
# =============================================================================

module "rds" {
  source  = "terraform-aws-modules/rds/aws"
  version = "~> 6.10"

  identifier = var.identifier

  engine               = "postgres"
  engine_version       = var.engine_version
  family               = "postgres16"
  major_engine_version = "16"
  instance_class       = var.instance_class
  allocated_storage    = var.allocated_storage

  db_name  = var.db_name
  username = var.username
  port     = 5432

  # Security
  publicly_accessible    = false
  storage_encrypted      = true
  deletion_protection    = var.deletion_protection
  skip_final_snapshot    = true
  copy_tags_to_snapshot  = true

  # Network
  db_subnet_group_name   = var.db_subnet_group_name
  vpc_security_group_ids = var.vpc_security_group_ids
  multi_az               = false # dev environment

  # Monitoring
  monitoring_interval                   = 60
  monitoring_role_name                  = "${var.identifier}-rds-monitoring"
  create_monitoring_role                = true
  enabled_cloudwatch_logs_exports       = ["postgresql", "upgrade"]
  performance_insights_enabled          = true
  performance_insights_retention_period = 7

  # Parameter group
  parameters = [
    {
      name  = "log_connections"
      value = "1"
    },
    {
      name  = "log_disconnections"
      value = "1"
    },
    {
      name  = "log_statement"
      value = "ddl"
    }
  ]

  tags = var.tags
}
