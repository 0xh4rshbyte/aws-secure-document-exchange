# Resource blocks assigned to workloads.
# Extracted from original jwks-sync.tf; original retained unchanged.

resource "aws_cloudwatch_metric_alarm" "jwks_scheduler_dlq_messages" {
  alarm_name = "cloudsec-jwks-scheduler-dlq-messages"

  alarm_description = "One or more JWKS scheduled invocations could not be delivered and were sent to the Scheduler dead-letter queue."

  namespace   = "AWS/SQS"
  metric_name = "ApproximateNumberOfMessagesVisible"

  dimensions = {
    QueueName = var.jwks_scheduler_dlq_name
  }

  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  datapoints_to_alarm = 1

  threshold           = 0
  comparison_operator = "GreaterThanThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [
    var.security_alerts_sns_topic_arn
  ]

  tags = {
    Name        = "cloudsec-jwks-scheduler-dlq-messages"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_cloudwatch_metric_alarm" "jwks_stale" {
  alarm_name = "cloudsec-jwks-stale"

  alarm_description = "No successful Cognito JWKS synchronization heartbeat was received for two consecutive hourly periods."

  namespace   = "CloudSec/JWKS"
  metric_name = "SyncSuccess"

  dimensions = {
    UserPoolId = var.cognito_user_pool_id
  }

  statistic           = "Sum"
  period              = 3600
  evaluation_periods  = 2
  datapoints_to_alarm = 2

  threshold           = 1
  comparison_operator = "LessThanThreshold"

  treat_missing_data = "breaching"

  alarm_actions = [
    var.security_alerts_sns_topic_arn
  ]

  tags = {
    Name        = "cloudsec-jwks-stale"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_cloudwatch_metric_alarm" "jwks_sync_errors" {
  alarm_name        = "cloudsec-jwks-sync-errors"
  alarm_description = "The Cognito JWKS synchronization Lambda reported an execution error."

  namespace   = "AWS/Lambda"
  metric_name = "Errors"

  dimensions = {
    FunctionName = aws_lambda_function.jwks_sync.function_name
  }

  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  datapoints_to_alarm = 1

  threshold           = 0
  comparison_operator = "GreaterThanThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [
    var.security_alerts_sns_topic_arn
  ]

  tags = {
    Name        = "cloudsec-jwks-sync-errors"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_cloudwatch_metric_alarm" "jwks_sync_lambda_dlq" {
  alarm_name = "cloudsec-jwks-sync-lambda-dlq"

  alarm_description = "Failed JWKS synchronization Lambda executions are waiting in the failure destination queue."

  namespace   = "AWS/SQS"
  metric_name = "ApproximateNumberOfMessagesVisible"

  dimensions = {
    QueueName = var.jwks_sync_failure_queue_name
  }

  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  datapoints_to_alarm = 1

  threshold           = 0
  comparison_operator = "GreaterThanThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [
    var.security_alerts_sns_topic_arn
  ]

  tags = {
    Name        = "cloudsec-jwks-sync-lambda-dlq"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_lambda_function" "jwks_sync" {
  reserved_concurrent_executions = 1

  #checkov:skip=CKV_AWS_116:Asynchronous invocation failure handling uses aws_lambda_function_event_invoke_config with an SQS on_failure destination; a legacy function-level DLQ is unnecessary.

  #checkov:skip=CKV_AWS_117:Scheduled AWS API workers intentionally run outside the VPC to avoid NAT Gateway and unnecessary VPC endpoint costs.

  #checkov:skip=CKV_AWS_173:Environment variables contain configuration identifiers only; no secrets are stored, and Lambda encrypts environment variables at rest by default.

  #checkov:skip=CKV_AWS_50:X-Ray tracing is deferred to control development costs; CloudWatch logs, metrics, and alarms provide current operational monitoring.

  function_name = "cloudsec-jwks-sync"
  description   = "Synchronizes Cognito public JWKS metadata to private S3 storage"

  role    = var.jwks_sync_lambda_role_arn
  runtime = "python3.12"
  handler = "handler.handler"

  s3_bucket         = data.aws_s3_object.lambda_release_artifacts["jwks_sync"].bucket
  s3_key            = data.aws_s3_object.lambda_release_artifacts["jwks_sync"].key
  s3_object_version = data.aws_s3_object.lambda_release_artifacts["jwks_sync"].version_id

  source_code_hash = local.lambda_release_manifest.artifacts["jwks_sync"].source_code_hash

  code_signing_config_arn = aws_lambda_code_signing_config.application.arn

  architectures = ["x86_64"]

  timeout     = 30
  memory_size = 128


  environment {
    variables = {
      USER_POOL_ID     = var.cognito_user_pool_id
      JWKS_BUCKET      = var.identity_metadata_bucket_name
      METRIC_NAMESPACE = "CloudSec/JWKS"
    }
  }



  tags = {
    Name        = "cloudsec-jwks-sync"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_lambda_function_event_invoke_config" "jwks_sync" {
  function_name = aws_lambda_function.jwks_sync.function_name

  maximum_event_age_in_seconds = 3600
  maximum_retry_attempts       = 2

  destination_config {
    on_failure {
      destination = var.jwks_sync_failure_queue_arn
    }
  }


}

resource "aws_scheduler_schedule" "jwks_sync" {

  #checkov:skip=CKV_AWS_297:Schedule targets contain no sensitive payload; AWS-owned encryption is sufficient, avoiding an unnecessary customer-managed KMS key.

  name        = "cloudsec-jwks-sync"
  description = "Synchronize Cognito JWKS metadata every hour"

  schedule_expression          = "cron(0 * * * ? *)"
  schedule_expression_timezone = "UTC"
  state                        = "ENABLED"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_function.jwks_sync.arn
    role_arn = var.jwks_scheduler_role_arn
    input    = "{}"

    dead_letter_config {
      arn = var.jwks_scheduler_dlq_arn
    }

    retry_policy {
      maximum_event_age_in_seconds = 3600
      maximum_retry_attempts       = 2
    }
  }


}
