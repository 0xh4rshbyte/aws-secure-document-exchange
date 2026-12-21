# Resource blocks assigned to iam-governance.
# Extracted from original jwks-sync.tf; original retained unchanged.

resource "aws_iam_role" "jwks_scheduler" {
  permissions_boundary = var.boundary_jwks_scheduler_arn
  name                 = "cloudsec-jwks-scheduler-role"
  description          = "Allows EventBridge Scheduler to invoke the JWKS Lambda"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "scheduler.amazonaws.com"
        }

        Action = "sts:AssumeRole"

        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }

          ArnEquals = {
            "aws:SourceArn" = "arn:${data.aws_partition.current.partition}:scheduler:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:schedule-group/default"
          }
        }
      }
    ]
  })

  tags = {
    Name        = "cloudsec-jwks-scheduler-role"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role" "jwks_sync_lambda" {
  permissions_boundary = var.boundary_jwks_sync_lambda_arn
  name                 = "cloudsec-jwks-sync-lambda-role"
  description          = "Execution role for scheduled Cognito JWKS synchronization"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "lambda.amazonaws.com"
        }

        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name        = "cloudsec-jwks-sync-lambda-role"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role_policy" "jwks_scheduler" {
  name   = "cloudsec-jwks-scheduler-invoke"
  role   = aws_iam_role.jwks_scheduler.id
  policy = module.shared_iam_policy_documents.jwks_scheduler_permissions_json
}

resource "aws_iam_role_policy" "jwks_sync_lambda" {
  name   = "cloudsec-jwks-sync-permissions"
  role   = aws_iam_role.jwks_sync_lambda.id
  policy = module.shared_iam_policy_documents.jwks_sync_lambda_permissions_json
}
