# Resource blocks assigned to iam-governance.
# Extracted from original cloudtrail-cloudwatch.tf; original retained unchanged.

resource "aws_iam_role_policy" "cloudtrail_cloudwatch" {
  name   = "CloudTrailCloudWatchLogsDeliveryPolicy"
  role   = aws_iam_role.cloudtrail_cloudwatch.id
  policy = module.shared_iam_policy_documents.cloudtrail_cloudwatch_permissions_json
}
