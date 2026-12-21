# Resource blocks assigned to iam-governance.
# Extracted from original ecs-iam.tf; original retained unchanged.

resource "aws_iam_role" "ecs_task" {
  name                 = "cloudsec-ecs-application-task-role"
  description          = "Application data-access role for ECS tasks"
  permissions_boundary = var.boundary_ecs_task_arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
      Action = "sts:AssumeRole"
      Condition = {
        ArnLike = {
          "aws:SourceArn" = "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"
        }
        StringEquals = {
          "aws:SourceAccount" = data.aws_caller_identity.current.account_id
        }
      }
    }]
  })

  tags = {
    Name        = "cloudsec-ecs-application-task-role"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role" "ecs_task_execution" {
  name                 = "cloudsec-ecs-task-execution-role"
  description          = "ECS image pull and CloudWatch log delivery role"
  permissions_boundary = var.boundary_ecs_execution_arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
      Action = "sts:AssumeRole"
      Condition = {
        ArnLike = {
          "aws:SourceArn" = "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"
        }
        StringEquals = {
          "aws:SourceAccount" = data.aws_caller_identity.current.account_id
        }
      }
    }]
  })

  tags = {
    Name        = "cloudsec-ecs-task-execution-role"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role_policy" "ec2_ecs_agent" {
  name = "cloudsec-ec2-ecs-agent"
  role = aws_iam_role.ec2_ssm.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ECSAgentEndpointDiscovery"
        Effect = "Allow"
        Action = [
          "ecs:DiscoverPollEndpoint"
        ]
        Resource = "*"
      },
      {
        Sid    = "ECSClusterRegistrationAndReporting"
        Effect = "Allow"
        Action = [
          "ecs:DeregisterContainerInstance",
          "ecs:RegisterContainerInstance",
          "ecs:SubmitAttachmentStateChanges",
          "ecs:SubmitContainerStateChange",
          "ecs:SubmitTaskStateChange"
        ]
        Resource = [
          "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cluster/${var.foundation_ecs_cluster_name}"
        ]
      },
      {
        Sid    = "ECSContainerInstanceCommunication"
        Effect = "Allow"
        Action = [
          "ecs:Poll",
          "ecs:StartTelemetrySession",
          "ecs:UpdateContainerInstancesState"
        ]
        Resource = [
          "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:container-instance/${var.foundation_ecs_cluster_name}/*"
        ]
      },
      {
        Sid    = "ECSTagResourceDuringRegistration"
        Effect = "Allow"
        Action = ["ecs:TagResource"]
        Resource = [
          "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cluster/${var.foundation_ecs_cluster_name}",
          "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:container-instance/${var.foundation_ecs_cluster_name}/*"
        ]
        Condition = {
          StringEquals = {
            "ecs:CreateAction" = [
              "RegisterContainerInstance"
            ]
          }
        }
      },
      {
        Sid    = "ECSListTaskAndContainerInstanceTags"
        Effect = "Allow"
        Action = ["ecs:ListTagsForResource"]
        Resource = [
          "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:task/${var.foundation_ecs_cluster_name}/*",
          "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:container-instance/${var.foundation_ecs_cluster_name}/*"
        ]
      },
      {
        Sid      = "EC2ECRAuthorizationToken"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "EC2ECRImagePull"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer"
        ]
        Resource = [var.foundation_ecr_repository_arn]
      }
    ]
  })
}

resource "aws_iam_role_policy" "ecs_application_permissions" {
  name   = "cloudsec-ecs-application-permissions"
  role   = aws_iam_role.ecs_task.id
  policy = module.shared_iam_policy_documents.ecs_application_permissions_json
}

resource "aws_iam_role_policy" "ecs_task_execution_permissions" {
  name   = "cloudsec-ecs-task-execution-permissions"
  role   = aws_iam_role.ecs_task_execution.id
  policy = module.shared_iam_policy_documents.ecs_execution_permissions_json
}
