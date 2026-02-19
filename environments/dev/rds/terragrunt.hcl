# =============================================================================
# RDS — PostgreSQL database (depends on VPC)
# =============================================================================

include "root" {
  path = find_in_parent_folders()
}

locals {
  common = read_terragrunt_config(find_in_parent_folders("common.hcl"))
  env    = read_terragrunt_config(find_in_parent_folders("env.hcl"))
}

dependency "vpc" {
  config_path = "../vpc"

  mock_outputs = {
    vpc_id                     = "vpc-00000000000000000"
    database_subnet_group_name = "mock-db-subnet-group"
    database_security_group_id = "sg-00000000000000000"
  }
}

terraform {
  source = "../../../modules/rds"
}

inputs = {
  identifier        = "${local.common.locals.project}-postgres"
  engine_version    = "16.4"
  instance_class    = "db.t3.micro"
  allocated_storage = 20
  db_name           = "appdb"
  username          = "vaultadmin"

  db_subnet_group_name   = dependency.vpc.outputs.database_subnet_group_name
  vpc_security_group_ids = [dependency.vpc.outputs.database_security_group_id]

  deletion_protection = false

  tags = merge(local.common.locals.common_tags, local.env.locals.env_tags)
}
