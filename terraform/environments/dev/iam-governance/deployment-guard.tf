# SAFETY GUARD:
# The canonical terraform/environments/dev root is the active deployment root.
# This extracted root may overlap resources managed by that root.
# Explicit opt-in is required before planning or applying this root.

# Intentional: this variable is consumed by the deployment-guard validation condition.
# tflint-ignore: terraform_unused_declarations
variable "allow_restructured_root_deployment" {
  description = "Explicitly acknowledge the separate-state and duplicate-resource ownership risks before using this extracted Terraform root."
  type        = bool
  default     = false

  validation {
    condition     = var.allow_restructured_root_deployment
    error_message = "Deployment blocked: this is a restructured Terraform root, not the canonical deployment root. Set allow_restructured_root_deployment=true only after reviewing resource ownership, state isolation, and deployment dependencies."
  }
}
