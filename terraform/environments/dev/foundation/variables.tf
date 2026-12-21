variable "security_alert_email" {
  description = "Optional email address for CloudWatch security alarm notifications."

  type     = string
  default  = null
  nullable = true

  validation {
    condition = (
      var.security_alert_email == null ||
      (
        trimspace(var.security_alert_email) != "" &&
        can(regex("^[^@[:space:]]+@[^@[:space:]]+\\.[^@[:space:]]+$", var.security_alert_email))
      )
    )

    error_message = "security_alert_email must be null or a valid non-empty email address."
  }
}

variable "cloudtrail_delivery_email" {
  description = "Optional email address for CloudTrail log delivery notifications."

  type     = string
  default  = null
  nullable = true

  validation {
    condition = (
      var.cloudtrail_delivery_email == null ||
      (
        trimspace(var.cloudtrail_delivery_email) != "" &&
        can(regex("^[^@[:space:]]+@[^@[:space:]]+\\.[^@[:space:]]+$", var.cloudtrail_delivery_email))
      )
    )

    error_message = "cloudtrail_delivery_email must be null or a valid non-empty email address."
  }
}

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

variable "api_gateway_cors_origin" {
  description = "Allowed browser origin for API Gateway CORS preflight responses."
  type        = string
  default     = "http://localhost:5173"

  validation {
    condition     = can(regex("^https?://[^/]+$", var.api_gateway_cors_origin))
    error_message = "api_gateway_cors_origin must be a single HTTP or HTTPS origin without a path."
  }
}

# Shared root interface: retained so this root accepts shared-features.tfvars.
# tflint-ignore: terraform_unused_declarations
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

variable "frontend_origin" {
  description = "Explicit frontend origin for Cognito callbacks and application S3 CORS. Set to the CloudFront URL after Workloads is deployed."
  type        = string
  default     = null
  nullable    = true

  validation {
    condition = (
      var.frontend_origin == null ||
      can(regex("^https?://[^/]+$", var.frontend_origin))
    )
    error_message = "frontend_origin must be null or a single HTTP/HTTPS origin without a path."
  }
}

# Shared root interface: retained so this root accepts shared-features.tfvars.
# tflint-ignore: terraform_unused_declarations
variable "enable_backend_image_publishing" {
  description = "Shared feature flag accepted by every Terraform root."
  type        = bool
  default     = false
}
