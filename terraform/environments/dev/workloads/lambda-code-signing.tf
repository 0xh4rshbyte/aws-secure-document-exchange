# Resource blocks assigned to workloads.
# Extracted from original lambda-code-signing.tf; original retained unchanged.

resource "aws_lambda_code_signing_config" "application" {
  description = "Enforce trusted AWS Signer signatures for application Lambda deployment packages"

  allowed_publishers {
    signing_profile_version_arns = [
      var.signer_signing_profile_version_arn
    ]
  }

  policies {
    untrusted_artifact_on_deployment = "Enforce"
  }

  tags = {
    Name        = "cloudsec-lambda-code-signing"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
