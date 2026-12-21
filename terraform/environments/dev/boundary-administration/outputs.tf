output "github_backend_image_publish_boundary_arn" {
  description = "Permissions boundary limiting GitHub backend image publishing access."
  value       = var.enable_backend_image_publishing ? aws_iam_policy.github_backend_image_publish_boundary[0].arn : null
}

output "github_frontend_deploy_boundary_arn" {
  description = "Permissions boundary limiting GitHub frontend deployment access."
  value       = var.enable_frontend_hosting ? aws_iam_policy.github_frontend_deploy_boundary[0].arn : null
}

output "github_lambda_signing_boundary_arn" {
  description = "Permissions boundary for the GitHub Lambda signing role."
  value       = var.enable_lambda_signing ? aws_iam_policy.github_lambda_signing_boundary[0].arn : null
}

output "boundary_api_gateway_cloudwatch_arn" {
  description = "Permissions boundary ARN for boundary api gateway cloudwatch arn."
  value       = aws_iam_policy.boundary_api_gateway_cloudwatch.arn
}

output "boundary_cloudtrail_cloudwatch_arn" {
  description = "Permissions boundary ARN for boundary cloudtrail cloudwatch arn."
  value       = aws_iam_policy.boundary_cloudtrail_cloudwatch.arn
}

output "boundary_document_cleanup_lambda_arn" {
  description = "Permissions boundary ARN for boundary document cleanup lambda arn."
  value       = aws_iam_policy.boundary_document_cleanup_lambda.arn
}

output "boundary_document_cleanup_scheduler_arn" {
  description = "Permissions boundary ARN for boundary document cleanup scheduler arn."
  value       = aws_iam_policy.boundary_document_cleanup_scheduler.arn
}

output "boundary_document_expiry_lambda_arn" {
  description = "Permissions boundary ARN for boundary document expiry lambda arn."
  value       = aws_iam_policy.boundary_document_expiry_lambda.arn
}

output "boundary_document_expiry_scheduler_arn" {
  description = "Permissions boundary ARN for boundary document expiry scheduler arn."
  value       = aws_iam_policy.boundary_document_expiry_scheduler.arn
}

output "boundary_document_finalization_lambda_arn" {
  description = "Permissions boundary ARN for boundary document finalization lambda arn."
  value       = aws_iam_policy.boundary_document_finalization_lambda.arn
}

output "boundary_document_finalization_scheduler_arn" {
  description = "Permissions boundary ARN for boundary document finalization scheduler arn."
  value       = aws_iam_policy.boundary_document_finalization_scheduler.arn
}

output "boundary_document_version_hygiene_lambda_arn" {
  description = "Permissions boundary ARN for boundary document version hygiene lambda arn."
  value       = aws_iam_policy.boundary_document_version_hygiene_lambda.arn
}

output "boundary_document_version_hygiene_scheduler_arn" {
  description = "Permissions boundary ARN for boundary document version hygiene scheduler arn."
  value       = aws_iam_policy.boundary_document_version_hygiene_scheduler.arn
}

output "boundary_ec2_ssm_arn" {
  description = "Permissions boundary ARN for boundary ec2 ssm arn."
  value       = aws_iam_policy.boundary_ec2_ssm.arn
}

output "boundary_jwks_scheduler_arn" {
  description = "Permissions boundary ARN for boundary jwks scheduler arn."
  value       = aws_iam_policy.boundary_jwks_scheduler.arn
}

output "boundary_jwks_sync_lambda_arn" {
  description = "Permissions boundary ARN for boundary jwks sync lambda arn."
  value       = aws_iam_policy.boundary_jwks_sync_lambda.arn
}

output "boundary_tenant_admin_provisioner_arn" {
  description = "Permissions boundary ARN for boundary tenant admin provisioner arn."
  value       = aws_iam_policy.boundary_tenant_admin_provisioner.arn
}

output "boundary_ecs_execution_arn" {
  description = "Permissions boundary ARN for boundary ecs execution arn."
  value       = aws_iam_policy.boundary_ecs_execution.arn
}

output "boundary_ecs_task_arn" {
  description = "Permissions boundary ARN for boundary ecs task arn."
  value       = aws_iam_policy.boundary_ecs_task.arn
}
