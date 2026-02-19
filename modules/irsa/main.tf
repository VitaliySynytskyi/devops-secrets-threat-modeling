# =============================================================================
# IRSA Module — IAM Roles for Service Accounts
# Provides Vault pods with KMS access for auto-unseal via IRSA
# =============================================================================

module "vault_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.47"

  role_name = "${var.cluster_name}-vault-kms-unseal"

  oidc_providers = {
    main = {
      provider_arn               = var.oidc_provider_arn
      namespace_service_accounts = ["${var.vault_namespace}:${var.vault_service_account}"]
    }
  }

  role_policy_arns = {
    vault_kms = aws_iam_policy.vault_kms.arn
  }

  tags = var.tags
}

# ---------------------------------------------------------------------------
# Policy: Vault can use KMS for auto-unseal
# ---------------------------------------------------------------------------
resource "aws_iam_policy" "vault_kms" {
  name        = "${var.cluster_name}-vault-kms-unseal"
  description = "Allow Vault to use KMS key for auto-unseal"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "VaultKMSUnseal"
        Effect = "Allow"
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:DescribeKey",
        ]
        Resource = [var.kms_key_arn]
      }
    ]
  })

  tags = var.tags
}
