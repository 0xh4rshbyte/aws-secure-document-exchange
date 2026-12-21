# Resource blocks assigned to iam-governance.
# Extracted from original tenant-admin-provisioning-iam.tf; original retained unchanged.

resource "aws_iam_role" "tenant_admin_provisioner" {
  permissions_boundary = var.boundary_tenant_admin_provisioner_arn
  name                 = "cloudsec-tenant-admin-provisioner"
  description          = "Dedicated short-lived role for initial tenant administrator provisioning."
  assume_role_policy   = data.aws_iam_policy_document.tenant_admin_provisioner_trust.json
  max_session_duration = 3600

  tags = {
    Name        = "cloudsec-tenant-admin-provisioner"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "TenantAdminBootstrap"
  }
}

resource "aws_iam_role_policy" "tenant_admin_provisioner" {
  name   = "cloudsec-tenant-admin-provisioning"
  role   = aws_iam_role.tenant_admin_provisioner.id
  policy = module.shared_iam_policy_documents.tenant_admin_provisioner_policy_json
}
