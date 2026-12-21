output "cloudtrail_cloudwatch_role_arn" {
  description = "IAM role used by CloudTrail to publish events to CloudWatch Logs."
  value       = aws_iam_role.cloudtrail_cloudwatch.arn
  depends_on = [
    aws_iam_role_policy.cloudtrail_cloudwatch,
  ]
}

output "github_backend_image_publish_role_arn" {
  description = "IAM role assumed by the protected GitHub backend image publishing workflow."
  value       = var.enable_backend_image_publishing ? aws_iam_role.github_backend_image_publish[0].arn : null
  depends_on = [
    aws_iam_role_policy.github_backend_image_publish,
  ]
}

output "github_frontend_deploy_role_arn" {
  description = "IAM role assumed by the trusted GitHub frontend deployment workflow."
  value       = var.enable_frontend_hosting ? aws_iam_role.github_frontend_deploy[0].arn : null
}

output "github_lambda_signing_role_arn" {
  description = "IAM role assumed by the protected GitHub Lambda signing environment."
  value       = var.enable_lambda_signing ? aws_iam_role.github_lambda_signing[0].arn : null
  depends_on = [
    aws_iam_role_policy.github_lambda_signing,
  ]
}

output "ec2_iam_role_arn" {
  description = "IAM role ARN assigned to EC2 instances."
  value       = aws_iam_role.ec2_ssm.arn
  depends_on = [
    aws_iam_role_policy.ec2_ecs_agent,
    aws_iam_role_policy_attachment.ec2_ssm_core,
  ]
}

output "ec2_instance_profile_name" {
  description = "Instance profile used by EC2 instances."
  value       = aws_iam_instance_profile.ec2_ssm.name
  depends_on = [
    aws_iam_instance_profile.ec2_ssm,
    aws_iam_role_policy.ec2_ecs_agent,
    aws_iam_role_policy_attachment.ec2_ssm_core,
  ]
}

output "tenant_admin_provisioner_role_arn" {
  description = "IAM role ARN for controlled initial tenant administrator provisioning."
  value       = aws_iam_role.tenant_admin_provisioner.arn
  depends_on = [
    aws_iam_role_policy.tenant_admin_provisioner,
  ]
}

output "tenant_admin_provisioner_role_name" {
  description = "IAM role name for controlled initial tenant administrator provisioning."
  value       = aws_iam_role.tenant_admin_provisioner.name
}


output "api_gateway_cloudwatch_role_arn" {
  description = "IAM role ARN for api gateway cloudwatch."
  value       = aws_iam_role.api_gateway_cloudwatch.arn
  depends_on = [
    aws_iam_role_policy_attachment.api_gateway_cloudwatch,
  ]
}


output "document_cleanup_lambda_role_arn" {
  description = "IAM role ARN for document cleanup lambda."
  value       = aws_iam_role.document_cleanup_lambda.arn
  depends_on = [
    aws_iam_role_policy.document_cleanup_lambda,
  ]
}


output "document_cleanup_scheduler_role_arn" {
  description = "IAM role ARN for document cleanup scheduler."
  value       = aws_iam_role.document_cleanup_scheduler.arn
  depends_on = [
    aws_iam_role_policy.document_cleanup_scheduler,
  ]
}


output "document_expiry_lambda_role_arn" {
  description = "IAM role ARN for document expiry lambda."
  value       = aws_iam_role.document_expiry_lambda.arn
  depends_on = [
    aws_iam_role_policy.document_expiry_lambda,
  ]
}


output "document_expiry_scheduler_role_arn" {
  description = "IAM role ARN for document expiry scheduler."
  value       = aws_iam_role.document_expiry_scheduler.arn
  depends_on = [
    aws_iam_role_policy.document_expiry_scheduler,
  ]
}


output "document_finalization_lambda_role_arn" {
  description = "IAM role ARN for document finalization lambda."
  value       = aws_iam_role.document_finalization_lambda.arn
  depends_on = [
    aws_iam_role_policy.document_finalization_lambda,
  ]
}


output "document_finalization_scheduler_role_arn" {
  description = "IAM role ARN for document finalization scheduler."
  value       = aws_iam_role.document_finalization_scheduler.arn
  depends_on = [
    aws_iam_role_policy.document_finalization_scheduler,
  ]
}


output "document_version_hygiene_lambda_role_arn" {
  description = "IAM role ARN for document version hygiene lambda."
  value       = aws_iam_role.document_version_hygiene_lambda.arn
  depends_on = [
    aws_iam_role_policy.document_version_hygiene_lambda,
  ]
}


output "document_version_hygiene_scheduler_role_arn" {
  description = "IAM role ARN for document version hygiene scheduler."
  value       = aws_iam_role.document_version_hygiene_scheduler.arn
  depends_on = [
    aws_iam_role_policy.document_version_hygiene_scheduler,
  ]
}


output "ecs_task_role_arn" {
  description = "IAM role ARN for ecs task."
  value       = aws_iam_role.ecs_task.arn
  depends_on = [
    aws_iam_role_policy.ecs_application_permissions,
  ]
}


output "ecs_task_execution_role_arn" {
  description = "IAM role ARN for ecs task execution."
  value       = aws_iam_role.ecs_task_execution.arn
  depends_on = [
    aws_iam_role_policy.ecs_task_execution_permissions,
  ]
}


output "jwks_scheduler_role_arn" {
  description = "IAM role ARN for jwks scheduler."
  value       = aws_iam_role.jwks_scheduler.arn
  depends_on = [
    aws_iam_role_policy.jwks_scheduler,
  ]
}


output "jwks_sync_lambda_role_arn" {
  description = "IAM role ARN for jwks sync lambda."
  value       = aws_iam_role.jwks_sync_lambda.arn
  depends_on = [
    aws_iam_role_policy.jwks_sync_lambda,
  ]
}

output "ec2_ssm_role_arn" {
  description = "IAM role ARN assigned to EC2 instances."
  value       = aws_iam_role.ec2_ssm.arn
  depends_on = [
    aws_iam_role_policy.ec2_ecs_agent,
    aws_iam_role_policy_attachment.ec2_ssm_core,
  ]
}


output "github_frontend_deploy_role_name" {
  description = "IAM role name used by the Workloads frontend deployment policy."
  value       = var.enable_frontend_hosting ? aws_iam_role.github_frontend_deploy[0].name : null
}
