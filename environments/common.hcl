# =============================================================================
# Common Variables — shared across all environments
# =============================================================================

locals {
  project    = "diploma-secrets"
  region     = "eu-central-1"

  common_tags = {
    Project     = "diploma-secrets"
    ManagedBy   = "terragrunt"
    Repository  = "diploma"
  }
}
