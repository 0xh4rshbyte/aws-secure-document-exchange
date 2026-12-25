data "aws_iam_policy_document" "terraform_plan_boundary" {
  #checkov:skip=CKV_AWS_107:Permissions boundary ceiling does not independently grant credential access.
  #checkov:skip=CKV_AWS_110:Broad Allow is limited by identity policies and explicit privilege-escalation denies.
  #checkov:skip=CKV_AWS_356:Permissions boundary must cover all resources granted by attached identity policies.
  #checkov:skip=CKV_AWS_109:Permissions boundary is a ceiling, not an independently attached permissions grant.
  #checkov:skip=CKV_AWS_111:Broad Allow is constrained by attached identity policies and explicit Deny statements.
  #checkov:skip=CKV_AWS_49:Wildcard actions are intentional in a permissions boundary ceiling.
  #checkov:skip=CKV_AWS_108:Boundary does not independently grant data access or exfiltration permissions.
  #checkov:skip=CKV_AWS_1:Boundary does not grant administrator access; identity policies determine effective permissions.
  #checkov:skip=CKV2_AWS_40:Broad Allow is a permissions boundary ceiling, constrained by identity policies and explicit Deny statements.
  statement {
    sid       = "AllowPermissionsGrantedByIdentityPolicies"
    effect    = "Allow"
    actions   = ["*"]
    resources = ["*"]
  }

  statement {
    sid     = "DenyChangesToExecutorControls"
    effect  = "Deny"
    actions = ["iam:Create*", "iam:Update*", "iam:Delete*", "iam:Put*", "iam:Attach*", "iam:Detach*", "iam:Set*", "iam:Tag*", "iam:Untag*"]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-Terraform-Plan",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-Terraform-Apply",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Terraform-Plan-Boundary",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Terraform-Apply-Boundary",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-CloudTrailCloudWatchLogsRole",

      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-Terraform-IAMGov-Plan",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-Terraform-IAMGov-Apply",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Terraform-Plan-Assume-IAMGov",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-TF-Apply-IAMGov-*",
    ]
  }

  statement {
    sid     = "DenyCreationOfAdditionalOIDCProviders"
    effect  = "Deny"
    actions = ["iam:CreateOpenIDConnectProvider"]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/*",
    ]
  }

  statement {
    sid     = "DenyBootstrapIdentityAndStateAdministration"
    effect  = "Deny"
    actions = ["iam:DeleteOpenIDConnectProvider", "iam:UpdateOpenIDConnectProviderThumbprint", "iam:AddClientIDToOpenIDConnectProvider", "iam:RemoveClientIDFromOpenIDConnectProvider", "s3:PutBucket*", "s3:DeleteBucket*", "s3:PutEncryptionConfiguration", "s3:PutVersioning", "s3:PutBucketPolicy", "s3:DeleteBucketPolicy"]
    resources = [
      aws_iam_openid_connect_provider.github_actions.arn,
      aws_s3_bucket.terraform_state.arn,
      "${aws_s3_bucket.terraform_state.arn}/*",
    ]
  }

  statement {
    sid    = "DenyTerraformStateObjectWrites"
    effect = "Deny"
    actions = [
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
    ]
    resources = local.terraform_state_object_arns
  }
  statement {
    sid    = "DenyDeploymentAttestationWritesAndDeletes"
    effect = "Deny"
    actions = [
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
    ]
    resources = local.terraform_deployment_attestation_object_arns
  }
}

data "aws_iam_policy_document" "terraform_apply_boundary" {
  #checkov:skip=CKV_AWS_107:Permissions boundary ceiling does not independently grant credential access.
  #checkov:skip=CKV_AWS_110:Broad Allow is limited by identity policies and explicit privilege-escalation denies.
  #checkov:skip=CKV_AWS_356:Permissions boundary must cover all resources granted by attached identity policies.
  #checkov:skip=CKV_AWS_109:Permissions boundary is a ceiling, not an independently attached permissions grant.
  #checkov:skip=CKV_AWS_111:Broad Allow is constrained by attached identity policies and explicit Deny statements.
  #checkov:skip=CKV_AWS_49:Wildcard actions are intentional in a permissions boundary ceiling.
  #checkov:skip=CKV_AWS_108:Boundary does not independently grant data access or exfiltration permissions.
  #checkov:skip=CKV_AWS_1:Boundary does not grant administrator access; identity policies determine effective permissions.
  #checkov:skip=CKV2_AWS_40:Broad Allow is a permissions boundary ceiling, constrained by identity policies and explicit Deny statements.
  statement {
    sid       = "AllowPermissionsGrantedByIdentityPolicies"
    effect    = "Allow"
    actions   = ["*"]
    resources = ["*"]
  }

  statement {
    sid     = "DenyChangesToExecutorControls"
    effect  = "Deny"
    actions = ["iam:Create*", "iam:Update*", "iam:Delete*", "iam:Put*", "iam:Attach*", "iam:Detach*", "iam:Set*", "iam:Tag*", "iam:Untag*"]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-Terraform-Plan",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-Terraform-Apply",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Terraform-Plan-Boundary",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Terraform-Apply-Boundary",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-CloudTrailCloudWatchLogsRole",

      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-Terraform-IAMGov-Plan",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-Terraform-IAMGov-Apply",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Terraform-Plan-Assume-IAMGov",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-TF-Apply-IAMGov-*",
    ]
  }

  statement {
    sid    = "DenyCloudTrailLoggingRoleTrustAndLifecycleChanges"
    effect = "Deny"
    actions = [
      "iam:UpdateAssumeRolePolicy",
      "iam:DeleteRole",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudTrailCloudWatchLogsRole",
    ]
  }

  statement {
    sid    = "DenyCloudTrailLoggingShutdownAndDeletion"
    effect = "Deny"
    actions = [
      "cloudtrail:StopLogging",
      "cloudtrail:DeleteTrail",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:cloudtrail:${var.aws_region}:${data.aws_caller_identity.current.account_id}:trail/cloudsec-account-audit-trail",
    ]
  }

  statement {
    sid     = "DenyCreationOfAdditionalOIDCProviders"
    effect  = "Deny"
    actions = ["iam:CreateOpenIDConnectProvider"]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/*",
    ]
  }

  statement {
    sid     = "DenyBootstrapIdentityAndStateAdministration"
    effect  = "Deny"
    actions = ["iam:DeleteOpenIDConnectProvider", "iam:UpdateOpenIDConnectProviderThumbprint", "iam:AddClientIDToOpenIDConnectProvider", "iam:RemoveClientIDFromOpenIDConnectProvider", "s3:PutBucket*", "s3:DeleteBucket*", "s3:PutEncryptionConfiguration", "s3:PutVersioning", "s3:PutBucketPolicy", "s3:DeleteBucketPolicy"]
    resources = [
      aws_iam_openid_connect_provider.github_actions.arn,
      aws_s3_bucket.terraform_state.arn,
      "${aws_s3_bucket.terraform_state.arn}/*",
    ]
  }
  statement {
    sid    = "DenyDeploymentAttestationDeletes"
    effect = "Deny"
    actions = [
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
    ]
    resources = local.terraform_deployment_attestation_object_arns
  }
}

data "aws_iam_policy_document" "terraform_plan_state" {
  statement {
    sid       = "AllowStateBucketLocationAndScopedListing"
    effect    = "Allow"
    actions   = ["s3:GetBucketLocation", "s3:ListBucket"]
    resources = [aws_s3_bucket.terraform_state.arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = local.terraform_state_listing_prefixes
    }
  }

  statement {
    sid       = "AllowStateObjectRead"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:GetObjectVersion"]
    resources = local.terraform_state_object_arns
  }

  statement {
    sid       = "AllowLockfileOperations"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = local.terraform_state_lockfile_arns
  }
  statement {
    sid       = "AllowDeploymentAttestationRead"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = local.terraform_deployment_attestation_object_arns
  }
}


resource "aws_iam_policy" "terraform_plan_boundary" {
  name        = "CloudSec-Terraform-Plan-Boundary"
  description = "Maximum permissions boundary protecting Terraform plan executor controls and bootstrap resources."
  policy      = data.aws_iam_policy_document.terraform_plan_boundary.json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    ManagedBy   = "Terraform"
  }
}

resource "aws_iam_policy" "terraform_apply_boundary" {
  name        = "CloudSec-Terraform-Apply-Boundary"
  description = "Maximum permissions boundary protecting Terraform apply executor controls and bootstrap resources."
  policy      = data.aws_iam_policy_document.terraform_apply_boundary.json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    ManagedBy   = "Terraform"
  }
}

resource "aws_iam_role_policy" "terraform_plan_state" {
  name   = "CloudSec-Terraform-Plan-StateAccess"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_state.json
}



# Terraform apply may pass only the explicitly approved application roles
# to the AWS services that consume them.


# Terraform execution API Gateway permissions
# Scope: project REST API, its child resources, project VPC Link, and tags.
#
# AWS authorization limitation:
# apigateway:PUT has no resource-level authorization for PutIntegration,
# PutMethod, CreateStage, or CreateVpcLink. The Apply role therefore receives
# region-restricted apigateway:PUT on Resource "*". This is an acknowledged
# residual permission and must be reviewed if AWS changes its authorization model.

data "aws_iam_policy_document" "terraform_plan_apigateway" {
  statement {
    sid     = "ReadAPIGatewayAccount"
    effect  = "Allow"
    actions = ["apigateway:GET"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/account",
    ]
  }

  statement {
    sid     = "ReadProjectRESTAPI"
    effect  = "Allow"
    actions = ["apigateway:GET"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Environment"
      values   = ["dev"]
    }
  }

  statement {
    sid     = "ReadProjectVPCLinks"
    effect  = "Allow"
    actions = ["apigateway:GET"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/vpclinks/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Environment"
      values   = ["dev"]
    }
  }

  statement {
    sid     = "ReadProjectAPIGatewayTags"
    effect  = "Allow"
    actions = ["apigateway:GET"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/tags/arn%3A${data.aws_partition.current.partition}%3Aapigateway%3A${var.aws_region}%3A%3A%2Frestapis%2F*",
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/tags/arn%3A${data.aws_partition.current.partition}%3Aapigateway%3A${var.aws_region}%3A%3A%2Frestapis%2F*%2Fstages%2F*",
    ]
  }
}


resource "aws_iam_role_policy" "terraform_plan_apigateway" {
  name   = "CloudSec-Terraform-Plan-APIGateway"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_apigateway.json
}

# ELBv2 permissions are separated from API Gateway permissions so the
# Terraform Plan role receives read-only access and Apply receives only
# the operations required by the canonical dev ALB configuration.

data "aws_iam_policy_document" "terraform_plan_elbv2" {
  statement {
    sid    = "ReadELBv2ProjectResources"
    effect = "Allow"
    actions = [
      "elasticloadbalancing:DescribeLoadBalancers",
      "elasticloadbalancing:DescribeLoadBalancerAttributes",
      "elasticloadbalancing:DescribeListeners",
      "elasticloadbalancing:DescribeListenerAttributes",
      "elasticloadbalancing:DescribeTargetGroups",
      "elasticloadbalancing:DescribeTargetGroupAttributes",
      "elasticloadbalancing:DescribeTags",
    ]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }
}


resource "aws_iam_role_policy" "terraform_plan_elbv2" {
  name   = "CloudSec-Terraform-Plan-ELBv2"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_elbv2.json
}



# Terraform execution permissions for the application Auto Scaling group.
data "aws_iam_policy_document" "terraform_plan_autoscaling" {
  statement {
    sid    = "ReadApplicationAutoScalingGroup"
    effect = "Allow"
    actions = [
      "autoscaling:DescribeAutoScalingGroups",
      "autoscaling:DescribeInstanceRefreshes",
    ]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }
}


# Public ECS-optimized Amazon Linux 2023 AMI parameter.
data "aws_iam_policy_document" "terraform_plan_ssm" {
  statement {
    sid     = "ReadECSOptimizedAMIParameter"
    effect  = "Allow"
    actions = ["ssm:GetParameter"]
    resources = [
      "arn:${data.aws_partition.current.partition}:ssm:${var.aws_region}::parameter/aws/service/ecs/optimized-ami/amazon-linux-2023/recommended/image_id",
    ]
  }
}


resource "aws_iam_role_policy" "terraform_plan_autoscaling" {
  name   = "CloudSec-Terraform-Plan-AutoScaling"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_autoscaling.json
}


resource "aws_iam_role_policy" "terraform_plan_ssm" {
  name   = "CloudSec-Terraform-Plan-SSM"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_ssm.json
}



# EC2 read-only permissions required for Terraform Plan and refresh.
data "aws_iam_policy_document" "terraform_plan_ec2" {
  #checkov:skip=CKV_AWS_356:EC2 Describe APIs used for read-only Terraform refresh require wildcard resource scope.
  statement {
    sid    = "ReadProjectEC2Infrastructure"
    effect = "Allow"

    actions = [
      "ec2:DescribeFlowLogs",
      "ec2:DescribeInternetGateways",
      "ec2:DescribeLaunchTemplateVersions",
      "ec2:DescribeLaunchTemplates",
      "ec2:DescribeNetworkAcls",
      "ec2:DescribeNetworkInterfaces",
      "ec2:DescribeRouteTables",
      "ec2:DescribeSecurityGroupRules",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeSubnets",
      "ec2:DescribeTags",
      "ec2:DescribeVpcAttribute",
      "ec2:DescribeVpcEndpoints",
      "ec2:DescribePrefixLists",
      "ec2:DescribeVpcs",
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }
}


resource "aws_iam_role_policy" "terraform_plan_ec2" {
  name   = "CloudSec-Terraform-Plan-EC2"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_ec2.json
}


# EC2 Apply permissions are defined separately from Plan permissions.
# Keep RunInstances resource authorization narrowly scoped to the
# application launch template and its referenced resources.



# Same-account S3 VPC Flow Logs delivery permissions.
# This configuration does not use a CloudWatch Logs delivery role.

# ==========================================
# TERRAFORM PLAN - CLOUDFRONT LOG DELIVERY V2
# ==========================================

data "aws_iam_policy_document" "terraform_plan_cloudwatch_delivery" {
  statement {
    sid    = "ReadFrontendCloudWatchLogDelivery"
    effect = "Allow"

    actions = [
      "logs:GetDelivery",
    ]

    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery:*",
    ]
  }

  statement {
    sid    = "ReadFrontendCloudWatchLogDeliverySource"
    effect = "Allow"

    actions = [
      "logs:GetDeliverySource",
    ]

    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
    ]
  }

  statement {
    sid    = "ReadFrontendCloudWatchLogDeliveryDestination"
    effect = "Allow"

    actions = [
      "logs:GetDeliveryDestination",
    ]

    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3",
    ]
  }
}


# ==========================================
# TERRAFORM APPLY - CLOUDFRONT LOG DELIVERY V2
# ==========================================




resource "aws_iam_role_policy" "terraform_plan_cloudwatch_delivery" {
  name   = "CloudSec-Terraform-Plan-CloudWatchDelivery"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_cloudwatch_delivery.json
}




# ==========================================
# TERRAFORM PLAN - CLOUDTRAIL
# ==========================================

data "aws_iam_policy_document" "terraform_plan_cloudtrail" {
  statement {
    sid       = "DiscoverCloudTrailTrails"
    effect    = "Allow"
    actions   = ["cloudtrail:DescribeTrails", "cloudtrail:ListTrails"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid    = "ReadProjectCloudTrail"
    effect = "Allow"
    actions = [
      "cloudtrail:GetTrailStatus",
      "cloudtrail:GetEventSelectors",
      "cloudtrail:GetInsightSelectors",
      "cloudtrail:ListTags",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:cloudtrail:${var.aws_region}:${data.aws_caller_identity.current.account_id}:trail/cloudsec-account-audit-trail",
    ]
  }

  statement {
    sid    = "ReadCloudTrailLoggingRole"
    effect = "Allow"
    actions = [
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:ListRolePolicies",
      "iam:ListRoleTags",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudTrailCloudWatchLogsRole",
    ]
  }
}

# ==========================================
# TERRAFORM APPLY - CLOUDTRAIL
# ==========================================


# ==========================================
# TERRAFORM PLAN - CLOUDWATCH LOGS AND ALARMS
# ==========================================

data "aws_iam_policy_document" "terraform_plan_cloudwatch" {
  statement {
    sid       = "DiscoverCloudWatchLogGroups"
    effect    = "Allow"
    actions   = ["logs:DescribeLogGroups"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid     = "DiscoverProjectCloudTrailMetricFilters"
    effect  = "Allow"
    actions = ["logs:DescribeMetricFilters"]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/cloudtrail/cloudsec-account-audit-trail",
    ]
  }

  statement {
    sid    = "ReadProjectCloudWatchLogGroups"
    effect = "Allow"
    actions = [
      "logs:ListTagsForResource",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/cloudsec-document-cleanup",
      "arn:${data.aws_partition.current.partition}:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/cloudsec-document-expiry",
      "arn:${data.aws_partition.current.partition}:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/cloudsec-document-finalization",
      "arn:${data.aws_partition.current.partition}:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/cloudsec-document-version-hygiene",
      "arn:${data.aws_partition.current.partition}:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/cloudsec-jwks-sync",
      "arn:${data.aws_partition.current.partition}:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/apigateway/cloudsec-document-api",
      "arn:${data.aws_partition.current.partition}:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/ecs/cloudsec-document-api",
      "arn:${data.aws_partition.current.partition}:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/cloudtrail/cloudsec-account-audit-trail",
      "arn:${data.aws_partition.current.partition}:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:aws-waf-logs-cloudsec-application",
    ]
  }

  statement {
    sid       = "ReadProjectCloudWatchAlarms"
    effect    = "Allow"
    actions   = ["cloudwatch:DescribeAlarms", "cloudwatch:ListTagsForResource"]
    resources = ["arn:${data.aws_partition.current.partition}:cloudwatch:${var.aws_region}:${data.aws_caller_identity.current.account_id}:alarm:cloudsec-*"]
  }
}

# ==========================================
# TERRAFORM APPLY - CLOUDWATCH LOGS AND ALARMS
# ==========================================


# ==========================================
# TERRAFORM PLAN - SNS
# ==========================================

data "aws_iam_policy_document" "terraform_plan_sns" {
  statement {
    sid    = "ReadProjectSNSTopics"
    effect = "Allow"
    actions = [
      "sns:GetTopicAttributes",
      "sns:ListTagsForResource",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-cloudtrail-delivery-notifications",
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-security-alerts",
    ]
  }

  statement {
    sid    = "ReadProjectSNSSubscriptions"
    effect = "Allow"
    actions = [
      "sns:GetSubscriptionAttributes",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-cloudtrail-delivery-notifications",
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-security-alerts",
    ]
  }
}

# ==========================================
# TERRAFORM APPLY - SNS
# ==========================================


# ==========================================
# INLINE POLICY ATTACHMENTS
# ==========================================

resource "aws_iam_role_policy" "terraform_plan_cloudtrail" {
  name   = "CloudSec-Terraform-Plan-CloudTrail"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_cloudtrail.json
}


resource "aws_iam_role_policy" "terraform_plan_cloudwatch" {
  name   = "CloudSec-Terraform-Plan-CloudWatch"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_cloudwatch.json
}


resource "aws_iam_role_policy" "terraform_plan_sns" {
  name   = "CloudSec-Terraform-Plan-SNS"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_sns.json
}


data "aws_iam_policy_document" "terraform_plan_s3" {
  statement {
    sid    = "ReadProjectFoundationBucketConfiguration"
    effect = "Allow"

    actions = [
      "s3:GetLifecycleConfiguration",
      "s3:GetBucketOwnershipControls",
      "s3:GetBucketPublicAccessBlock",
      "s3:GetBucketVersioning",
      "s3:GetEncryptionConfiguration",
      "s3:GetBucketPolicy",
      "s3:GetBucketCORS",
      "s3:GetBucketLogging",
    ]

    resources = [
      "arn:${data.aws_partition.current.partition}:s3:::cloudsec-application-${data.aws_caller_identity.current.account_id}-*",
      "arn:${data.aws_partition.current.partition}:s3:::cloudsec-vpc-flowlogs-${data.aws_caller_identity.current.account_id}-*",
      "arn:${data.aws_partition.current.partition}:s3:::cloudsec-s3-access-logs-${data.aws_caller_identity.current.account_id}-*",
      "arn:${data.aws_partition.current.partition}:s3:::cloudsec-frontend-${data.aws_caller_identity.current.account_id}-*",
      "arn:${data.aws_partition.current.partition}:s3:::cloudsec-identity-metadata-*",
      "arn:${data.aws_partition.current.partition}:s3:::cloudsec-lambda-signing-${data.aws_caller_identity.current.account_id}-*",
      "arn:${data.aws_partition.current.partition}:s3:::cloudsec-cloudtrail-${data.aws_caller_identity.current.account_id}-*",
    ]

    condition {
      test     = "StringEquals"
      variable = "s3:ResourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role_policy" "terraform_plan_s3" {
  name   = "CloudSec-Terraform-Plan-S3"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_s3.json
}

data "aws_iam_policy_document" "terraform_plan_kms" {
  statement {
    sid    = "ReadProjectKMSKeyConfiguration"
    effect = "Allow"
    actions = [
      "kms:DescribeKey",
      "kms:GetKeyPolicy",
      "kms:GetKeyRotationStatus",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:kms:ap-south-1:${data.aws_caller_identity.current.account_id}:key/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Environment"
      values   = ["dev"]
    }
  }
}

resource "aws_iam_role_policy" "terraform_plan_kms" {
  name   = "CloudSec-Terraform-Plan-KMS"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_kms.json
}


data "aws_iam_policy_document" "terraform_plan_signer" {
  statement {
    sid     = "ReadProjectLambdaSigningProfile"
    effect  = "Allow"
    actions = ["signer:GetSigningProfile"]

    resources = [
      "arn:${data.aws_partition.current.partition}:signer:ap-south-1:${data.aws_caller_identity.current.account_id}:/signing-profiles/cloudsec_lambda_*",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Environment"
      values   = ["dev"]
    }
  }
}

resource "aws_iam_role_policy" "terraform_plan_signer" {
  name   = "CloudSec-Terraform-Plan-Signer"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_signer.json
}


# Read-only ECS access required for Terraform Plan refresh.
data "aws_iam_policy_document" "terraform_plan_ecs" {
  statement {
    sid     = "ReadApplicationECSCluster"
    effect  = "Allow"
    actions = ["ecs:DescribeClusters"]
    resources = [
      "arn:${data.aws_partition.current.partition}:ecs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cluster/cloudsec-application-cluster",
    ]
  }
}

resource "aws_iam_role_policy" "terraform_plan_ecs" {
  name   = "CloudSec-Terraform-Plan-ECS"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_ecs.json
}

# Read-only SQS access required for Terraform Plan refresh.
data "aws_iam_policy_document" "terraform_plan_sqs" {
  statement {
    sid     = "ReadJWKSFailureQueueAttributes"
    effect  = "Allow"
    actions = ["sqs:GetQueueAttributes"]
    resources = [
      "arn:${data.aws_partition.current.partition}:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-jwks-scheduler-failures",
      "arn:${data.aws_partition.current.partition}:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-jwks-sync-failures",
    ]
  }
}

resource "aws_iam_role_policy" "terraform_plan_sqs" {
  name   = "CloudSec-Terraform-Plan-SQS"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.terraform_plan_sqs.json
}
