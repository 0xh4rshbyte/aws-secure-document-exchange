# Resource blocks assigned to oidc-administration.
# Extracted from original github-frontend-deployment-iam.tf; original retained unchanged.

data "aws_iam_openid_connect_provider" "github_actions" {
  count = (var.enable_frontend_hosting || var.enable_lambda_signing || var.enable_backend_image_publishing) ? 1 : 0
  url   = "https://token.actions.githubusercontent.com"
}
