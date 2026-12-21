locals {
  security_alerts_topic_name = "cloudsec-security-alerts"
  cloudtrail_sns_topic_name  = "cloudsec-cloudtrail-delivery-notifications"
  cloudtrail_log_group_name  = "/aws/cloudtrail/cloudsec-account-audit-trail"
  cloudtrail_name            = "cloudsec-account-audit-trail"
  cloudtrail_trail_arn       = "arn:${data.aws_partition.current.partition}:cloudtrail:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:trail/${local.cloudtrail_name}"

  cloudtrail_log_group_arn = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:${local.cloudtrail_log_group_name}"

  security_alarm_arn_pattern = "arn:${data.aws_partition.current.partition}:cloudwatch:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:alarm:cloudsec-*"
}
