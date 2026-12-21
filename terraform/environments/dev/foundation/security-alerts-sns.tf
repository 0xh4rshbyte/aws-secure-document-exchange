# Resource blocks assigned to foundation.
# Extracted from original security-alerts-sns.tf; original retained unchanged.

resource "aws_sns_topic" "security_alerts" {
  name              = local.security_alerts_topic_name
  display_name      = "Cloud Security Alerts"
  kms_master_key_id = aws_kms_key.cloudtrail.arn

  tags = {
    Name        = local.security_alerts_topic_name
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Cloud Security Alert Notifications"
  }
}

resource "aws_sns_topic_policy" "security_alerts" {
  arn    = aws_sns_topic.security_alerts.arn
  policy = data.aws_iam_policy_document.security_alerts_sns.json
}

resource "aws_sns_topic_subscription" "security_alerts_email" {
  count = var.security_alert_email == null ? 0 : 1

  topic_arn = aws_sns_topic.security_alerts.arn
  protocol  = "email"
  endpoint  = var.security_alert_email
}
