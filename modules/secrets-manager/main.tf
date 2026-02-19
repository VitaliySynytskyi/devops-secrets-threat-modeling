# =============================================================================
# AWS Secrets Manager Module — RDS credential rotation via Lambda
# Used for comparison with Vault dynamic secrets in the diploma analysis
# =============================================================================

# ---------------------------------------------------------------------------
# Secrets Manager Secret
# ---------------------------------------------------------------------------
resource "aws_secretsmanager_secret" "rds_creds" {
  name                    = "${var.project}-rds-flask-app"
  description             = "RDS PostgreSQL credentials for Flask app (SM-managed rotation)"
  recovery_window_in_days = 0 # dev: immediate deletion

  tags = var.tags
}

resource "aws_secretsmanager_secret_version" "rds_creds" {
  secret_id = aws_secretsmanager_secret.rds_creds.id

  secret_string = jsonencode({
    username = var.db_username
    password = var.db_initial_password
    engine   = "postgres"
    host     = var.rds_address
    port     = 5432
    dbname   = var.db_name
  })

  lifecycle {
    ignore_changes = [secret_string]
  }
}

# ---------------------------------------------------------------------------
# Lambda Rotation Function
# ---------------------------------------------------------------------------
data "archive_file" "rotation_lambda" {
  type        = "zip"
  source_dir  = "${path.module}/lambda"
  output_path = "${path.module}/lambda/rotation.zip"
}

resource "aws_lambda_function" "rotation" {
  function_name = "${var.project}-rds-rotation"
  description   = "Rotates RDS PostgreSQL credentials stored in Secrets Manager"
  runtime       = "python3.12"
  handler       = "rotation.lambda_handler"
  timeout       = 30
  memory_size   = 128

  filename         = data.archive_file.rotation_lambda.output_path
  source_code_hash = data.archive_file.rotation_lambda.output_base64sha256

  role = aws_iam_role.rotation_lambda.arn

  environment {
    variables = {
      SECRETS_MANAGER_ENDPOINT = "https://secretsmanager.${var.region}.amazonaws.com"
    }
  }

  vpc_config {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [aws_security_group.lambda.id]
  }

  tags = var.tags
}

# ---------------------------------------------------------------------------
# Lambda permissions for Secrets Manager
# ---------------------------------------------------------------------------
resource "aws_lambda_permission" "secrets_manager" {
  statement_id  = "AllowSecretsManagerInvocation"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.rotation.function_name
  principal     = "secretsmanager.amazonaws.com"
}

# ---------------------------------------------------------------------------
# Rotation schedule
# ---------------------------------------------------------------------------
resource "aws_secretsmanager_secret_rotation" "rds_rotation" {
  secret_id           = aws_secretsmanager_secret.rds_creds.id
  rotation_lambda_arn = aws_lambda_function.rotation.arn

  rotation_rules {
    automatically_after_days = var.rotation_days
  }

  depends_on = [aws_lambda_permission.secrets_manager]
}

# ---------------------------------------------------------------------------
# IAM Role & Policy for Lambda
# ---------------------------------------------------------------------------
resource "aws_iam_role" "rotation_lambda" {
  name = "${var.project}-rds-rotation-lambda"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "rotation_lambda" {
  name = "rotation-policy"
  role = aws_iam_role.rotation_lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "SecretsManagerAccess"
        Effect = "Allow"
        Action = [
          "secretsmanager:DescribeSecret",
          "secretsmanager:GetSecretValue",
          "secretsmanager:PutSecretValue",
          "secretsmanager:UpdateSecretVersionStage",
        ]
        Resource = aws_secretsmanager_secret.rds_creds.arn
      },
      {
        Sid    = "GetRandomPassword"
        Effect = "Allow"
        Action = ["secretsmanager:GetRandomPassword"]
        Resource = "*"
      },
      {
        Sid    = "CloudWatchLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
        ]
        Resource = "arn:aws:logs:*:*:*"
      },
      {
        Sid    = "VPCAccess"
        Effect = "Allow"
        Action = [
          "ec2:CreateNetworkInterface",
          "ec2:DescribeNetworkInterfaces",
          "ec2:DeleteNetworkInterface",
        ]
        Resource = "*"
      }
    ]
  })
}

# ---------------------------------------------------------------------------
# Security Group for Lambda (RDS access)
# ---------------------------------------------------------------------------
resource "aws_security_group" "lambda" {
  name_prefix = "${var.project}-rotation-lambda-"
  description = "Lambda rotation function — access to RDS"
  vpc_id      = var.vpc_id

  egress {
    description = "PostgreSQL to RDS"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = var.database_subnet_cidrs
  }

  egress {
    description = "HTTPS to Secrets Manager endpoint"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, {
    Name = "${var.project}-rotation-lambda-sg"
  })

  lifecycle {
    create_before_destroy = true
  }
}
