# Resource blocks assigned to iam-governance.
# Extracted from original github-frontend-deployment-iam.tf; original retained unchanged.

resource "aws_iam_role" "github_frontend_deploy" {
  count                = var.enable_frontend_hosting ? 1 : 0
  name                 = "CloudSec-GitHubFrontendDeployRole"
  description          = "Allows the trusted GitHub Actions workflow to deploy frontend assets."
  permissions_boundary = var.github_frontend_deploy_boundary_arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "AllowTrustedGitHubEnvironment"
        Effect = "Allow"

        Principal = {
          Federated = var.github_actions_oidc_provider_arn
        }

        Action = "sts:AssumeRoleWithWebIdentity"

        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            "token.actions.githubusercontent.com:sub" = local.github_frontend_oidc_subject
          }
        }
      }
    ]
  })

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-GitHubFrontendDeployRole"
  }
}
