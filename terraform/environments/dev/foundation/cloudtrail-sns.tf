# Resource blocks assigned to foundation.
# Extracted from original cloudtrail-sns.tf; original retained unchanged.

resource "aws_sns_topic" "cloudtrail" {
  name              = local.cloudtrail_sns_topic_name
  display_name      = "CloudTrail Delivery Notifications"
  kms_master_key_id = aws_kms_key.cloudtrail.arn

  tags = {
    Name        = local.cloudtrail_sns_topic_name
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "CloudTrail Log Delivery Notifications"
  }
}

resource "aws_sns_topic_policy" "cloudtrail" {
  arn    = aws_sns_topic.cloudtrail.arn
  policy = data.aws_iam_policy_document.cloudtrail_sns.json
}

resource "aws_sns_topic_subscription" "cloudtrail_delivery_email" {
  count = var.cloudtrail_delivery_email == null ? 0 : 1

  topic_arn = aws_sns_topic.cloudtrail.arn
  protocol  = "email"
  endpoint  = var.cloudtrail_delivery_email
}
