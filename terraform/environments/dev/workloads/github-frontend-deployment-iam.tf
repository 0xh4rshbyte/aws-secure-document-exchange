# Frontend deployment permissions are attached here because this root
# owns the CloudFront distribution and can scope invalidation to its exact ARN.

resource "aws_iam_role_policy" "github_frontend_deploy" {
  count = var.enable_frontend_hosting ? 1 : 0
  name  = "CloudSec-GitHubFrontendDeployPolicy"
  role  = var.github_frontend_deploy_role_name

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
        Resource = "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:distribution/${aws_cloudfront_distribution.frontend[0].id}"
      }
    ]
  })
}
