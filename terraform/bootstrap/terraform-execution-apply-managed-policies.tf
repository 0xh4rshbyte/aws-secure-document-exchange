data "aws_iam_policy_document" "terraform_apply_managed_state" {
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
    sid       = "AllowStateObjectReadWrite"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:GetObjectVersion", "s3:PutObject"]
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

  statement {
    sid       = "AllowCreateDeploymentAttestation"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = local.terraform_deployment_attestation_object_arns

    condition {
      test     = "StringEquals"
      variable = "s3:if-none-match"
      values   = ["*"]
    }
  }
}

data "aws_iam_policy_document" "terraform_apply_managed_pass_role" {
  statement {
    sid     = "PassLambdaExecutionRoles"
    effect  = "Allow"
    actions = ["iam:PassRole"]
    resources = [
      for name in [
        "cloudsec-document-cleanup-lambda-role",
        "cloudsec-document-expiry-lambda-role",
        "cloudsec-document-finalization-lambda-role",
        "cloudsec-document-version-hygiene-lambda-role",
        "cloudsec-jwks-sync-lambda-role",
      ] : "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/${name}"
    ]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["lambda.amazonaws.com"]
    }
  }

  statement {
    sid     = "PassSchedulerExecutionRoles"
    effect  = "Allow"
    actions = ["iam:PassRole"]
    resources = [
      for name in [
        "cloudsec-document-cleanup-scheduler-role",
        "cloudsec-document-expiry-scheduler-role",
        "cloudsec-document-finalization-scheduler-role",
        "cloudsec-document-version-hygiene-scheduler-role",
        "cloudsec-jwks-scheduler-role",
      ] : "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/${name}"
    ]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["scheduler.amazonaws.com"]
    }
  }

  statement {
    sid     = "PassECSTaskRoles"
    effect  = "Allow"
    actions = ["iam:PassRole"]
    resources = [
      for name in [
        "cloudsec-ecs-task-execution-role",
        "cloudsec-ecs-application-task-role",
      ] : "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/${name}"
    ]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }

  statement {
    sid       = "PassAPIGatewayLoggingRole"
    effect    = "Allow"
    actions   = ["iam:PassRole"]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-api-gateway-cloudwatch"]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["apigateway.amazonaws.com"]
    }
  }

  statement {
    sid       = "PassCloudTrailLoggingRole"
    effect    = "Allow"
    actions   = ["iam:PassRole"]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudTrailCloudWatchLogsRole"]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["cloudtrail.amazonaws.com"]
    }
  }

  statement {
    sid       = "PassEC2InstanceProfileRole"
    effect    = "Allow"
    actions   = ["iam:PassRole"]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-ec2-ssm-role"]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ec2.amazonaws.com", "autoscaling.amazonaws.com"]
    }
  }


}

data "aws_iam_policy_document" "terraform_apply_managed_apigateway_part_1" {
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

  # CreateRestApi requires POST on the collection, PUT on the resulting
  # RestApi resource, and the additional UpdateRestApiPolicy authorization.
  statement {
    sid     = "CreateProjectRESTAPI"
    effect  = "Allow"
    actions = ["apigateway:POST"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis",
    ]

    condition {
      test     = "StringEquals"
      variable = "apigateway:Request/ApiName"
      values   = ["cloudsec-document-api"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
  }





  statement {
    sid    = "ManageProjectRESTAPI"
    effect = "Allow"
    actions = [
      "apigateway:PATCH",
      "apigateway:DELETE",
    ]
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

    condition {
      test     = "StringEquals"
      variable = "apigateway:Resource/ApiName"
      values   = ["cloudsec-document-api"]
    }
  }

  statement {
    sid     = "CreateProjectAuthorizers"
    effect  = "Allow"
    actions = ["apigateway:POST"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/authorizers",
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
    sid    = "ManageProjectAuthorizers"
    effect = "Allow"
    actions = [
      "apigateway:PATCH",
      "apigateway:DELETE",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/authorizers/*",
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
    sid     = "CreateProjectDeployments"
    effect  = "Allow"
    actions = ["apigateway:POST"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/deployments",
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
    sid    = "ManageProjectDeployments"
    effect = "Allow"
    actions = [
      "apigateway:PATCH",
      "apigateway:DELETE",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/deployments/*",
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
    sid    = "ManageProjectGatewayResponses"
    effect = "Allow"
    actions = [
      "apigateway:PUT",
      "apigateway:PATCH",
      "apigateway:DELETE",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/gatewayresponses/*",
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

  # PutIntegration uses apigateway:PUT, which does not support Integration
  # as a resource type. PATCH and DELETE remain resource-scoped.
  statement {
    sid    = "ManageProjectIntegrations"
    effect = "Allow"
    actions = [
      "apigateway:PATCH",
      "apigateway:DELETE",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/resources/*/methods/*/integration",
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
    sid    = "ManageProjectIntegrationResponses"
    effect = "Allow"
    actions = [
      "apigateway:PUT",
      "apigateway:PATCH",
      "apigateway:DELETE",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/resources/*/methods/*/integration/responses/*",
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

  # PutMethod uses apigateway:PUT, which does not support Method as a
  # resource type. PATCH and DELETE remain resource-scoped.
  statement {
    sid    = "ManageProjectMethods"
    effect = "Allow"
    actions = [
      "apigateway:PATCH",
      "apigateway:DELETE",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/resources/*/methods/*",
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
    sid    = "ManageProjectMethodResponses"
    effect = "Allow"
    actions = [
      "apigateway:PUT",
      "apigateway:PATCH",
      "apigateway:DELETE",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/resources/*/methods/*/responses/*",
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
    sid     = "CreateProjectRequestValidators"
    effect  = "Allow"
    actions = ["apigateway:POST"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/requestvalidators",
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
    sid    = "ManageProjectRequestValidators"
    effect = "Allow"
    actions = [
      "apigateway:PATCH",
      "apigateway:DELETE",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/requestvalidators/*",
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

  # Create and delete API resources under the tagged project REST API.
  statement {
    sid     = "CreateProjectResources"
    effect  = "Allow"
    actions = ["apigateway:POST"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/resources",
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
    sid     = "DeleteProjectResources"
    effect  = "Allow"
    actions = ["apigateway:DELETE"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/resources/*",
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

data "aws_iam_policy_document" "terraform_apply_managed_apigateway_part_2" {

  statement {
    sid     = "CreateProjectStage"
    effect  = "Allow"
    actions = ["apigateway:POST"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/stages",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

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
    sid    = "ManageProjectStage"
    effect = "Allow"
    actions = [
      "apigateway:PATCH",
      "apigateway:DELETE",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/restapis/*/stages/*",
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
    sid     = "UpdateAPIGatewayAccountLoggingRole"
    effect  = "Allow"
    actions = ["apigateway:PATCH"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/account",
    ]
  }

  statement {
    sid     = "CreateProjectVPCLink"
    effect  = "Allow"
    actions = ["apigateway:POST"]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/vpclinks",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
  }

  statement {
    sid    = "ManageProjectVPCLinks"
    effect = "Allow"
    actions = [
      "apigateway:POST",
      "apigateway:PATCH",
      "apigateway:DELETE",
    ]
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

  # Required for PutIntegration, PutMethod, CreateStage, and CreateVpcLink.
  # The generic apigateway:PUT action cannot distinguish these operations
  # through resource ARNs. Region restriction is the available guardrail.
  statement {
    sid       = "RegionRestrictedAPIGatewayPUT"
    effect    = "Allow"
    actions   = ["apigateway:PUT"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid    = "ManageProjectAPIGatewayTags"
    effect = "Allow"
    actions = [
      "apigateway:POST",
      "apigateway:PUT",
      "apigateway:PATCH",
      "apigateway:DELETE",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/tags/arn%3A${data.aws_partition.current.partition}%3Aapigateway%3A${var.aws_region}%3A%3A%2Frestapis%2F*",
      "arn:${data.aws_partition.current.partition}:apigateway:${var.aws_region}::/tags/arn%3A${data.aws_partition.current.partition}%3Aapigateway%3A${var.aws_region}%3A%3A%2Frestapis%2F*%2Fstages%2F*",
    ]
  }
}

data "aws_iam_policy_document" "terraform_apply_managed_elbv2" {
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

  statement {
    sid     = "CreateProjectALB"
    effect  = "Allow"
    actions = ["elasticloadbalancing:CreateLoadBalancer"]
    resources = [
      "arn:${data.aws_partition.current.partition}:elasticloadbalancing:${var.aws_region}:${data.aws_caller_identity.current.account_id}:loadbalancer/app/cloudsec-application-alb/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "elasticloadbalancing:Scheme"
      values   = ["internal"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
  }

  statement {
    sid     = "CreateProjectHTTPSListener"
    effect  = "Allow"
    actions = ["elasticloadbalancing:CreateListener"]
    resources = [
      "arn:${data.aws_partition.current.partition}:elasticloadbalancing:${var.aws_region}:${data.aws_caller_identity.current.account_id}:loadbalancer/app/cloudsec-application-alb/*",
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

    condition {
      test     = "StringEquals"
      variable = "elasticloadbalancing:ListenerProtocol"
      values   = ["HTTPS"]
    }

    condition {
      test     = "StringEquals"
      variable = "elasticloadbalancing:SecurityPolicy"
      values   = ["ELBSecurityPolicy-TLS13-1-2-2021-06"]
    }
  }

  statement {
    sid     = "CreateProjectTargetGroup"
    effect  = "Allow"
    actions = ["elasticloadbalancing:CreateTargetGroup"]
    resources = [
      "arn:${data.aws_partition.current.partition}:elasticloadbalancing:${var.aws_region}:${data.aws_caller_identity.current.account_id}:targetgroup/cloudsec-application-tg/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
  }

  statement {
    sid    = "ManageProjectALB"
    effect = "Allow"
    actions = [
      "elasticloadbalancing:ModifyLoadBalancerAttributes",
      "elasticloadbalancing:SetSecurityGroups",
      "elasticloadbalancing:SetSubnets",
      "elasticloadbalancing:DeleteLoadBalancer",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:elasticloadbalancing:${var.aws_region}:${data.aws_caller_identity.current.account_id}:loadbalancer/app/cloudsec-application-alb/*",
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
    sid    = "ManageProjectHTTPSListener"
    effect = "Allow"
    actions = [
      "elasticloadbalancing:ModifyListener",
      "elasticloadbalancing:DeleteListener",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:elasticloadbalancing:${var.aws_region}:${data.aws_caller_identity.current.account_id}:listener/app/cloudsec-application-alb/*/*",
    ]
  }

  statement {
    sid    = "ManageProjectTargetGroup"
    effect = "Allow"
    actions = [
      "elasticloadbalancing:ModifyTargetGroup",
      "elasticloadbalancing:ModifyTargetGroupAttributes",
      "elasticloadbalancing:DeleteTargetGroup",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:elasticloadbalancing:${var.aws_region}:${data.aws_caller_identity.current.account_id}:targetgroup/cloudsec-application-tg/*",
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
    sid     = "TagProjectALBDuringCreation"
    effect  = "Allow"
    actions = ["elasticloadbalancing:AddTags"]
    resources = [
      "arn:${data.aws_partition.current.partition}:elasticloadbalancing:${var.aws_region}:${data.aws_caller_identity.current.account_id}:loadbalancer/app/cloudsec-application-alb/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "elasticloadbalancing:CreateAction"
      values   = ["CreateLoadBalancer"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
  }



  statement {
    sid     = "TagProjectTargetGroupDuringCreation"
    effect  = "Allow"
    actions = ["elasticloadbalancing:AddTags"]
    resources = [
      "arn:${data.aws_partition.current.partition}:elasticloadbalancing:${var.aws_region}:${data.aws_caller_identity.current.account_id}:targetgroup/cloudsec-application-tg/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "elasticloadbalancing:CreateAction"
      values   = ["CreateTargetGroup"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
  }

  statement {
    sid    = "ManageProjectALBAndTargetGroupTags"
    effect = "Allow"
    actions = [
      "elasticloadbalancing:AddTags",
      "elasticloadbalancing:RemoveTags",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:elasticloadbalancing:${var.aws_region}:${data.aws_caller_identity.current.account_id}:loadbalancer/app/cloudsec-application-alb/*",
      "arn:${data.aws_partition.current.partition}:elasticloadbalancing:${var.aws_region}:${data.aws_caller_identity.current.account_id}:targetgroup/cloudsec-application-tg/*",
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

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name"]
    }
  }
}

data "aws_iam_policy_document" "terraform_apply_managed_autoscaling" {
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

  statement {
    sid    = "CreateApplicationAutoScalingGroup"
    effect = "Allow"
    actions = [
      "autoscaling:CreateAutoScalingGroup",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:autoscaling:${var.aws_region}:${data.aws_caller_identity.current.account_id}:autoScalingGroup:*:autoScalingGroupName/cloudsec-application-asg",
    ]

    condition {
      test     = "NumericEquals"
      variable = "autoscaling:MinSize"
      values   = ["0"]
    }

    condition {
      test     = "NumericEquals"
      variable = "autoscaling:MaxSize"
      values   = ["3"]
    }

    condition {
      test     = "Bool"
      variable = "autoscaling:LaunchTemplateVersionSpecified"
      values   = ["true"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project", "AmazonECSManaged"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-application-instance"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/AmazonECSManaged"
      values   = ["true"]
    }
  }

  statement {
    sid    = "ManageApplicationAutoScalingGroup"
    effect = "Allow"
    actions = [
      "autoscaling:DeleteAutoScalingGroup",
      "autoscaling:StartInstanceRefresh",
      "autoscaling:CancelInstanceRefresh",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:autoscaling:${var.aws_region}:${data.aws_caller_identity.current.account_id}:autoScalingGroup:*:autoScalingGroupName/cloudsec-application-asg",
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
    sid    = "UpdateApplicationAutoScalingGroupWithNumberedLaunchTemplateVersion"
    effect = "Allow"
    actions = [
      "autoscaling:UpdateAutoScalingGroup",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:autoscaling:${var.aws_region}:${data.aws_caller_identity.current.account_id}:autoScalingGroup:*:autoScalingGroupName/cloudsec-application-asg",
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

    condition {
      test     = "Bool"
      variable = "autoscaling:LaunchTemplateVersionSpecified"
      values   = ["true"]
    }

    condition {
      test     = "NumericEquals"
      variable = "autoscaling:MinSize"
      values   = ["0"]
    }

    condition {
      test     = "NumericEquals"
      variable = "autoscaling:MaxSize"
      values   = ["3"]
    }
  }












  statement {
    sid     = "DenyForceDeleteApplicationAutoScalingGroup"
    effect  = "Deny"
    actions = ["autoscaling:DeleteAutoScalingGroup"]
    resources = [
      "arn:${data.aws_partition.current.partition}:autoscaling:${var.aws_region}:${data.aws_caller_identity.current.account_id}:autoScalingGroup:*:autoScalingGroupName/cloudsec-application-asg",
    ]

    condition {
      test     = "Bool"
      variable = "autoscaling:ForceDelete"
      values   = ["true"]
    }
  }

  statement {
    sid    = "CreateOrUpdateApplicationAutoScalingGroupTagsSafely"
    effect = "Allow"
    actions = [
      "autoscaling:CreateOrUpdateTags",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:autoscaling:${var.aws_region}:${data.aws_caller_identity.current.account_id}:autoScalingGroup:*:autoScalingGroupName/cloudsec-application-asg",
    ]

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Project", "Environment", "AmazonECSManaged"]
    }

    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-application-instance"]
    }

    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/AmazonECSManaged"
      values   = ["true"]
    }
  }

  statement {
    sid     = "DeleteApplicationAutoScalingGroupNameTagOnly"
    effect  = "Allow"
    actions = ["autoscaling:DeleteTags"]
    resources = [
      "arn:${data.aws_partition.current.partition}:autoscaling:${var.aws_region}:${data.aws_caller_identity.current.account_id}:autoScalingGroup:*:autoScalingGroupName/cloudsec-application-asg",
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

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name"]
    }
  }
}

data "aws_iam_policy_document" "terraform_apply_managed_ssm" {
  statement {
    sid    = "ReadECSOptimizedAMIParameter"
    effect = "Allow"
    actions = [
      "ssm:GetParameter",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:ssm:${var.aws_region}::parameter/aws/service/ecs/optimized-ami/amazon-linux-2023/recommended/image_id",
    ]
  }
}

data "aws_iam_policy_document" "terraform_apply_managed_ec2_part_1" {

  statement {
    sid       = "CreateProjectVPC"
    effect    = "Allow"
    actions   = ["ec2:CreateVpc"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-vpc"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Project", "Environment"]
    }
  }

  statement {
    sid    = "ManageProjectVPC"
    effect = "Allow"

    actions = [
      "ec2:DeleteVpc",
      "ec2:ModifyVpcAttribute",
    ]

    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc/*"]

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
    sid       = "CreateProjectInternetGateway"
    effect    = "Allow"
    actions   = ["ec2:CreateInternetGateway"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:internet-gateway/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-igw"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid       = "ManageProjectInternetGateway"
    effect    = "Allow"
    actions   = ["ec2:DeleteInternetGateway"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:internet-gateway/*"]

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
    sid    = "AttachDetachProjectInternetGateway"
    effect = "Allow"

    actions = [
      "ec2:AttachInternetGateway",
      "ec2:DetachInternetGateway",
    ]

    resources = [
      "arn:aws:ec2:ap-south-1:117088935455:internet-gateway/*",
      "arn:aws:ec2:ap-south-1:117088935455:vpc/*",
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
    sid       = "CreateProjectSubnets"
    effect    = "Allow"
    actions   = ["ec2:CreateSubnet"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:subnet/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-public-a", "cloudsec-public-b", "cloudsec-private-a", "cloudsec-private-b"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Tier"
      values   = ["public", "private"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Tier", "Project", "Environment"]
    }
  }

  statement {
    sid       = "CreateSubnetsInProjectVPC"
    effect    = "Allow"
    actions   = ["ec2:CreateSubnet"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc/*"]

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
    sid    = "ManageProjectSubnets"
    effect = "Allow"

    actions = [
      "ec2:DeleteSubnet",
      "ec2:ModifySubnetAttribute",
    ]

    resources = ["arn:aws:ec2:ap-south-1:117088935455:subnet/*"]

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
    sid    = "TagProjectVPCOnCreation"
    effect = "Allow"

    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["CreateVpc"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Project", "Environment"]
    }
  }

  statement {
    sid    = "TagProjectInternetGatewayOnCreation"
    effect = "Allow"

    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:internet-gateway/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["CreateInternetGateway"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-igw"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid    = "TagProjectSubnetsOnCreation"
    effect = "Allow"

    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:subnet/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["CreateSubnet"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-public-a", "cloudsec-public-b", "cloudsec-private-a", "cloudsec-private-b"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Tier"
      values   = ["public", "private"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Tier", "Project", "Environment"]
    }
  }

  # Launch templates are created with mandatory project governance tags.
  statement {
    sid    = "CreateTaggedApplicationLaunchTemplate"
    effect = "Allow"

    actions = ["ec2:CreateLaunchTemplate"]

    resources = [
      "arn:aws:ec2:ap-south-1:117088935455:launch-template/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-application-launch-template"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  # Terraform may create new versions when the launch-template data changes.
  statement {
    sid    = "ManageTaggedApplicationLaunchTemplate"
    effect = "Allow"

    actions = [
      "ec2:CreateLaunchTemplateVersion",
      "ec2:ModifyLaunchTemplate",
      "ec2:DeleteLaunchTemplate",
    ]

    resources = [
      "arn:aws:ec2:ap-south-1:117088935455:launch-template/*",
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

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Name"
      values   = ["cloudsec-application-launch-template"]
    }
  }

  # Permit tagging only during launch-template creation.
  statement {
    sid    = "TagApplicationLaunchTemplateOnCreation"
    effect = "Allow"

    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:launch-template/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["CreateLaunchTemplate"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-application-launch-template"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }
}

data "aws_iam_policy_document" "terraform_apply_managed_ec2_part_2" {


  # RunInstances is restricted to resources referenced by the tagged
  # application launch template. IsLaunchTemplateResource prevents
  # callers from overriding resources outside that template.

  statement {
    sid       = "RunInstancesForProjectApplicationInstance"
    effect    = "Allow"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:instance/*"]

    condition {
      test     = "ArnLike"
      variable = "ec2:LaunchTemplate"
      values   = ["arn:aws:ec2:ap-south-1:117088935455:launch-template/*"]
    }

    condition {
      test     = "Bool"
      variable = "ec2:IsLaunchTemplateResource"
      values   = ["true"]
    }

    condition {
      test     = "StringEquals"
      variable = "ec2:InstanceType"
      values   = ["t3.small"]
    }

    condition {
      test     = "StringEquals"
      variable = "ec2:MetadataHttpTokens"
      values   = ["required"]
    }

    condition {
      test     = "NumericEquals"
      variable = "ec2:MetadataHttpPutResponseHopLimit"
      values   = ["1"]
    }

    condition {
      test     = "Bool"
      variable = "ec2:AssociatePublicIpAddress"
      values   = ["false"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-application-instance"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
  }

  statement {
    sid       = "RunInstancesForProjectApplicationImage"
    effect    = "Allow"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:aws:ec2:ap-south-1::image/*"]

    condition {
      test     = "ArnLike"
      variable = "ec2:LaunchTemplate"
      values   = ["arn:aws:ec2:ap-south-1:117088935455:launch-template/*"]
    }

    condition {
      test     = "Bool"
      variable = "ec2:IsLaunchTemplateResource"
      values   = ["true"]
    }

    condition {
      test     = "StringEquals"
      variable = "ec2:Owner"
      values   = ["591542846629"]
    }
  }

  statement {
    sid       = "RunInstancesForProjectApplicationSnapshot"
    effect    = "Allow"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:aws:ec2:ap-south-1:591542846629:snapshot/*"]

    condition {
      test     = "ArnLike"
      variable = "ec2:LaunchTemplate"
      values   = ["arn:aws:ec2:ap-south-1:117088935455:launch-template/*"]
    }

    condition {
      test     = "Bool"
      variable = "ec2:IsLaunchTemplateResource"
      values   = ["true"]
    }
  }

  statement {
    sid       = "RunInstancesForProjectApplicationSubnet"
    effect    = "Allow"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:subnet/*"]

    condition {
      test     = "ArnLike"
      variable = "ec2:LaunchTemplate"
      values   = ["arn:aws:ec2:ap-south-1:117088935455:launch-template/*"]
    }

    condition {
      test     = "Bool"
      variable = "ec2:IsLaunchTemplateResource"
      values   = ["true"]
    }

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

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Tier"
      values   = ["private"]
    }
  }

  statement {
    sid       = "RunInstancesForProjectApplicationNetworkInterface"
    effect    = "Allow"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:network-interface/*"]

    condition {
      test     = "ArnLike"
      variable = "ec2:LaunchTemplate"
      values   = ["arn:aws:ec2:ap-south-1:117088935455:launch-template/*"]
    }

    condition {
      test     = "Bool"
      variable = "ec2:IsLaunchTemplateResource"
      values   = ["true"]
    }

    condition {
      test     = "ArnLike"
      variable = "ec2:Subnet"
      values   = ["arn:aws:ec2:ap-south-1:117088935455:subnet/*"]
    }

    condition {
      test     = "Bool"
      variable = "ec2:AssociatePublicIpAddress"
      values   = ["false"]
    }
  }

  statement {
    sid       = "RunInstancesForProjectApplicationSecurityGroup"
    effect    = "Allow"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:security-group/*"]

    condition {
      test     = "ArnLike"
      variable = "ec2:LaunchTemplate"
      values   = ["arn:aws:ec2:ap-south-1:117088935455:launch-template/*"]
    }

    condition {
      test     = "Bool"
      variable = "ec2:IsLaunchTemplateResource"
      values   = ["true"]
    }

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

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Name"
      values   = ["cloudsec-app-sg"]
    }
  }

  statement {
    sid       = "RunInstancesForProjectApplicationVolume"
    effect    = "Allow"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:volume/*"]

    condition {
      test     = "ArnLike"
      variable = "ec2:LaunchTemplate"
      values   = ["arn:aws:ec2:ap-south-1:117088935455:launch-template/*"]
    }

    condition {
      test     = "Bool"
      variable = "ec2:IsLaunchTemplateResource"
      values   = ["true"]
    }

    condition {
      test     = "Bool"
      variable = "ec2:Encrypted"
      values   = ["true"]
    }

    condition {
      test     = "StringEquals"
      variable = "ec2:VolumeType"
      values   = ["gp3"]
    }

    condition {
      test     = "NumericEquals"
      variable = "ec2:VolumeSize"
      values   = ["12"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-application-volume"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
  }

  statement {
    sid       = "RunInstancesForProjectLaunchTemplate"
    effect    = "Allow"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:launch-template/*"]

    condition {
      test     = "ArnLike"
      variable = "ec2:LaunchTemplate"
      values   = ["arn:aws:ec2:ap-south-1:117088935455:launch-template/*"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Name"
      values   = ["cloudsec-application-launch-template"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
  }

  # Launch-template instance and volume tags may only be applied
  # as part of RunInstances, never to existing resources.

  statement {
    sid    = "TagProjectApplicationInstancesOnRun"
    effect = "Allow"

    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:instance/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["RunInstances"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-application-instance"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid    = "TagProjectApplicationVolumesOnRun"
    effect = "Allow"

    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:volume/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["RunInstances"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-application-volume"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid       = "CreateProjectRouteTables"
    effect    = "Allow"
    actions   = ["ec2:CreateRouteTable"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:route-table/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-public-rt", "cloudsec-private-rt"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid       = "CreateRouteTablesInProjectVPC"
    effect    = "Allow"
    actions   = ["ec2:CreateRouteTable"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc/*"]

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
    sid       = "ManageProjectRouteTables"
    effect    = "Allow"
    actions   = ["ec2:DeleteRouteTable"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:route-table/*"]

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

data "aws_iam_policy_document" "terraform_apply_managed_ec2_part_3" {

  statement {
    sid    = "ManageRoutesInProjectRouteTables"
    effect = "Allow"

    actions = [
      "ec2:CreateRoute",
      "ec2:ReplaceRoute",
      "ec2:DeleteRoute",
    ]

    resources = ["arn:aws:ec2:ap-south-1:117088935455:route-table/*"]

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
    sid    = "AssociateProjectSubnetsWithRouteTables"
    effect = "Allow"

    actions = [
      "ec2:AssociateRouteTable",
      "ec2:ReplaceRouteTableAssociation",
      "ec2:DisassociateRouteTable",
    ]

    resources = [
      "arn:aws:ec2:ap-south-1:117088935455:route-table/*",
      "arn:aws:ec2:ap-south-1:117088935455:subnet/*",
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
    sid    = "TagProjectRouteTablesOnCreation"
    effect = "Allow"

    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:route-table/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["CreateRouteTable"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-public-rt", "cloudsec-private-rt"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }



  # GROUP 3: Security groups and separately managed security-group rules.

  statement {
    sid    = "CreateTaggedProjectSecurityGroups"
    effect = "Allow"

    actions   = ["ec2:CreateSecurityGroup"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:security-group/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values = [
        "cloudsec-alb-sg",
        "cloudsec-app-sg",
        "cloudsec-api-vpc-link-sg",
        "cloudsec-ecs-tasks-sg",
        "cloudsec-ssm-endpoints-sg",
        "cloudsec-ecr-endpoints-sg",
        "cloudsec-ecs-endpoints-sg",
      ]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid       = "CreateSecurityGroupsInProjectVPC"
    effect    = "Allow"
    actions   = ["ec2:CreateSecurityGroup"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc/*"]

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
    sid    = "ManageProjectSecurityGroups"
    effect = "Allow"

    actions = [
      "ec2:DeleteSecurityGroup",
      "ec2:RevokeSecurityGroupIngress",
      "ec2:RevokeSecurityGroupEgress",
    ]

    resources = ["arn:aws:ec2:ap-south-1:117088935455:security-group/*"]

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
    sid    = "CreateRulesOnProjectSecurityGroups"
    effect = "Allow"

    actions = [
      "ec2:AuthorizeSecurityGroupIngress",
      "ec2:AuthorizeSecurityGroupEgress",
    ]

    resources = ["arn:aws:ec2:ap-south-1:117088935455:security-group/*"]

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
    sid    = "CreateTaggedProjectSecurityGroupRules"
    effect = "Allow"

    actions = [
      "ec2:AuthorizeSecurityGroupIngress",
      "ec2:AuthorizeSecurityGroupEgress",
    ]

    resources = ["arn:aws:ec2:ap-south-1:117088935455:security-group-rule/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Project", "Environment"]
    }
  }

  statement {
    sid    = "ManageProjectSecurityGroupRules"
    effect = "Allow"

    actions = [
      "ec2:ModifySecurityGroupRules",
    ]

    resources = [
      "arn:aws:ec2:ap-south-1:117088935455:security-group/*",
      "arn:aws:ec2:ap-south-1:117088935455:security-group-rule/*",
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

  # Prefix lists are referenced by the S3 and DynamoDB gateway endpoint rules.
  # This authorizes their use during rule modification, not prefix-list mutation.
  statement {
    sid     = "ManageRulesUsingRegionalPrefixLists"
    effect  = "Allow"
    actions = ["ec2:ModifySecurityGroupRules"]

    resources = [
      "arn:aws:ec2:ap-south-1:aws:prefix-list/pl-78a54011",
      "arn:aws:ec2:ap-south-1:aws:prefix-list/pl-66a7420f",
    ]
  }

  statement {
    sid    = "TagProjectSecurityGroupsOnCreation"
    effect = "Allow"

    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:security-group/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["CreateSecurityGroup"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid    = "TagProjectSecurityGroupRulesOnCreation"
    effect = "Allow"

    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:security-group-rule/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values = [
        "AuthorizeSecurityGroupIngress",
        "AuthorizeSecurityGroupEgress",
      ]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Project", "Environment"]
    }
  }


  statement {
    sid    = "ReadVpcEndpointsAndFlowLogs"
    effect = "Allow"

    actions = [
      "ec2:DescribeFlowLogs",
      "ec2:DescribeVpcEndpoints",
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }
}

data "aws_iam_policy_document" "terraform_apply_managed_ec2_part_4" {

  statement {
    sid       = "CreateTaggedProjectVpcEndpoints"
    effect    = "Allow"
    actions   = ["ec2:CreateVpcEndpoint"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc-endpoint/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values = [
        "cloudsec-ssm-endpoint",
        "cloudsec-ssmmessages-endpoint",
        "cloudsec-s3-endpoint",
        "cloudsec-dynamodb-endpoint",
        "cloudsec-ecr-api-endpoint",
        "cloudsec-ecr-dkr-endpoint",
        "cloudsec-ecs-endpoint",
        "cloudsec-ecs-agent-endpoint",
        "cloudsec-ecs-telemetry-endpoint",
        "cloudsec-cloudwatch-logs-endpoint",
        "cloudsec-secretsmanager-endpoint",
      ]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }

    condition {
      test     = "StringEquals"
      variable = "ec2:VpceServiceName"
      values = [
        "com.amazonaws.ap-south-1.ssm",
        "com.amazonaws.ap-south-1.ssmmessages",
        "com.amazonaws.ap-south-1.s3",
        "com.amazonaws.ap-south-1.dynamodb",
        "com.amazonaws.ap-south-1.ecr.api",
        "com.amazonaws.ap-south-1.ecr.dkr",
        "com.amazonaws.ap-south-1.ecs",
        "com.amazonaws.ap-south-1.ecs-agent",
        "com.amazonaws.ap-south-1.ecs-telemetry",
        "com.amazonaws.ap-south-1.logs",
        "com.amazonaws.ap-south-1.secretsmanager",
      ]
    }
  }

  statement {
    sid    = "CreateVpcEndpointsInProjectNetwork"
    effect = "Allow"

    actions = ["ec2:CreateVpcEndpoint"]

    resources = [
      "arn:aws:ec2:ap-south-1:117088935455:vpc/*",
      "arn:aws:ec2:ap-south-1:117088935455:subnet/*",
      "arn:aws:ec2:ap-south-1:117088935455:security-group/*",
      "arn:aws:ec2:ap-south-1:117088935455:route-table/*",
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
    sid    = "ManageTaggedProjectVpcEndpoints"
    effect = "Allow"

    actions = [
      "ec2:ModifyVpcEndpoint",
    ]

    resources = [
      "arn:aws:ec2:ap-south-1:117088935455:vpc-endpoint/*",
      "arn:aws:ec2:ap-south-1:117088935455:route-table/*",
      "arn:aws:ec2:ap-south-1:117088935455:security-group/*",
      "arn:aws:ec2:ap-south-1:117088935455:subnet/*",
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
    sid       = "DeleteTaggedProjectVpcEndpoints"
    effect    = "Allow"
    actions   = ["ec2:DeleteVpcEndpoints"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc-endpoint/*"]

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
    sid       = "TagProjectVpcEndpointsOnCreation"
    effect    = "Allow"
    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc-endpoint/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["CreateVpcEndpoint"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid       = "CreateTaggedProjectVpcFlowLogs"
    effect    = "Allow"
    actions   = ["ec2:CreateFlowLogs"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc-flow-log/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-vpc-flow-logs"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid       = "CreateFlowLogsForProjectVPC"
    effect    = "Allow"
    actions   = ["ec2:CreateFlowLogs"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc/*"]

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
    sid       = "DeleteTaggedProjectVpcFlowLogs"
    effect    = "Allow"
    actions   = ["ec2:DeleteFlowLogs"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc-flow-log/*"]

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
    sid       = "TagProjectVpcFlowLogsOnCreation"
    effect    = "Allow"
    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:ap-south-1:117088935455:vpc-flow-log/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["CreateFlowLogs"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

}

data "aws_iam_policy_document" "terraform_apply_managed_flow_logs_delivery" {
  statement {
    sid    = "ManageS3FlowLogsDelivery"
    effect = "Allow"

    actions = [
      "logs:CreateLogDelivery",
      "logs:DeleteLogDelivery",
    ]

    resources = ["*"]
  }
}

data "aws_iam_policy_document" "terraform_apply_managed_cloudwatch_delivery_part_1" {
  statement {
    sid    = "ReadFrontendCloudWatchLogDelivery"
    effect = "Allow"
    actions = [
      "logs:GetDelivery",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery:*",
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
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/ManagedBy"
      values   = ["Terraform"]
    }
  }

  statement {
    sid    = "ReadFrontendCloudWatchLogDeliverySource"
    effect = "Allow"
    actions = [
      "logs:GetDeliverySource",
      "logs:ListTagsForResource",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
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
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/ManagedBy"
      values   = ["Terraform"]
    }
  }

  statement {
    sid    = "ReadFrontendCloudWatchLogDeliveryDestination"
    effect = "Allow"
    actions = [
      "logs:GetDeliveryDestination",
      "logs:ListTagsForResource",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3",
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
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/ManagedBy"
      values   = ["Terraform"]
    }
  }

  # CreateDelivery authorizes the new delivery and both existing endpoints.
  statement {
    sid     = "CreateTaggedFrontendCloudWatchDelivery"
    effect  = "Allow"
    actions = ["logs:CreateDelivery"]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery:*",
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/ManagedBy"
      values   = ["Terraform"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Project", "Environment", "ManagedBy"]
    }
  }

  statement {
    sid     = "UseTaggedFrontendCloudWatchDeliveryEndpoints"
    effect  = "Allow"
    actions = ["logs:CreateDelivery"]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3",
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
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/ManagedBy"
      values   = ["Terraform"]
    }
  }

  statement {
    sid     = "UpdateTaggedFrontendCloudWatchDelivery"
    effect  = "Allow"
    actions = ["logs:UpdateDeliveryConfiguration"]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery:*",
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3",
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
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/ManagedBy"
      values   = ["Terraform"]
    }
  }

  statement {
    sid     = "DeleteTaggedFrontendCloudWatchDelivery"
    effect  = "Allow"
    actions = ["logs:DeleteDelivery"]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery:*",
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
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/ManagedBy"
      values   = ["Terraform"]
    }
  }

  statement {
    sid     = "ManageTaggedFrontendCloudWatchDeliverySource"
    effect  = "Allow"
    actions = ["logs:PutDeliverySource"]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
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
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/ManagedBy"
      values   = ["Terraform"]
    }
  }

  statement {
    sid     = "DeleteTaggedFrontendCloudWatchDeliverySource"
    effect  = "Allow"
    actions = ["logs:DeleteDeliverySource"]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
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
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/ManagedBy"
      values   = ["Terraform"]
    }
  }

  statement {
    sid     = "CreateOrUpdateTaggedFrontendCloudWatchDeliverySource"
    effect  = "Allow"
    actions = ["logs:PutDeliverySource"]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/ManagedBy"
      values   = ["Terraform"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Project", "Environment", "ManagedBy"]
    }
    condition {
      test     = "ForAllValues:ArnLike"
      variable = "logs:LogGeneratingResourceArns"
      values   = ["arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:distribution/*"]
    }
  }

  statement {
    sid    = "ManageTaggedFrontendCloudWatchDeliveryDestination"
    effect = "Allow"
    actions = [
      "logs:PutDeliveryDestination",
      "logs:DeleteDeliveryDestination",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3",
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
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/ManagedBy"
      values   = ["Terraform"]
    }
  }

  statement {
    sid     = "CreateOrUpdateTaggedFrontendCloudWatchDeliveryDestination"
    effect  = "Allow"
    actions = ["logs:PutDeliveryDestination"]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3",
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/ManagedBy"
      values   = ["Terraform"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Project", "Environment", "ManagedBy"]
    }
    condition {
      test     = "ArnLike"
      variable = "logs:DeliveryDestinationResourceArn"
      values   = ["arn:${data.aws_partition.current.partition}:s3:::cloudsec-s3-access-logs-${data.aws_caller_identity.current.account_id}-*"]
    }
  }
}

data "aws_iam_policy_document" "terraform_apply_managed_cloudwatch_delivery_part_2" {

  statement {
    sid     = "TagFrontendCloudWatchDeliveryResources"
    effect  = "Allow"
    actions = ["logs:TagResource"]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery:*",
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3",
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/ManagedBy"
      values   = ["Terraform"]
    }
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
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/ManagedBy"
      values   = ["Terraform"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Project", "Environment", "ManagedBy"]
    }
  }

  statement {
    sid     = "ListTagsForTaggedFrontendCloudWatchDeliveryResources"
    effect  = "Allow"
    actions = ["logs:ListTagsForResource"]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery:*",
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3",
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
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/ManagedBy"
      values   = ["Terraform"]
    }
  }

  statement {
    sid     = "UntagOnlyFrontendCloudWatchDeliveryNameTag"
    effect  = "Allow"
    actions = ["logs:UntagResource"]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery:*",
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
      "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3",
    ]
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name"]
    }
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
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/ManagedBy"
      values   = ["Terraform"]
    }
  }

  statement {
    sid    = "ManageCloudFrontLogDeliveryDestinationBucketPolicy"
    effect = "Allow"
    actions = [
      "s3:GetBucketPolicy",
      "s3:PutBucketPolicy",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:s3:::cloudsec-s3-access-logs-${data.aws_caller_identity.current.account_id}-*",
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

data "aws_iam_policy_document" "terraform_apply_managed_cloudtrail" {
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
    sid    = "ManageProjectCloudTrail"
    effect = "Allow"
    actions = [
      "cloudtrail:CreateTrail",
      "cloudtrail:UpdateTrail",
      "cloudtrail:DeleteTrail",
      "cloudtrail:StartLogging",
      "cloudtrail:StopLogging",
      "cloudtrail:PutEventSelectors",
      "cloudtrail:AddTags",
      "cloudtrail:RemoveTags",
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

  statement {
    sid    = "CreateProjectCloudTrailLoggingRole"
    effect = "Allow"
    actions = [
      "iam:CreateRole",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudTrailCloudWatchLogsRole",
    ]
    condition {
      test     = "StringEquals"
      variable = "iam:PermissionsBoundary"
      values   = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-CloudTrailCloudWatchLogsRole"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid    = "ManageProjectCloudTrailLoggingRole"
    effect = "Allow"
    actions = [
      "iam:DeleteRole",
      "iam:UpdateAssumeRolePolicy",
      "iam:DeleteRolePolicy",
    ]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudTrailCloudWatchLogsRole"]
  }

  statement {
    sid       = "ManageProjectCloudTrailLoggingRoleInlinePolicy"
    effect    = "Allow"
    actions   = ["iam:PutRolePolicy"]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudTrailCloudWatchLogsRole"]

    condition {
      test     = "StringEquals"
      variable = "iam:PermissionsBoundary"
      values   = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-CloudTrailCloudWatchLogsRole"]
    }
  }

  statement {
    sid       = "SetProjectCloudTrailLoggingRolePermissionsBoundary"
    effect    = "Allow"
    actions   = ["iam:PutRolePermissionsBoundary"]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudTrailCloudWatchLogsRole"]

    condition {
      test     = "StringEquals"
      variable = "iam:PermissionsBoundary"
      values   = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-CloudTrailCloudWatchLogsRole"]
    }
  }

  statement {
    sid       = "UntagProjectCloudTrailLoggingRoleName"
    effect    = "Allow"
    actions   = ["iam:UntagRole"]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudTrailCloudWatchLogsRole"]

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name"]
    }
  }

  statement {
    sid    = "ManageProjectCloudTrailLoggingRoleTags"
    effect = "Allow"
    actions = [
      "iam:TagRole",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudTrailCloudWatchLogsRole",
    ]
    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }
}

data "aws_iam_policy_document" "terraform_apply_managed_cloudwatch_part_1" {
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
    sid    = "ManageProjectCloudWatchLogGroups"
    effect = "Allow"
    actions = [
      "logs:DeleteLogGroup",
      "logs:PutRetentionPolicy",
      "logs:DeleteRetentionPolicy",
      "logs:AssociateKmsKey",
      "logs:DisassociateKmsKey",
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
    sid     = "CreateProjectCloudWatchLogGroups"
    effect  = "Allow"
    actions = ["logs:CreateLogGroup"]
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

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project", "Purpose"]
    }
  }

  statement {
    sid     = "TagProjectCloudWatchLogGroups"
    effect  = "Allow"
    actions = ["logs:TagResource"]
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

    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project", "Purpose"]
    }
  }
}

data "aws_iam_policy_document" "terraform_apply_managed_cloudwatch_part_2" {

  statement {
    sid     = "UntagNonOwnershipCloudWatchLogGroupTags"
    effect  = "Allow"
    actions = ["logs:UntagResource"]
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

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Purpose"]
    }
  }

  statement {
    sid    = "ManageProjectCloudTrailMetricFilters"
    effect = "Allow"
    actions = [
      "logs:PutMetricFilter",
      "logs:DeleteMetricFilter",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/cloudtrail/cloudsec-account-audit-trail",
    ]
  }

  statement {
    sid       = "ReadProjectCloudWatchAlarms"
    effect    = "Allow"
    actions   = ["cloudwatch:DescribeAlarms", "cloudwatch:ListTagsForResource"]
    resources = ["arn:${data.aws_partition.current.partition}:cloudwatch:${var.aws_region}:${data.aws_caller_identity.current.account_id}:alarm:cloudsec-*"]
  }

  statement {
    sid       = "ManageProjectCloudWatchAlarms"
    effect    = "Allow"
    actions   = ["cloudwatch:DeleteAlarms"]
    resources = ["arn:${data.aws_partition.current.partition}:cloudwatch:${var.aws_region}:${data.aws_caller_identity.current.account_id}:alarm:cloudsec-*"]
  }

  statement {
    sid       = "PutProjectCloudWatchAlarms"
    effect    = "Allow"
    actions   = ["cloudwatch:PutMetricAlarm"]
    resources = ["arn:${data.aws_partition.current.partition}:cloudwatch:${var.aws_region}:${data.aws_caller_identity.current.account_id}:alarm:cloudsec-*"]

    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid       = "TagProjectCloudWatchAlarms"
    effect    = "Allow"
    actions   = ["cloudwatch:TagResource"]
    resources = ["arn:${data.aws_partition.current.partition}:cloudwatch:${var.aws_region}:${data.aws_caller_identity.current.account_id}:alarm:cloudsec-*"]

    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid       = "UntagProjectCloudWatchAlarmName"
    effect    = "Allow"
    actions   = ["cloudwatch:UntagResource"]
    resources = ["arn:${data.aws_partition.current.partition}:cloudwatch:${var.aws_region}:${data.aws_caller_identity.current.account_id}:alarm:cloudsec-*"]

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name"]
    }
  }
}

data "aws_iam_policy_document" "terraform_apply_managed_sns" {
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
    sid     = "CreateProjectSNSTopics"
    effect  = "Allow"
    actions = ["sns:CreateTopic"]
    resources = [
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-cloudtrail-delivery-notifications",
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-security-alerts",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project", "Purpose"]
    }
  }

  statement {
    sid    = "ManageProjectSNSTopics"
    effect = "Allow"
    actions = [
      "sns:SetTopicAttributes",
      "sns:DeleteTopic",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-cloudtrail-delivery-notifications",
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-security-alerts",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
  }

  statement {
    sid     = "TagProjectSNSTopics"
    effect  = "Allow"
    actions = ["sns:TagResource"]
    resources = [
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-cloudtrail-delivery-notifications",
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-security-alerts",
    ]

    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project", "Purpose"]
    }
  }

  statement {
    sid     = "UntagNonOwnershipProjectSNSTags"
    effect  = "Allow"
    actions = ["sns:UntagResource"]
    resources = [
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-cloudtrail-delivery-notifications",
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-security-alerts",
    ]

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Purpose"]
    }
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

  statement {
    sid     = "ManageProjectEmailSubscriptions"
    effect  = "Allow"
    actions = ["sns:Subscribe"]
    resources = [
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-cloudtrail-delivery-notifications",
      "arn:${data.aws_partition.current.partition}:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cloudsec-security-alerts",
    ]
    condition {
      test     = "StringEquals"
      variable = "sns:Protocol"
      values   = ["email"]
    }
    condition {
      test     = "StringEquals"
      variable = "sns:Endpoint"
      values   = ["harsh.maurya.cybersec@gmail.com"]
    }
  }

}

locals {
  terraform_apply_iam_role_boundaries = {
    "CloudSec-GitHubBackendImagePublishRole"           = "CloudSec-GitHubBackendImagePublishBoundary"
    "CloudSec-GitHubFrontendDeployRole"                = "CloudSec-GitHubFrontendDeployBoundary"
    "CloudSec-GitHubLambdaSigningRole"                 = "CloudSec-GitHubLambdaSigningBoundary"
    "cloudsec-api-gateway-cloudwatch"                  = "CloudSec-Boundary-cloudsec-api-gateway-cloudwatch"
    "cloudsec-document-cleanup-lambda-role"            = "CloudSec-Boundary-cloudsec-document-cleanup-lambda-role"
    "cloudsec-document-cleanup-scheduler-role"         = "CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role"
    "cloudsec-document-expiry-lambda-role"             = "CloudSec-Boundary-cloudsec-document-expiry-lambda-role"
    "cloudsec-document-expiry-scheduler-role"          = "CloudSec-Boundary-cloudsec-document-expiry-scheduler-role"
    "cloudsec-document-finalization-lambda-role"       = "CloudSec-Boundary-cloudsec-document-finalization-lambda-role"
    "cloudsec-document-finalization-scheduler-role"    = "CloudSec-Boundary-cloudsec-document-finalization-scheduler-role"
    "cloudsec-document-version-hygiene-lambda-role"    = "CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role"
    "cloudsec-document-version-hygiene-scheduler-role" = "CloudSec-Boundary-cloudsec-document-version-hygiene-scheduler-role"
    "cloudsec-ec2-ssm-role"                            = "CloudSec-Boundary-cloudsec-ec2-ssm-role"
    "cloudsec-ecs-application-task-role"               = "CloudSec-Boundary-cloudsec-ecs-application-task"
    "cloudsec-ecs-task-execution-role"                 = "CloudSec-Boundary-cloudsec-ecs-task-execution"
    "cloudsec-jwks-scheduler-role"                     = "CloudSec-Boundary-cloudsec-jwks-scheduler-role"
    "cloudsec-jwks-sync-lambda-role"                   = "CloudSec-Boundary-cloudsec-jwks-sync-lambda-role"
    "cloudsec-tenant-admin-provisioner"                = "CloudSec-Boundary-cloudsec-tenant-admin-provisioner"
  }
}

locals {
  terraform_apply_iam_role_arns = [
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-GitHubBackendImagePublishRole",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-GitHubFrontendDeployRole",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-GitHubLambdaSigningRole",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-api-gateway-cloudwatch",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-document-cleanup-lambda-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-document-cleanup-scheduler-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-document-expiry-lambda-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-document-expiry-scheduler-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-document-finalization-lambda-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-document-finalization-scheduler-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-document-version-hygiene-lambda-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-document-version-hygiene-scheduler-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-ec2-ssm-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-ecs-application-task-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-ecs-task-execution-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-jwks-scheduler-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-jwks-sync-lambda-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-tenant-admin-provisioner",
  ]
  terraform_apply_iam_boundary_policy_names = [
    "CloudSec-Boundary-CloudTrailCloudWatchLogsRole",
    "CloudSec-Boundary-cloudsec-api-gateway-cloudwatch",
    "CloudSec-Boundary-cloudsec-document-cleanup-lambda-role",
    "CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role",
    "CloudSec-Boundary-cloudsec-document-expiry-lambda-role",
    "CloudSec-Boundary-cloudsec-document-expiry-scheduler-role",
    "CloudSec-Boundary-cloudsec-document-finalization-lambda-role",
    "CloudSec-Boundary-cloudsec-document-finalization-scheduler-role",
    "CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role",
    "CloudSec-Boundary-cloudsec-document-version-hygiene-scheduler-role",
    "CloudSec-Boundary-cloudsec-ec2-ssm-role",
    "CloudSec-Boundary-cloudsec-ecs-application-task",
    "CloudSec-Boundary-cloudsec-ecs-task-execution",
    "CloudSec-Boundary-cloudsec-jwks-scheduler-role",
    "CloudSec-Boundary-cloudsec-jwks-sync-lambda-role",
    "CloudSec-Boundary-cloudsec-tenant-admin-provisioner",
    "CloudSec-GitHubBackendImagePublishBoundary",
    "CloudSec-GitHubFrontendDeployBoundary",
    "CloudSec-GitHubLambdaSigningBoundary",
  ]

  terraform_apply_iam_boundary_policy_arns = [
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-CloudTrailCloudWatchLogsRole",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-api-gateway-cloudwatch",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-document-cleanup-lambda-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-document-expiry-lambda-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-document-expiry-scheduler-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-document-finalization-lambda-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-document-finalization-scheduler-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-document-version-hygiene-scheduler-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-ec2-ssm-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-ecs-application-task",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-ecs-task-execution",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-jwks-scheduler-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-cloudsec-tenant-admin-provisioner",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-GitHubBackendImagePublishBoundary",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-GitHubFrontendDeployBoundary",
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-GitHubLambdaSigningBoundary",
  ]
}


data "aws_iam_policy_document" "terraform_apply_managed_boundary_policy_versions" {
  statement {
    sid    = "ManageApprovedBoundaryPolicyVersionsForGeneralApply"
    effect = "Allow"
    actions = [
      "iam:CreatePolicyVersion",
      "iam:DeletePolicyVersion",
      "iam:GetPolicy",
      "iam:GetPolicyVersion",
      "iam:ListPolicyVersions",
      "iam:SetDefaultPolicyVersion",
    ]
    resources = local.terraform_apply_iam_boundary_policy_arns
  }
}


data "aws_iam_policy_document" "terraform_apply_managed_iam_governance" {
  statement {
    sid       = "CreateApprovedBoundaryPolicies"
    effect    = "Allow"
    actions   = ["iam:CreatePolicy"]
    resources = local.terraform_apply_iam_boundary_policy_arns

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = local.terraform_apply_iam_boundary_policy_names
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid    = "ManageApprovedBoundaryPolicyVersions"
    effect = "Allow"
    actions = [
      "iam:CreatePolicyVersion",
      "iam:DeletePolicy",
      "iam:DeletePolicyVersion",
      "iam:SetDefaultPolicyVersion",
      "iam:GetPolicy",
      "iam:GetPolicyVersion",
      "iam:ListPolicyVersions",
    ]
    resources = local.terraform_apply_iam_boundary_policy_arns
  }

  statement {
    sid       = "TagApprovedBoundaryPolicies"
    effect    = "Allow"
    actions   = ["iam:TagPolicy"]
    resources = local.terraform_apply_iam_boundary_policy_arns

    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Name"
      values   = local.terraform_apply_iam_boundary_policy_names
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid    = "ReadApprovedGovernanceRoles"
    effect = "Allow"
    actions = [
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:ListRolePolicies",
      "iam:ListRoleTags",
      "iam:ListAttachedRolePolicies",
    ]
    resources = local.terraform_apply_iam_role_arns
  }

  statement {
    sid    = "ManageApprovedGovernanceRoles"
    effect = "Allow"
    actions = [
      "iam:DeleteRole",
      "iam:PutRolePolicy",
      "iam:DeleteRolePolicy",
    ]
    resources = local.terraform_apply_iam_role_arns
  }

  dynamic "statement" {
    for_each = local.terraform_apply_iam_role_boundaries
    content {
      sid       = "TagApprovedRole${replace(replace(statement.key, "-", ""), "_", "")}"
      effect    = "Allow"
      actions   = ["iam:TagRole"]
      resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/${statement.key}"]

      condition {
        test     = "StringEquals"
        variable = "aws:RequestTag/Project"
        values   = ["AWS-Secure-Infrastructure"]
      }
      condition {
        test     = "StringEquals"
        variable = "aws:RequestTag/Environment"
        values   = ["dev"]
      }
      condition {
        test     = "StringEquals"
        variable = "aws:RequestTag/Name"
        values   = [statement.key]
      }
      condition {
        test     = "ForAllValues:StringEquals"
        variable = "aws:TagKeys"
        values   = statement.key == "cloudsec-tenant-admin-provisioner" ? ["Name", "Environment", "Project", "Purpose"] : ["Name", "Environment", "Project"]
      }
      dynamic "condition" {
        for_each = statement.key == "cloudsec-tenant-admin-provisioner" ? [true] : []
        content {
          test     = "StringEqualsIfExists"
          variable = "aws:RequestTag/Purpose"
          values   = ["TenantAdminBootstrap"]
        }
      }
    }
  }

  dynamic "statement" {
    for_each = local.terraform_apply_iam_role_boundaries
    content {
      sid       = "CreateApprovedRole${replace(replace(statement.key, "-", ""), "_", "")}"
      effect    = "Allow"
      actions   = ["iam:CreateRole"]
      resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/${statement.key}"]

      condition {
        test     = "StringEquals"
        variable = "iam:PermissionsBoundary"
        values   = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/${statement.value}"]
      }
      condition {
        test     = "StringEquals"
        variable = "aws:RequestTag/Environment"
        values   = ["dev"]
      }
      condition {
        test     = "StringEquals"
        variable = "aws:RequestTag/Project"
        values   = ["AWS-Secure-Infrastructure"]
      }
      condition {
        test     = "StringEquals"
        variable = "aws:RequestTag/Name"
        values   = [statement.key]
      }
      condition {
        test     = "ForAllValues:StringEquals"
        variable = "aws:TagKeys"
        values   = statement.key == "cloudsec-tenant-admin-provisioner" ? ["Name", "Environment", "Project", "Purpose"] : ["Name", "Environment", "Project"]
      }
      dynamic "condition" {
        for_each = statement.key == "cloudsec-tenant-admin-provisioner" ? [true] : []
        content {
          test     = "StringEquals"
          variable = "aws:RequestTag/Purpose"
          values   = ["TenantAdminBootstrap"]
        }
      }
    }
  }

  dynamic "statement" {
    for_each = local.terraform_apply_iam_role_boundaries
    content {
      sid       = "SetMatchingBoundary${replace(replace(statement.key, "-", ""), "_", "")}"
      effect    = "Allow"
      actions   = ["iam:PutRolePermissionsBoundary"]
      resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/${statement.key}"]

      condition {
        test     = "StringEquals"
        variable = "iam:PermissionsBoundary"
        values   = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/${statement.value}"]
      }
    }
  }

  statement {
    sid    = "AttachOnlyApprovedAWSManagedPolicies"
    effect = "Allow"
    actions = [
      "iam:AttachRolePolicy",
      "iam:DetachRolePolicy",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-api-gateway-cloudwatch",
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-ec2-ssm-role",
    ]
    condition {
      test     = "StringEquals"
      variable = "iam:PolicyARN"
      values = [
        "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs",
        "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore",
      ]
    }
  }

  statement {
    sid       = "CreateApprovedEC2SSMInstanceProfile"
    effect    = "Allow"
    actions   = ["iam:CreateInstanceProfile"]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:instance-profile/cloudsec-ec2-ssm-profile"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-ec2-ssm-profile"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }

  statement {
    sid       = "AddApprovedRoleToEC2SSMInstanceProfile"
    effect    = "Allow"
    actions   = ["iam:AddRoleToInstanceProfile"]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:instance-profile/cloudsec-ec2-ssm-profile"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Name"
      values   = ["cloudsec-ec2-ssm-profile"]
    }
  }

  statement {
    sid       = "PassApprovedEC2SSMRoleToEC2"
    effect    = "Allow"
    actions   = ["iam:PassRole"]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/cloudsec-ec2-ssm-role"]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ec2.amazonaws.com"]
    }

    condition {
      test     = "ArnLike"
      variable = "iam:AssociatedResourceArn"
      values   = ["arn:${data.aws_partition.current.partition}:ec2:*:${data.aws_caller_identity.current.account_id}:instance/*"]
    }
  }

  statement {
    sid       = "RemoveRoleFromEC2SSMInstanceProfile"
    effect    = "Allow"
    actions   = ["iam:RemoveRoleFromInstanceProfile"]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:instance-profile/cloudsec-ec2-ssm-profile"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Name"
      values   = ["cloudsec-ec2-ssm-profile"]
    }
  }

  statement {
    sid    = "ReadAndDeleteApprovedEC2SSMInstanceProfile"
    effect = "Allow"
    actions = [
      "iam:DeleteInstanceProfile",
      "iam:GetInstanceProfile",
    ]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:instance-profile/cloudsec-ec2-ssm-profile"]
  }

  statement {
    sid       = "TagApprovedEC2SSMInstanceProfile"
    effect    = "Allow"
    actions   = ["iam:TagInstanceProfile"]
    resources = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:instance-profile/cloudsec-ec2-ssm-profile"]

    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Project"
      values   = ["AWS-Secure-Infrastructure"]
    }
    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Environment"
      values   = ["dev"]
    }
    condition {
      test     = "StringEqualsIfExists"
      variable = "aws:RequestTag/Name"
      values   = ["cloudsec-ec2-ssm-profile"]
    }
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["Name", "Environment", "Project"]
    }
  }
}


locals {
  terraform_apply_iam_governance_fixed_sids = toset([
    "CreateApprovedBoundaryPolicies",
    "ManageApprovedBoundaryPolicyVersions",
    "TagApprovedBoundaryPolicies",
    "ReadApprovedGovernanceRoles",
    "ManageApprovedGovernanceRoles",
    "AttachOnlyApprovedAWSManagedPolicies",
    "CreateApprovedEC2SSMInstanceProfile",
    "AddApprovedRoleToEC2SSMInstanceProfile",
    "PassApprovedEC2SSMRoleToEC2",
    "RemoveRoleFromEC2SSMInstanceProfile",
    "ReadAndDeleteApprovedEC2SSMInstanceProfile",
    "TagApprovedEC2SSMInstanceProfile",
  ])

  terraform_apply_iam_governance_statements = jsondecode(
    data.aws_iam_policy_document.terraform_apply_managed_iam_governance.json
  ).Statement

  terraform_apply_iam_governance_fixed_statements = [
    for statement in local.terraform_apply_iam_governance_statements :
    jsonencode(statement)
    if contains(local.terraform_apply_iam_governance_fixed_sids, lookup(statement, "Sid", ""))
  ]

  terraform_apply_iam_governance_role_names = [
    for statement in local.terraform_apply_iam_governance_statements :
    trimprefix(lookup(statement, "Sid", ""), "CreateApprovedRole")
    if startswith(lookup(statement, "Sid", ""), "CreateApprovedRole")
  ]

  terraform_apply_iam_governance_role_statement_bundles = [
    for role_name in local.terraform_apply_iam_governance_role_names :
    jsonencode([
      for prefix in [
        "CreateApprovedRole",
        "SetMatchingBoundary",
        "TagApprovedRole",
      ] :
      one([
        for statement in local.terraform_apply_iam_governance_statements :
        statement
        if lookup(statement, "Sid", "") == "${prefix}${role_name}"
      ])
    ])
  ]

  terraform_apply_iam_governance_shards = merge(
    {
      for index, statements in chunklist(local.terraform_apply_iam_governance_fixed_statements, 2) :
      "fixed-${index + 1}" => jsonencode({
        Version   = "2012-10-17"
        Statement = [for statement in statements : jsondecode(statement)]
      })
    },
    {
      for index, bundles in chunklist(local.terraform_apply_iam_governance_role_statement_bundles, 3) :
      "roles-${index + 1}" => jsonencode({
        Version   = "2012-10-17"
        Statement = flatten([for bundle in bundles : jsondecode(bundle)])
      })
    }
  )

  terraform_apply_iam_governance_sharded_statements = flatten([
    for policy in values(local.terraform_apply_iam_governance_shards) :
    jsondecode(policy).Statement
  ])

  terraform_apply_iam_governance_source_sids = [
    for statement in local.terraform_apply_iam_governance_statements :
    lookup(statement, "Sid", "")
  ]

  terraform_apply_iam_governance_sharded_sids = [
    for statement in local.terraform_apply_iam_governance_sharded_statements :
    lookup(statement, "Sid", "")
  ]
}

resource "aws_iam_policy" "terraform_apply_iam_governance_shard" {
  for_each = local.terraform_apply_iam_governance_shards

  name        = "CloudSec-TF-Apply-IAMGov-${each.key}"
  description = "Scoped IAM governance permissions (${each.key})."
  policy      = each.value

  lifecycle {
    precondition {
      condition = (
        length(local.terraform_apply_iam_governance_source_sids) ==
        length(toset(local.terraform_apply_iam_governance_source_sids)) &&
        length(local.terraform_apply_iam_governance_sharded_sids) ==
        length(toset(local.terraform_apply_iam_governance_sharded_sids)) &&
        length(local.terraform_apply_iam_governance_source_sids) ==
        length(local.terraform_apply_iam_governance_sharded_sids) &&
        toset(local.terraform_apply_iam_governance_source_sids) ==
        toset(local.terraform_apply_iam_governance_sharded_sids)
      )
      error_message = "IAM governance sharding must preserve every source statement SID exactly once."
    }

    precondition {
      condition = (
        length(local.terraform_apply_iam_governance_role_statement_bundles) ==
        length(local.terraform_apply_iam_governance_role_names) &&
        alltrue([
          for bundle in local.terraform_apply_iam_governance_role_statement_bundles :
          length(jsondecode(bundle)) == 3
        ])
      )
      error_message = "Every IAM governance role must have exactly one complete three-statement permission bundle."
    }

    precondition {
      condition     = length(each.value) <= 6144
      error_message = "IAM governance policy ${each.key} exceeds the AWS managed policy size limit."
    }

    precondition {
      condition     = length(local.terraform_apply_iam_governance_shards) + 1 <= 20
      error_message = "The IAM governance shards and Apply state policy exceed the default 20 managed-policy attachments per role."
    }
  }

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    ManagedBy   = "Terraform"
  }
}



resource "aws_iam_policy" "terraform_apply_managed_state" {
  name        = "CloudSec-Terraform-Apply-StateAccess"
  description = "Terraform apply permissions for StateAccess."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_state.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_state" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_state.arn
}

resource "aws_iam_policy" "terraform_apply_managed_pass_role" {
  name        = "TerraformApplyPassRole"
  description = "Terraform apply permissions for TerraformApplyPassRole."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_pass_role.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_pass_role" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_pass_role.arn
}

resource "aws_iam_policy" "terraform_apply_managed_apigateway_part_1" {
  name        = "CloudSec-Terraform-Apply-APIGateway-Part1"
  description = "Terraform apply permissions for APIGateway Part1."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_apigateway_part_1.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_apigateway_part_1" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_apigateway_part_1.arn
}

resource "aws_iam_policy" "terraform_apply_managed_apigateway_part_2" {
  name        = "CloudSec-Terraform-Apply-APIGateway-Part2"
  description = "Terraform apply permissions for APIGateway Part2."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_apigateway_part_2.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_apigateway_part_2" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_apigateway_part_2.arn
}

resource "aws_iam_policy" "terraform_apply_managed_elbv2" {
  name        = "CloudSec-Terraform-Apply-ELBv2"
  description = "Terraform apply permissions for ELBv2."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_elbv2.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_elbv2" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_elbv2.arn
}

resource "aws_iam_policy" "terraform_apply_managed_autoscaling" {
  name        = "CloudSec-Terraform-Apply-AutoScaling"
  description = "Terraform apply permissions for AutoScaling."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_autoscaling.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_autoscaling" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_autoscaling.arn
}

resource "aws_iam_policy" "terraform_apply_managed_ssm" {
  name        = "CloudSec-Terraform-Apply-SSM"
  description = "Terraform apply permissions for SSM."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_ssm.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_ssm" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_ssm.arn
}

resource "aws_iam_policy" "terraform_apply_managed_ec2_part_1" {
  name        = "CloudSec-Terraform-Apply-EC2-Part1"
  description = "Terraform apply permissions for EC2 Part1."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_ec2_part_1.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_ec2_part_1" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_ec2_part_1.arn
}

resource "aws_iam_policy" "terraform_apply_managed_ec2_part_2" {
  name        = "CloudSec-Terraform-Apply-EC2-Part2"
  description = "Terraform apply permissions for EC2 Part2."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_ec2_part_2.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_ec2_part_2" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_ec2_part_2.arn
}

resource "aws_iam_policy" "terraform_apply_managed_ec2_part_3" {
  name        = "CloudSec-Terraform-Apply-EC2-Part3"
  description = "Terraform apply permissions for EC2 Part3."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_ec2_part_3.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_ec2_part_3" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_ec2_part_3.arn
}

resource "aws_iam_policy" "terraform_apply_managed_ec2_part_4" {
  name        = "CloudSec-Terraform-Apply-EC2-Part4"
  description = "Terraform apply permissions for EC2 Part4."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_ec2_part_4.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_ec2_part_4" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_ec2_part_4.arn
}

resource "aws_iam_policy" "terraform_apply_managed_flow_logs_delivery" {
  name        = "CloudSec-Terraform-Apply-FlowLogsDelivery"
  description = "Terraform apply permissions for FlowLogsDelivery."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_flow_logs_delivery.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_flow_logs_delivery" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_flow_logs_delivery.arn
}

resource "aws_iam_policy" "terraform_apply_managed_cloudwatch_delivery_part_1" {
  name        = "CloudSec-Terraform-Apply-CloudWatchDelivery-Part1"
  description = "Terraform apply permissions for CloudWatchDelivery Part1."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_cloudwatch_delivery_part_1.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_cloudwatch_delivery_part_1" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_cloudwatch_delivery_part_1.arn
}

resource "aws_iam_policy" "terraform_apply_managed_cloudwatch_delivery_part_2" {
  name        = "CloudSec-Terraform-Apply-CloudWatchDelivery-Part2"
  description = "Terraform apply permissions for CloudWatchDelivery Part2."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_cloudwatch_delivery_part_2.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_cloudwatch_delivery_part_2" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_cloudwatch_delivery_part_2.arn
}

resource "aws_iam_policy" "terraform_apply_managed_cloudtrail" {
  name        = "CloudSec-Terraform-Apply-CloudTrail"
  description = "Terraform apply permissions for CloudTrail."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_cloudtrail.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_cloudtrail" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_cloudtrail.arn
}

resource "aws_iam_policy" "terraform_apply_managed_cloudwatch_part_1" {
  name        = "CloudSec-Terraform-Apply-CloudWatch-Part1"
  description = "Terraform apply permissions for CloudWatch Part1."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_cloudwatch_part_1.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_cloudwatch_part_1" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_cloudwatch_part_1.arn
}

resource "aws_iam_policy" "terraform_apply_managed_cloudwatch_part_2" {
  name        = "CloudSec-Terraform-Apply-CloudWatch-Part2"
  description = "Terraform apply permissions for CloudWatch Part2."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_cloudwatch_part_2.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_cloudwatch_part_2" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_cloudwatch_part_2.arn
}

resource "aws_iam_policy" "terraform_apply_managed_boundary_policy_versions" {
  name        = "CloudSec-Terraform-Apply-BoundaryPolicyVersions"
  description = "Scoped version-management permissions for approved boundary policies."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_boundary_policy_versions.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_boundary_policy_versions" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_boundary_policy_versions.arn
}

resource "aws_iam_policy" "terraform_apply_managed_sns" {
  name        = "CloudSec-Terraform-Apply-SNS"
  description = "Terraform apply permissions for SNS."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_sns.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_sns" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_sns.arn
}


data "aws_iam_policy_document" "terraform_apply_managed_ecs" {
  statement {
    sid     = "RegisterCloudSecDocumentTaskDefinition"
    effect  = "Allow"
    actions = ["ecs:RegisterTaskDefinition"]
    resources = [
      "arn:${data.aws_partition.current.partition}:ecs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:task-definition/cloudsec-document-api:*"
    ]
  }

  statement {
    sid     = "TagCloudSecDocumentTaskDefinitionOnRegistration"
    effect  = "Allow"
    actions = ["ecs:TagResource"]
    resources = [
      "arn:${data.aws_partition.current.partition}:ecs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:task-definition/cloudsec-document-api:*"
    ]

    condition {
      test     = "StringEquals"
      variable = "ecs:CreateAction"
      values   = ["RegisterTaskDefinition"]
    }
  }

  statement {
    sid       = "DescribeTaskDefinitions"
    effect    = "Allow"
    actions   = ["ecs:DescribeTaskDefinition"]
    resources = ["*"]
  }

  statement {
    sid     = "ManageCloudSecDocumentService"
    effect  = "Allow"
    actions = ["ecs:DescribeServices", "ecs:UpdateService"]
    resources = [
      "arn:${data.aws_partition.current.partition}:ecs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:service/cloudsec-application-cluster/cloudsec-document-api"
    ]
  }

  statement {
    sid     = "TagCloudSecDocumentService"
    effect  = "Allow"
    actions = ["ecs:TagResource", "ecs:UntagResource"]
    resources = [
      "arn:${data.aws_partition.current.partition}:ecs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:service/cloudsec-application-cluster/cloudsec-document-api"
    ]
  }
  statement {
    sid    = "UpdateCloudSecWorkloadLambdaCode"
    effect = "Allow"
    actions = [
      "lambda:GetFunction",
      "lambda:GetFunctionCodeSigningConfig",
      "lambda:ListVersionsByFunction",
      "lambda:UpdateFunctionCode",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:lambda:${var.aws_region}:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-cleanup",
      "arn:${data.aws_partition.current.partition}:lambda:${var.aws_region}:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-expiry",
      "arn:${data.aws_partition.current.partition}:lambda:${var.aws_region}:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-finalization",
      "arn:${data.aws_partition.current.partition}:lambda:${var.aws_region}:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-version-hygiene",
      "arn:${data.aws_partition.current.partition}:lambda:${var.aws_region}:${data.aws_caller_identity.current.account_id}:function:cloudsec-jwks-sync",
    ]
  }

  statement {
    sid     = "ReadWorkloadLambdaCodeSigningConfig"
    effect  = "Allow"
    actions = ["lambda:GetCodeSigningConfig"]
    resources = [
      "arn:${data.aws_partition.current.partition}:lambda:${var.aws_region}:${data.aws_caller_identity.current.account_id}:code-signing-config:csc-04e8011d01e3390ea"
    ]
  }

  statement {
    sid     = "ReadSignedLambdaReleaseArtifactsForApply"
    effect  = "Allow"
    actions = ["s3:GetObjectVersion"]
    resources = [
      "arn:${data.aws_partition.current.partition}:s3:::cloudsec-lambda-signing-${data.aws_caller_identity.current.account_id}-*/signed/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "s3:ResourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }



  statement {
    sid    = "UpdateFrontendResponseHeadersPolicy"
    effect = "Allow"
    actions = [
      "cloudfront:GetResponseHeadersPolicy",
      "cloudfront:UpdateResponseHeadersPolicy",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:response-headers-policy/bff1d444-e2cf-48f5-8dbf-48b9b0b014a4"
    ]
  }
}

resource "aws_iam_policy" "terraform_apply_managed_ecs" {
  name        = "CloudSec-Terraform-Apply-ECS"
  description = "Scoped Terraform apply permissions for the CloudSec document service."
  policy      = data.aws_iam_policy_document.terraform_apply_managed_ecs.json
}

resource "aws_iam_role_policy_attachment" "terraform_apply_managed_ecs" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = aws_iam_policy.terraform_apply_managed_ecs.arn
}
