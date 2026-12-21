output "cloudtrail_kms_key_arn" {
  description = "Customer-managed KMS key ARN for CloudTrail, CloudWatch Logs and SNS notifications."
  value       = aws_kms_key.cloudtrail.arn
}

output "cloudtrail_sns_topic_arn" {
  description = "ARN of the encrypted CloudTrail delivery notification SNS topic."
  value       = aws_sns_topic.cloudtrail.arn
}

output "cloudtrail_bucket_name" {
  description = "Dedicated S3 bucket storing CloudTrail audit logs."
  value       = aws_s3_bucket.cloudtrail.id
}

output "cloudtrail_bucket_arn" {
  description = "ARN of the dedicated CloudTrail audit bucket."
  value       = aws_s3_bucket.cloudtrail.arn
}

output "cognito_user_pool_id" {
  description = "Cognito User Pool ID."
  value       = aws_cognito_user_pool.application.id
}

output "cognito_issuer_url" {
  description = "OIDC issuer URL for JWT validation."
  value       = "https://cognito-idp.ap-south-1.amazonaws.com/${aws_cognito_user_pool.application.id}"
}

output "cognito_managed_login_domain" {
  description = "Cognito Managed Login domain."
  value       = "https://${var.cognito_domain_prefix}.auth.ap-south-1.amazoncognito.com"
}

output "cognito_browser_client_id" {
  description = "Public OIDC browser App Client ID."
  value       = aws_cognito_user_pool_client.browser_oidc.id
}

output "cognito_srp_client_id" {
  description = "Public SRP authentication App Client ID."
  value       = aws_cognito_user_pool_client.native_srp.id
}

output "document_cleanup_scheduler_dlq_arn" {
  description = "ARN of the document cleanup Scheduler DLQ."
  value       = aws_sqs_queue.document_cleanup_scheduler_dlq.arn
}

output "document_finalization_scheduler_dlq_arn" {
  description = "ARN of the document finalization Scheduler DLQ."
  value       = aws_sqs_queue.document_finalization_scheduler_dlq.arn
}

output "document_version_hygiene_scheduler_dlq_arn" {
  description = "ARN of the document version hygiene Scheduler DLQ."
  value       = aws_sqs_queue.document_version_hygiene_scheduler_dlq.arn
}

output "submissions_table_name" {
  description = "DynamoDB table storing submissions and related items."
  value       = aws_dynamodb_table.submissions.name
}

output "tenant_memberships_table_name" {
  description = "DynamoDB table storing tenant memberships."
  value       = aws_dynamodb_table.tenant_memberships.name
}

output "tenants_table_name" {
  description = "DynamoDB table storing tenant registry records."
  value       = aws_dynamodb_table.tenants.name
}

output "audit_events_table_name" {
  description = "DynamoDB table storing application audit events."
  value       = aws_dynamodb_table.audit_events.name
}

output "ecr_repository_url" {
  description = "Private ECR repository URL for the document API."
  value       = aws_ecr_repository.document_api.repository_url
}

output "ecr_repository_arn" {
  description = "Private ECR repository ARN."
  value       = aws_ecr_repository.document_api.arn
}

output "frontend_bucket_name" {
  description = "Private S3 bucket containing frontend assets."
  value = (
    var.enable_frontend_hosting
    ? aws_s3_bucket.frontend[0].id
    : null
  )
}

output "jwks_metadata_bucket_name" {
  description = "Private S3 bucket containing the synchronized Cognito JWKS."
  value       = aws_s3_bucket.identity_metadata.id
}

output "jwks_metadata_object_arn" {
  description = "Exact S3 object ARN containing the Cognito JWKS."
  value       = "${aws_s3_bucket.identity_metadata.arn}/security/jwks.json"
}

output "jwks_scheduler_dlq_arn" {
  description = "ARN of the EventBridge Scheduler delivery failure queue."
  value       = aws_sqs_queue.jwks_scheduler_failures.arn
}

output "application_kms_key_arn" {
  description = "Customer-managed KMS key ARN for application data."
  value       = aws_kms_key.application.arn
}

output "application_logs_kms_key_arn" {
  description = "Customer-managed KMS key ARN for application logs."
  value       = aws_kms_key.application_logs.arn
}

output "ecs_tls_kms_key_arn" {
  description = "Customer-managed KMS key ARN for ECS backend TLS secrets."
  value       = aws_kms_key.ecs_tls.arn
}

output "lambda_signing_artifact_bucket" {
  description = "Private S3 bucket used for Lambda signing artifacts."
  value       = aws_s3_bucket.lambda_signing_artifacts.id
}

output "lambda_signing_profile_name" {
  description = "AWS Signer profile used for Lambda packages."
  value       = aws_signer_signing_profile.lambda.name
}

output "aws_account_id" {
  description = "AWS account ID used by Terraform."
  value       = data.aws_caller_identity.current.account_id
}

output "aws_caller_arn" {
  description = "IAM identity currently authenticated with AWS."
  value       = data.aws_caller_identity.current.arn
}

output "aws_region" {
  description = "AWS region used by Terraform."
  value       = data.aws_region.current.region
}

output "vpc_id" {
  description = "ID of the Cloud Security VPC."
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "IDs of the public subnets."
  value = [
    aws_subnet.public_a.id,
    aws_subnet.public_b.id
  ]
}

output "private_subnet_ids" {
  description = "IDs of the private subnets."
  value = [
    aws_subnet.private_a.id,
    aws_subnet.private_b.id
  ]
}

output "security_alerts_sns_topic_arn" {
  description = "Encrypted SNS topic ARN for CloudTrail security alerts."
  value       = aws_sns_topic.security_alerts.arn
}

output "application_bucket_name" {
  description = "Name of the application bucket."
  value       = aws_s3_bucket.application.id
}

output "application_bucket_arn" {
  description = "ARN of the application bucket."
  value       = aws_s3_bucket.application.arn
}

output "api_gateway_access_log_group_arn" {
  description = "Foundation export for api gateway access log group arn."
  value       = aws_cloudwatch_log_group.api_gateway_access.arn
}

output "cloudtrail_log_group_arn" {
  description = "Foundation export for cloudtrail log group arn."
  value       = aws_cloudwatch_log_group.cloudtrail.arn
}

output "submissions_table_arn" {
  description = "Foundation export for submissions table arn."
  value       = aws_dynamodb_table.submissions.arn
}

output "tenant_memberships_table_arn" {
  description = "Foundation export for tenant memberships table arn."
  value       = aws_dynamodb_table.tenant_memberships.arn
}

output "tenants_table_arn" {
  description = "Foundation export for tenants table arn."
  value       = aws_dynamodb_table.tenants.arn
}

output "audit_events_table_arn" {
  description = "Foundation export for audit events table arn."
  value       = aws_dynamodb_table.audit_events.arn
}

output "invitations_table_arn" {
  description = "Foundation export for invitations table arn."
  value       = aws_dynamodb_table.invitations.arn
}

output "application_user_pool_arn" {
  description = "Foundation export for application user pool arn."
  value       = aws_cognito_user_pool.application.arn
}

output "ecs_cluster_name" {
  description = "Foundation export for ecs cluster name."
  value       = aws_ecs_cluster.application.name
}

output "ecr_repository_name" {
  description = "Foundation export for ecr repository name."
  value       = aws_ecr_repository.document_api.name
}

output "ecs_application_log_group_arn" {
  description = "Foundation export for ecs application log group arn."
  value       = aws_cloudwatch_log_group.ecs_application.arn
}

output "ecs_tls_secret_arn" {
  description = "Foundation export for ecs tls secret arn."
  value       = aws_secretsmanager_secret.ecs_tls.arn
}

output "lambda_signing_artifacts_bucket_arn" {
  description = "Foundation export for lambda signing artifacts bucket arn."
  value       = aws_s3_bucket.lambda_signing_artifacts.arn
}

output "signing_profile_version_arn" {
  description = "Foundation export for signing profile version arn."
  value       = aws_signer_signing_profile.lambda.version_arn
}

output "identity_metadata_bucket_arn" {
  description = "Foundation export for identity metadata bucket arn."
  value       = aws_s3_bucket.identity_metadata.arn
}

output "document_cleanup_log_group_arn" {
  description = "Foundation export for document cleanup log group arn."
  value       = aws_cloudwatch_log_group.document_cleanup.arn
}

output "document_expiry_log_group_arn" {
  description = "Foundation export for document expiry log group arn."
  value       = aws_cloudwatch_log_group.document_expiry.arn
}

output "document_finalization_log_group_arn" {
  description = "Foundation export for document finalization log group arn."
  value       = aws_cloudwatch_log_group.document_finalization.arn
}

output "document_version_hygiene_log_group_arn" {
  description = "Foundation export for document version hygiene log group arn."
  value       = aws_cloudwatch_log_group.document_version_hygiene.arn
}

output "jwks_sync_log_group_arn" {
  description = "Foundation export for jwks sync log group arn."
  value       = aws_cloudwatch_log_group.jwks_sync.arn
}

output "document_cleanup_lambda_failure_queue_arn" {
  description = "Foundation SQS queue ARN for document cleanup lambda failure queue arn."
  value       = aws_sqs_queue.document_cleanup_lambda_failures.arn
}

output "document_expiry_lambda_failure_queue_arn" {
  description = "Foundation SQS queue ARN for document expiry lambda failure queue arn."
  value       = aws_sqs_queue.document_expiry_lambda_failures.arn
}

output "document_expiry_scheduler_dlq_arn" {
  description = "Foundation SQS queue ARN for document expiry scheduler dlq arn."
  value       = aws_sqs_queue.document_expiry_scheduler_dlq.arn
}

output "document_finalization_lambda_failure_queue_arn" {
  description = "Foundation SQS queue ARN for document finalization lambda failure queue arn."
  value       = aws_sqs_queue.document_finalization_lambda_failures.arn
}

output "document_version_hygiene_lambda_failure_queue_arn" {
  description = "Foundation SQS queue ARN for document version hygiene lambda failure queue arn."
  value       = aws_sqs_queue.document_version_hygiene_lambda_failures.arn
}

output "jwks_sync_lambda_failure_queue_arn" {
  description = "Foundation SQS queue ARN for jwks sync lambda failure queue arn."
  value       = aws_sqs_queue.jwks_sync_failures.arn
}

output "invitations_table_name" {
  description = "Foundation DynamoDB table name for invitations table name."
  value       = aws_dynamodb_table.invitations.name
}

output "frontend_bucket_arn" {
  description = "Private frontend bucket ARN when frontend hosting is enabled."
  value       = try(aws_s3_bucket.frontend[0].arn, null)
}

output "lambda_signing_artifacts_bucket_name" {
  description = "Name of the Foundation-owned private Lambda signing artifacts bucket."
  value       = aws_s3_bucket.lambda_signing_artifacts.id
}

output "ecs_application_log_group_name" {
  description = "Name of the Foundation-owned ECS application CloudWatch log group."
  value       = aws_cloudwatch_log_group.ecs_application.name
}

output "alb_security_group_id" {
  description = "Foundation interface value: alb_security_group_id."
  value       = aws_security_group.alb.id
}

output "api_gateway_vpc_link_security_group_id" {
  description = "Foundation interface value: api_gateway_vpc_link_security_group_id."
  value       = aws_security_group.api_gateway_vpc_link.id
}

output "application_bucket_regional_domain_name" {
  description = "Foundation interface value: application_bucket_regional_domain_name."
  value       = aws_s3_bucket.application.bucket_regional_domain_name
}

output "application_security_group_id" {
  description = "Foundation interface value: application_security_group_id."
  value       = aws_security_group.app.id
}

output "cloudtrail_log_group_name" {
  description = "Foundation interface value: cloudtrail_log_group_name."
  value       = aws_cloudwatch_log_group.cloudtrail.name
}

output "cloudtrail_sns_topic_name" {
  description = "Foundation interface value: cloudtrail_sns_topic_name."
  value       = aws_sns_topic.cloudtrail.name
}

output "cognito_user_pool_arn" {
  description = "Foundation interface value: cognito_user_pool_arn."
  value       = aws_cognito_user_pool.application.arn
}

output "document_cleanup_lambda_failure_queue_name" {
  description = "Foundation interface value: document_cleanup_lambda_failure_queue_name."
  value       = aws_sqs_queue.document_cleanup_lambda_failures.name
}

output "document_cleanup_scheduler_dlq_name" {
  description = "Foundation interface value: document_cleanup_scheduler_dlq_name."
  value       = aws_sqs_queue.document_cleanup_scheduler_dlq.name
}

output "document_expiry_lambda_failure_queue_name" {
  description = "Foundation interface value: document_expiry_lambda_failure_queue_name."
  value       = aws_sqs_queue.document_expiry_lambda_failures.name
}

output "document_expiry_scheduler_dlq_name" {
  description = "Foundation interface value: document_expiry_scheduler_dlq_name."
  value       = aws_sqs_queue.document_expiry_scheduler_dlq.name
}

output "document_finalization_lambda_failure_queue_name" {
  description = "Foundation interface value: document_finalization_lambda_failure_queue_name."
  value       = aws_sqs_queue.document_finalization_lambda_failures.name
}

output "document_finalization_scheduler_dlq_name" {
  description = "Foundation interface value: document_finalization_scheduler_dlq_name."
  value       = aws_sqs_queue.document_finalization_scheduler_dlq.name
}

output "document_version_hygiene_lambda_failure_queue_name" {
  description = "Foundation interface value: document_version_hygiene_lambda_failure_queue_name."
  value       = aws_sqs_queue.document_version_hygiene_lambda_failures.name
}

output "document_version_hygiene_scheduler_dlq_name" {
  description = "Foundation interface value: document_version_hygiene_scheduler_dlq_name."
  value       = aws_sqs_queue.document_version_hygiene_scheduler_dlq.name
}

output "ecs_cluster_id" {
  description = "Foundation interface value: ecs_cluster_id."
  value       = aws_ecs_cluster.application.id
}

output "ecs_tasks_security_group_id" {
  description = "Foundation interface value: ecs_tasks_security_group_id."
  value       = aws_security_group.ecs_tasks.id
}

output "frontend_bucket_regional_domain_name" {
  description = "Foundation interface value: frontend_bucket_regional_domain_name."
  value       = try(aws_s3_bucket.frontend[0].bucket_regional_domain_name, null)
}

output "identity_metadata_bucket_name" {
  description = "Foundation interface value: identity_metadata_bucket_name."
  value       = aws_s3_bucket.identity_metadata.id
}

output "jwks_scheduler_dlq_name" {
  description = "Foundation interface value: jwks_scheduler_dlq_name."
  value       = aws_sqs_queue.jwks_scheduler_failures.name
}

output "jwks_sync_failure_queue_arn" {
  description = "Foundation interface value: jwks_sync_failure_queue_arn."
  value       = aws_sqs_queue.jwks_sync_failures.arn
}

output "jwks_sync_failure_queue_name" {
  description = "Foundation interface value: jwks_sync_failure_queue_name."
  value       = aws_sqs_queue.jwks_sync_failures.name
}

output "private_subnet_a_id" {
  description = "Foundation interface value: private_subnet_a_id."
  value       = aws_subnet.private_a.id
}

output "private_subnet_b_id" {
  description = "Foundation interface value: private_subnet_b_id."
  value       = aws_subnet.private_b.id
}

output "s3_access_logs_bucket_arn" {
  description = "Foundation interface value: s3_access_logs_bucket_arn."
  value       = aws_s3_bucket.s3_access_logs.arn
}

output "s3_access_logs_bucket_name" {
  description = "Foundation interface value: s3_access_logs_bucket_name."
  value       = aws_s3_bucket.s3_access_logs.id
}

output "signer_signing_profile_version_arn" {
  description = "Foundation interface value: signer_signing_profile_version_arn."
  value       = aws_signer_signing_profile.lambda.version_arn
}

output "waf_log_group_arn" {
  description = "Foundation interface value: waf_log_group_arn."
  value       = aws_cloudwatch_log_group.waf.arn
}
