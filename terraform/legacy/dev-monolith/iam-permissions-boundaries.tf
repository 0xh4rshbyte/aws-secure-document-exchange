# Role-specific IAM permissions boundaries.
# Source documents were validated with IAM Access Analyzer.

data "aws_iam_policy" "boundary_api_gateway_cloudwatch" {
  name = "CloudSec-Boundary-cloudsec-api-gateway-cloudwatch"
}

data "aws_iam_policy" "boundary_cloudtrail_cloudwatch" {
  name = "CloudSec-Boundary-CloudTrailCloudWatchLogsRole"
}

data "aws_iam_policy" "boundary_document_cleanup_lambda" {
  name = "CloudSec-Boundary-cloudsec-document-cleanup-lambda-role"
}

data "aws_iam_policy" "boundary_document_cleanup_scheduler" {
  name = "CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role"
}

data "aws_iam_policy" "boundary_document_expiry_lambda" {
  name = "CloudSec-Boundary-cloudsec-document-expiry-lambda-role"
}

data "aws_iam_policy" "boundary_document_expiry_scheduler" {
  name = "CloudSec-Boundary-cloudsec-document-expiry-scheduler-role"
}

data "aws_iam_policy" "boundary_document_finalization_lambda" {
  name = "CloudSec-Boundary-cloudsec-document-finalization-lambda-role"
}

data "aws_iam_policy" "boundary_document_finalization_scheduler" {
  name = "CloudSec-Boundary-cloudsec-document-finalization-scheduler-role"
}

data "aws_iam_policy" "boundary_document_version_hygiene_lambda" {
  name = "CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role"
}

data "aws_iam_policy" "boundary_document_version_hygiene_scheduler" {
  name = "CloudSec-Boundary-cloudsec-document-version-hygiene-scheduler-role"
}

data "aws_iam_policy" "boundary_ec2_ssm" {
  name = "CloudSec-Boundary-cloudsec-ec2-ssm-role"
}

data "aws_iam_policy" "boundary_jwks_scheduler" {
  name = "CloudSec-Boundary-cloudsec-jwks-scheduler-role"
}

data "aws_iam_policy" "boundary_jwks_sync_lambda" {
  name = "CloudSec-Boundary-cloudsec-jwks-sync-lambda-role"
}

data "aws_iam_policy" "boundary_tenant_admin_provisioner" {
  name = "CloudSec-Boundary-cloudsec-tenant-admin-provisioner"
}
