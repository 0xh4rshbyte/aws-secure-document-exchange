# Independent Terraform root.

terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0, < 7.0"
    }
  }
}

provider "aws" {
  region = "ap-south-1"
}

module "shared_iam_policy_documents" {
  source = "../../../modules/shared-iam-policy-documents"

  inputs = {
    partition                                         = data.aws_partition.current.partition
    region                                            = data.aws_region.current.region
    account_id                                        = data.aws_caller_identity.current.account_id
    cloudtrail_log_group_arn                          = var.cloudtrail_log_group_arn
    api_gateway_access_log_group_arn                  = var.api_gateway_access_log_group_arn
    submissions_table_arn                             = var.submissions_table_arn
    submissions_table_name                            = var.submissions_table_name
    tenant_memberships_table_arn                      = var.tenant_memberships_table_arn
    tenant_memberships_table_name                     = var.tenant_memberships_table_name
    audit_events_table_arn                            = var.audit_events_table_arn
    audit_events_table_name                           = var.audit_events_table_name
    tenants_table_arn                                 = var.tenants_table_arn
    tenants_table_name                                = var.tenants_table_name
    invitations_table_arn                             = var.invitations_table_arn
    invitations_table_name                            = var.invitations_table_name
    application_bucket_arn                            = var.application_bucket_arn
    identity_metadata_bucket_arn                      = var.identity_metadata_bucket_arn
    application_kms_key_arn                           = var.application_kms_key_arn
    application_user_pool_arn                         = var.application_user_pool_arn
    ecs_cluster_name                                  = var.ecs_cluster_name
    ecr_repository_name                               = var.ecr_repository_name
    ecr_repository_arn                                = var.ecr_repository_arn
    ecs_application_log_group_arn                     = var.ecs_application_log_group_arn
    ecs_tls_secret_arn                                = var.ecs_tls_secret_arn
    ecs_tls_kms_key_arn                               = var.ecs_tls_kms_key_arn
    document_cleanup_log_group_arn                    = var.document_cleanup_log_group_arn
    document_cleanup_lambda_failure_queue_arn         = var.document_cleanup_lambda_failure_queue_arn
    document_cleanup_lambda_arn                       = "arn:${data.aws_partition.current.partition}:lambda:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-cleanup"
    document_cleanup_scheduler_dlq_arn                = "arn:${data.aws_partition.current.partition}:sqs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cloudsec-document-cleanup-scheduler-dlq"
    document_expiry_log_group_arn                     = var.document_expiry_log_group_arn
    document_expiry_lambda_failure_queue_arn          = var.document_expiry_lambda_failure_queue_arn
    document_expiry_lambda_arn                        = "arn:${data.aws_partition.current.partition}:lambda:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-expiry"
    document_expiry_scheduler_dlq_arn                 = "arn:${data.aws_partition.current.partition}:sqs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cloudsec-document-expiry-scheduler-dlq"
    document_finalization_log_group_arn               = var.document_finalization_log_group_arn
    document_finalization_lambda_failure_queue_arn    = var.document_finalization_lambda_failure_queue_arn
    document_finalization_lambda_arn                  = "arn:${data.aws_partition.current.partition}:lambda:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-finalization"
    document_finalization_scheduler_dlq_arn           = "arn:${data.aws_partition.current.partition}:sqs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cloudsec-document-finalization-scheduler-dlq"
    document_version_hygiene_log_group_arn            = var.document_version_hygiene_log_group_arn
    document_version_hygiene_lambda_failure_queue_arn = var.document_version_hygiene_lambda_failure_queue_arn
    document_version_hygiene_lambda_arn               = "arn:${data.aws_partition.current.partition}:lambda:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-version-hygiene"
    document_version_hygiene_scheduler_dlq_arn        = "arn:${data.aws_partition.current.partition}:sqs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cloudsec-document-version-hygiene-scheduler-dlq"
    jwks_sync_log_group_arn                           = var.jwks_sync_log_group_arn
    jwks_sync_lambda_failure_queue_arn                = var.jwks_sync_lambda_failure_queue_arn
    jwks_sync_lambda_arn                              = "arn:${data.aws_partition.current.partition}:lambda:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:function:cloudsec-jwks-sync"
    jwks_scheduler_dlq_arn                            = "arn:${data.aws_partition.current.partition}:sqs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cloudsec-jwks-scheduler-failures"
    lambda_signing_artifacts_bucket_arn               = var.lambda_signing_artifacts_bucket_arn
    signing_profile_arn                               = try(regex("^(.*)/[^/]+$", var.signing_profile_version_arn)[0], null)
    signing_profile_version_id                        = try(regex("([^/]+)$", var.signing_profile_version_arn)[0], null)
    signing_job_arn                                   = "arn:${data.aws_partition.current.partition}:signer:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:/signing-jobs/*"
  }
}
