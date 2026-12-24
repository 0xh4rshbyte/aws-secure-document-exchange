locals {
  cloudtrail_name                      = "cloudsec-account-audit-trail"
  cloudtrail_security_metric_namespace = "CloudSec/CloudTrailSecurity"

  cloudtrail_security_detections = {

    # --------------------------------------
    # 1. ROOT ACCOUNT USAGE
    # --------------------------------------

    root_account_usage = {
      metric_name = "RootAccountUsage"
      alarm_name  = "cloudsec-root-account-usage"

      description = "Detects CloudTrail events performed using root account credentials."

      filter_pattern = "{ $.userIdentity.type = \"Root\" }"
    }

    # --------------------------------------
    # 2. FAILED CONSOLE SIGN-INS
    # --------------------------------------

    failed_console_signins = {
      metric_name = "FailedConsoleSignIns"
      alarm_name  = "cloudsec-failed-console-signins"

      description = "Detects unsuccessful AWS Management Console sign-in attempts."

      filter_pattern = "{ $.eventSource = \"signin.amazonaws.com\" && $.eventName = \"ConsoleLogin\" && $.responseElements.ConsoleLogin = \"Failure\" }"
    }

    # --------------------------------------
    # 3. UNAUTHORIZED API CALLS
    # --------------------------------------

    unauthorized_api_calls = {
      metric_name = "UnauthorizedApiCalls"
      alarm_name  = "cloudsec-unauthorized-api-calls"

      description = "Detects API calls rejected due to access-denied or unauthorized-operation errors."

      filter_pattern = "{ $.errorCode = \"*AccessDenied*\" || $.errorCode = \"*UnauthorizedOperation*\" }"
    }

    # --------------------------------------
    # 4. IAM POLICY CHANGES
    # --------------------------------------

    iam_policy_changes = {
      metric_name = "IamPolicyChanges"
      alarm_name  = "cloudsec-iam-policy-changes"

      description = "Detects IAM policy creation, modification, attachment, detachment and deletion."

      filter_pattern = "{ $.eventSource = \"iam.amazonaws.com\" && ($.eventName = \"CreatePolicy\" || $.eventName = \"CreatePolicyVersion\" || $.eventName = \"DeletePolicy\" || $.eventName = \"DeletePolicyVersion\" || $.eventName = \"SetDefaultPolicyVersion\" || $.eventName = \"AttachGroupPolicy\" || $.eventName = \"AttachRolePolicy\" || $.eventName = \"AttachUserPolicy\" || $.eventName = \"DetachGroupPolicy\" || $.eventName = \"DetachRolePolicy\" || $.eventName = \"DetachUserPolicy\" || $.eventName = \"PutGroupPolicy\" || $.eventName = \"PutRolePolicy\" || $.eventName = \"PutUserPolicy\" || $.eventName = \"DeleteGroupPolicy\" || $.eventName = \"DeleteRolePolicy\" || $.eventName = \"DeleteUserPolicy\" || $.eventName = \"UpdateAssumeRolePolicy\") }"
    }

    # --------------------------------------
    # 5. IAM IDENTITY AND CREDENTIAL CHANGES
    # --------------------------------------

    iam_identity_and_credential_changes = {
      metric_name = "IamIdentityCredentialChanges"
      alarm_name  = "cloudsec-iam-identity-credential-changes"

      description = "Detects IAM user, role, access key, console credential, group membership and MFA device changes."

      filter_pattern = "{ $.eventSource = \"iam.amazonaws.com\" && ($.eventName = \"CreateUser\" || $.eventName = \"DeleteUser\" || $.eventName = \"CreateRole\" || $.eventName = \"DeleteRole\" || $.eventName = \"CreateAccessKey\" || $.eventName = \"UpdateAccessKey\" || $.eventName = \"DeleteAccessKey\" || $.eventName = \"CreateLoginProfile\" || $.eventName = \"UpdateLoginProfile\" || $.eventName = \"DeleteLoginProfile\" || $.eventName = \"AddUserToGroup\" || $.eventName = \"RemoveUserFromGroup\" || $.eventName = \"CreateVirtualMFADevice\" || $.eventName = \"EnableMFADevice\" || $.eventName = \"DeactivateMFADevice\" || $.eventName = \"DeleteVirtualMFADevice\" || $.eventName = \"ResyncMFADevice\") }"
    }

    # --------------------------------------
    # 6. SECURITY GROUP CHANGES
    # --------------------------------------

    security_group_changes = {
      metric_name = "SecurityGroupChanges"
      alarm_name  = "cloudsec-security-group-changes"

      description = "Detects creation, deletion and ingress or egress rule modifications of security groups."

      filter_pattern = "{ $.eventSource = \"ec2.amazonaws.com\" && ($.eventName = \"CreateSecurityGroup\" || $.eventName = \"DeleteSecurityGroup\" || $.eventName = \"AuthorizeSecurityGroupIngress\" || $.eventName = \"AuthorizeSecurityGroupEgress\" || $.eventName = \"RevokeSecurityGroupIngress\" || $.eventName = \"RevokeSecurityGroupEgress\" || $.eventName = \"ModifySecurityGroupRules\") }"
    }

    # --------------------------------------
    # 7. CLOUDTRAIL TAMPERING
    # --------------------------------------

    cloudtrail_tampering = {
      metric_name = "CloudTrailTampering"
      alarm_name  = "cloudsec-cloudtrail-tampering"

      description = "Detects attempts to stop, delete or modify CloudTrail logging configuration."

      filter_pattern = "{ $.eventSource = \"cloudtrail.amazonaws.com\" && ($.eventName = \"StopLogging\" || $.eventName = \"DeleteTrail\" || $.eventName = \"UpdateTrail\" || $.eventName = \"PutEventSelectors\" || $.eventName = \"PutInsightSelectors\") }"
    }
  }

  frontend_cognito_domain = "https://${var.cognito_domain_prefix}.auth.ap-south-1.amazoncognito.com"

  frontend_api_origin = "https://${aws_api_gateway_rest_api.application.id}.execute-api.ap-south-1.amazonaws.com"

  frontend_origin = (
    var.enable_frontend_hosting
    ? "https://${aws_cloudfront_distribution.frontend[0].domain_name}"
    : var.api_gateway_cors_origin
  )

  lambda_release_manifest = jsondecode(
    file(var.lambda_release_manifest_path)
  )

  lambda_release_artifact_specs = {
    document_expiry = {
      filename = "document_expiry.zip"
      prefix   = "signed/document-expiry/"
    }
    document_cleanup = {
      filename = "document_cleanup.zip"
      prefix   = "signed/document-cleanup/"
    }
    document_finalization = {
      filename = "document_finalization.zip"
      prefix   = "signed/document-finalization/"
    }
    document_version_hygiene = {
      filename = "document_version_hygiene.zip"
      prefix   = "signed/document-version-hygiene/"
    }
    jwks_sync = {
      filename = "jwks_sync.zip"
      prefix   = "signed/jwks-sync/"
    }
  }
}

locals {
  ecs_application_container_definition = {
    name      = "cloudsec-document-api"
    image     = var.application_image_digest == null ? "${var.ecr_repository_url}:deployment-pending" : "${var.ecr_repository_url}@${var.application_image_digest}"
    essential = true
    cpu       = 512
    memory    = 512
    user      = "10001:10001"

    portMappings = [
      {
        containerPort = 8080
        hostPort      = 8080
        protocol      = "tcp"
      }
    ]

    readonlyRootFilesystem = true

    linuxParameters = {
      capabilities = {
        add  = []
        drop = ["ALL"]
      }

      initProcessEnabled = true
      sharedMemorySize   = 64

      tmpfs = [
        {
          containerPath = "/tmp"
          size          = 64
          mountOptions  = ["noexec", "nosuid", "nodev"]
        }
      ]
    }

    dockerSecurityOptions = ["no-new-privileges"]

    mountPoints    = []
    systemControls = []
    volumesFrom    = []

    secrets = [
      {
        name      = "ECS_TLS_BUNDLE"
        valueFrom = var.ecs_tls_secret_arn
      }
    ]

    environment = [
      { name = "APP_NAME", value = "Secure Multi-Tenant Document Exchange Platform" },
      { name = "APP_VERSION", value = "0.1.0" },
      { name = "ENVIRONMENT", value = "development" },
      { name = "DEBUG", value = "false" },
      { name = "LOG_LEVEL", value = "INFO" },
      { name = "AWS_REGION", value = "ap-south-1" },
      { name = "SUBMISSIONS_TABLE_NAME", value = var.submissions_table_name },
      { name = "MEMBERSHIPS_TABLE_NAME", value = var.tenant_memberships_table_name },
      { name = "TENANTS_TABLE_NAME", value = var.tenants_table_name },
      { name = "AUDIT_EVENTS_TABLE_NAME", value = var.audit_events_table_name },
      { name = "INVITATIONS_TABLE_NAME", value = var.invitations_table_name },
      { name = "DOCUMENTS_BUCKET_NAME", value = var.application_bucket_name },
      { name = "DOCUMENTS_KMS_KEY_ARN", value = var.application_kms_key_arn },
      { name = "COGNITO_REGION", value = "ap-south-1" },
      { name = "COGNITO_USER_POOL_ID", value = var.cognito_user_pool_id },
      { name = "COGNITO_API_CLIENT_ID", value = var.cognito_browser_client_id },
      { name = "CORS_ALLOWED_ORIGINS", value = jsonencode([local.frontend_origin]) },
      { name = "JWKS_BUCKET_NAME", value = var.identity_metadata_bucket_name },
      { name = "JWKS_OBJECT_KEY", value = "security/jwks.json" },
      { name = "API_GATEWAY_STAGE_PREFIX", value = "" }
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = var.ecs_application_log_group_name
        awslogs-region        = "ap-south-1"
        awslogs-stream-prefix = "application"
      }
    }

    healthCheck = {
      command     = ["CMD", "python", "-m", "app.tls_healthcheck"]
      interval    = 30
      timeout     = 5
      retries     = 3
      startPeriod = 60
    }
  }
}
