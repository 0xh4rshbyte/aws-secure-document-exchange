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

variable "api_gateway_access_log_group_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "cloudtrail_log_group_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "submissions_table_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "submissions_table_name" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "tenant_memberships_table_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "tenant_memberships_table_name" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "tenants_table_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "tenants_table_name" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "audit_events_table_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "audit_events_table_name" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "invitations_table_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "invitations_table_name" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "application_bucket_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "identity_metadata_bucket_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "application_kms_key_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "application_user_pool_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "ecs_cluster_name" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "ecr_repository_name" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "ecr_repository_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "ecs_application_log_group_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "ecs_tls_secret_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "ecs_tls_kms_key_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "document_cleanup_log_group_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "document_cleanup_lambda_failure_queue_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}


variable "document_expiry_log_group_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "document_expiry_lambda_failure_queue_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}


variable "document_finalization_log_group_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "document_finalization_lambda_failure_queue_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}


variable "document_version_hygiene_log_group_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "document_version_hygiene_lambda_failure_queue_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}


variable "jwks_sync_log_group_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "jwks_sync_lambda_failure_queue_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}


variable "lambda_signing_artifacts_bucket_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "signing_profile_version_arn" {
  description = "Value exported by the owning Terraform root."
  type        = string
  default     = null
  nullable    = true
}

variable "frontend_bucket_arn" {
  description = "Foundation root output: frontend_bucket_arn."
  type        = string
  default     = null
  nullable    = true
}
