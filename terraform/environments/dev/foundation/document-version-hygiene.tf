# Resource blocks assigned to foundation.
# Extracted from original document-version-hygiene.tf; original retained unchanged.

resource "aws_cloudwatch_log_group" "document_version_hygiene" {
  name              = "/aws/lambda/cloudsec-document-version-hygiene"
  kms_key_id        = aws_kms_key.application_logs.arn
  retention_in_days = 365

  tags = {
    Name        = "cloudsec-document-version-hygiene"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Remove unaccepted uploaded document versions"
  }
}

resource "aws_sqs_queue" "document_version_hygiene_lambda_failures" {
  name                      = "cloudsec-document-version-hygiene-lambda-failures"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true

  tags = {
    Name        = "cloudsec-document-version-hygiene-lambda-failures"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_sqs_queue" "document_version_hygiene_scheduler_dlq" {
  name                      = "cloudsec-document-version-hygiene-scheduler-dlq"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true

  tags = {
    Name        = "cloudsec-document-version-hygiene-scheduler-dlq"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
