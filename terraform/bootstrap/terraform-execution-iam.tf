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

  terraform_deployment_attestation_listing_prefixes = [
    for root in [
      "foundation",
      "boundary-administration",
      "oidc-administration",
      "iam-governance",
      "workloads",
    ] : "deployment-attestations/dev/${root}/*"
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

  terraform_iam_governance_upstream_roots = [
    "foundation",
    "boundary_administration",
    "oidc_administration",
  ]

  terraform_iam_governance_upstream_attestation_roots = [
    "foundation",
    "boundary-administration",
    "oidc-administration",
  ]

  terraform_iam_governance_state_keys = [
    for root in concat(
      local.terraform_iam_governance_upstream_roots,
      ["iam_governance"]
    ) : local.terraform_state_keys[root]
  ]

  terraform_iam_governance_state_object_arns = [
    for key in local.terraform_iam_governance_state_keys :
    "${aws_s3_bucket.terraform_state.arn}/${key}"
  ]

  terraform_iam_governance_state_listing_prefixes = concat(
    local.terraform_iam_governance_state_keys,
    ["${local.terraform_state_keys.iam_governance}.tflock"]
  )

  terraform_iam_governance_state_lockfile_arns = [
    "${aws_s3_bucket.terraform_state.arn}/${local.terraform_state_keys.iam_governance}.tflock"
  ]

  terraform_iam_governance_upstream_attestation_object_arns = [
    for root in local.terraform_iam_governance_upstream_attestation_roots :
    "${aws_s3_bucket.terraform_state.arn}/deployment-attestations/dev/${root}/*"
  ]

  terraform_iam_governance_own_attestation_object_arns = [
    "${aws_s3_bucket.terraform_state.arn}/deployment-attestations/dev/iam-governance/*"
  ]

  terraform_iam_governance_upstream_attestation_listing_prefixes = [
    for root in local.terraform_iam_governance_upstream_attestation_roots :
    "deployment-attestations/dev/${root}/*"
  ]

  terraform_iam_governance_own_attestation_listing_prefixes = [
    "deployment-attestations/dev/iam-governance/*"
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


data "aws_iam_policy_document" "terraform_iam_governance_plan_trust" {
  statement {
    sid     = "AllowTerraformPlanExecutorOnly"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = [aws_iam_role.terraform_plan.arn]
    }
  }
}

data "aws_iam_policy_document" "terraform_iam_governance_apply_trust" {
  statement {
    sid     = "AllowTerraformApplyExecutorOnly"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = [aws_iam_role.terraform_apply.arn]
    }
  }
}

resource "aws_iam_role" "terraform_iam_governance_plan" {
  name                 = "CloudSec-Terraform-IAMGov-Plan"
  description          = "Restricted state-read role for Terraform IAM governance planning."
  assume_role_policy   = data.aws_iam_policy_document.terraform_iam_governance_plan_trust.json
  permissions_boundary = aws_iam_policy.terraform_plan_boundary.arn
  max_session_duration = 3600

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    Purpose     = "TerraformIAMGovernancePlan"
    ManagedBy   = "Terraform"
  }
}

resource "aws_iam_role" "terraform_iam_governance_apply" {
  name                 = "CloudSec-Terraform-IAMGov-Apply"
  description          = "Restricted IAM governance mutation role for the approved project role allowlist."
  assume_role_policy   = data.aws_iam_policy_document.terraform_iam_governance_apply_trust.json
  permissions_boundary = aws_iam_policy.terraform_apply_boundary.arn
  max_session_duration = 3600

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    Purpose     = "TerraformIAMGovernanceApply"
    ManagedBy   = "Terraform"
  }
}

resource "aws_iam_policy" "terraform_plan_assume_iam_governance" {
  name        = "CloudSec-Terraform-Plan-Assume-IAMGov"
  description = "Allows the Terraform Plan executor to assume only the IAM governance Plan role."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "AssumeOnlyIAMGovernancePlanRole"
      Effect   = "Allow"
      Action   = ["sts:AssumeRole"]
      Resource = aws_iam_role.terraform_iam_governance_plan.arn
    }]
  })

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    Purpose     = "TerraformIAMGovernancePlanAssumption"
    ManagedBy   = "Terraform"
  }
}

resource "aws_iam_role_policy_attachment" "terraform_plan_assume_iam_governance" {
  role       = aws_iam_role.terraform_plan.name
  policy_arn = aws_iam_policy.terraform_plan_assume_iam_governance.arn
}

resource "aws_iam_role_policy" "terraform_apply_assume_iam_governance" {
  name = "AssumeTerraformIAMGovernanceApply"
  role = aws_iam_role.terraform_apply.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "AssumeOnlyIAMGovernanceApplyRole"
      Effect   = "Allow"
      Action   = ["sts:AssumeRole"]
      Resource = aws_iam_role.terraform_iam_governance_apply.arn
    }]
  })
}

data "aws_iam_policy_document" "terraform_iam_governance_plan_state" {
  statement {
    sid       = "AllowStateBucketLocation"
    effect    = "Allow"
    actions   = ["s3:GetBucketLocation"]
    resources = [aws_s3_bucket.terraform_state.arn]
  }

  statement {
    sid       = "AllowScopedStateBucketListing"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.terraform_state.arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = local.terraform_iam_governance_state_listing_prefixes
    }
  }

  statement {
    sid       = "AllowUpstreamAttestationPrefixListing"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.terraform_state.arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = local.terraform_iam_governance_upstream_attestation_listing_prefixes
    }
  }

  statement {
    sid       = "AllowUpstreamAndGovernanceStateRead"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = local.terraform_iam_governance_state_object_arns
  }

  statement {
    sid       = "AllowGovernanceLockfileOperations"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = local.terraform_iam_governance_state_lockfile_arns
  }

  statement {
    sid       = "AllowUpstreamDeploymentAttestationRead"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = local.terraform_iam_governance_upstream_attestation_object_arns
  }
}

data "aws_iam_policy_document" "terraform_iam_governance_apply_state" {
  statement {
    sid       = "AllowStateBucketLocation"
    effect    = "Allow"
    actions   = ["s3:GetBucketLocation"]
    resources = [aws_s3_bucket.terraform_state.arn]
  }

  statement {
    sid       = "AllowScopedStateBucketListing"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.terraform_state.arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = local.terraform_iam_governance_state_listing_prefixes
    }
  }

  statement {
    sid       = "AllowUpstreamAttestationPrefixListing"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.terraform_state.arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values = concat(
        local.terraform_iam_governance_upstream_attestation_listing_prefixes,
        local.terraform_iam_governance_own_attestation_listing_prefixes
      )
    }
  }

  statement {
    sid       = "AllowUpstreamAndGovernanceStateRead"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = local.terraform_iam_governance_state_object_arns
  }

  statement {
    sid     = "AllowGovernanceStateWrite"
    effect  = "Allow"
    actions = ["s3:PutObject"]
    resources = [
      "${aws_s3_bucket.terraform_state.arn}/${local.terraform_state_keys.iam_governance}"
    ]
  }

  statement {
    sid       = "AllowGovernanceLockfileOperations"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = local.terraform_iam_governance_state_lockfile_arns
  }

  statement {
    sid       = "AllowUpstreamDeploymentAttestationRead"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = local.terraform_iam_governance_upstream_attestation_object_arns
  }

  statement {
    sid       = "AllowGovernanceDeploymentAttestationRead"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = local.terraform_iam_governance_own_attestation_object_arns
  }

  statement {
    sid       = "AllowCreateGovernanceDeploymentAttestation"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = local.terraform_iam_governance_own_attestation_object_arns

    condition {
      test     = "StringEquals"
      variable = "s3:if-none-match"
      values   = ["*"]
    }
  }
}

resource "aws_iam_role_policy" "terraform_iam_governance_plan_state" {
  name   = "TerraformIAMGovernancePlanStateRead"
  role   = aws_iam_role.terraform_iam_governance_plan.id
  policy = data.aws_iam_policy_document.terraform_iam_governance_plan_state.json
}


resource "aws_iam_role_policy" "terraform_iam_governance_plan_iam_read" {
  name = "TerraformIAMGovernancePlanIAMRead"
  role = aws_iam_role.terraform_iam_governance_plan.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadProjectIAMRoles"
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:ListRolePolicies",
          "iam:GetRolePolicy",
          "iam:ListAttachedRolePolicies",
          "iam:ListRoleTags",
          "iam:ListInstanceProfilesForRole",
        ]
        Resource = concat(
          local.terraform_apply_iam_role_arns,
          [
            "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudTrailCloudWatchLogsRole",
          ]
        )
      },
      {
        Sid    = "ReadProjectEC2InstanceProfiles"
        Effect = "Allow"
        Action = ["iam:GetInstanceProfile"]
        Resource = [
          "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:instance-profile/cloudsec-ec2-ssm-profile",
        ]
      },
    ]
  })
}

resource "aws_iam_role_policy" "terraform_iam_governance_apply_state" {
  name   = "TerraformIAMGovernanceApplyStateAccess"
  role   = aws_iam_role.terraform_iam_governance_apply.id
  policy = data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
}

resource "aws_iam_role_policy_attachment" "terraform_iam_governance_apply_shards" {
  for_each = aws_iam_policy.terraform_apply_iam_governance_shard

  role       = aws_iam_role.terraform_iam_governance_apply.name
  policy_arn = each.value.arn
}
