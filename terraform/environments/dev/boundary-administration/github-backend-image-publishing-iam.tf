# Resource blocks assigned to boundary-administration.
# Extracted from original github-backend-image-publishing-iam.tf; original retained unchanged.

resource "aws_iam_policy" "github_backend_image_publish_boundary" {
  count = var.enable_backend_image_publishing ? 1 : 0

  name        = "CloudSec-GitHubBackendImagePublishBoundary"
  description = "Maximum permissions boundary for GitHub Actions backend image publishing."

  policy = jsonencode(module.shared_iam_policy_documents.github_backend_image_permissions)

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-GitHubBackendImagePublishBoundary"
  }
}
