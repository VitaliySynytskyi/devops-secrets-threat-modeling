# =============================================================================
# Vault Configuration — policies, auth, DB engine (depends on Vault HA, RDS, EKS)
# =============================================================================

include "root" {
  path = find_in_parent_folders()
}

locals {
  common = read_terragrunt_config(find_in_parent_folders("common.hcl"))
  env    = read_terragrunt_config(find_in_parent_folders("env.hcl"))
}

dependency "vault_ha" {
  config_path = "../vault-ha"

  mock_outputs = {
    vault_address = "https://vault.vault.svc.cluster.local:8200"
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

dependency "eks" {
  config_path = "../eks"

  mock_outputs = {
    cluster_endpoint       = "https://mock-eks-endpoint.eks.amazonaws.com"
    cluster_ca_certificate = "bW9jay1jYS1jZXJ0"
  }
}

terraform {
  source = "../../../modules/vault-config"
}

inputs = {
  vault_address = dependency.vault_ha.outputs.vault_address
  vault_token   = "" # Set via VAULT_TOKEN env var at apply time

  eks_cluster_endpoint = dependency.eks.outputs.cluster_endpoint
  eks_ca_cert          = dependency.eks.outputs.cluster_ca_certificate

  rds_address        = dependency.rds.outputs.address
  rds_db_name        = dependency.rds.outputs.db_name
  rds_admin_user     = "" # Set via TF_VAR_rds_admin_user env var
  rds_admin_password = "" # Set via TF_VAR_rds_admin_password env var

  db_credential_ttl     = 3600  # 1 hour
  db_credential_max_ttl = 86400 # 24 hours

  tags = merge(local.common.locals.common_tags, local.env.locals.env_tags)
}
