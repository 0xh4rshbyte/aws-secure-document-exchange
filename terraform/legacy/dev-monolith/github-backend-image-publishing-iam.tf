# ============================================================
# GITHUB ACTIONS OIDC - BACKEND ECR IMAGE PUBLISHING
# ============================================================

locals {
  github_backend_image_oidc_subject = (
    "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:backend-image-publish"
  )

  github_backend_image_permissions = {
    Version = "2012-10-17"

    Statement = [
      {
        Sid      = "ECRAuthentication"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "PublishApplicationImages"
        Effect = "Allow"

        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:DescribeImages"
        ]

        Resource = aws_ecr_repository.document_api.arn
      }
    ]
  }
}

resource "aws_iam_policy" "github_backend_image_publish_boundary" {
  count       = var.enable_backend_image_publishing ? 1 : 0
  name        = "CloudSec-GitHubBackendImagePublishBoundary"
  description = "Permissions boundary for the GitHub Actions backend ECR image publishing role."
  policy      = jsonencode(local.github_backend_image_permissions)

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-GitHubBackendImagePublishBoundary"
  }
}

resource "aws_iam_role" "github_backend_image_publish" {
  count = var.enable_backend_image_publishing ? 1 : 0

  name        = "CloudSec-GitHubBackendImagePublishRole"
  description = "Allows the trusted GitHub Actions environment to publish backend images to the application ECR repository."

  permissions_boundary = aws_iam_policy.github_backend_image_publish_boundary[0].arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "AllowBackendImagePublishingEnvironment"
        Effect = "Allow"

        Principal = {
          Federated = data.aws_iam_openid_connect_provider.github_actions[0].arn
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
  policy = jsonencode(local.github_backend_image_permissions)
}

output "github_backend_image_publish_role_arn" {
  description = "IAM role assumed by the protected GitHub backend image publishing workflow."
  value       = var.enable_backend_image_publishing ? aws_iam_role.github_backend_image_publish[0].arn : null
}

output "github_backend_image_publish_boundary_arn" {
  description = "Permissions boundary limiting GitHub backend image publishing access."
  value       = var.enable_backend_image_publishing ? aws_iam_policy.github_backend_image_publish_boundary[0].arn : null
}
