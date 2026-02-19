# =============================================================================
# EKS — Kubernetes cluster (depends on VPC, KMS)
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
    vpc_id          = "vpc-00000000000000000"
    private_subnets = ["subnet-000000001", "subnet-000000002", "subnet-000000003"]
  }
}

dependency "kms" {
  config_path = "../kms"

  mock_outputs = {
    key_arn = "arn:aws:kms:eu-central-1:000000000000:key/mock-key-id"
  }
}

terraform {
  source = "../../../modules/eks"
}

inputs = {
  cluster_name    = "${local.common.locals.project}-eks"
  cluster_version = "1.31"

  vpc_id     = dependency.vpc.outputs.vpc_id
  subnet_ids = dependency.vpc.outputs.private_subnets

  secrets_encryption_kms_key_arn = dependency.kms.outputs.key_arn

  cluster_endpoint_public_access = true

  node_instance_types = ["t3.medium"]
  node_min_size       = 2
  node_max_size       = 4
  node_desired_size   = 3

  tags = merge(local.common.locals.common_tags, local.env.locals.env_tags)
}
