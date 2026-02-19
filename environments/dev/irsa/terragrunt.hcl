# =============================================================================
# IRSA — IAM Roles for Service Accounts (depends on EKS, KMS)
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
    cluster_name     = "mock-eks-cluster"
    oidc_provider_arn = "arn:aws:iam::000000000000:oidc-provider/mock"
  }
}

dependency "kms" {
  config_path = "../kms"

  mock_outputs = {
    key_arn = "arn:aws:kms:eu-central-1:000000000000:key/mock-key-id"
  }
}

terraform {
  source = "../../../modules/irsa"
}

inputs = {
  cluster_name          = dependency.eks.outputs.cluster_name
  oidc_provider_arn     = dependency.eks.outputs.oidc_provider_arn
  kms_key_arn           = dependency.kms.outputs.key_arn
  vault_namespace       = "vault"
  vault_service_account = "vault"

  tags = merge(local.common.locals.common_tags, local.env.locals.env_tags)
}
