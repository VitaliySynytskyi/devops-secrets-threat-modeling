# =============================================================================
# KMS — Vault auto-unseal key (no dependencies)
# =============================================================================

include "root" {
  path = find_in_parent_folders()
}

locals {
  common = read_terragrunt_config(find_in_parent_folders("common.hcl"))
  env    = read_terragrunt_config(find_in_parent_folders("env.hcl"))
}

terraform {
  source = "../../../modules/kms"
}

inputs = {
  alias_name  = "alias/vault-unseal"
  description = "KMS key for Vault HA auto-unseal"

  # Will be updated after IRSA module creates the role
  vault_role_arns = []

  tags = merge(local.common.locals.common_tags, local.env.locals.env_tags)
}
