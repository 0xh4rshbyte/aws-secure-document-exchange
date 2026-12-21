# Resource blocks assigned to iam-governance.
# Extracted from original document-expiry.tf; original retained unchanged.

resource "aws_iam_role" "document_expiry_lambda" {
  permissions_boundary = var.boundary_document_expiry_lambda_arn
  name                 = "cloudsec-document-expiry-lambda-role"
  description          = "Execution role for pending document upload cleanup"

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
    Name        = "cloudsec-document-expiry-lambda-role"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role" "document_expiry_scheduler" {
  permissions_boundary = var.boundary_document_expiry_scheduler_arn
  name                 = "cloudsec-document-expiry-scheduler-role"
  description          = "Allows EventBridge Scheduler to invoke document expiry cleanup"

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
    Name        = "cloudsec-document-expiry-scheduler-role"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role_policy" "document_expiry_lambda" {
  name = "cloudsec-document-expiry-permissions"
  role = aws_iam_role.document_expiry_lambda.id

  policy = module.shared_iam_policy_documents.document_expiry_lambda_permissions_json
}

resource "aws_iam_role_policy" "document_expiry_scheduler" {
  name   = "cloudsec-document-expiry-scheduler-invoke"
  role   = aws_iam_role.document_expiry_scheduler.id
  policy = module.shared_iam_policy_documents.document_expiry_scheduler_permissions_json
}
