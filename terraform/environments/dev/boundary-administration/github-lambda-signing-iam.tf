# Resource blocks assigned to boundary-administration.
# Extracted from original github-lambda-signing-iam.tf; original retained unchanged.

resource "aws_iam_policy" "github_lambda_signing_boundary" {
  count = var.enable_lambda_signing ? 1 : 0

  name        = "CloudSec-GitHubLambdaSigningBoundary"
  description = "Maximum permissions boundary for the GitHub Lambda artifact signing workflow."

  policy = jsonencode(module.shared_iam_policy_documents.github_lambda_signing_permissions)

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-GitHubLambdaSigningBoundary"
  }
}
