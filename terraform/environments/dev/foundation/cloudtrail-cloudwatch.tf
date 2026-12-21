# Resource blocks assigned to foundation.
# Extracted from original cloudtrail-cloudwatch.tf; original retained unchanged.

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
