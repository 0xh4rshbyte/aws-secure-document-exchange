output "terraform_state_bucket_name" {
  description = "Dedicated S3 bucket for Terraform state."
  value       = aws_s3_bucket.terraform_state.bucket
}

output "terraform_state_bucket_arn" {
  description = "ARN of the dedicated Terraform state bucket."
  value       = aws_s3_bucket.terraform_state.arn
}

output "terraform_state_region" {
  description = "AWS region containing the Terraform state bucket."
  value       = var.aws_region
}

output "dev_state_keys" {
  description = "Remote state keys for the five independent development roots."
  value       = local.terraform_state_keys
}

output "github_actions_oidc_provider_arn" {
  description = "Shared GitHub Actions OIDC provider ARN."
  value       = aws_iam_openid_connect_provider.github_actions.arn
}

output "terraform_plan_role_arn" {
  description = "GitHub Actions role ARN for Terraform plan."
  value       = aws_iam_role.terraform_plan.arn
}

output "terraform_apply_role_arn" {
  description = "GitHub Actions role ARN for approved development Terraform apply."
  value       = aws_iam_role.terraform_apply.arn
}
