# ==========================================
# CLOUDTRAIL CLOUDWATCH LOG GROUP
# ==========================================

resource "aws_cloudwatch_log_group" "cloudtrail" {
  name              = local.cloudtrail_log_group_name
  retention_in_days = 365
  kms_key_id        = aws_kms_key.cloudtrail.arn

  tags = {
    Name        = "cloudsec-cloudtrail-logs"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Centralized CloudTrail Audit Events"
  }
}

# ==========================================
# CLOUDTRAIL CLOUDWATCH DELIVERY POLICY
# ==========================================

locals {
  cloudtrail_cloudwatch_permissions_json = templatefile(
    "${path.module}/permissions-boundaries/CloudSec-Boundary-CloudTrailCloudWatchLogsRole.json.tftpl",
    {
      cloudtrail_log_stream_arn = "${local.cloudtrail_log_group_arn}:log-stream:${data.aws_caller_identity.current.account_id}_CloudTrail_*"
    }
  )
}

# ==========================================
# ATTACH DELIVERY POLICY TO IAM ROLE
# ==========================================

resource "aws_iam_role_policy" "cloudtrail_cloudwatch" {
  name   = "CloudTrailCloudWatchLogsDeliveryPolicy"
  role   = aws_iam_role.cloudtrail_cloudwatch.id
  policy = local.cloudtrail_cloudwatch_permissions_json
}
