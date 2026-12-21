# Resource blocks assigned to boundary-administration.
# Extracted from original github-frontend-deployment-iam.tf; original retained unchanged.

resource "aws_iam_policy" "github_frontend_deploy_boundary" {
  count       = var.enable_frontend_hosting ? 1 : 0
  name        = "CloudSec-GitHubFrontendDeployBoundary"
  description = "Maximum permissions boundary for GitHub frontend deployments."

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-GitHubFrontendDeployBoundary"
  }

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

        Resource = "${var.frontend_bucket_arn}/*"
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
}
