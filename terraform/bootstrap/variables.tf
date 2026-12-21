variable "aws_region" {
  description = "AWS region containing the Terraform state bucket."
  type        = string
  default     = "ap-south-1"
}

variable "state_bucket_prefix" {
  description = "Globally unique prefix used to generate the dedicated Terraform state bucket name."
  type        = string
  default     = "cloudsec-tfstate-117088935455-"

  validation {
    condition = (
      length(var.state_bucket_prefix) >= 3 &&
      length(var.state_bucket_prefix) <= 37 &&
      can(regex("^[a-z0-9][a-z0-9-]*$", var.state_bucket_prefix))
    )
    error_message = "state_bucket_prefix must be a valid S3 bucket-name prefix of at most 37 characters."
  }
}
