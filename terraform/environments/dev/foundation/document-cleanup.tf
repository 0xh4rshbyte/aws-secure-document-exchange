# Resource blocks assigned to foundation.
# Extracted from original document-cleanup.tf; original retained unchanged.

resource "aws_cloudwatch_log_group" "document_cleanup" {
  name              = "/aws/lambda/cloudsec-document-cleanup"
  kms_key_id        = aws_kms_key.application_logs.arn
  retention_in_days = 365

  tags = {
    Name        = "cloudsec-document-cleanup"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Delete expired S3 document versions"
  }
}

resource "aws_sqs_queue" "document_cleanup_lambda_failures" {
  name                      = "cloudsec-document-cleanup-lambda-failures"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true

  tags = {
    Name        = "cloudsec-document-cleanup-lambda-failures"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_sqs_queue" "document_cleanup_scheduler_dlq" {
  name                      = "cloudsec-document-cleanup-scheduler-dlq"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true

  tags = {
    Name        = "cloudsec-document-cleanup-scheduler-dlq"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
