# =============================================================================
# Secrets Manager — RDS credential rotation via Lambda (depends on VPC, RDS)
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
    vpc_id                      = "vpc-00000000000000000"
    private_subnets             = ["subnet-000000001", "subnet-000000002", "subnet-000000003"]
    private_subnets_cidr_blocks = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  }
}

dependency "rds" {
  config_path = "../rds"

  mock_outputs = {
    address         = "mock-rds-endpoint.rds.amazonaws.com"
    db_name         = "appdb"
    master_username = "vaultadmin"
  }
}

terraform {
  source = "../../../modules/secrets-manager"
}

inputs = {
  project             = local.common.locals.project
  region              = local.common.locals.region
  db_username         = "sm_flask_user"
  db_initial_password = "" # Set via TF_VAR_db_initial_password env var
  rds_address         = dependency.rds.outputs.address
  db_name             = dependency.rds.outputs.db_name
  rotation_days       = 1

  vpc_id                = dependency.vpc.outputs.vpc_id
  private_subnet_ids    = dependency.vpc.outputs.private_subnets
  database_subnet_cidrs = ["10.0.201.0/24", "10.0.202.0/24", "10.0.203.0/24"]

  tags = merge(local.common.locals.common_tags, local.env.locals.env_tags)
}
