# Resource blocks assigned to workloads.
# Extracted from original cloudtrail-detections.tf; original retained unchanged.

resource "aws_cloudwatch_log_metric_filter" "security" {
  for_each = local.cloudtrail_security_detections

  name           = "cloudsec-${each.key}"
  log_group_name = var.cloudtrail_log_group_name

  pattern = each.value.filter_pattern

  metric_transformation {
    name          = each.value.metric_name
    namespace     = local.cloudtrail_security_metric_namespace
    value         = "1"
    default_value = 0
  }
}

resource "aws_cloudwatch_metric_alarm" "security" {
  for_each = local.cloudtrail_security_detections

  alarm_name        = each.value.alarm_name
  alarm_description = each.value.description

  comparison_operator = "GreaterThanThreshold"

  evaluation_periods  = 1
  datapoints_to_alarm = 1

  metric_name = each.value.metric_name
  namespace   = local.cloudtrail_security_metric_namespace

  period    = 300
  statistic = "Sum"

  threshold = 0

  treat_missing_data = "notBreaching"

  actions_enabled = true

  alarm_actions = [
    var.security_alerts_sns_topic_arn
  ]

  tags = {
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "CloudTrail Security Detection"
    Detection   = each.key
  }


}
