mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect   = "Allow"
          Action   = "sts:GetCallerIdentity"
          Resource = "*"
        }]
      })
    }
  }
}

run "state_bucket_security" {
  command = plan

  override_data {
    target = data.aws_iam_policy_document.terraform_apply_managed_pass_role
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect   = "Allow"
          Action   = "iam:PassRole"
          Resource = "arn:aws:iam::123456789012:role/mock-application-role"
        }]
      })
    }
  }

  assert {
    condition     = aws_s3_bucket.terraform_state.force_destroy == false
    error_message = "The Terraform state bucket must never use force_destroy."
  }

  assert {
    condition     = aws_s3_bucket_ownership_controls.terraform_state.rule[0].object_ownership == "BucketOwnerEnforced"
    error_message = "The state bucket must enforce bucket-owner ownership."
  }

  assert {
    condition = (
      aws_s3_bucket_public_access_block.terraform_state.block_public_acls &&
      aws_s3_bucket_public_access_block.terraform_state.block_public_policy &&
      aws_s3_bucket_public_access_block.terraform_state.ignore_public_acls &&
      aws_s3_bucket_public_access_block.terraform_state.restrict_public_buckets
    )
    error_message = "All S3 public access block controls must be enabled."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.terraform_state.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256"
    error_message = "The state bucket must use SSE-S3 encryption."
  }

  assert {
    condition     = aws_s3_bucket_versioning.terraform_state.versioning_configuration[0].status == "Enabled"
    error_message = "S3 state versioning must be enabled."
  }

  assert {
    condition = (
      length(data.aws_iam_policy_document.terraform_state.statement) == 1 &&
      data.aws_iam_policy_document.terraform_state.statement[0].effect == "Deny" &&
      contains(data.aws_iam_policy_document.terraform_state.statement[0].actions, "s3:*") &&
      length(data.aws_iam_policy_document.terraform_state.statement[0].condition) == 1 &&
      length([
        for condition in data.aws_iam_policy_document.terraform_state.statement[0].condition :
        condition
        if condition.test == "Bool" &&
        condition.variable == "aws:SecureTransport" &&
        contains(condition.values, "false")
      ]) == 1
    )
    error_message = "The state bucket policy must explicitly deny all S3 actions over insecure transport."
  }
}

run "github_oidc_provider" {
  command = plan

  override_data {
    target = data.aws_iam_policy_document.terraform_apply_managed_pass_role
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect   = "Allow"
          Action   = "iam:PassRole"
          Resource = "arn:aws:iam::123456789012:role/mock-application-role"
        }]
      })
    }
  }

  assert {
    condition = (
      aws_iam_openid_connect_provider.github_actions.url ==
      "https://token.actions.githubusercontent.com"
    )
    error_message = "The shared OIDC provider must use the official GitHub Actions issuer."
  }

  assert {
    condition = contains(
      aws_iam_openid_connect_provider.github_actions.client_id_list,
      "sts.amazonaws.com"
    )
    error_message = "The OIDC provider must register the AWS STS audience."
  }
}
