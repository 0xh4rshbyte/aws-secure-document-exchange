variable "enable_lambda_signing" {
  description = "Enable the dedicated GitHub Actions Lambda artifact signing role."
  type        = bool
  default     = true
}

variable "enable_frontend_hosting" {
  description = "Enable the private S3 and CloudFront frontend hosting infrastructure."
  type        = bool
  default     = false
}

variable "enable_backend_image_publishing" {
  description = "Enable the dedicated GitHub Actions OIDC role for publishing backend images to ECR."
  type        = bool
  default     = false
}

variable "github_actions_oidc_provider_arn" {
  description = "GitHub Actions OIDC provider ARN exported by the OIDC Administration root."
  type        = string
  default     = null
  nullable    = true

  validation {
    condition = (
      var.github_actions_oidc_provider_arn == null
      ? !(
        var.enable_backend_image_publishing ||
        var.enable_frontend_hosting ||
        var.enable_lambda_signing
      )
      : can(regex(
        "^arn:[^:]+:iam::[0-9]{12}:oidc-provider/token\\.actions\\.githubusercontent\\.com$",
        var.github_actions_oidc_provider_arn
      ))
    )
    error_message = "github_actions_oidc_provider_arn must be a valid GitHub Actions OIDC provider ARN whenever any GitHub Actions IAM role is enabled."
  }
}

variable "foundation_application_bucket_arn" {
  description = "Foundation root output: application_bucket_arn."
  type        = string
  nullable    = false
}

variable "foundation_application_kms_key_arn" {
  description = "Foundation root output: application_kms_key_arn."
  type        = string
  nullable    = false
}

variable "foundation_application_user_pool_arn" {
  description = "Foundation root output: application_user_pool_arn."
  type        = string
  nullable    = false
}

variable "foundation_audit_events_table_arn" {
  description = "Foundation root output: audit_events_table_arn."
  type        = string
  nullable    = false
}

variable "foundation_audit_events_table_name" {
  description = "Foundation root output: audit_events_table_name."
  type        = string
  nullable    = false
}

variable "foundation_cloudtrail_log_group_arn" {
  description = "Foundation root output: cloudtrail_log_group_arn."
  type        = string
  nullable    = false
}

variable "foundation_document_cleanup_lambda_failure_queue_arn" {
  description = "Foundation root output: document_cleanup_lambda_failure_queue_arn."
  type        = string
  nullable    = false
}

variable "foundation_document_cleanup_log_group_arn" {
  description = "Foundation root output: document_cleanup_log_group_arn."
  type        = string
  nullable    = false
}

variable "foundation_document_cleanup_scheduler_dlq_arn" {
  description = "Foundation root output: document_cleanup_scheduler_dlq_arn."
  type        = string
  nullable    = false
}

variable "foundation_document_expiry_lambda_failure_queue_arn" {
  description = "Foundation root output: document_expiry_lambda_failure_queue_arn."
  type        = string
  nullable    = false
}

variable "foundation_document_expiry_log_group_arn" {
  description = "Foundation root output: document_expiry_log_group_arn."
  type        = string
  nullable    = false
}

variable "foundation_document_expiry_scheduler_dlq_arn" {
  description = "Foundation root output: document_expiry_scheduler_dlq_arn."
  type        = string
  nullable    = false
}

variable "foundation_document_finalization_lambda_failure_queue_arn" {
  description = "Foundation root output: document_finalization_lambda_failure_queue_arn."
  type        = string
  nullable    = false
}

variable "foundation_document_finalization_log_group_arn" {
  description = "Foundation root output: document_finalization_log_group_arn."
  type        = string
  nullable    = false
}

variable "foundation_document_finalization_scheduler_dlq_arn" {
  description = "Foundation root output: document_finalization_scheduler_dlq_arn."
  type        = string
  nullable    = false
}

variable "foundation_document_version_hygiene_lambda_failure_queue_arn" {
  description = "Foundation root output: document_version_hygiene_lambda_failure_queue_arn."
  type        = string
  nullable    = false
}

variable "foundation_document_version_hygiene_log_group_arn" {
  description = "Foundation root output: document_version_hygiene_log_group_arn."
  type        = string
  nullable    = false
}

variable "foundation_document_version_hygiene_scheduler_dlq_arn" {
  description = "Foundation root output: document_version_hygiene_scheduler_dlq_arn."
  type        = string
  nullable    = false
}

variable "foundation_api_gateway_access_log_group_arn" {
  description = "Foundation root output: api_gateway_access_log_group_arn."
  type        = string
  nullable    = false
}

variable "foundation_ecr_repository_arn" {
  description = "Foundation root output: ecr_repository_arn."
  type        = string
  nullable    = false
}

variable "foundation_ecr_repository_name" {
  description = "Foundation root output: ecr_repository_name."
  type        = string
  nullable    = false
}

variable "foundation_ecs_application_log_group_arn" {
  description = "Foundation root output: ecs_application_log_group_arn."
  type        = string
  nullable    = false
}

variable "foundation_ecs_cluster_name" {
  description = "Foundation root output: ecs_cluster_name."
  type        = string
  nullable    = false
}

variable "foundation_ecs_tls_kms_key_arn" {
  description = "Foundation root output: ecs_tls_kms_key_arn."
  type        = string
  nullable    = false
}

variable "foundation_ecs_tls_secret_arn" {
  description = "Foundation root output: ecs_tls_secret_arn."
  type        = string
  nullable    = false
}
variable "foundation_identity_metadata_bucket_arn" {
  description = "Foundation root output: identity_metadata_bucket_arn."
  type        = string
  nullable    = false
}

variable "foundation_invitations_table_arn" {
  description = "Foundation root output: invitations_table_arn."
  type        = string
  nullable    = false
}

variable "foundation_invitations_table_name" {
  description = "Foundation root output: invitations_table_name."
  type        = string
  nullable    = false
}

variable "foundation_jwks_scheduler_dlq_arn" {
  description = "Foundation root output: jwks_scheduler_dlq_arn."
  type        = string
  nullable    = false
}

variable "foundation_jwks_sync_lambda_failure_queue_arn" {
  description = "Foundation root output: jwks_sync_lambda_failure_queue_arn."
  type        = string
  nullable    = false
}

variable "foundation_jwks_sync_log_group_arn" {
  description = "Foundation root output: jwks_sync_log_group_arn."
  type        = string
  nullable    = false
}

variable "foundation_lambda_signing_artifacts_bucket_arn" {
  description = "Foundation root output: lambda_signing_artifacts_bucket_arn."
  type        = string
  default     = null
  nullable    = true

  validation {
    condition = (
      !var.enable_lambda_signing ||
      (
        var.foundation_lambda_signing_artifacts_bucket_arn != null &&
        can(regex(
          "^arn:[^:]+:s3:::[^/]+$",
          var.foundation_lambda_signing_artifacts_bucket_arn
        ))
      )
    )
    error_message = "foundation_lambda_signing_artifacts_bucket_arn must be a valid S3 bucket ARN whenever Lambda signing is enabled."
  }
}
variable "foundation_signing_profile_version_arn" {
  description = "Foundation root output: signing_profile_version_arn."
  type        = string
  default     = null
  nullable    = true

  validation {
    condition = (
      !var.enable_lambda_signing ||
      (
        var.foundation_signing_profile_version_arn != null &&
        can(regex(
          "^arn:[^:]+:signer:[^:]+:[0-9]{12}:/signing-profiles/[^/]+/[^/]+$",
          var.foundation_signing_profile_version_arn
        ))
      )
    )
    error_message = "foundation_signing_profile_version_arn must be a valid AWS Signer profile version ARN whenever Lambda signing is enabled."
  }
}
variable "foundation_submissions_table_arn" {
  description = "Foundation root output: submissions_table_arn."
  type        = string
  nullable    = false
}

variable "foundation_submissions_table_name" {
  description = "Foundation root output: submissions_table_name."
  type        = string
  nullable    = false
}

variable "foundation_tenant_memberships_table_arn" {
  description = "Foundation root output: tenant_memberships_table_arn."
  type        = string
  nullable    = false
}

variable "foundation_tenant_memberships_table_name" {
  description = "Foundation root output: tenant_memberships_table_name."
  type        = string
  nullable    = false
}

variable "foundation_tenants_table_arn" {
  description = "Foundation root output: tenants_table_arn."
  type        = string
  nullable    = false
}

variable "foundation_tenants_table_name" {
  description = "Foundation root output: tenants_table_name."
  type        = string
  nullable    = false
}








variable "github_backend_image_publish_boundary_arn" {
  description = "Boundary Administration root output: github_backend_image_publish_boundary_arn."
  type        = string
  default     = null
  nullable    = true


  validation {
    condition = (
      !var.enable_backend_image_publishing ||
      (
        var.github_backend_image_publish_boundary_arn != null &&
        can(regex(
          "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
          var.github_backend_image_publish_boundary_arn
        ))
      )
    )
    error_message = "github_backend_image_publish_boundary_arn must be a valid IAM policy ARN whenever its GitHub Actions role is enabled."
  }
}

variable "github_frontend_deploy_boundary_arn" {
  description = "Boundary Administration root output: github_frontend_deploy_boundary_arn."
  type        = string
  default     = null
  nullable    = true


  validation {
    condition = (
      !var.enable_frontend_hosting ||
      (
        var.github_frontend_deploy_boundary_arn != null &&
        can(regex(
          "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
          var.github_frontend_deploy_boundary_arn
        ))
      )
    )
    error_message = "github_frontend_deploy_boundary_arn must be a valid IAM policy ARN whenever its GitHub Actions role is enabled."
  }
}

variable "github_lambda_signing_boundary_arn" {
  description = "Boundary Administration root output: github_lambda_signing_boundary_arn."
  type        = string
  default     = null
  nullable    = true


  validation {
    condition = (
      !var.enable_lambda_signing ||
      (
        var.github_lambda_signing_boundary_arn != null &&
        can(regex(
          "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
          var.github_lambda_signing_boundary_arn
        ))
      )
    )
    error_message = "github_lambda_signing_boundary_arn must be a valid IAM policy ARN whenever its GitHub Actions role is enabled."
  }
}

variable "boundary_api_gateway_cloudwatch_arn" {
  description = "Boundary Administration root output: boundary_api_gateway_cloudwatch_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_api_gateway_cloudwatch_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_cloudtrail_cloudwatch_arn" {
  description = "Boundary Administration root output: boundary_cloudtrail_cloudwatch_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_cloudtrail_cloudwatch_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_document_cleanup_lambda_arn" {
  description = "Boundary Administration root output: boundary_document_cleanup_lambda_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_document_cleanup_lambda_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_document_cleanup_scheduler_arn" {
  description = "Boundary Administration root output: boundary_document_cleanup_scheduler_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_document_cleanup_scheduler_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_document_expiry_lambda_arn" {
  description = "Boundary Administration root output: boundary_document_expiry_lambda_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_document_expiry_lambda_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_document_expiry_scheduler_arn" {
  description = "Boundary Administration root output: boundary_document_expiry_scheduler_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_document_expiry_scheduler_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_document_finalization_lambda_arn" {
  description = "Boundary Administration root output: boundary_document_finalization_lambda_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_document_finalization_lambda_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_document_finalization_scheduler_arn" {
  description = "Boundary Administration root output: boundary_document_finalization_scheduler_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_document_finalization_scheduler_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_document_version_hygiene_lambda_arn" {
  description = "Boundary Administration root output: boundary_document_version_hygiene_lambda_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_document_version_hygiene_lambda_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_document_version_hygiene_scheduler_arn" {
  description = "Boundary Administration root output: boundary_document_version_hygiene_scheduler_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_document_version_hygiene_scheduler_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_ec2_ssm_arn" {
  description = "Boundary Administration root output: boundary_ec2_ssm_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_ec2_ssm_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_jwks_scheduler_arn" {
  description = "Boundary Administration root output: boundary_jwks_scheduler_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_jwks_scheduler_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_jwks_sync_lambda_arn" {
  description = "Boundary Administration root output: boundary_jwks_sync_lambda_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_jwks_sync_lambda_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_tenant_admin_provisioner_arn" {
  description = "Boundary Administration root output: boundary_tenant_admin_provisioner_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_tenant_admin_provisioner_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_ecs_execution_arn" {
  description = "Boundary Administration root output: boundary_ecs_execution_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_ecs_execution_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}

variable "boundary_ecs_task_arn" {
  description = "Boundary Administration root output: boundary_ecs_task_arn."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[^:]+:iam::[0-9]{12}:policy/.+$",
      var.boundary_ecs_task_arn
    ))

    error_message = "The boundary input must be a valid IAM customer-managed policy ARN."
  }
}
