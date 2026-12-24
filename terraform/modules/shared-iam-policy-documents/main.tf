terraform {
  required_version = ">= 1.9.0"
}

locals {
  cloudtrail_cloudwatch_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-CloudTrailCloudWatchLogsRole.json.tftpl",
    {
      cloudtrail_log_stream_arn = "${var.inputs.cloudtrail_log_group_arn}:log-stream:${var.inputs.account_id}_CloudTrail_*"
    }
  )

  api_gateway_cloudwatch_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-cloudsec-api-gateway-cloudwatch.json.tftpl",
    {
      execution_log_group_arn = "arn:${var.inputs.partition}:logs:${var.inputs.region}:${var.inputs.account_id}:log-group:API-Gateway-Execution-Logs_*"
      access_log_group_arn    = var.inputs.api_gateway_access_log_group_arn
    }
  )

  document_cleanup_lambda_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-cloudsec-document-cleanup-lambda-role.json.tftpl",
    {
      pending_cleanup_index_arn      = "${var.inputs.submissions_table_arn}/index/PendingDocumentCleanupIndex"
      submissions_table_arn          = var.inputs.submissions_table_arn
      application_bucket_arn         = var.inputs.application_bucket_arn
      application_tenant_objects_arn = "${var.inputs.application_bucket_arn}/tenants/*"
      log_stream_arn                 = "${var.inputs.document_cleanup_log_group_arn}:*"
      failure_queue_arn              = var.inputs.document_cleanup_lambda_failure_queue_arn
    }
  )

  document_cleanup_scheduler_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role.json.tftpl",
    {
      lambda_function_arn = var.inputs.document_cleanup_lambda_arn
      failure_queue_arn   = var.inputs.document_cleanup_scheduler_dlq_arn
    }
  )

  document_expiry_lambda_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-cloudsec-document-expiry-lambda-role.json.tftpl",
    {
      pending_expiry_index_arn = "${var.inputs.submissions_table_arn}/index/PendingDocumentExpiryIndex"
      submissions_table_arn    = var.inputs.submissions_table_arn
      log_stream_arn           = "${var.inputs.document_expiry_log_group_arn}:*"
      failure_queue_arn        = var.inputs.document_expiry_lambda_failure_queue_arn
    }
  )

  document_expiry_scheduler_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-cloudsec-document-expiry-scheduler-role.json.tftpl",
    {
      lambda_function_arn = var.inputs.document_expiry_lambda_arn
      failure_queue_arn   = var.inputs.document_expiry_scheduler_dlq_arn
    }
  )

  document_finalization_lambda_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-cloudsec-document-finalization-lambda-role.json.tftpl",
    {
      pending_cleanup_index_arn = "${var.inputs.submissions_table_arn}/index/PendingDocumentCleanupIndex"
      submissions_table_arn     = var.inputs.submissions_table_arn
      application_bucket_arn    = var.inputs.application_bucket_arn
      log_stream_arn            = "${var.inputs.document_finalization_log_group_arn}:*"
      failure_queue_arn         = var.inputs.document_finalization_lambda_failure_queue_arn
    }
  )

  document_finalization_scheduler_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-cloudsec-document-finalization-scheduler-role.json.tftpl",
    {
      lambda_function_arn = var.inputs.document_finalization_lambda_arn
      failure_queue_arn   = var.inputs.document_finalization_scheduler_dlq_arn
    }
  )

  document_version_hygiene_lambda_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role.json.tftpl",
    {
      pending_expiry_index_arn = "${var.inputs.submissions_table_arn}/index/PendingDocumentExpiryIndex"
      submissions_table_arn    = var.inputs.submissions_table_arn
      application_bucket_arn   = var.inputs.application_bucket_arn
      tenant_objects_arn       = "${var.inputs.application_bucket_arn}/tenants/*"
      log_stream_arn           = "${var.inputs.document_version_hygiene_log_group_arn}:*"
      failure_queue_arn        = var.inputs.document_version_hygiene_lambda_failure_queue_arn
    }
  )

  document_version_hygiene_scheduler_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-cloudsec-document-version-hygiene-scheduler-role.json.tftpl",
    {
      lambda_function_arn = var.inputs.document_version_hygiene_lambda_arn
      failure_queue_arn   = var.inputs.document_version_hygiene_scheduler_dlq_arn
    }
  )

  ec2_ssm_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-cloudsec-ec2-ssm-role.json.tftpl",
    {
      partition           = var.inputs.partition
      region              = var.inputs.region
      account_id          = var.inputs.account_id
      cluster_name        = var.inputs.ecs_cluster_name
      ecr_repository_name = var.inputs.ecr_repository_name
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
        Resource = [var.inputs.ecr_repository_arn]
      },
      {
        Sid    = "ECSApplicationLogDelivery"
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = ["${var.inputs.ecs_application_log_group_arn}:*"]
      },
      {
        Sid      = "ECSBackendTLSSecretRead"
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = [var.inputs.ecs_tls_secret_arn]
      },
      {
        Sid      = "ECSBackendTLSSecretKMSDecrypt"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = [var.inputs.ecs_tls_kms_key_arn]
        Condition = {
          StringEquals = {
            "kms:ViaService"                  = "secretsmanager.${var.inputs.region}.amazonaws.com"
            "kms:EncryptionContext:SecretARN" = var.inputs.ecs_tls_secret_arn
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
        Resource = [var.inputs.submissions_table_arn]
      },
      {
        Sid    = "SubmissionIndexQueries"
        Effect = "Allow"
        Action = ["dynamodb:Query"]
        Resource = [
          "${var.inputs.submissions_table_arn}/index/OwnerIndex",
          "${var.inputs.submissions_table_arn}/index/TenantDocumentIndex"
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
        Resource = [var.inputs.tenant_memberships_table_arn]
      },
      {
        Sid    = "TenantMembershipIndexQueries"
        Effect = "Allow"
        Action = ["dynamodb:Query"]
        Resource = [
          "${var.inputs.tenant_memberships_table_arn}/index/TenantMembersIndex"
        ]
      },
      {
        Sid      = "TenantRegistryCreation"
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem"]
        Resource = [var.inputs.tenants_table_arn]
      },
      {
        Sid    = "ApplicationAuditAccess"
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:Query"
        ]
        Resource = [var.inputs.audit_events_table_arn]
      },
      {
        Sid    = "TenantAuditIndexQuery"
        Effect = "Allow"
        Action = ["dynamodb:Query"]
        Resource = [
          "${var.inputs.audit_events_table_arn}/index/TenantAuditIndex"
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
        Resource = [var.inputs.invitations_table_arn]
      },
      {
        Sid    = "TenantInvitationIndexQuery"
        Effect = "Allow"
        Action = ["dynamodb:Query"]
        Resource = [
          "${var.inputs.invitations_table_arn}/index/TenantInvitationsIndex"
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
          "${var.inputs.application_bucket_arn}/tenants/*"
        ]
      },
      {
        Sid    = "ApplicationJWKSRead"
        Effect = "Allow"
        Action = ["s3:GetObject"]
        Resource = [
          "${var.inputs.identity_metadata_bucket_arn}/security/jwks.json"
        ]
      },
      {
        Sid    = "ApplicationS3KMSAccess"
        Effect = "Allow"
        Action = [
          "kms:GenerateDataKey",
          "kms:Decrypt"
        ]
        Resource = [var.inputs.application_kms_key_arn]
        Condition = {
          StringEquals = {
            "kms:ViaService" = ["s3.${var.inputs.region}.amazonaws.com"]
            "kms:EncryptionContext:aws:s3:arn" = [
              var.inputs.application_bucket_arn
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
        Resource = [var.inputs.application_kms_key_arn]
        Condition = {
          StringEquals = {
            "kms:ViaService" = ["dynamodb.${var.inputs.region}.amazonaws.com"]
            "kms:EncryptionContext:aws:dynamodb:tableName" = [
              var.inputs.submissions_table_name,
              var.inputs.tenant_memberships_table_name,
              var.inputs.audit_events_table_name,
              var.inputs.tenants_table_name,
              var.inputs.invitations_table_name
            ]
            "kms:EncryptionContext:aws:dynamodb:subscriberId" = [
              var.inputs.account_id
            ]
          }
        }
      },
      {
        Sid      = "ApplicationDynamoDBKMSDescribeKey"
        Effect   = "Allow"
        Action   = ["kms:DescribeKey"]
        Resource = [var.inputs.application_kms_key_arn]
        Condition = {
          StringEquals = {
            "kms:ViaService" = ["dynamodb.${var.inputs.region}.amazonaws.com"]
          }
        }
      }
    ]
  })

  github_backend_image_permissions = {
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ECRAuthentication"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "PublishApplicationImages"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:DescribeImages",
          "ecr:BatchGetImage"
        ]
        Resource = var.inputs.ecr_repository_arn
      }
    ]
  }

  github_lambda_signing_permissions = {
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "UploadUnsignedReleasePackages"
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = "${var.inputs.lambda_signing_artifacts_bucket_arn}/unsigned/*"
      },
      {
        Sid      = "ReadUnsignedReleasePackageVersions"
        Effect   = "Allow"
        Action   = ["s3:GetObjectVersion"]
        Resource = "${var.inputs.lambda_signing_artifacts_bucket_arn}/unsigned/*"
      },
      {
        Sid      = "WriteSignedArtifacts"
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = "${var.inputs.lambda_signing_artifacts_bucket_arn}/signed/*"
      },
      {
        Sid      = "ReadVerifiedSignedArtifacts"
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:GetObjectVersion"]
        Resource = "${var.inputs.lambda_signing_artifacts_bucket_arn}/signed/*"
      },
      {
        Sid      = "StartSigningWithApprovedProfileVersion"
        Effect   = "Allow"
        Action   = ["signer:StartSigningJob"]
        Resource = var.inputs.signing_profile_arn
        Condition = {
          StringEquals = {
            "signer:ProfileVersion" = var.inputs.signing_profile_version_id
          }
        }
      },
      {
        Sid      = "ReadApprovedSigningProfile"
        Effect   = "Allow"
        Action   = ["signer:GetSigningProfile"]
        Resource = var.inputs.signing_profile_arn
        Condition = {
          StringEquals = {
            "signer:ProfileVersion" = var.inputs.signing_profile_version_id
          }
        }
      },
      {
        Sid      = "InspectSigningJobs"
        Effect   = "Allow"
        Action   = ["signer:DescribeSigningJob"]
        Resource = var.inputs.signing_job_arn
      },
      {
        Sid      = "ReadSigningArtifactsBucketLocation"
        Effect   = "Allow"
        Action   = ["s3:GetBucketLocation"]
        Resource = var.inputs.lambda_signing_artifacts_bucket_arn
      },
      {
        Sid      = "CheckSigningArtifactsBucket"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = var.inputs.lambda_signing_artifacts_bucket_arn
      }
    ]
  }

  jwks_sync_lambda_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl",
    {
      identity_metadata_bucket_arn = var.inputs.identity_metadata_bucket_arn
      jwks_sync_log_group_arn      = var.inputs.jwks_sync_log_group_arn
      jwks_sync_failure_queue_arn  = var.inputs.jwks_sync_lambda_failure_queue_arn
    }
  )

  jwks_scheduler_permissions_json = templatefile(
    "${path.module}/templates/CloudSec-Boundary-cloudsec-jwks-scheduler-role.json.tftpl",
    {
      jwks_sync_lambda_arn             = var.inputs.jwks_sync_lambda_arn
      jwks_scheduler_failure_queue_arn = var.inputs.jwks_scheduler_dlq_arn
    }
  )

  tenant_admin_provisioner_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "VerifyCognitoUser"
        Effect   = "Allow"
        Action   = ["cognito-idp:AdminGetUser"]
        Resource = [var.inputs.application_user_pool_arn]
      },
      {
        Sid    = "CheckExistingTenantAdministrator"
        Effect = "Allow"
        Action = ["dynamodb:Query"]
        Resource = [
          "${var.inputs.tenant_memberships_table_arn}/index/TenantMembersIndex"
        ]
      },
      {
        Sid    = "ProvisionTenantAdministratorTransaction"
        Effect = "Allow"
        Action = ["dynamodb:PutItem"]
        Resource = [
          var.inputs.tenant_memberships_table_arn,
          var.inputs.audit_events_table_arn
        ]
      },
      {
        Sid    = "DynamoDBKMSAccess"
        Effect = "Allow"
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*"
        ]
        Resource = [var.inputs.application_kms_key_arn]
        Condition = {
          StringEquals = {
            "kms:ViaService" = "dynamodb.${var.inputs.region}.amazonaws.com"
            "kms:EncryptionContext:aws:dynamodb:tableName" = [
              var.inputs.tenant_memberships_table_name,
              var.inputs.audit_events_table_name
            ]
            "kms:EncryptionContext:aws:dynamodb:subscriberId" = var.inputs.account_id
          }
        }
      },
      {
        Sid      = "DynamoDBKMSDescribeKey"
        Effect   = "Allow"
        Action   = ["kms:DescribeKey"]
        Resource = [var.inputs.application_kms_key_arn]
        Condition = {
          StringEquals = {
            "kms:ViaService" = "dynamodb.${var.inputs.region}.amazonaws.com"
          }
        }
      }
    ]
  })
}
