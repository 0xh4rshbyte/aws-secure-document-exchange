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

data "aws_iam_policy_document" "terraform_plan_iam_read" {
  statement {
    sid     = "ReadProjectBoundaryPolicies"
    effect  = "Allow"
    actions = ["iam:GetPolicy", "iam:GetPolicyVersion"]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-*",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-GitHubBackendImagePublishBoundary",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-GitHubFrontendDeployBoundary",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-GitHubLambdaSigningBoundary",
    ]
  }

  statement {
    sid       = "ListAccountOIDCProviders"
    effect    = "Allow"
    actions   = ["iam:ListOpenIDConnectProviders"]
    resources = ["*"]
  }

  statement {
    sid     = "ReadGitHubOIDCProvider"
    effect  = "Allow"
    actions = ["iam:GetOpenIDConnectProvider"]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/token.actions.githubusercontent.com",
    ]
  }

  statement {
    sid    = "ReadWorkloadPlanResources"
    effect = "Allow"
    actions = [
      "ecs:DescribeCapacityProviders",
      "ecs:DescribeServices",
      "cloudfront:GetCachePolicy",
      "cloudfront:DescribeFunction",
      "cloudfront:GetFunction",
      "cloudfront:GetOriginAccessControl",
      "cloudfront:GetResponseHeadersPolicy",
      "logs:ListTagsForResource",
      "lambda:GetCodeSigningConfig",
      "lambda:ListTags",
      "wafv2:GetWebACL",
      "wafv2:GetLoggingConfiguration",
      "wafv2:ListTagsForResource",
      "cloudfront:ListTagsForResource",
      "cloudfront:GetDistribution",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:ecs:ap-south-1:${data.aws_caller_identity.current.account_id}:capacity-provider/cloudsec-application-capacity-provider",
      "arn:${data.aws_partition.current.partition}:ecs:ap-south-1:${data.aws_caller_identity.current.account_id}:service/cloudsec-application-cluster/cloudsec-document-api",
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
      "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:cache-policy/b6ae973f-bd06-4750-a451-55ece662f93c",
      "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:cache-policy/699e5bad-5456-477f-87ff-1f421b781ac9",
      "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:function/cloudsec-frontend-spa-routing",
      "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:origin-access-control/E2VPFHV42Q30F1",
      "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:response-headers-policy/bff1d444-e2cf-48f5-8dbf-48b9b0b014a4",
      "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:distribution/E3EWYZ1JT8GJ6E",
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3",
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery:g9AputmmFuAgB0vM",
      "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:code-signing-config:csc-04e8011d01e3390ea",
      "arn:${data.aws_partition.current.partition}:wafv2:ap-south-1:${data.aws_caller_identity.current.account_id}:regional/webacl/cloudsec-application-waf/c5d47bb6-7edc-420a-8482-1dced4123d44",
    ]
  }

  statement {
    sid    = "ReadApiGatewayWafAssociation"
    effect = "Allow"
    actions = [
      "wafv2:GetWebACLForResource",
      "wafv2:GetWebACL",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:wafv2:ap-south-1:${data.aws_caller_identity.current.account_id}:regional/webacl/*/*",
    ]
  }

  statement {
    sid     = "ReadFrontendDeploymentRolePolicy"
    effect  = "Allow"
    actions = ["iam:GetRolePolicy"]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-GitHubFrontendDeployRole",
    ]
  }

  statement {
    sid    = "ReadWorkloadLambdaFunctions"
    effect = "Allow"
    actions = [
      "lambda:GetFunction",
      "lambda:GetFunctionCodeSigningConfig",
      "lambda:ListVersionsByFunction",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-cleanup",
      "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-expiry",
      "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-finalization",
      "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-version-hygiene",
      "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-jwks-sync",
    ]
  }

  statement {
    sid     = "ReadWorkloadLambdaEventInvokeConfigs"
    effect  = "Allow"
    actions = ["lambda:GetFunctionEventInvokeConfig"]
    resources = [
      "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-cleanup",
      "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-expiry",
      "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-finalization",
      "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-version-hygiene",
      "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-jwks-sync",
    ]
  }

  statement {
    sid     = "ReadWorkloadEventBridgeSchedules"
    effect  = "Allow"
    actions = ["scheduler:GetSchedule"]
    resources = [
      "arn:${data.aws_partition.current.partition}:scheduler:ap-south-1:${data.aws_caller_identity.current.account_id}:schedule/default/cloudsec-document-cleanup",
      "arn:${data.aws_partition.current.partition}:scheduler:ap-south-1:${data.aws_caller_identity.current.account_id}:schedule/default/cloudsec-document-expiry",
      "arn:${data.aws_partition.current.partition}:scheduler:ap-south-1:${data.aws_caller_identity.current.account_id}:schedule/default/cloudsec-document-finalization",
      "arn:${data.aws_partition.current.partition}:scheduler:ap-south-1:${data.aws_caller_identity.current.account_id}:schedule/default/cloudsec-document-version-hygiene",
      "arn:${data.aws_partition.current.partition}:scheduler:ap-south-1:${data.aws_caller_identity.current.account_id}:schedule/default/cloudsec-jwks-sync",
    ]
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
    sid       = "AllowDeploymentAttestationPrefixListing"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.terraform_state.arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = local.terraform_deployment_attestation_listing_prefixes
    }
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

data "aws_iam_policy_document" "terraform_plan_s3" {
  statement {
    sid    = "ReadProjectFoundationBucketConfiguration"
    effect = "Allow"

    actions = [
      "s3:ListBucket",
      "s3:GetBucketLocation",
      "s3:GetLifecycleConfiguration",
      "s3:GetBucketOwnershipControls",
      "s3:GetBucketPublicAccessBlock",
      "s3:GetBucketVersioning",
      "s3:GetEncryptionConfiguration",
      "s3:GetBucketPolicy",
      "s3:GetBucketCORS",
      "s3:GetBucketLogging",
      "s3:GetBucketAcl",
      "s3:GetBucketWebsite",
      "s3:GetAccelerateConfiguration",
      "s3:GetBucketRequestPayment",
      "s3:GetReplicationConfiguration",
      "s3:GetBucketObjectLockConfiguration",
      "s3:GetBucketTagging",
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

  statement {
    sid     = "ReadSignedLambdaReleaseArtifacts"
    effect  = "Allow"
    actions = ["s3:GetObject", "s3:GetObjectVersion", "s3:GetObjectTagging", "s3:GetObjectVersionTagging"]
    resources = [
      "arn:${data.aws_partition.current.partition}:s3:::cloudsec-lambda-signing-${data.aws_caller_identity.current.account_id}-*/signed/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "s3:ResourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

data "aws_iam_policy_document" "terraform_plan_kms" {
  statement {
    sid    = "ReadProjectKMSKeyConfiguration"
    effect = "Allow"
    actions = [
      "kms:DescribeKey",
      "kms:GetKeyPolicy",
      "kms:GetKeyRotationStatus",
      "kms:ListResourceTags",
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

  statement {
    sid       = "ListKMSAliases"
    effect    = "Allow"
    actions   = ["kms:ListAliases"]
    resources = ["*"]
  }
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

  statement {
    sid     = "ReadProjectQueueTags"
    effect  = "Allow"
    actions = ["sqs:ListQueueTags", "sqs:GetQueueAttributes"]
    resources = [
      "arn:${data.aws_partition.current.partition}:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-document-cleanup-lambda-failures",
      "arn:${data.aws_partition.current.partition}:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-document-cleanup-scheduler-dlq",
      "arn:${data.aws_partition.current.partition}:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-document-expiry-lambda-failures",
      "arn:${data.aws_partition.current.partition}:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-document-expiry-scheduler-dlq",
      "arn:${data.aws_partition.current.partition}:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-document-finalization-lambda-failures",
      "arn:${data.aws_partition.current.partition}:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-document-finalization-scheduler-dlq",
      "arn:${data.aws_partition.current.partition}:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-document-version-hygiene-lambda-failures",
      "arn:${data.aws_partition.current.partition}:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-document-version-hygiene-scheduler-dlq",
      "arn:${data.aws_partition.current.partition}:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-jwks-scheduler-failures",
      "arn:${data.aws_partition.current.partition}:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-jwks-sync-failures",
    ]
  }
}

# Read-only Cognito access required for Terraform Plan refresh.
data "aws_iam_policy_document" "terraform_plan_cognito" {
  statement {
    sid    = "DescribeApplicationUserPool"
    effect = "Allow"
    actions = [
      "cognito-idp:DescribeUserPool",
      "cognito-idp:GetUserPoolMfaConfig",
      "cognito-idp:DescribeUserPoolClient",
      "cognito-idp:DescribeResourceServer",
      "cognito-idp:DescribeManagedLoginBranding",
      "cognito-idp:ListUserPoolClients",
      "cognito-idp:DescribeManagedLoginBrandingByClient",
    ]
    resources = ["arn:aws:cognito-idp:ap-south-1:117088935455:userpool/ap-south-1_eynQPsZjE"]
  }

  statement {
    sid       = "DescribeApplicationUserPoolDomain"
    effect    = "Allow"
    actions   = ["cognito-idp:DescribeUserPoolDomain"]
    resources = ["*"]
  }
}

# Read-only ECR access required for Terraform Plan refresh.
data "aws_iam_policy_document" "terraform_plan_ecr" {
  statement {
    sid       = "DescribeDocumentAPIRepository"
    effect    = "Allow"
    actions   = ["ecr:DescribeRepositories", "ecr:ListTagsForResource", "ecr:GetLifecyclePolicy"]
    resources = ["arn:${data.aws_partition.current.partition}:ecr:${var.aws_region}:${data.aws_caller_identity.current.account_id}:repository/cloudsec-document-api"]
  }
}

# Read-only DynamoDB access required for Terraform Plan refresh.
data "aws_iam_policy_document" "terraform_plan_dynamodb" {
  statement {
    sid    = "DescribeProjectApplicationTables"
    effect = "Allow"
    actions = [
      "dynamodb:DescribeTable",
      "dynamodb:DescribeContinuousBackups",
      "dynamodb:DescribeTimeToLive",
      "dynamodb:ListTagsOfResource",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/cloudsec-audit-events-dev",
      "arn:${data.aws_partition.current.partition}:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/cloudsec-submissions-dev",
      "arn:${data.aws_partition.current.partition}:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/cloudsec-tenant-memberships-dev",
      "arn:${data.aws_partition.current.partition}:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/cloudsec-tenants-dev",
      "arn:${data.aws_partition.current.partition}:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/cloudsec-invitations-dev",
    ]
  }
}

# Read-only Secrets Manager access required for Terraform Plan refresh.
data "aws_iam_policy_document" "terraform_plan_secretsmanager" {
  statement {
    sid       = "DescribeApplicationTLSSecret"
    effect    = "Allow"
    actions   = ["secretsmanager:DescribeSecret", "secretsmanager:GetResourcePolicy"]
    resources = ["arn:${data.aws_partition.current.partition}:secretsmanager:${var.aws_region}:${data.aws_caller_identity.current.account_id}:secret:cloudsec/ecs/backend-tls-7samIF"]
  }
}

# Customer-managed policies attached to the Terraform Plan executor.

resource "aws_iam_policy" "terraform_plan_compute" {
  name        = "CloudSec-Terraform-Plan-Compute"
  description = "Read-only compute and API discovery for Terraform planning."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      jsondecode(data.aws_iam_policy_document.terraform_plan_apigateway.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_elbv2.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_autoscaling.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_ssm.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_ec2.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_ecs.json).Statement
    )
  })

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    ManagedBy   = "Terraform"
  }
}

resource "aws_iam_policy" "terraform_plan_observability" {
  name        = "CloudSec-Terraform-Plan-Observability"
  description = "Read-only observability, logging, CloudTrail and notification discovery."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      jsondecode(data.aws_iam_policy_document.terraform_plan_cloudwatch_delivery.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_cloudtrail.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_cloudwatch.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_sns.json).Statement
    )
  })

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    ManagedBy   = "Terraform"
  }
}

resource "aws_iam_policy" "terraform_plan_application" {
  name        = "CloudSec-Terraform-Plan-Application"
  description = "Read-only application, encryption, signing and queue discovery."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      jsondecode(data.aws_iam_policy_document.terraform_plan_kms.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_signer.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_sqs.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_cognito.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_ecr.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_dynamodb.json).Statement,
      jsondecode(data.aws_iam_policy_document.terraform_plan_secretsmanager.json).Statement
    )
  })

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    ManagedBy   = "Terraform"
  }
}

resource "aws_iam_policy" "terraform_plan_storage" {
  name        = "CloudSec-Terraform-Plan-Storage"
  description = "Read-only discovery of approved project storage configuration."

  policy = data.aws_iam_policy_document.terraform_plan_s3.json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    ManagedBy   = "Terraform"
  }
}

resource "aws_iam_policy" "terraform_plan_iam_read" {
  name        = "CloudSec-Terraform-Plan-IAM-Read"
  description = "Read-only discovery of project boundary policies and account OIDC providers."

  policy = data.aws_iam_policy_document.terraform_plan_iam_read.json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    ManagedBy   = "Terraform"
  }
}

resource "aws_iam_policy" "terraform_plan_state_managed" {
  name        = "CloudSec-Terraform-Plan-State"
  description = "Scoped Terraform state, lockfile and deployment attestation access."

  policy = data.aws_iam_policy_document.terraform_plan_state.json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    ManagedBy   = "Terraform"
  }
}

resource "aws_iam_role_policy_attachment" "terraform_plan_compute" {
  role       = aws_iam_role.terraform_plan.name
  policy_arn = aws_iam_policy.terraform_plan_compute.arn
}

resource "aws_iam_role_policy_attachment" "terraform_plan_observability" {
  role       = aws_iam_role.terraform_plan.name
  policy_arn = aws_iam_policy.terraform_plan_observability.arn
}

resource "aws_iam_role_policy_attachment" "terraform_plan_application" {
  role       = aws_iam_role.terraform_plan.name
  policy_arn = aws_iam_policy.terraform_plan_application.arn
}

resource "aws_iam_role_policy_attachment" "terraform_plan_storage" {
  role       = aws_iam_role.terraform_plan.name
  policy_arn = aws_iam_policy.terraform_plan_storage.arn
}

resource "aws_iam_role_policy_attachment" "terraform_plan_iam_read" {
  role       = aws_iam_role.terraform_plan.name
  policy_arn = aws_iam_policy.terraform_plan_iam_read.arn
}

resource "aws_iam_role_policy_attachment" "terraform_plan_state_managed" {
  role       = aws_iam_role.terraform_plan.name
  policy_arn = aws_iam_policy.terraform_plan_state_managed.arn
}
