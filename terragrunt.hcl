# =============================================================================
# Root Terragrunt Configuration
# Diploma: "Threat models and risk analysis for secrets in DevOps processes"
# =============================================================================

locals {
  common = read_terragrunt_config(find_in_parent_folders("common.hcl", "common.hcl"))
  region = local.common.locals.region
}

# ---------------------------------------------------------------------------
# Remote State — S3 + DynamoDB locking, encryption at rest
# ---------------------------------------------------------------------------
remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = {
    bucket         = "diploma-secrets-terraform-state"
    key            = "${path_relative_to_include()}/terraform.tfstate"
    region         = local.region
    encrypt        = true
    dynamodb_table = "diploma-secrets-terraform-locks"

    s3_bucket_tags = {
      Name      = "diploma-secrets-terraform-state"
      ManagedBy = "terragrunt"
    }

    dynamodb_table_tags = {
      Name      = "diploma-secrets-terraform-locks"
      ManagedBy = "terragrunt"
    }
  }
}

# ---------------------------------------------------------------------------
# Provider Generation — shared across all child modules
# ---------------------------------------------------------------------------
generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"

  contents = <<-EOF
    terraform {
      required_version = ">= 1.9.0"

      required_providers {
        aws = {
          source  = "hashicorp/aws"
          version = "~> 5.80"
        }
        helm = {
          source  = "hashicorp/helm"
          version = "~> 2.16"
        }
        vault = {
          source  = "hashicorp/vault"
          version = "~> 4.5"
        }
        kubernetes = {
          source  = "hashicorp/kubernetes"
          version = "~> 2.34"
        }
      }
    }

    provider "aws" {
      region = "${local.region}"

      default_tags {
        tags = {
          Project     = "diploma-secrets"
          ManagedBy   = "terragrunt"
        }
      }
    }
  EOF
}

# ---------------------------------------------------------------------------
# Global inputs available to all child modules
# ---------------------------------------------------------------------------
inputs = {
  region = local.region
}
