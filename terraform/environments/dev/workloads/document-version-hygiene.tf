# Resource blocks assigned to workloads.
# Extracted from original document-version-hygiene.tf; original retained unchanged.

resource "aws_cloudwatch_metric_alarm" "document_version_hygiene_errors" {
  alarm_name        = "cloudsec-document-version-hygiene-errors"
  alarm_description = "The document version hygiene Lambda reported an execution error."

  namespace   = "AWS/Lambda"
  metric_name = "Errors"

  dimensions = {
    FunctionName = aws_lambda_function.document_version_hygiene.function_name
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
    Name        = "cloudsec-document-version-hygiene-errors"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_cloudwatch_metric_alarm" "document_version_hygiene_lambda_dlq" {
  alarm_name        = "cloudsec-document-version-hygiene-lambda-dlq"
  alarm_description = "Failed document version hygiene Lambda executions are waiting in the failure queue."

  namespace   = "AWS/SQS"
  metric_name = "ApproximateNumberOfMessagesVisible"

  dimensions = {
    QueueName = var.document_version_hygiene_lambda_failure_queue_name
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
    Name        = "cloudsec-document-version-hygiene-lambda-dlq"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_cloudwatch_metric_alarm" "document_version_hygiene_scheduler_dlq" {
  alarm_name        = "cloudsec-document-version-hygiene-scheduler-dlq"
  alarm_description = "Failed Scheduler deliveries are waiting in the document version hygiene Scheduler DLQ."

  namespace   = "AWS/SQS"
  metric_name = "ApproximateNumberOfMessagesVisible"

  dimensions = {
    QueueName = var.document_version_hygiene_scheduler_dlq_name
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
    Name        = "cloudsec-document-version-hygiene-scheduler-dlq"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_lambda_function" "document_version_hygiene" {
  reserved_concurrent_executions = 1

  #checkov:skip=CKV_AWS_116:Asynchronous invocation failure handling uses aws_lambda_function_event_invoke_config with an SQS on_failure destination.

  #checkov:skip=CKV_AWS_117:Scheduled AWS API workers intentionally run outside the VPC to avoid NAT Gateway and unnecessary VPC endpoint costs.

  #checkov:skip=CKV_AWS_173:Environment variables contain configuration identifiers only; no secrets are stored.

  #checkov:skip=CKV_AWS_50:X-Ray tracing is deferred to control development costs; CloudWatch logs, metrics, and alarms provide operational monitoring.

  function_name = "cloudsec-document-version-hygiene"

  description = "Preserves accepted document versions and removes unaccepted S3 versions and delete markers"

  role    = var.document_version_hygiene_lambda_role_arn
  runtime = "python3.12"
  handler = "handler.handler"

  s3_bucket         = data.aws_s3_object.lambda_release_artifacts["document_version_hygiene"].bucket
  s3_key            = data.aws_s3_object.lambda_release_artifacts["document_version_hygiene"].key
  s3_object_version = data.aws_s3_object.lambda_release_artifacts["document_version_hygiene"].version_id

  source_code_hash = local.lambda_release_manifest.artifacts["document_version_hygiene"].source_code_hash

  code_signing_config_arn = aws_lambda_code_signing_config.application.arn

  architectures = ["x86_64"]

  timeout     = 300
  memory_size = 128

  environment {
    variables = {
      TABLE_NAME    = var.submissions_table_name
      HYGIENE_INDEX = "PendingDocumentExpiryIndex"
      BUCKET_NAME   = var.application_bucket_name
      SHARD_COUNT   = "4"
      MAX_ITEMS     = "50"
      LOG_LEVEL     = "INFO"
    }
  }



  tags = {
    Name        = "cloudsec-document-version-hygiene"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_lambda_function_event_invoke_config" "document_version_hygiene" {
  function_name = aws_lambda_function.document_version_hygiene.function_name

  maximum_event_age_in_seconds = 3600
  maximum_retry_attempts       = 2

  destination_config {
    on_failure {
      destination = var.document_version_hygiene_lambda_failure_queue_arn
    }
  }
}

resource "aws_scheduler_schedule" "document_version_hygiene" {

  #checkov:skip=CKV_AWS_297:Schedule targets contain no sensitive payload; AWS-owned encryption is sufficient.

  name        = "cloudsec-document-version-hygiene"
  description = "Remove unaccepted uploaded document versions every 15 minutes"

  schedule_expression          = "rate(15 minutes)"
  schedule_expression_timezone = "UTC"
  state                        = "ENABLED"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_function.document_version_hygiene.arn
    role_arn = var.document_version_hygiene_scheduler_role_arn
    input    = "{}"

    dead_letter_config {
      arn = var.document_version_hygiene_scheduler_dlq_arn
    }

    retry_policy {
      maximum_event_age_in_seconds = 3600
      maximum_retry_attempts       = 2
    }
  }


}
