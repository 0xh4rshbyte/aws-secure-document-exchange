# Resource blocks assigned to foundation.
# Extracted from original cloudtrail-kms.tf; original retained unchanged.

resource "aws_kms_alias" "cloudtrail" {
  name          = "alias/cloudsec-cloudtrail"
  target_key_id = aws_kms_key.cloudtrail.key_id
}

resource "aws_kms_key" "cloudtrail" {
  description             = "Customer-managed KMS key for CloudTrail audit logs, CloudWatch Logs, SNS notifications and security alerts"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  policy                  = data.aws_iam_policy_document.cloudtrail_kms.json

  tags = {
    Name        = "cloudsec-cloudtrail-kms-key"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "CloudTrail Audit Logs CloudWatch Logs SNS Notifications and Security Alerts Encryption"
  }
}
