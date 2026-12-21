# ============================================================
# TENANT ADMIN PROVISIONING - DEDICATED IAM ROLE
# ============================================================

data "aws_iam_policy_document" "tenant_admin_provisioner_trust" {
  statement {
    sid     = "AllowProjectAdminRoleAssumption"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type = "AWS"

      identifiers = [
        "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSecurityProjectAdmin"
      ]
    }
  }
}

resource "aws_iam_role" "tenant_admin_provisioner" {
  permissions_boundary = data.aws_iam_policy.boundary_tenant_admin_provisioner.arn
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


# ============================================================
# TENANT ADMIN PROVISIONING - LEAST PRIVILEGE POLICY
# ============================================================

data "aws_iam_policy_document" "tenant_admin_provisioner" {

  # ----------------------------------------------------------
  # COGNITO USER VERIFICATION
  # ----------------------------------------------------------

  statement {
    sid    = "VerifyCognitoUser"
    effect = "Allow"

    actions = [
      "cognito-idp:AdminGetUser"
    ]

    resources = [
      aws_cognito_user_pool.application.arn
    ]
  }

  # ----------------------------------------------------------
  # MEMBERSHIP INDEX PREFLIGHT QUERY
  # ----------------------------------------------------------

  statement {
    sid    = "CheckExistingTenantAdministrator"
    effect = "Allow"

    actions = [
      "dynamodb:Query"
    ]

    resources = [
      "${aws_dynamodb_table.tenant_memberships.arn}/index/TenantMembersIndex"
    ]
  }

  # ----------------------------------------------------------
  # ATOMIC MEMBERSHIP + AUDIT + BOOTSTRAP TRANSACTION
  # ----------------------------------------------------------

  statement {
    sid    = "ProvisionTenantAdministratorTransaction"
    effect = "Allow"

    actions = [
      "dynamodb:PutItem"
    ]

    resources = [
      aws_dynamodb_table.tenant_memberships.arn,
      aws_dynamodb_table.audit_events.arn
    ]
  }

  # ----------------------------------------------------------
  # DYNAMODB CUSTOMER-MANAGED KMS KEY ACCESS
  # ----------------------------------------------------------

  statement {
    sid    = "DynamoDBKMSAccess"
    effect = "Allow"

    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*"
    ]

    resources = [
      aws_kms_key.application.arn
    ]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"

      values = [
        "dynamodb.${data.aws_region.current.region}.amazonaws.com"
      ]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:EncryptionContext:aws:dynamodb:tableName"

      values = [
        aws_dynamodb_table.tenant_memberships.name,
        aws_dynamodb_table.audit_events.name
      ]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:EncryptionContext:aws:dynamodb:subscriberId"

      values = [
        data.aws_caller_identity.current.account_id
      ]
    }
  }

  statement {
    sid    = "DynamoDBKMSDescribeKey"
    effect = "Allow"

    actions = [
      "kms:DescribeKey"
    ]

    resources = [
      aws_kms_key.application.arn
    ]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"

      values = [
        "dynamodb.${data.aws_region.current.region}.amazonaws.com"
      ]
    }
  }
}

resource "aws_iam_role_policy" "tenant_admin_provisioner" {
  name   = "cloudsec-tenant-admin-provisioning"
  role   = aws_iam_role.tenant_admin_provisioner.id
  policy = data.aws_iam_policy_document.tenant_admin_provisioner.json
}


# ============================================================
# OUTPUTS
# ============================================================

output "tenant_admin_provisioner_role_arn" {
  description = "IAM role ARN for controlled initial tenant administrator provisioning."
  value       = aws_iam_role.tenant_admin_provisioner.arn
}

output "tenant_admin_provisioner_role_name" {
  description = "IAM role name for controlled initial tenant administrator provisioning."
  value       = aws_iam_role.tenant_admin_provisioner.name
}
