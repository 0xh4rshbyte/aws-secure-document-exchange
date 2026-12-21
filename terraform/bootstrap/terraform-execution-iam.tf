locals {
  terraform_execution_roles = {
    plan = {
      name = "CloudSec-Terraform-Plan"
      sub  = "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:terraform-plan"
    }
    apply = {
      name = "CloudSec-Terraform-Apply"
      sub  = "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:terraform-dev-apply"
    }
  }

  terraform_state_keys = {
    foundation              = "environments/dev/foundation/terraform.tfstate"
    boundary_administration = "environments/dev/boundary-administration/terraform.tfstate"
    oidc_administration     = "environments/dev/oidc-administration/terraform.tfstate"
    iam_governance          = "environments/dev/iam-governance/terraform.tfstate"
    workloads               = "environments/dev/workloads/terraform.tfstate"
  }

  terraform_deployment_attestation_object_arns = [
    "${aws_s3_bucket.terraform_state.arn}/deployment-attestations/dev/*"
  ]

  terraform_state_lock_keys = [
    for key in values(local.terraform_state_keys) : "${key}.tflock"
  ]

  terraform_state_listing_prefixes = concat(
    values(local.terraform_state_keys),
    local.terraform_state_lock_keys
  )

  terraform_state_object_arns = [
    for key in values(local.terraform_state_keys) :
    "${aws_s3_bucket.terraform_state.arn}/${key}"
  ]

  terraform_state_lockfile_arns = [
    for key in local.terraform_state_lock_keys :
    "${aws_s3_bucket.terraform_state.arn}/${key}"
  ]
}

data "aws_iam_policy_document" "terraform_plan_trust" {
  statement {
    sid     = "GitHubActionsPlanOnly"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github_actions.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [local.terraform_execution_roles.plan.sub]
    }
  }
}

data "aws_iam_policy_document" "terraform_apply_trust" {
  statement {
    sid     = "GitHubActionsApplyOnly"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github_actions.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [local.terraform_execution_roles.apply.sub]
    }
  }
}

resource "aws_iam_role" "terraform_plan" {
  name                 = local.terraform_execution_roles.plan.name
  description          = "GitHub Actions role for read-only Terraform planning."
  assume_role_policy   = data.aws_iam_policy_document.terraform_plan_trust.json
  permissions_boundary = aws_iam_policy.terraform_plan_boundary.arn
  max_session_duration = 3600

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    Purpose     = "TerraformPlan"
    ManagedBy   = "Terraform"
  }
}

resource "aws_iam_role" "terraform_apply" {
  name                 = local.terraform_execution_roles.apply.name
  description          = "GitHub Actions role for approved development Terraform applies."
  assume_role_policy   = data.aws_iam_policy_document.terraform_apply_trust.json
  permissions_boundary = aws_iam_policy.terraform_apply_boundary.arn
  max_session_duration = 3600

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    Purpose     = "TerraformApply"
    ManagedBy   = "Terraform"
  }
}
