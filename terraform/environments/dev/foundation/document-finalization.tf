# Resource blocks assigned to foundation.
# Extracted from original document-finalization.tf; original retained unchanged.

resource "aws_cloudwatch_log_group" "document_finalization" {
  name              = "/aws/lambda/cloudsec-document-finalization"
  kms_key_id        = aws_kms_key.application_logs.arn
  retention_in_days = 365

  tags = {
    Name        = "cloudsec-document-finalization"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Finalize completed document cleanup records"
  }
}

resource "aws_sqs_queue" "document_finalization_lambda_failures" {
  name                      = "cloudsec-document-finalization-lambda-failures"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true

  tags = {
    Name        = "cloudsec-document-finalization-lambda-failures"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_sqs_queue" "document_finalization_scheduler_dlq" {
  name                      = "cloudsec-document-finalization-scheduler-dlq"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true

  tags = {
    Name        = "cloudsec-document-finalization-scheduler-dlq"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
