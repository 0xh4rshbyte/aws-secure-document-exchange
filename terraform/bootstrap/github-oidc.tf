resource "aws_iam_openid_connect_provider" "github_actions" {
  url = "https://token.actions.githubusercontent.com"

  client_id_list = [
    "sts.amazonaws.com"
  ]

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    Name        = "CloudSec-GitHubActions-OIDC"
    ManagedBy   = "Terraform"
  }
}
