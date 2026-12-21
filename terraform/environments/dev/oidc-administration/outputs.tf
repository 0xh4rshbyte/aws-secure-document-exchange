

output "github_actions_oidc_provider_arn" {
  description = "ARN of the bootstrap-managed GitHub Actions OIDC provider, when enabled."
  value       = try(data.aws_iam_openid_connect_provider.github_actions[0].arn, null)
}
