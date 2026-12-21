# Resource blocks assigned to workloads.
# Extracted from original cloudtrail.tf; original retained unchanged.

resource "aws_cloudtrail" "account" {
  #checkov:skip=CKV2_AWS_10:CloudWatch Logs group is Foundation-owned and the scoped delivery role and policy are IAM Governance-owned; this root supplies both ARNs.
  name                       = local.cloudtrail_name
  s3_bucket_name             = var.cloudtrail_bucket_name
  cloud_watch_logs_group_arn = "${var.cloudtrail_log_group_arn}:*"
  cloud_watch_logs_role_arn  = var.cloudtrail_cloudwatch_role_arn
  kms_key_id                 = var.cloudtrail_kms_key_arn

  sns_topic_name = var.cloudtrail_sns_topic_name

  enable_logging                = true
  enable_log_file_validation    = true
  include_global_service_events = true
  is_multi_region_trail         = true
  is_organization_trail         = false

  event_selector {
    include_management_events = true
    read_write_type           = "All"
  }

  lifecycle {
    prevent_destroy = true
  }

  tags = {
    Name        = "cloudsec-account-audit-trail"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Multi-region Account Audit Logging"
  }


}
