# Resource blocks assigned to iam-governance.
# Extracted from original github-backend-image-publishing-iam.tf; original retained unchanged.

resource "aws_iam_role" "github_backend_image_publish" {
  count = var.enable_backend_image_publishing ? 1 : 0

  name        = "CloudSec-GitHubBackendImagePublishRole"
  description = "Allows the trusted GitHub Actions environment to publish backend images to the application ECR repository."

  permissions_boundary = var.github_backend_image_publish_boundary_arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "AllowBackendImagePublishingEnvironment"
        Effect = "Allow"

        Principal = {
          Federated = var.github_actions_oidc_provider_arn
        }

        Action = "sts:AssumeRoleWithWebIdentity"

        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            "token.actions.githubusercontent.com:sub" = local.github_backend_image_oidc_subject
          }
        }
      }
    ]
  })

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-GitHubBackendImagePublishRole"
  }
}

resource "aws_iam_role_policy" "github_backend_image_publish" {
  count = var.enable_backend_image_publishing ? 1 : 0

  name   = "CloudSec-GitHubBackendImagePublishPolicy"
  role   = aws_iam_role.github_backend_image_publish[0].id
  policy = jsonencode(module.shared_iam_policy_documents.github_backend_image_permissions)
}
