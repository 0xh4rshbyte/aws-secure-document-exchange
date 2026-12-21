# Resource blocks assigned to boundary-administration.
# Extracted from original iam-permissions-boundaries.tf; original retained unchanged.

resource "aws_iam_policy" "boundary_api_gateway_cloudwatch" {
  name        = "CloudSec-Boundary-cloudsec-api-gateway-cloudwatch"
  description = "Permissions boundary for cloudsec-api-gateway-cloudwatch"
  policy      = module.shared_iam_policy_documents.api_gateway_cloudwatch_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-api-gateway-cloudwatch"
  }
}

resource "aws_iam_policy" "boundary_cloudtrail_cloudwatch" {
  name        = "CloudSec-Boundary-CloudTrailCloudWatchLogsRole"
  description = "Permissions boundary for CloudTrailCloudWatchLogsRole"
  policy      = module.shared_iam_policy_documents.cloudtrail_cloudwatch_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-CloudTrailCloudWatchLogsRole"
  }
}

resource "aws_iam_policy" "boundary_document_cleanup_lambda" {
  name        = "CloudSec-Boundary-cloudsec-document-cleanup-lambda-role"
  description = "Permissions boundary for cloudsec-document-cleanup-lambda-role"
  policy      = module.shared_iam_policy_documents.document_cleanup_lambda_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-document-cleanup-lambda-role"
  }
}

resource "aws_iam_policy" "boundary_document_cleanup_scheduler" {
  name        = "CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role"
  description = "Permissions boundary for cloudsec-document-cleanup-scheduler-role"
  policy      = module.shared_iam_policy_documents.document_cleanup_scheduler_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role"
  }
}

resource "aws_iam_policy" "boundary_document_expiry_lambda" {
  name        = "CloudSec-Boundary-cloudsec-document-expiry-lambda-role"
  description = "Permissions boundary for cloudsec-document-expiry-lambda-role"
  policy      = module.shared_iam_policy_documents.document_expiry_lambda_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-document-expiry-lambda-role"
  }
}

resource "aws_iam_policy" "boundary_document_expiry_scheduler" {
  name        = "CloudSec-Boundary-cloudsec-document-expiry-scheduler-role"
  description = "Permissions boundary for cloudsec-document-expiry-scheduler-role"
  policy      = module.shared_iam_policy_documents.document_expiry_scheduler_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-document-expiry-scheduler-role"
  }
}

resource "aws_iam_policy" "boundary_document_finalization_lambda" {
  name        = "CloudSec-Boundary-cloudsec-document-finalization-lambda-role"
  description = "Permissions boundary for cloudsec-document-finalization-lambda-role"
  policy      = module.shared_iam_policy_documents.document_finalization_lambda_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-document-finalization-lambda-role"
  }
}

resource "aws_iam_policy" "boundary_document_finalization_scheduler" {
  name        = "CloudSec-Boundary-cloudsec-document-finalization-scheduler-role"
  description = "Permissions boundary for cloudsec-document-finalization-scheduler-role"
  policy      = module.shared_iam_policy_documents.document_finalization_scheduler_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-document-finalization-scheduler-role"
  }
}

resource "aws_iam_policy" "boundary_document_version_hygiene_lambda" {
  name        = "CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role"
  description = "Permissions boundary for cloudsec-document-version-hygiene-lambda-role"
  policy      = module.shared_iam_policy_documents.document_version_hygiene_lambda_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role"
  }
}

resource "aws_iam_policy" "boundary_document_version_hygiene_scheduler" {
  name        = "CloudSec-Boundary-cloudsec-document-version-hygiene-scheduler-role"
  description = "Permissions boundary for cloudsec-document-version-hygiene-scheduler-role"
  policy      = module.shared_iam_policy_documents.document_version_hygiene_scheduler_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-document-version-hygiene-scheduler-role"
  }
}

resource "aws_iam_policy" "boundary_ec2_ssm" {
  name        = "CloudSec-Boundary-cloudsec-ec2-ssm-role"
  description = "Permissions boundary for cloudsec-ec2-ssm-role"
  policy      = module.shared_iam_policy_documents.ec2_ssm_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-ec2-ssm-role"
  }
}

resource "aws_iam_policy" "boundary_jwks_scheduler" {
  name        = "CloudSec-Boundary-cloudsec-jwks-scheduler-role"
  description = "Permissions boundary for cloudsec-jwks-scheduler-role"
  policy      = module.shared_iam_policy_documents.jwks_scheduler_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-jwks-scheduler-role"
  }
}

resource "aws_iam_policy" "boundary_jwks_sync_lambda" {
  name        = "CloudSec-Boundary-cloudsec-jwks-sync-lambda-role"
  description = "Permissions boundary for cloudsec-jwks-sync-lambda-role"
  policy      = module.shared_iam_policy_documents.jwks_sync_lambda_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-jwks-sync-lambda-role"
  }
}

resource "aws_iam_policy" "boundary_tenant_admin_provisioner" {
  name        = "CloudSec-Boundary-cloudsec-tenant-admin-provisioner"
  description = "Permissions boundary for cloudsec-tenant-admin-provisioner"
  policy      = module.shared_iam_policy_documents.tenant_admin_provisioner_policy_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-tenant-admin-provisioner"
  }
}
