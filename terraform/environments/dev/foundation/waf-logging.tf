# Resource blocks assigned to foundation.
# Extracted from original waf-logging.tf; original retained unchanged.

resource "aws_cloudwatch_log_group" "waf" {
  name              = "aws-waf-logs-cloudsec-application"
  retention_in_days = 365
  kms_key_id        = aws_kms_key.waf_logs.arn

  tags = {
    Name        = "cloudsec-waf-logs"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
