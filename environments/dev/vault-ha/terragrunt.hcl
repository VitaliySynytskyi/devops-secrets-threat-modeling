# =============================================================================
# Vault HA — Helm deployment (depends on EKS, KMS, IRSA)
# =============================================================================

include "root" {
  path = find_in_parent_folders()
}

locals {
  common = read_terragrunt_config(find_in_parent_folders("common.hcl"))
  env    = read_terragrunt_config(find_in_parent_folders("env.hcl"))
}

dependency "eks" {
  config_path = "../eks"

  mock_outputs = {
    cluster_name = "mock-eks-cluster"
  }
}

dependency "kms" {
  config_path = "../kms"

  mock_outputs = {
    key_id = "mock-kms-key-id"
  }
}

dependency "irsa" {
  config_path = "../irsa"

  mock_outputs = {
    vault_role_arn = "arn:aws:iam::000000000000:role/mock-vault-role"
  }
}

terraform {
  source = "../../../modules/vault-ha"
}

inputs = {
  eks_cluster_name    = dependency.eks.outputs.cluster_name
  kms_key_id          = dependency.kms.outputs.key_id
  vault_irsa_role_arn = dependency.irsa.outputs.vault_role_arn

  region             = local.common.locals.region
  helm_chart_version = "0.28.1"
  vault_image_tag    = "1.17.6"
  replicas           = 3
  storage_class      = "gp3"
  storage_size       = "10Gi"

  tags = merge(local.common.locals.common_tags, local.env.locals.env_tags)
}
