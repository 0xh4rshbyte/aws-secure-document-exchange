# Resource blocks assigned to iam-governance.
# Extracted from original github-lambda-signing-iam.tf; original retained unchanged.

resource "aws_iam_role" "github_lambda_signing" {
  count = var.enable_lambda_signing ? 1 : 0

  name        = "CloudSec-GitHubLambdaSigningRole"
  description = "Uploads unsigned Lambda packages and requests signing with the approved AWS Signer profile."

  permissions_boundary = var.github_lambda_signing_boundary_arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "AllowLambdaSigningGitHubEnvironment"
        Effect = "Allow"

        Principal = {
          Federated = var.github_actions_oidc_provider_arn
        }

        Action = "sts:AssumeRoleWithWebIdentity"

        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            "token.actions.githubusercontent.com:sub" = local.github_lambda_signing_oidc_subject
          }
        }
      }
    ]
  })

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-GitHubLambdaSigningRole"
  }
}

resource "aws_iam_role_policy" "github_lambda_signing" {
  count = var.enable_lambda_signing ? 1 : 0

  name   = "CloudSec-GitHubLambdaSigningPolicy"
  role   = aws_iam_role.github_lambda_signing[0].id
  policy = jsonencode(module.shared_iam_policy_documents.github_lambda_signing_permissions)
}
