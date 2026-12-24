variable "cognito_domain_prefix" {
  description = "Globally unique Cognito domain prefix for the development User Pool."

  type     = string
  nullable = false

  validation {
    condition = (
      length(var.cognito_domain_prefix) >= 1 &&
      length(var.cognito_domain_prefix) <= 63 &&
      can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.cognito_domain_prefix))
    )

    error_message = "The Cognito domain prefix must contain 1-63 lowercase letters, numbers, or hyphens, and must not start or end with a hyphen."
  }
}

variable "waf_rate_limit" {
  description = "Maximum API requests per IP during the configured WAF evaluation window."
  type        = number
  default     = 300

  validation {
    condition     = var.waf_rate_limit >= 100
    error_message = "waf_rate_limit must be at least 100."
  }
}

variable "waf_rate_evaluation_window_sec" {
  description = "WAF rate-based rule evaluation window in seconds."
  type        = number
  default     = 300

  validation {
    condition = contains(
      [60, 120, 300, 600],
      var.waf_rate_evaluation_window_sec
    )
    error_message = "The WAF evaluation window must be 60, 120, 300, or 600 seconds."
  }
}

variable "application_image_digest" {
  description = "SHA-256 digest of the application image in private ECR. Leave null until the image has been pushed."
  type        = string
  default     = null
  nullable    = true

  validation {
    condition = (
      var.application_image_digest == null ||
      can(regex("^sha256:[a-f0-9]{64}$", var.application_image_digest))
    )

    error_message = "application_image_digest must be null or a valid sha256 digest."
  }
}

variable "api_gateway_cors_origin" {
  description = "Allowed browser origin for API Gateway CORS preflight responses."
  type        = string
  default     = "http://localhost:5173"

  validation {
    condition     = can(regex("^https?://[^/]+$", var.api_gateway_cors_origin))
    error_message = "api_gateway_cors_origin must be a single HTTP or HTTPS origin without a path."
  }
}

variable "lambda_release_manifest_path" {
  description = "Path to the verified, version-pinned AWS Signer release manifest."
  type        = string
  default     = "../../../../build/lambda-release-manifest.json"

  validation {
    condition = (
      trimspace(var.lambda_release_manifest_path) != "" &&
      fileexists(var.lambda_release_manifest_path) &&
      can(jsondecode(file(var.lambda_release_manifest_path)))
    )
    error_message = "lambda_release_manifest_path must identify an existing valid JSON release manifest."
  }
}

variable "enable_frontend_hosting" {
  description = "Enable the private S3 and CloudFront frontend hosting infrastructure."
  type        = bool
  default     = false
}

# Shared root interface: retained so this root accepts shared-features.tfvars.
# tflint-ignore: terraform_unused_declarations
variable "enable_backend_image_publishing" {
  description = "Shared feature flag accepted by every Terraform root."
  type        = bool
  default     = false
}

# Shared root interface: retained so this root accepts shared-features.tfvars.
# tflint-ignore: terraform_unused_declarations
variable "enable_lambda_signing" {
  description = "Shared feature flag accepted by every Terraform root."
  type        = bool
  default     = true
}


variable "alb_security_group_id" {
  description = "Foundation-owned aws_security_group.alb id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "api_gateway_access_log_group_arn" {
  description = "Foundation-owned aws_cloudwatch_log_group.api_gateway_access arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "api_gateway_vpc_link_security_group_id" {
  description = "Foundation-owned aws_security_group.api_gateway_vpc_link id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "application_bucket_name" {
  description = "Foundation-owned aws_s3_bucket.application id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "application_bucket_regional_domain_name" {
  description = "Foundation-owned aws_s3_bucket.application bucket_regional_domain_name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "application_security_group_id" {
  description = "Foundation-owned aws_security_group.app id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "cloudtrail_bucket_name" {
  description = "Foundation-owned aws_s3_bucket.cloudtrail id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "cloudtrail_kms_key_arn" {
  description = "Foundation-owned aws_kms_key.cloudtrail arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "cloudtrail_log_group_arn" {
  description = "Foundation-owned aws_cloudwatch_log_group.cloudtrail arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "cloudtrail_log_group_name" {
  description = "Foundation-owned aws_cloudwatch_log_group.cloudtrail name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "cloudtrail_sns_topic_name" {
  description = "Foundation-owned aws_sns_topic.cloudtrail name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "cognito_user_pool_arn" {
  description = "Foundation-owned aws_cognito_user_pool.application arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "cognito_user_pool_id" {
  description = "Foundation-owned aws_cognito_user_pool.application id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_cleanup_lambda_failure_queue_arn" {
  description = "Foundation-owned aws_sqs_queue.document_cleanup_lambda_failures arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_cleanup_lambda_failure_queue_name" {
  description = "Foundation-owned aws_sqs_queue.document_cleanup_lambda_failures name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_cleanup_scheduler_dlq_arn" {
  description = "Foundation-owned aws_sqs_queue.document_cleanup_scheduler_dlq arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_cleanup_scheduler_dlq_name" {
  description = "Foundation-owned aws_sqs_queue.document_cleanup_scheduler_dlq name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_expiry_lambda_failure_queue_arn" {
  description = "Foundation-owned aws_sqs_queue.document_expiry_lambda_failures arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_expiry_lambda_failure_queue_name" {
  description = "Foundation-owned aws_sqs_queue.document_expiry_lambda_failures name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_expiry_scheduler_dlq_arn" {
  description = "Foundation-owned aws_sqs_queue.document_expiry_scheduler_dlq arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_expiry_scheduler_dlq_name" {
  description = "Foundation-owned aws_sqs_queue.document_expiry_scheduler_dlq name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_finalization_lambda_failure_queue_arn" {
  description = "Foundation-owned aws_sqs_queue.document_finalization_lambda_failures arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_finalization_lambda_failure_queue_name" {
  description = "Foundation-owned aws_sqs_queue.document_finalization_lambda_failures name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_finalization_scheduler_dlq_arn" {
  description = "Foundation-owned aws_sqs_queue.document_finalization_scheduler_dlq arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_finalization_scheduler_dlq_name" {
  description = "Foundation-owned aws_sqs_queue.document_finalization_scheduler_dlq name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_version_hygiene_lambda_failure_queue_arn" {
  description = "Foundation-owned aws_sqs_queue.document_version_hygiene_lambda_failures arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_version_hygiene_lambda_failure_queue_name" {
  description = "Foundation-owned aws_sqs_queue.document_version_hygiene_lambda_failures name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_version_hygiene_scheduler_dlq_arn" {
  description = "Foundation-owned aws_sqs_queue.document_version_hygiene_scheduler_dlq arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "document_version_hygiene_scheduler_dlq_name" {
  description = "Foundation-owned aws_sqs_queue.document_version_hygiene_scheduler_dlq name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "ecs_cluster_id" {
  description = "Foundation-owned aws_ecs_cluster.application id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "ecs_cluster_name" {
  description = "Foundation-owned aws_ecs_cluster.application name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "ecs_tasks_security_group_id" {
  description = "Foundation-owned aws_security_group.ecs_tasks id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "frontend_bucket_arn" {
  description = "Foundation-owned aws_s3_bucket.frontend arn value supplied through the cross-root interface."
  type        = string
  nullable    = true
  default     = null
}


variable "frontend_bucket_name" {
  description = "Foundation-owned aws_s3_bucket.frontend id value supplied through the cross-root interface."
  type        = string
  nullable    = true
  default     = null
}


variable "frontend_bucket_regional_domain_name" {
  description = "Foundation-owned aws_s3_bucket.frontend bucket_regional_domain_name value supplied through the cross-root interface."
  type        = string
  nullable    = true
  default     = null
}


variable "identity_metadata_bucket_name" {
  description = "Foundation-owned aws_s3_bucket.identity_metadata id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "jwks_scheduler_dlq_arn" {
  description = "Foundation-owned aws_sqs_queue.jwks_scheduler_failures arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "jwks_scheduler_dlq_name" {
  description = "Foundation-owned aws_sqs_queue.jwks_scheduler_failures name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "jwks_sync_failure_queue_arn" {
  description = "Foundation-owned aws_sqs_queue.jwks_sync_failures arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "jwks_sync_failure_queue_name" {
  description = "Foundation-owned aws_sqs_queue.jwks_sync_failures name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "private_subnet_a_id" {
  description = "Foundation-owned aws_subnet.private_a id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "private_subnet_b_id" {
  description = "Foundation-owned aws_subnet.private_b id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "s3_access_logs_bucket_arn" {
  description = "Foundation-owned aws_s3_bucket.s3_access_logs arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "s3_access_logs_bucket_name" {
  description = "Foundation-owned aws_s3_bucket.s3_access_logs id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "security_alerts_sns_topic_arn" {
  description = "Foundation-owned aws_sns_topic.security_alerts arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "signer_signing_profile_version_arn" {
  description = "Foundation-owned aws_signer_signing_profile.lambda version_arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "submissions_table_name" {
  description = "Foundation-owned aws_dynamodb_table.submissions name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "vpc_id" {
  description = "Foundation-owned aws_vpc.main id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "waf_log_group_arn" {
  description = "Foundation-owned aws_cloudwatch_log_group.waf arn value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "lambda_signing_artifacts_bucket_name" {
  description = "Foundation-owned aws_s3_bucket.lambda_signing_artifacts id value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "ecs_application_log_group_name" {
  description = "Foundation-owned aws_cloudwatch_log_group.ecs_application name value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "api_gateway_cloudwatch_role_arn" {
  description = "IAM Governance output consumed by Workloads: api_gateway_cloudwatch_role_arn."
  type        = string
  nullable    = false
}


variable "cloudtrail_cloudwatch_role_arn" {
  description = "IAM Governance output consumed by Workloads: cloudtrail_cloudwatch_role_arn."
  type        = string
  nullable    = false
}


variable "document_cleanup_lambda_role_arn" {
  description = "IAM Governance output consumed by Workloads: document_cleanup_lambda_role_arn."
  type        = string
  nullable    = false
}


variable "document_cleanup_scheduler_role_arn" {
  description = "IAM Governance output consumed by Workloads: document_cleanup_scheduler_role_arn."
  type        = string
  nullable    = false
}


variable "document_expiry_lambda_role_arn" {
  description = "IAM Governance output consumed by Workloads: document_expiry_lambda_role_arn."
  type        = string
  nullable    = false
}


variable "document_expiry_scheduler_role_arn" {
  description = "IAM Governance output consumed by Workloads: document_expiry_scheduler_role_arn."
  type        = string
  nullable    = false
}


variable "document_finalization_lambda_role_arn" {
  description = "IAM Governance output consumed by Workloads: document_finalization_lambda_role_arn."
  type        = string
  nullable    = false
}


variable "document_finalization_scheduler_role_arn" {
  description = "IAM Governance output consumed by Workloads: document_finalization_scheduler_role_arn."
  type        = string
  nullable    = false
}


variable "document_version_hygiene_lambda_role_arn" {
  description = "IAM Governance output consumed by Workloads: document_version_hygiene_lambda_role_arn."
  type        = string
  nullable    = false
}


variable "document_version_hygiene_scheduler_role_arn" {
  description = "IAM Governance output consumed by Workloads: document_version_hygiene_scheduler_role_arn."
  type        = string
  nullable    = false
}


variable "ecs_task_role_arn" {
  description = "IAM Governance output consumed by Workloads: ecs_task_role_arn."
  type        = string
  nullable    = false
}


variable "ecs_task_execution_role_arn" {
  description = "IAM Governance output consumed by Workloads: ecs_task_execution_role_arn."
  type        = string
  nullable    = false
}


variable "jwks_scheduler_role_arn" {
  description = "IAM Governance output consumed by Workloads: jwks_scheduler_role_arn."
  type        = string
  nullable    = false
}


variable "jwks_sync_lambda_role_arn" {
  description = "IAM Governance output consumed by Workloads: jwks_sync_lambda_role_arn."
  type        = string
  nullable    = false
}


variable "ec2_instance_profile_name" {
  description = "IAM Governance output consumed by Workloads: ec2_instance_profile_name."
  type        = string
  nullable    = false
}

variable "ecr_repository_url" {
  description = "Foundation-owned value supplied through the cross-root interface."
  type        = string
  nullable    = false
}

variable "ecs_tls_secret_arn" {
  description = "Foundation-owned value supplied through the cross-root interface."
  type        = string
  nullable    = false
}

variable "tenant_memberships_table_name" {
  description = "Foundation-owned value supplied through the cross-root interface."
  type        = string
  nullable    = false
}

variable "tenants_table_name" {
  description = "Foundation-owned value supplied through the cross-root interface."
  type        = string
  nullable    = false
}

variable "audit_events_table_name" {
  description = "Foundation-owned value supplied through the cross-root interface."
  type        = string
  nullable    = false
}

variable "invitations_table_name" {
  description = "Foundation-owned value supplied through the cross-root interface."
  type        = string
  nullable    = false
}

variable "application_kms_key_arn" {
  description = "Foundation-owned value supplied through the cross-root interface."
  type        = string
  nullable    = false
}

variable "cognito_browser_client_id" {
  description = "Foundation-owned value supplied through the cross-root interface."
  type        = string
  nullable    = false
}


variable "github_frontend_deploy_role_name" {
  description = "IAM Governance output: github_frontend_deploy_role_name."
  type        = string
  default     = null
  nullable    = true

  validation {
    condition = (
      !var.enable_frontend_hosting ||
      (
        var.github_frontend_deploy_role_name != null &&
        length(trimspace(var.github_frontend_deploy_role_name)) > 0
      )
    )
    error_message = "github_frontend_deploy_role_name must be provided whenever frontend hosting is enabled."
  }
}

variable "alb_certificate_arn" {
  description = "Explicit ACM certificate ARN for the internal application ALB HTTPS listener."
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:aws:acm:ap-south-1:117088935455:certificate/[0-9a-f-]+$",
      var.alb_certificate_arn
    ))
    error_message = "alb_certificate_arn must be an ACM certificate ARN in ap-south-1 for this AWS account."
  }
}
