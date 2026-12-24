
mock_provider "aws" {
  mock_data "aws_iam_openid_connect_provider" {
    defaults = {
      arn            = "arn:aws:iam::117088935455:oidc-provider/token.actions.githubusercontent.com"
      url            = "https://token.actions.githubusercontent.com"
      client_id_list = ["sts.amazonaws.com"]
      tags = {
        Project     = "AWS-Secure-Infrastructure"
        Environment = "bootstrap"
        Name        = "CloudSec-GitHubActions-OIDC"
        ManagedBy   = "Terraform"
      }
    }
  }

  mock_data "aws_s3_object" {
    defaults = {
      version_id = "test-signed-version-001"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Effect    = "Allow"
            Principal = { AWS = "*" }
            Action    = "*"
            Resource  = "*"
          }
        ]
      })
    }
  }

  mock_data "aws_acm_certificate" {
    defaults = {
      arn    = "arn:aws:acm:ap-south-1:117088935455:certificate/12345678-1234-1234-1234-123456789012"
      domain = "alb.cloudsec.internal"
    }
  }

  mock_data "aws_iam_policy" {
    defaults = {
      arn = "arn:aws:iam::123456789012:policy/mock-boundary"
    }
  }
}

override_data {
  target = data.aws_caller_identity.current

  values = {
    account_id = "117088935455"
  }
}

override_data {
  target = data.aws_region.current

  values = {
    region = "ap-south-1"
  }
}

override_resource {
  target          = aws_ecr_repository.document_api
  override_during = plan

  values = {
    id             = "cloudsec-document-api"
    name           = "cloudsec-document-api"
    arn            = "arn:aws:ecr:ap-south-1:117088935455:repository/cloudsec-document-api"
    repository_url = "117088935455.dkr.ecr.ap-south-1.amazonaws.com/cloudsec-document-api"
  }
}


override_resource {
  target          = aws_iam_policy.github_backend_image_publish_boundary
  override_during = plan

  values = {
    arn = "arn:aws:iam::117088935455:policy/CloudSec-GitHubBackendImagePublishBoundary"
  }
}

override_resource {
  target          = aws_iam_role.github_backend_image_publish
  override_during = plan

  values = {
    arn                  = "arn:aws:iam::117088935455:role/CloudSec-GitHubBackendImagePublishRole"
    permissions_boundary = "arn:aws:iam::117088935455:policy/CloudSec-GitHubBackendImagePublishBoundary"

    assume_role_policy = jsonencode({
      Version = "2012-10-17"

      Statement = [
        {
          Sid    = "AllowBackendImagePublishingEnvironment"
          Effect = "Allow"

          Principal = {
            Federated = "arn:aws:iam::117088935455:oidc-provider/token.actions.githubusercontent.com"
          }

          Action = "sts:AssumeRoleWithWebIdentity"

          Condition = {
            StringEquals = {
              "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
              "token.actions.githubusercontent.com:sub" = "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:backend-image-publish"
            }
          }
        }
      ]
    })
  }
}

override_resource {
  target          = aws_iam_role_policy.github_backend_image_publish
  override_during = plan

  values = {}
}

run "backend_image_publishing_disabled" {
  command = plan

  variables {
    enable_backend_image_publishing = false
    enable_frontend_hosting         = false
    enable_lambda_signing           = false
    lambda_release_manifest_path    = "tests/fixtures/lambda-release-manifest.json"
  }

  assert {
    condition = (
      length(aws_iam_role.github_backend_image_publish) == 0 &&
      length(aws_iam_policy.github_backend_image_publish_boundary) == 0 &&
      length(aws_iam_role_policy.github_backend_image_publish) == 0 &&
      length(data.aws_iam_openid_connect_provider.github_actions) == 0 &&
      output.github_backend_image_publish_role_arn == null &&
      output.github_backend_image_publish_boundary_arn == null
    )

    error_message = "Disabling backend image publishing must create no publishing IAM resources or GitHub OIDC provider when all OIDC features are disabled."
  }
}

run "backend_image_publishing_enabled" {
  command = plan

  variables {
    enable_backend_image_publishing = true
    enable_frontend_hosting         = false
    enable_lambda_signing           = false
    lambda_release_manifest_path    = "tests/fixtures/lambda-release-manifest.json"
  }

  assert {
    condition = (
      length(aws_iam_role.github_backend_image_publish) == 1 &&
      length(aws_iam_policy.github_backend_image_publish_boundary) == 1 &&
      length(aws_iam_role_policy.github_backend_image_publish) == 1 &&
      length(data.aws_iam_openid_connect_provider.github_actions) == 1
    )

    error_message = "Enabling backend image publishing must create its role, permissions boundary, inline policy, and reference the shared bootstrap-owned GitHub OIDC provider."
  }

  assert {
    condition = (
      local.github_backend_image_oidc_subject ==
      "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:backend-image-publish" &&
      jsondecode(aws_iam_role.github_backend_image_publish[0].assume_role_policy).Statement[0].Principal.Federated ==
      data.aws_iam_openid_connect_provider.github_actions[0].arn &&
      jsondecode(aws_iam_role.github_backend_image_publish[0].assume_role_policy).Statement[0].Action ==
      "sts:AssumeRoleWithWebIdentity" &&
      jsondecode(aws_iam_role.github_backend_image_publish[0].assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] ==
      "sts.amazonaws.com" &&
      jsondecode(aws_iam_role.github_backend_image_publish[0].assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] ==
      local.github_backend_image_oidc_subject
    )

    error_message = "The backend publishing role must trust only the exact GitHub repository environment and the STS audience."
  }

  assert {
    condition = (
      aws_iam_role.github_backend_image_publish[0].permissions_boundary ==
      aws_iam_policy.github_backend_image_publish_boundary[0].arn &&
      jsondecode(aws_iam_policy.github_backend_image_publish_boundary[0].policy) ==
      local.github_backend_image_permissions &&
      jsondecode(aws_iam_role_policy.github_backend_image_publish[0].policy) ==
      local.github_backend_image_permissions
    )

    error_message = "The publishing role must use the dedicated boundary, and its inline policy must match that boundary."
  }

  assert {
    condition = (
      length(local.github_backend_image_permissions.Statement) == 2 &&
      local.github_backend_image_permissions.Statement[0].Sid == "ECRAuthentication" &&
      local.github_backend_image_permissions.Statement[0].Resource == "*" &&
      toset(local.github_backend_image_permissions.Statement[0].Action) ==
      toset(["ecr:GetAuthorizationToken"]) &&
      local.github_backend_image_permissions.Statement[1].Sid == "PublishApplicationImages" &&
      local.github_backend_image_permissions.Statement[1].Resource ==
      aws_ecr_repository.document_api.arn &&
      toset(local.github_backend_image_permissions.Statement[1].Action) ==
      toset([
        "ecr:BatchCheckLayerAvailability",
        "ecr:InitiateLayerUpload",
        "ecr:UploadLayerPart",
        "ecr:CompleteLayerUpload",
        "ecr:PutImage",
        "ecr:DescribeImages",
        "ecr:BatchGetImage"
      ])
    )

    error_message = "The publishing permissions must contain only the required ECR authentication and repository-scoped image publishing actions."
  }

  assert {
    condition = (
      !contains(flatten([
        for statement in local.github_backend_image_permissions.Statement :
        statement.Action
      ]), "ecs:UpdateService") &&
      !contains(flatten([
        for statement in local.github_backend_image_permissions.Statement :
        statement.Action
      ]), "iam:PassRole") &&
      !contains(flatten([
        for statement in local.github_backend_image_permissions.Statement :
        statement.Action
      ]), "sts:AssumeRole") &&
      !contains(flatten([
        for statement in local.github_backend_image_permissions.Statement :
        statement.Action
      ]), "terraform:Apply")
    )

    error_message = "The publishing role must not gain ECS deployment, role-passing, role-assumption, or Terraform permissions."
  }

  assert {
    condition = (
      output.github_backend_image_publish_role_arn ==
      aws_iam_role.github_backend_image_publish[0].arn &&
      output.github_backend_image_publish_boundary_arn ==
      aws_iam_policy.github_backend_image_publish_boundary[0].arn
    )

    error_message = "The publishing role and boundary outputs must expose the correct resource ARNs."
  }
}
