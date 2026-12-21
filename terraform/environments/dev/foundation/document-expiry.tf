# Resource blocks assigned to foundation.
# Extracted from original document-expiry.tf; original retained unchanged.

resource "aws_cloudwatch_log_group" "document_expiry" {
  name              = "/aws/lambda/cloudsec-document-expiry"
  kms_key_id        = aws_kms_key.application_logs.arn
  retention_in_days = 365

  tags = {
    Name        = "cloudsec-document-expiry"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Pending document upload cleanup"
  }
}

resource "aws_sqs_queue" "document_expiry_lambda_failures" {
  name = "cloudsec-document-expiry-lambda-failures"

  message_retention_seconds = 1209600

  sqs_managed_sse_enabled = true

  tags = {
    Name        = "cloudsec-document-expiry-lambda-failures"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Capture failed document expiry Lambda executions"
  }
}

resource "aws_sqs_queue" "document_expiry_scheduler_dlq" {
  name = "cloudsec-document-expiry-scheduler-dlq"

  message_retention_seconds = 1209600

  sqs_managed_sse_enabled = true

  tags = {
    Name        = "cloudsec-document-expiry-scheduler-dlq"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Capture failed document expiry Scheduler deliveries"
  }
}
