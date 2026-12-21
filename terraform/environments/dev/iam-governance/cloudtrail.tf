# Resource blocks assigned to iam-governance.
# Extracted from original cloudtrail.tf; original retained unchanged.

resource "aws_iam_role" "cloudtrail_cloudwatch" {
  permissions_boundary = var.boundary_cloudtrail_cloudwatch_arn
  name                 = "CloudTrailCloudWatchLogsRole"
  description          = "Allows CloudTrail to publish audit events to its CloudWatch Logs group."
  assume_role_policy   = data.aws_iam_policy_document.cloudtrail_assume_role.json

  tags = {
    Name        = "cloudsec-cloudtrail-cloudwatch-role"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
