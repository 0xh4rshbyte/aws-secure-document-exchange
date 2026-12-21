# ============================================================
# GITHUB ACTIONS OIDC - LAMBDA ARTIFACT SIGNING
# ============================================================

locals {
  github_lambda_signing_oidc_subject = (
    "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:lambda-signing"
  )

  github_lambda_signing_profile_arn = regex(
    "^(.*)/[^/]+$",
    aws_signer_signing_profile.lambda.version_arn
  )[0]

  github_lambda_signing_profile_version_id = regex(
    "([^/]+)$",
    aws_signer_signing_profile.lambda.version_arn
  )[0]

  github_lambda_signing_job_arn = (
    "arn:${data.aws_partition.current.partition}:signer:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:/signing-jobs/*"
  )

  github_lambda_signing_permissions = {
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "UploadUnsignedReleasePackages"
        Effect = "Allow"
        Action = ["s3:PutObject"]
        Resource = (
          "${aws_s3_bucket.lambda_signing_artifacts.arn}/unsigned/*"
        )
      },
      {
        Sid    = "ReadVerifiedSignedArtifacts"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion"
        ]
        Resource = "${aws_s3_bucket.lambda_signing_artifacts.arn}/signed/*"
      },
      {
        Sid      = "StartSigningWithApprovedProfileVersion"
        Effect   = "Allow"
        Action   = ["signer:StartSigningJob"]
        Resource = local.github_lambda_signing_profile_arn

        Condition = {
          StringEquals = {
            "signer:ProfileVersion" = local.github_lambda_signing_profile_version_id
          }
        }
      },
      {
        Sid      = "ReadApprovedSigningProfile"
        Effect   = "Allow"
        Action   = ["signer:GetSigningProfile"]
        Resource = local.github_lambda_signing_profile_arn

        Condition = {
          StringEquals = {
            "signer:ProfileVersion" = local.github_lambda_signing_profile_version_id
          }
        }
      },
      {
        Sid      = "InspectSigningJobs"
        Effect   = "Allow"
        Action   = ["signer:DescribeSigningJob"]
        Resource = local.github_lambda_signing_job_arn
      }
    ]
  }
}

resource "aws_iam_policy" "github_lambda_signing_boundary" {
  count       = var.enable_lambda_signing ? 1 : 0
  name        = "CloudSec-GitHubLambdaSigningBoundary"
  description = "Permissions boundary for the GitHub Actions Lambda artifact signing role."
  policy      = jsonencode(local.github_lambda_signing_permissions)

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-GitHubLambdaSigningBoundary"
  }
}

resource "aws_iam_role" "github_lambda_signing" {
  count = var.enable_lambda_signing ? 1 : 0

  name        = "CloudSec-GitHubLambdaSigningRole"
  description = "Uploads unsigned Lambda packages and requests signing with the approved AWS Signer profile."

  permissions_boundary = aws_iam_policy.github_lambda_signing_boundary[0].arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "AllowLambdaSigningGitHubEnvironment"
        Effect = "Allow"

        Principal = {
          Federated = data.aws_iam_openid_connect_provider.github_actions[0].arn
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
  policy = jsonencode(local.github_lambda_signing_permissions)
}

output "github_lambda_signing_role_arn" {
  description = "IAM role assumed by the protected GitHub Lambda signing environment."
  value       = var.enable_lambda_signing ? aws_iam_role.github_lambda_signing[0].arn : null
}

output "github_lambda_signing_boundary_arn" {
  description = "Permissions boundary for the GitHub Lambda signing role."
  value       = var.enable_lambda_signing ? aws_iam_policy.github_lambda_signing_boundary[0].arn : null
}
