# Resource blocks assigned to foundation.
# Extracted from original waf-logging-kms.tf; original retained unchanged.

resource "aws_kms_alias" "waf_logs" {
  name          = "alias/cloudsec-waf-logs"
  target_key_id = aws_kms_key.waf_logs.key_id
}

resource "aws_kms_key" "waf_logs" {
  description             = "KMS key for encrypting AWS WAF CloudWatch logs"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  policy                  = data.aws_iam_policy_document.waf_logs.json

  tags = {
    Name        = "cloudsec-waf-logs-key"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
