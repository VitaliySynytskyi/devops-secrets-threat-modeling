# =============================================================================
# KMS Module — Vault auto-unseal key
# =============================================================================

resource "aws_kms_key" "vault_unseal" {
  description             = var.description
  deletion_window_in_days = 7
  enable_key_rotation     = true
  multi_region            = false

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "RootAccountFullAccess"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "VaultUnseal"
        Effect = "Allow"
        Principal = {
          AWS = var.vault_role_arns
        }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:DescribeKey",
        ]
        Resource = "*"
      }
    ]
  })

  tags = merge(var.tags, {
    Name = var.alias_name
  })
}

resource "aws_kms_alias" "vault_unseal" {
  name          = var.alias_name
  target_key_id = aws_kms_key.vault_unseal.key_id
}

data "aws_caller_identity" "current" {}
