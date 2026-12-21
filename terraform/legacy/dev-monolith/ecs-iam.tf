locals {
  # Rendered for Terraform regression tests that verify the EC2 permissions-boundary template.
  # tflint-ignore: terraform_unused_declarations
  ec2_ssm_permissions_json = templatefile(
    "${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-ec2-ssm-role.json.tftpl",
    {
      partition           = data.aws_partition.current.partition
      region              = data.aws_region.current.region
      account_id          = data.aws_caller_identity.current.account_id
      cluster_name        = aws_ecs_cluster.application.name
      ecr_repository_name = aws_ecr_repository.document_api.name
    }
  )
  ecs_execution_permissions_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ECRAuthentication"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = ["*"]
      },
      {
        Sid    = "ECRImagePull"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]
        Resource = [aws_ecr_repository.document_api.arn]
      },
      {
        Sid    = "ECSApplicationLogDelivery"
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = ["${aws_cloudwatch_log_group.ecs_application.arn}:*"]
      },
      {
        Sid      = "ECSBackendTLSSecretRead"
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = [aws_secretsmanager_secret.ecs_tls.arn]
      },
      {
        Sid      = "ECSBackendTLSSecretKMSDecrypt"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = [aws_kms_key.ecs_tls.arn]

        Condition = {
          StringEquals = {
            "kms:ViaService"                  = "secretsmanager.ap-south-1.amazonaws.com"
            "kms:EncryptionContext:SecretARN" = aws_secretsmanager_secret.ecs_tls.arn
          }
        }
      }
    ]
  })

  ecs_application_permissions_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "SubmissionItemAccess"
        Effect = "Allow"
        Action = [
          "dynamodb:GetItem",
          "dynamodb:BatchGetItem",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem",
          "dynamodb:Query"
        ]
        Resource = [aws_dynamodb_table.submissions.arn]
      },
      {
        Sid    = "SubmissionIndexQueries"
        Effect = "Allow"
        Action = ["dynamodb:Query"]
        Resource = [
          "${aws_dynamodb_table.submissions.arn}/index/OwnerIndex",
          "${aws_dynamodb_table.submissions.arn}/index/TenantDocumentIndex"
        ]
      },
      {
        Sid    = "TenantMembershipAccess"
        Effect = "Allow"
        Action = [
          "dynamodb:GetItem",
          "dynamodb:Query",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem",
          "dynamodb:ConditionCheckItem"
        ]
        Resource = [aws_dynamodb_table.tenant_memberships.arn]
      },
      {
        Sid    = "TenantMembershipIndexQueries"
        Effect = "Allow"
        Action = ["dynamodb:Query"]
        Resource = [
          "${aws_dynamodb_table.tenant_memberships.arn}/index/TenantMembersIndex"
        ]
      },
      {
        Sid      = "TenantRegistryCreation"
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem"]
        Resource = [aws_dynamodb_table.tenants.arn]
      },
      {
        Sid    = "ApplicationAuditAccess"
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:Query"
        ]
        Resource = [aws_dynamodb_table.audit_events.arn]
      },
      {
        Sid    = "TenantAuditIndexQuery"
        Effect = "Allow"
        Action = ["dynamodb:Query"]
        Resource = [
          "${aws_dynamodb_table.audit_events.arn}/index/TenantAuditIndex"
        ]
      },
      {
        Sid    = "TenantInvitationItemAccess"
        Effect = "Allow"
        Action = [
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem"
        ]
        Resource = [aws_dynamodb_table.invitations.arn]
      },
      {
        Sid    = "TenantInvitationIndexQuery"
        Effect = "Allow"
        Action = ["dynamodb:Query"]
        Resource = [
          "${aws_dynamodb_table.invitations.arn}/index/TenantInvitationsIndex"
        ]
      },
      {
        Sid    = "ApplicationDocumentObjectAccess"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion",
          "s3:PutObject"
        ]
        Resource = [
          "${aws_s3_bucket.application.arn}/tenants/*"
        ]
      },
      {
        Sid    = "ApplicationJWKSRead"
        Effect = "Allow"
        Action = ["s3:GetObject"]
        Resource = [
          "${aws_s3_bucket.identity_metadata.arn}/security/jwks.json"
        ]
      },
      {
        Sid    = "ApplicationS3KMSAccess"
        Effect = "Allow"
        Action = [
          "kms:GenerateDataKey",
          "kms:Decrypt"
        ]
        Resource = [aws_kms_key.application.arn]
        Condition = {
          StringEquals = {
            "kms:ViaService" = ["s3.ap-south-1.amazonaws.com"]
            "kms:EncryptionContext:aws:s3:arn" = [
              aws_s3_bucket.application.arn
            ]
          }
        }
      },
      {
        Sid    = "ApplicationDynamoDBKMSAccess"
        Effect = "Allow"
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*"
        ]
        Resource = [aws_kms_key.application.arn]
        Condition = {
          StringEquals = {
            "kms:ViaService" = ["dynamodb.ap-south-1.amazonaws.com"]
            "kms:EncryptionContext:aws:dynamodb:tableName" = [
              aws_dynamodb_table.submissions.name,
              aws_dynamodb_table.tenant_memberships.name,
              aws_dynamodb_table.audit_events.name,
              aws_dynamodb_table.tenants.name,
              aws_dynamodb_table.invitations.name
            ]
            "kms:EncryptionContext:aws:dynamodb:subscriberId" = [
              data.aws_caller_identity.current.account_id
            ]
          }
        }
      },
      {
        Sid      = "ApplicationDynamoDBKMSDescribeKey"
        Effect   = "Allow"
        Action   = ["kms:DescribeKey"]
        Resource = [aws_kms_key.application.arn]
        Condition = {
          StringEquals = {
            "kms:ViaService" = ["dynamodb.ap-south-1.amazonaws.com"]
          }
        }
      }
    ]
  })
}


# ============================================================
# ECS CONTAINER INSTANCE AGENT POLICY
# EC2 HOST ROLE: ECS AGENT + EXISTING SSM ONLY
# ============================================================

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
          "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cluster/${aws_ecs_cluster.application.name}"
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
          "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:container-instance/${aws_ecs_cluster.application.name}/*"
        ]
      },
      {
        Sid    = "ECSTagResourceDuringRegistration"
        Effect = "Allow"
        Action = ["ecs:TagResource"]
        Resource = [
          "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cluster/${aws_ecs_cluster.application.name}",
          "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:container-instance/${aws_ecs_cluster.application.name}/*"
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
          "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:task/${aws_ecs_cluster.application.name}/*",
          "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:container-instance/${aws_ecs_cluster.application.name}/*"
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
        Resource = [aws_ecr_repository.document_api.arn]
      }
    ]
  })
}

# ============================================================
# ECS TASK EXECUTION ROLE BOUNDARY
# ============================================================

data "aws_iam_policy" "boundary_ecs_execution" {
  name = "CloudSec-Boundary-cloudsec-ecs-task-execution"
}

resource "aws_iam_role" "ecs_task_execution" {
  name                 = "cloudsec-ecs-task-execution-role"
  description          = "ECS image pull and CloudWatch log delivery role"
  permissions_boundary = data.aws_iam_policy.boundary_ecs_execution.arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })

  tags = {
    Name        = "cloudsec-ecs-task-execution-role"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role_policy" "ecs_task_execution_permissions" {
  name   = "cloudsec-ecs-task-execution-permissions"
  role   = aws_iam_role.ecs_task_execution.id
  policy = local.ecs_execution_permissions_json
}

# ============================================================
# APPLICATION TASK ROLE PERMISSIONS
# ============================================================

data "aws_iam_policy" "boundary_ecs_task" {
  name = "CloudSec-Boundary-cloudsec-ecs-application-task"
}

resource "aws_iam_role" "ecs_task" {
  name                 = "cloudsec-ecs-application-task-role"
  description          = "Application data-access role for ECS tasks"
  permissions_boundary = data.aws_iam_policy.boundary_ecs_task.arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })

  tags = {
    Name        = "cloudsec-ecs-application-task-role"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role_policy" "ecs_application_permissions" {
  name   = "cloudsec-ecs-application-permissions"
  role   = aws_iam_role.ecs_task.id
  policy = local.ecs_application_permissions_json
}
