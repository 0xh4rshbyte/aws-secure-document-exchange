output "cloudtrail_cloudwatch_permissions_json" {
  description = "Shared IAM policy document: cloudtrail_cloudwatch_permissions_json."
  value       = try(local.cloudtrail_cloudwatch_permissions_json, null)
}
output "api_gateway_cloudwatch_permissions_json" {
  description = "Shared IAM policy document: api_gateway_cloudwatch_permissions_json."
  value       = try(local.api_gateway_cloudwatch_permissions_json, null)
}
output "document_cleanup_lambda_permissions_json" {
  description = "Shared IAM policy document: document_cleanup_lambda_permissions_json."
  value       = try(local.document_cleanup_lambda_permissions_json, null)
}
output "document_cleanup_scheduler_permissions_json" {
  description = "Shared IAM policy document: document_cleanup_scheduler_permissions_json."
  value       = try(local.document_cleanup_scheduler_permissions_json, null)
}
output "document_expiry_lambda_permissions_json" {
  description = "Shared IAM policy document: document_expiry_lambda_permissions_json."
  value       = try(local.document_expiry_lambda_permissions_json, null)
}
output "document_expiry_scheduler_permissions_json" {
  description = "Shared IAM policy document: document_expiry_scheduler_permissions_json."
  value       = try(local.document_expiry_scheduler_permissions_json, null)
}
output "document_finalization_lambda_permissions_json" {
  description = "Shared IAM policy document: document_finalization_lambda_permissions_json."
  value       = try(local.document_finalization_lambda_permissions_json, null)
}
output "document_finalization_scheduler_permissions_json" {
  description = "Shared IAM policy document: document_finalization_scheduler_permissions_json."
  value       = try(local.document_finalization_scheduler_permissions_json, null)
}
output "document_version_hygiene_lambda_permissions_json" {
  description = "Shared IAM policy document: document_version_hygiene_lambda_permissions_json."
  value       = try(local.document_version_hygiene_lambda_permissions_json, null)
}
output "document_version_hygiene_scheduler_permissions_json" {
  description = "Shared IAM policy document: document_version_hygiene_scheduler_permissions_json."
  value       = try(local.document_version_hygiene_scheduler_permissions_json, null)
}
output "ec2_ssm_permissions_json" {
  description = "Shared IAM policy document: ec2_ssm_permissions_json."
  value       = try(local.ec2_ssm_permissions_json, null)
}
output "ecs_execution_permissions_json" {
  description = "Shared IAM policy document: ecs_execution_permissions_json."
  value       = try(local.ecs_execution_permissions_json, null)
}
output "ecs_application_permissions_json" {
  description = "Shared IAM policy document: ecs_application_permissions_json."
  value       = try(local.ecs_application_permissions_json, null)
}
output "github_backend_image_permissions" {
  description = "Shared IAM policy document: github_backend_image_permissions."
  value       = try(local.github_backend_image_permissions, null)
}
output "github_lambda_signing_permissions" {
  description = "Shared IAM policy document: github_lambda_signing_permissions."
  value       = try(local.github_lambda_signing_permissions, null)
}
output "jwks_sync_lambda_permissions_json" {
  description = "Shared IAM policy document: jwks_sync_lambda_permissions_json."
  value       = try(local.jwks_sync_lambda_permissions_json, null)
}
output "jwks_scheduler_permissions_json" {
  description = "Shared IAM policy document: jwks_scheduler_permissions_json."
  value       = try(local.jwks_scheduler_permissions_json, null)
}
output "tenant_admin_provisioner_policy_json" {
  description = "Shared IAM policy document: tenant_admin_provisioner_policy_json."
  value       = try(local.tenant_admin_provisioner_policy_json, null)
}
