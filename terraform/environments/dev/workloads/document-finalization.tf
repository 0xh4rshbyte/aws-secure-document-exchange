# Resource blocks assigned to workloads.
# Extracted from original document-finalization.tf; original retained unchanged.

resource "aws_cloudwatch_metric_alarm" "document_finalization_errors" {
  alarm_name        = "cloudsec-document-finalization-errors"
  alarm_description = "The document finalization Lambda reported an execution error."

  namespace   = "AWS/Lambda"
  metric_name = "Errors"

  dimensions = {
    FunctionName = aws_lambda_function.document_finalization.function_name
  }

  statistic           = "Sum"
  period              = 900
  evaluation_periods  = 1
  datapoints_to_alarm = 1

  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  alarm_actions = [
    var.security_alerts_sns_topic_arn
  ]

  tags = {
    Name        = "cloudsec-document-finalization-errors"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_cloudwatch_metric_alarm" "document_finalization_lambda_dlq" {
  alarm_name        = "cloudsec-document-finalization-lambda-dlq"
  alarm_description = "Failed finalization Lambda executions are waiting in the failure queue."

  namespace   = "AWS/SQS"
  metric_name = "ApproximateNumberOfMessagesVisible"

  dimensions = {
    QueueName = var.document_finalization_lambda_failure_queue_name
  }

  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 1
  datapoints_to_alarm = 1

  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  alarm_actions = [
    var.security_alerts_sns_topic_arn
  ]

  tags = {
    Name        = "cloudsec-document-finalization-lambda-dlq"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_cloudwatch_metric_alarm" "document_finalization_scheduler_dlq" {
  alarm_name        = "cloudsec-document-finalization-scheduler-dlq"
  alarm_description = "Failed Scheduler deliveries are waiting in the finalization Scheduler DLQ."

  namespace   = "AWS/SQS"
  metric_name = "ApproximateNumberOfMessagesVisible"

  dimensions = {
    QueueName = var.document_finalization_scheduler_dlq_name
  }

  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 1
  datapoints_to_alarm = 1

  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  alarm_actions = [
    var.security_alerts_sns_topic_arn
  ]

  tags = {
    Name        = "cloudsec-document-finalization-scheduler-dlq"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_lambda_function" "document_finalization" {
  reserved_concurrent_executions = 1

  #checkov:skip=CKV_AWS_116:Asynchronous invocation failure handling uses aws_lambda_function_event_invoke_config with an SQS on_failure destination; a legacy function-level DLQ is unnecessary.

  #checkov:skip=CKV_AWS_117:Scheduled AWS API workers intentionally run outside the VPC to avoid NAT Gateway and unnecessary VPC endpoint costs.

  #checkov:skip=CKV_AWS_173:Environment variables contain configuration identifiers only; no secrets are stored, and Lambda encrypts environment variables at rest by default.

  #checkov:skip=CKV_AWS_50:X-Ray tracing is deferred to control development costs; CloudWatch logs, metrics, and alarms provide current operational monitoring.

  function_name = "cloudsec-document-finalization"

  description = "Verifies S3 cleanup and conditionally removes finalized DynamoDB document records"

  role    = var.document_finalization_lambda_role_arn
  runtime = "python3.12"
  handler = "handler.handler"

  s3_bucket         = data.aws_s3_object.lambda_release_artifacts["document_finalization"].bucket
  s3_key            = data.aws_s3_object.lambda_release_artifacts["document_finalization"].key
  s3_object_version = data.aws_s3_object.lambda_release_artifacts["document_finalization"].version_id

  source_code_hash = local.lambda_release_manifest.artifacts["document_finalization"].source_code_hash

  code_signing_config_arn = aws_lambda_code_signing_config.application.arn

  architectures = ["x86_64"]

  timeout     = 300
  memory_size = 128

  environment {
    variables = {
      TABLE_NAME         = var.submissions_table_name
      FINALIZATION_INDEX = "PendingDocumentCleanupIndex"
      BUCKET_NAME        = var.application_bucket_name
      SHARD_COUNT        = "4"
      MAX_ITEMS          = "50"
    }
  }



  tags = {
    Name        = "cloudsec-document-finalization"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_lambda_function_event_invoke_config" "document_finalization" {
  function_name = aws_lambda_function.document_finalization.function_name

  maximum_event_age_in_seconds = 3600
  maximum_retry_attempts       = 2

  destination_config {
    on_failure {
      destination = var.document_finalization_lambda_failure_queue_arn
    }
  }
}

resource "aws_scheduler_schedule" "document_finalization" {

  #checkov:skip=CKV_AWS_297:Schedule targets contain no sensitive payload; AWS-owned encryption is sufficient, avoiding an unnecessary customer-managed KMS key.

  name        = "cloudsec-document-finalization"
  description = "Finalize completed document cleanup records every 15 minutes"

  schedule_expression          = "rate(15 minutes)"
  schedule_expression_timezone = "UTC"
  state                        = "ENABLED"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_function.document_finalization.arn
    role_arn = var.document_finalization_scheduler_role_arn
    input    = "{}"

    dead_letter_config {
      arn = var.document_finalization_scheduler_dlq_arn
    }

    retry_policy {
      maximum_event_age_in_seconds = 3600
      maximum_retry_attempts       = 2
    }
  }


}
