# ============================================================
# GITHUB ACTIONS OIDC - FRONTEND DEPLOYMENT
# ============================================================

locals {
  github_frontend_oidc_subject = (
    "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:ref:refs/heads/main"
  )

  github_frontend_bucket_arn = (
    var.enable_frontend_hosting
    ? aws_s3_bucket.frontend[0].arn
    : "arn:aws:s3:::frontend-hosting-disabled"
  )

  github_frontend_distribution_arn = (
    var.enable_frontend_hosting
    ? aws_cloudfront_distribution.frontend[0].arn
    : "arn:aws:cloudfront::${data.aws_caller_identity.current.account_id}:distribution/FRONTEND-HOSTING-DISABLED"
  )
}

# ============================================================
# GITHUB OIDC IDENTITY PROVIDER
# ============================================================

data "aws_iam_openid_connect_provider" "github_actions" {
  count = (
    var.enable_frontend_hosting ||
    var.enable_lambda_signing ||
    var.enable_backend_image_publishing
  ) ? 1 : 0

  url = "https://token.actions.githubusercontent.com"
}

# ============================================================
# DEPLOYMENT PERMISSIONS BOUNDARY
# ============================================================

resource "aws_iam_policy" "github_frontend_deploy_boundary" {
  count       = var.enable_frontend_hosting ? 1 : 0
  name        = "CloudSec-GitHubFrontendDeployBoundary"
  description = "Permissions boundary for the GitHub Actions frontend deployment role."

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid      = "FrontendObjectDeployment"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:AbortMultipartUpload"]
        Resource = "${local.github_frontend_bucket_arn}/*"
      },
      {
        Sid      = "FrontendCloudFrontInvalidation"
        Effect   = "Allow"
        Action   = ["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"]
        Resource = "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:distribution/*"

        Condition = {
          StringEquals = {
            "aws:ResourceTag/Project"     = "AWS-Secure-Infrastructure"
            "aws:ResourceTag/Environment" = "dev"
          }
        }
      }
    ]
  })

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-GitHubFrontendDeployBoundary"
  }
}

# ============================================================
# GITHUB ACTIONS TRUST POLICY
# ============================================================

resource "aws_iam_role" "github_frontend_deploy" {
  count                = var.enable_frontend_hosting ? 1 : 0
  name                 = "CloudSec-GitHubFrontendDeployRole"
  description          = "Allows the trusted GitHub Actions workflow to deploy frontend assets."
  permissions_boundary = aws_iam_policy.github_frontend_deploy_boundary[0].arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "AllowTrustedGitHubMainBranch"
        Effect = "Allow"

        Principal = {
          Federated = data.aws_iam_openid_connect_provider.github_actions[0].arn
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
}

# ============================================================
# ACTUAL DEPLOYMENT PERMISSIONS
# A permissions boundary limits these permissions; it does not
# grant permissions by itself.
# ============================================================

resource "aws_iam_role_policy" "github_frontend_deploy" {
  count = var.enable_frontend_hosting ? 1 : 0
  name  = "CloudSec-GitHubFrontendDeployPolicy"
  role  = aws_iam_role.github_frontend_deploy[0].id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "FrontendObjectDeployment"
        Effect = "Allow"

        Action = [
          "s3:PutObject",
          "s3:AbortMultipartUpload"
        ]

        Resource = "${local.github_frontend_bucket_arn}/*"
      },
      {
        Sid      = "FrontendCloudFrontInvalidation"
        Effect   = "Allow"
        Action   = ["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"]
        Resource = local.github_frontend_distribution_arn
      }
    ]
  })
}

# ============================================================
# OUTPUTS
# ============================================================

output "github_frontend_deploy_role_arn" {
  description = "IAM role assumed by the trusted GitHub frontend deployment workflow."
  value       = var.enable_frontend_hosting ? aws_iam_role.github_frontend_deploy[0].arn : null
}

output "github_frontend_deploy_boundary_arn" {
  description = "Permissions boundary limiting GitHub frontend deployment access."
  value       = var.enable_frontend_hosting ? aws_iam_policy.github_frontend_deploy_boundary[0].arn : null
}
