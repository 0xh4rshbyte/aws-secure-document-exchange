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
