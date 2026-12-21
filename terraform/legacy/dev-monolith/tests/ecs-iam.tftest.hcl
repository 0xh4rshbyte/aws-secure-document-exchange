mock_provider "aws" {
  mock_resource "aws_secretsmanager_secret" {
    defaults = {
      arn  = "arn:aws:secretsmanager:ap-south-1:117088935455:secret:cloudsec/ecs/backend-tls-test"
      name = "cloudsec/ecs/backend-tls"
    }
  }

  mock_data "aws_acm_certificate" {
    defaults = {
      arn    = "arn:aws:acm:ap-south-1:117088935455:certificate/12345678-1234-1234-1234-123456789012"
      domain = "alb.cloudsec.internal"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Effect    = "Allow"
            Principal = { AWS = "*" }
            Action    = "*"
            Resource  = "*"
          }
        ]
      })
    }
  }


  mock_data "aws_iam_policy" {
    defaults = {
      arn = "arn:aws:iam::123456789012:policy/mock-boundary"
    }
  }
}


override_data {
  target = data.aws_partition.current

  values = {
    partition = "aws"
  }
}

override_data {
  target = data.aws_ssm_parameter.amazon_linux_2023

  values = {
    value = "ami-0123456789abcdef0"
  }
}

override_data {
  target = data.aws_s3_object.lambda_release_artifacts["document_expiry"]

  values = {
    version_id = "test-signed-version-001"
  }
}

override_data {
  target = data.aws_s3_object.lambda_release_artifacts["document_cleanup"]

  values = {
    version_id = "test-signed-version-001"
  }
}

override_data {
  target = data.aws_s3_object.lambda_release_artifacts["document_finalization"]

  values = {
    version_id = "test-signed-version-001"
  }
}

override_data {
  target = data.aws_s3_object.lambda_release_artifacts["document_version_hygiene"]

  values = {
    version_id = "test-signed-version-001"
  }
}

override_data {
  target = data.aws_s3_object.lambda_release_artifacts["jwks_sync"]

  values = {
    version_id = "test-signed-version-001"
  }
}

override_data {
  target = data.aws_caller_identity.current

  values = {
    account_id = "117088935455"
  }
}

override_data {
  target = data.aws_region.current

  values = {
    region = "ap-south-1"
  }
}

# Stable resource attributes for plan-time IAM policy regression tests.
# These overrides do not mock or replace the IAM policy-document data sources.
override_resource {
  target          = aws_ecr_repository.document_api
  override_during = plan

  values = {
    id             = "cloudsec-document-api"
    name           = "cloudsec-document-api"
    arn            = "arn:aws:ecr:ap-south-1:117088935455:repository/cloudsec-document-api"
    repository_url = "117088935455.dkr.ecr.ap-south-1.amazonaws.com/cloudsec-document-api"
  }
}

override_resource {
  target          = aws_ecs_cluster.application
  override_during = plan

  values = {
    id   = "cloudsec-application-cluster"
    name = "cloudsec-application-cluster"
    arn  = "arn:aws:ecs:ap-south-1:117088935455:cluster/cloudsec-application-cluster"
  }
}

override_resource {
  target          = aws_cognito_user_pool.application
  override_during = plan

  values = {
    id   = "ap-south-1_testpool123"
    name = "cloudsec-users-dev"
    arn  = "arn:aws:cognito-idp:ap-south-1:117088935455:userpool/ap-south-1_testpool123"
  }
}

override_resource {
  target          = aws_cloudwatch_log_group.ecs_application
  override_during = plan

  values = {
    id   = "/aws/ecs/cloudsec-document-api"
    name = "/aws/ecs/cloudsec-document-api"
    arn  = "arn:aws:logs:ap-south-1:117088935455:log-group:/aws/ecs/cloudsec-document-api"
  }
}

override_resource {
  target          = aws_dynamodb_table.submissions
  override_during = plan

  values = {
    id   = "cloudsec-submissions-dev"
    name = "cloudsec-submissions-dev"
    arn  = "arn:aws:dynamodb:ap-south-1:117088935455:table/cloudsec-submissions-dev"
  }
}

override_resource {
  target          = aws_dynamodb_table.tenant_memberships
  override_during = plan

  values = {
    id   = "cloudsec-tenant-memberships-dev"
    name = "cloudsec-tenant-memberships-dev"
    arn  = "arn:aws:dynamodb:ap-south-1:117088935455:table/cloudsec-tenant-memberships-dev"
  }
}

override_resource {
  target          = aws_dynamodb_table.tenants
  override_during = plan

  values = {
    id   = "cloudsec-tenants-dev"
    name = "cloudsec-tenants-dev"
    arn  = "arn:aws:dynamodb:ap-south-1:117088935455:table/cloudsec-tenants-dev"
  }
}

override_resource {
  target          = aws_dynamodb_table.audit_events
  override_during = plan

  values = {
    id   = "cloudsec-audit-events-dev"
    name = "cloudsec-audit-events-dev"
    arn  = "arn:aws:dynamodb:ap-south-1:117088935455:table/cloudsec-audit-events-dev"
  }
}

override_resource {
  target          = aws_dynamodb_table.invitations
  override_during = plan

  values = {
    id   = "cloudsec-invitations-dev"
    name = "cloudsec-invitations-dev"
    arn  = "arn:aws:dynamodb:ap-south-1:117088935455:table/cloudsec-invitations-dev"
  }
}

override_resource {
  target          = aws_s3_bucket.application
  override_during = plan

  values = {
    id  = "cloudsec-document-storage-dev"
    arn = "arn:aws:s3:::cloudsec-document-storage-dev"
  }
}

override_resource {
  target          = aws_s3_bucket.identity_metadata
  override_during = plan

  values = {
    id  = "cloudsec-identity-metadata-dev"
    arn = "arn:aws:s3:::cloudsec-identity-metadata-dev"
  }
}

override_resource {
  target          = aws_kms_key.application
  override_during = plan

  values = {
    id  = "11111111-2222-3333-4444-555555555555"
    arn = "arn:aws:kms:ap-south-1:117088935455:key/11111111-2222-3333-4444-555555555555"
  }
}

override_resource {
  target          = aws_kms_key.ecs_tls
  override_during = plan

  values = {
    id     = "66666666-7777-8888-9999-aaaaaaaaaaaa"
    key_id = "66666666-7777-8888-9999-aaaaaaaaaaaa"
    arn    = "arn:aws:kms:ap-south-1:117088935455:key/66666666-7777-8888-9999-aaaaaaaaaaaa"
  }
}

override_data {
  target          = data.aws_iam_policy.boundary_ec2_ssm
  override_during = plan

  values = {
    id  = "CloudSec-Boundary-cloudsec-ec2-ssm-role"
    arn = "arn:aws:iam::117088935455:policy/CloudSec-Boundary-cloudsec-ec2-ssm-role"
  }
}

override_data {
  target          = data.aws_iam_policy.boundary_ecs_execution
  override_during = plan

  values = {
    id  = "CloudSec-Boundary-cloudsec-ecs-task-execution"
    arn = "arn:aws:iam::117088935455:policy/CloudSec-Boundary-cloudsec-ecs-task-execution"
  }
}

override_data {
  target          = data.aws_iam_policy.boundary_ecs_task
  override_during = plan

  values = {
    id  = "CloudSec-Boundary-cloudsec-ecs-application-task"
    arn = "arn:aws:iam::117088935455:policy/CloudSec-Boundary-cloudsec-ecs-application-task"
  }
}

override_resource {
  target          = aws_iam_role.ecs_task_execution
  override_during = plan

  values = {
    id   = "cloudsec-ecs-task-execution-role"
    name = "cloudsec-ecs-task-execution-role"
    arn  = "arn:aws:iam::117088935455:role/cloudsec-ecs-task-execution-role"
  }
}

override_resource {
  target          = aws_iam_role.ecs_task
  override_during = plan

  values = {
    id   = "cloudsec-ecs-application-task-role"
    name = "cloudsec-ecs-application-task-role"
    arn  = "arn:aws:iam::117088935455:role/cloudsec-ecs-application-task-role"
  }
}

override_resource {
  target          = aws_secretsmanager_secret.ecs_tls
  override_during = plan

  values = {
    id   = "cloudsec/ecs/backend-tls"
    name = "cloudsec/ecs/backend-tls"
    arn  = "arn:aws:secretsmanager:ap-south-1:117088935455:secret:cloudsec/ecs/backend-tls-test"
  }
}


# Stable plan-time values for ECS TLS and endpoint network regression tests.
override_resource {
  target          = aws_subnet.private_a
  override_during = plan

  values = {
    id = "subnet-0123456789abcdef0"
  }
}

override_resource {
  target          = aws_subnet.private_b
  override_during = plan

  values = {
    id = "subnet-0fedcba9876543210"
  }
}

override_resource {
  target          = aws_security_group.ecs_endpoints
  override_during = plan

  values = {
    id = "sg-0123456789abcdef0"
  }
}

override_resource {
  target          = aws_security_group.app
  override_during = plan

  values = {
    id = "sg-0abcdef0123456789"
  }
}

override_resource {
  target          = aws_security_group.alb
  override_during = plan

  values = {
    id = "sg-0fedcba9876543210"
  }
}

override_resource {
  target          = aws_security_group.ecs_tasks
  override_during = plan

  values = {
    id = "sg-0123abc456def7890"
  }
}

override_resource {
  target          = aws_vpc_endpoint.s3
  override_during = plan

  values = {
    id             = "vpce-0123456789abcdef0"
    prefix_list_id = "pl-0123456789abcdef0"
  }
}

override_resource {
  target          = aws_vpc_endpoint.dynamodb
  override_during = plan

  values = {
    id             = "vpce-0abcdef0123456789"
    prefix_list_id = "pl-0abcdef0123456789"
  }
}

override_data {
  target          = data.aws_iam_policy.boundary_jwks_scheduler
  override_during = plan

  values = {
    id  = "CloudSec-Boundary-cloudsec-jwks-scheduler-role"
    arn = "arn:aws:iam::117088935455:policy/CloudSec-Boundary-cloudsec-jwks-scheduler-role"
  }
}

run "ecs_iam_security_regression" {
  command = plan

  variables {
    lambda_release_manifest_path = "tests/fixtures/lambda-release-manifest.json"
  }

  # ----------------------------------------------------------
  # ROLE SEPARATION AND TRUST
  # ----------------------------------------------------------

  assert {
    condition = (
      jsondecode(aws_iam_role.ecs_task_execution.assume_role_policy).Statement[0].Principal.Service
      == "ecs-tasks.amazonaws.com" &&
      jsondecode(aws_iam_role.ecs_task.assume_role_policy).Statement[0].Principal.Service
      == "ecs-tasks.amazonaws.com" &&
      aws_iam_role.ecs_task_execution.permissions_boundary
      == data.aws_iam_policy.boundary_ecs_execution.arn &&
      aws_iam_role.ecs_task.permissions_boundary
      == data.aws_iam_policy.boundary_ecs_task.arn
    )

    error_message = "ECS execution and application roles must have ECS task trust and their respective permissions boundaries."
  }

  assert {
    condition = (
      length(jsondecode(aws_iam_role.ec2_ssm.assume_role_policy).Statement) == 1 &&
      jsondecode(aws_iam_role.ec2_ssm.assume_role_policy).Statement[0].Principal.Service == "ec2.amazonaws.com" &&
      jsondecode(aws_iam_role.ec2_ssm.assume_role_policy).Statement[0].Action == "sts:AssumeRole" &&
      aws_iam_role.ec2_ssm.permissions_boundary == data.aws_iam_policy.boundary_ec2_ssm.arn &&
      aws_iam_role_policy_attachment.ec2_ssm_core.role == aws_iam_role.ec2_ssm.name &&
      aws_iam_role_policy_attachment.ec2_ssm_core.policy_arn == "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
    )

    error_message = "The EC2 container-instance role must trust only EC2, use its dedicated permissions boundary, and attach only the expected SSM managed policy."
  }

  assert {
    condition = (
      aws_ecs_task_definition.application.execution_role_arn
      == aws_iam_role.ecs_task_execution.arn &&
      aws_ecs_task_definition.application.task_role_arn
      == aws_iam_role.ecs_task.arn
    )

    error_message = "The ECS task definition must reference the dedicated execution role and application task role."
  }

  # ----------------------------------------------------------
  # EXECUTION ROLE POLICY AND BOUNDARY
  # ----------------------------------------------------------

  assert {
    condition = (
      strcontains(
        file("${path.module}/boundary-administration/ecs-iam.tf"),
        "policy      = module.shared_iam_policy_documents.ecs_execution_permissions_json"
      ) &&
      jsondecode(aws_iam_role_policy.ecs_task_execution_permissions.policy) ==
      jsondecode(local.ecs_execution_permissions_json)
    )

    error_message = "The ECS execution-role boundary and inline policy must exactly match the reviewed execution permissions document."
  }

  assert {
    condition = (
      toset(flatten([
        for statement in jsondecode(local.ecs_execution_permissions_json).Statement :
        try(tolist(statement.Action), [statement.Action])
        ])) == toset([
        "ecr:GetAuthorizationToken",
        "ecr:BatchCheckLayerAvailability",
        "ecr:GetDownloadUrlForLayer",
        "ecr:BatchGetImage",
        "logs:CreateLogStream",
        "logs:PutLogEvents",
        "secretsmanager:GetSecretValue",
        "kms:Decrypt"
      ])
    )

    error_message = "The execution role must contain only the approved ECR image-pull, CloudWatch log-delivery, and TLS secret-read actions."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(local.ecs_execution_permissions_json).Statement :
        statement
        if statement.Sid == "ECSBackendTLSSecretRead"
      ]).Action == ["secretsmanager:GetSecretValue"] &&
      one([
        for statement in jsondecode(local.ecs_execution_permissions_json).Statement :
        statement
        if statement.Sid == "ECSBackendTLSSecretRead"
      ]).Resource == [aws_secretsmanager_secret.ecs_tls.arn]
    )

    error_message = "The ECS execution role must read only the dedicated backend TLS secret."
  }

  assert {
    condition = (
      aws_secretsmanager_secret.ecs_tls.kms_key_id == aws_kms_key.ecs_tls.arn &&
      one([
        for statement in jsondecode(local.ecs_execution_permissions_json).Statement :
        statement
        if statement.Sid == "ECSBackendTLSSecretKMSDecrypt"
      ]).Action == ["kms:Decrypt"] &&
      one([
        for statement in jsondecode(local.ecs_execution_permissions_json).Statement :
        statement
        if statement.Sid == "ECSBackendTLSSecretKMSDecrypt"
      ]).Resource == [aws_kms_key.ecs_tls.arn] &&
      one([
        for statement in jsondecode(local.ecs_execution_permissions_json).Statement :
        statement
        if statement.Sid == "ECSBackendTLSSecretKMSDecrypt"
      ]).Condition.StringEquals["kms:ViaService"] == "secretsmanager.ap-south-1.amazonaws.com" &&
      one([
        for statement in jsondecode(local.ecs_execution_permissions_json).Statement :
        statement
        if statement.Sid == "ECSBackendTLSSecretKMSDecrypt"
      ]).Condition.StringEquals["kms:EncryptionContext:SecretARN"] == aws_secretsmanager_secret.ecs_tls.arn
    )

    error_message = "TLS decryption must use only the dedicated KMS key through Secrets Manager and the exact TLS secret encryption context."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(local.ecs_execution_permissions_json).Statement :
        statement
        if statement.Sid == "ECRImagePull"
      ]).Resource == [aws_ecr_repository.document_api.arn] &&
      one([
        for statement in jsondecode(local.ecs_execution_permissions_json).Statement :
        statement
        if statement.Sid == "ECSApplicationLogDelivery"
      ]).Resource == ["${aws_cloudwatch_log_group.ecs_application.arn}:*"]
    )

    error_message = "Execution-role ECR and CloudWatch permissions must remain scoped to the project repository and ECS log group."
  }

  # ----------------------------------------------------------
  # APPLICATION ROLE POLICY AND BOUNDARY
  # ----------------------------------------------------------

  assert {
    condition = (
      strcontains(
        file("${path.module}/boundary-administration/ecs-iam.tf"),
        "policy      = module.shared_iam_policy_documents.ecs_application_permissions_json"
      ) &&
      jsondecode(aws_iam_role_policy.ecs_application_permissions.policy) ==
      jsondecode(local.ecs_application_permissions_json)
    )

    error_message = "The ECS application-role boundary and inline policy must exactly match the reviewed application permissions document."
  }

  assert {
    condition = (
      !contains(
        flatten([
          for statement in jsondecode(local.ecs_application_permissions_json).Statement :
          try(tolist(statement.Action), [statement.Action])
        ]),
        "ecr:GetAuthorizationToken"
      ) &&
      !contains(
        flatten([
          for statement in jsondecode(local.ecs_application_permissions_json).Statement :
          try(tolist(statement.Action), [statement.Action])
        ]),
        "logs:PutLogEvents"
      ) &&
      !contains(
        flatten([
          for statement in jsondecode(local.ecs_application_permissions_json).Statement :
          try(tolist(statement.Action), [statement.Action])
        ]),
        "iam:PassRole"
      )
    )

    error_message = "The application task role must not receive execution-role, IAM administration, or PassRole permissions."
  }

  assert {
    condition = (
      !contains(
        flatten([
          for statement in jsondecode(local.ecs_execution_permissions_json).Statement :
          try(tolist(statement.Action), [statement.Action])
        ]),
        "dynamodb:GetItem"
      ) &&
      !contains(
        flatten([
          for statement in jsondecode(local.ecs_execution_permissions_json).Statement :
          try(tolist(statement.Action), [statement.Action])
        ]),
        "s3:GetObject"
      )
    )

    error_message = "The ECS execution role must not receive application data-plane permissions."
  }

  # ----------------------------------------------------------
  # DYNAMODB TABLE AND INDEX SCOPING
  # ----------------------------------------------------------

  # ----------------------------------------------------------
  # DYNAMODB ACTION AUTHORIZATION
  # ----------------------------------------------------------

  assert {
    condition = (
      toset(flatten([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        [
          for action in try(tolist(statement.Action), [statement.Action]) :
          action if startswith(action, "dynamodb:")
        ]
        ])) == toset([
        "dynamodb:BatchGetItem",
        "dynamodb:ConditionCheckItem",
        "dynamodb:GetItem",
        "dynamodb:PutItem",
        "dynamodb:Query",
        "dynamodb:UpdateItem"
      ])
    )

    error_message = "The application role must grant only the DynamoDB API actions used by the repositories."
  }

  assert {
    condition = (
      !strcontains(local.ecs_application_permissions_json, "dynamodb:TransactWriteItems") &&
      !strcontains(local.ecs_application_permissions_json, "dynamodb:DeleteItem") &&
      !strcontains(local.ecs_application_permissions_json, "dynamodb:Scan")
    )

    error_message = "The application role must not grant unsupported transaction-level actions, unused delete access, or table scans."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "SubmissionItemAccess"
      ]).Resource == [aws_dynamodb_table.submissions.arn] &&
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "SubmissionIndexQueries"
        ]).Resource == [
        "${aws_dynamodb_table.submissions.arn}/index/OwnerIndex",
        "${aws_dynamodb_table.submissions.arn}/index/TenantDocumentIndex"
      ]
    )

    error_message = "Submission permissions must be scoped to the submissions table and only its two application-used GSIs."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "TenantMembershipAccess"
      ]).Resource == [aws_dynamodb_table.tenant_memberships.arn] &&
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "TenantMembershipIndexQueries"
        ]).Resource == [
        "${aws_dynamodb_table.tenant_memberships.arn}/index/TenantMembersIndex"
      ]
    )

    error_message = "Membership permissions must be scoped to the membership table and TenantMembersIndex."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "TenantAuditIndexQuery"
        ]).Resource == [
        "${aws_dynamodb_table.audit_events.arn}/index/TenantAuditIndex"
      ] &&
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "TenantInvitationIndexQuery"
        ]).Resource == [
        "${aws_dynamodb_table.invitations.arn}/index/TenantInvitationsIndex"
      ]
    )

    error_message = "Audit and invitation index queries must be restricted to their respective application-used GSIs."
  }

  assert {
    condition = (
      !strcontains(
        local.ecs_application_permissions_json,
        "TenantStatusIndex"
      ) &&
      !strcontains(
        local.ecs_application_permissions_json,
        "PendingDocumentExpiryIndex"
      ) &&
      !strcontains(
        local.ecs_application_permissions_json,
        "PendingDocumentCleanupIndex"
      )
    )

    error_message = "The ECS application role must not access unused submission indexes reserved for other workflows."
  }

  # ----------------------------------------------------------
  # S3 OBJECT AND JWKS SCOPING
  # ----------------------------------------------------------

  assert {
    condition = (
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "ApplicationDocumentObjectAccess"
        ]).Resource == [
        "${aws_s3_bucket.application.arn}/tenants/*"
      ] &&
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "ApplicationJWKSRead"
        ]).Resource == [
        "${aws_s3_bucket.identity_metadata.arn}/security/jwks.json"
      ]
    )

    error_message = "Application S3 permissions must remain restricted to tenant objects and the specific JWKS object."
  }

  # ----------------------------------------------------------
  # KMS SERVICE AND ENCRYPTION-CONTEXT RESTRICTIONS
  # ----------------------------------------------------------

  assert {
    condition = (
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "ApplicationS3KMSAccess"
      ]).Condition.StringEquals["kms:ViaService"] ==
      ["s3.ap-south-1.amazonaws.com"] &&
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "ApplicationS3KMSAccess"
      ]).Condition.StringEquals["kms:EncryptionContext:aws:s3:arn"] ==
      [aws_s3_bucket.application.arn]
    )

    error_message = "S3 KMS permissions must remain restricted to the S3 service and application bucket encryption context."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "ApplicationDynamoDBKMSAccess"
      ]).Condition.StringEquals["kms:ViaService"] ==
      ["dynamodb.ap-south-1.amazonaws.com"] &&
      toset(one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "ApplicationDynamoDBKMSAccess"
      ]).Condition.StringEquals["kms:EncryptionContext:aws:dynamodb:tableName"]) ==
      toset([
        "cloudsec-submissions-dev",
        "cloudsec-tenant-memberships-dev",
        "cloudsec-audit-events-dev",
        "cloudsec-tenants-dev",
        "cloudsec-invitations-dev"
      ]) &&
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "ApplicationDynamoDBKMSAccess"
      ]).Condition.StringEquals["kms:EncryptionContext:aws:dynamodb:subscriberId"] ==
      ["117088935455"] &&
      one([
        for statement in jsondecode(local.ecs_application_permissions_json).Statement :
        statement
        if statement.Sid == "ApplicationDynamoDBKMSDescribeKey"
      ]).Action == ["kms:DescribeKey"] &&
      !strcontains(local.ecs_application_permissions_json, "kms:CreateGrant")
    )

    error_message = "ECS DynamoDB KMS permissions must be table/account scoped, separate DescribeKey, and exclude runtime grant creation."
  }

  assert {
    condition = (
      !contains(
        flatten([
          for statement in jsondecode(local.ecs_application_permissions_json).Statement :
          try(tolist(statement.Resource), [statement.Resource])
        ]),
        aws_kms_key.ecs_tls.arn
      ) &&
      !contains(
        flatten([
          for statement in jsondecode(local.ecs_application_permissions_json).Statement :
          try(tolist(statement.Action), [statement.Action])
        ]),
        "secretsmanager:GetSecretValue"
      ) &&
      !contains(
        flatten([
          for statement in jsondecode(local.ecs_application_permissions_json).Statement :
          try(tolist(statement.Action), [statement.Action])
        ]),
        "secretsmanager:DescribeSecret"
      )
    )

    error_message = "The ECS application role must not access the dedicated TLS KMS key or read the TLS secret directly."
  }




  assert {
    condition = (
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "sid    = \"VerifyCognitoUser\""
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "actions = [\n      \"cognito-idp:AdminGetUser\""
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "sid    = \"CheckExistingTenantAdministrator\""
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "actions = [\n      \"dynamodb:Query\""
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "sid    = \"ProvisionTenantAdministratorTransaction\""
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "actions = [\n      \"dynamodb:PutItem\""
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "sid    = \"DynamoDBKMSAccess\""
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "sid    = \"DynamoDBKMSDescribeKey\""
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "variable = \"kms:ViaService\""
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "variable = \"kms:EncryptionContext:aws:dynamodb:tableName\""
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "variable = \"kms:EncryptionContext:aws:dynamodb:subscriberId\""
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "aws_dynamodb_table.tenant_memberships.arn}/index/TenantMembersIndex"
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "aws_dynamodb_table.audit_events.arn"
      ) &&
      !strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "kms:CreateGrant"
      ) &&
      strcontains(
        file("${path.module}/tenant-admin-provisioning-iam.tf"),
        "policy = data.aws_iam_policy_document.tenant_admin_provisioner.json"
      ) &&
      strcontains(
        file("${path.module}/boundary-administration/iam-permissions-boundaries.tf"),
        "policy      = module.shared_iam_policy_documents.tenant_admin_provisioner_policy_json"
      )
    )

    error_message = "Tenant Admin policy source must retain its least-privilege statements, scoped DynamoDB/KMS conditions, no grant creation, and shared inline/boundary policy document."
  }

  assert {
    condition = (
      strcontains(
        file("${path.module}/boundary-administration/iam-permissions-boundaries.tf"),
        "policy      = module.shared_iam_policy_documents.ec2_ssm_permissions_json"
      ) &&
      strcontains(
        file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-ec2-ssm-role.json.tftpl"),
        "$${partition}"
      ) &&
      strcontains(
        file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-ec2-ssm-role.json.tftpl"),
        "$${cluster_name}"
      ) &&
      strcontains(
        file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-ec2-ssm-role.json.tftpl"),
        "$${ecr_repository_name}"
      ) &&
      strcontains(local.ec2_ssm_permissions_json, "cloudsec-application-cluster") &&
      strcontains(local.ec2_ssm_permissions_json, "cloudsec-document-api")
    )

    error_message = "EC2 SSM boundary must match its rendered template and use dynamically supplied account, region, cluster, and ECR identifiers."
  }

  # ----------------------------------------------------------
  # EC2 ECS AGENT POLICY AND BOUNDARY
  # ----------------------------------------------------------

  assert {
    condition = (
      length([
        for statement in jsondecode(aws_iam_role_policy.ec2_ecs_agent.policy).Statement :
        statement
        if startswith(try(statement.Sid, ""), "ECS")
      ]) == 5 &&
      length([
        for statement in jsondecode(local.ec2_ssm_permissions_json).Statement :
        statement
        if startswith(try(statement.Sid, ""), "ECS")
      ]) == 5
    )

    error_message = "The EC2 ECS agent inline policy and permissions boundary must both retain exactly five reviewed ECS statements."
  }

  assert {
    condition = alltrue([
      for sid in [
        "ECSAgentEndpointDiscovery",
        "ECSClusterRegistrationAndReporting",
        "ECSContainerInstanceCommunication",
        "ECSTagResourceDuringRegistration",
        "ECSListTaskAndContainerInstanceTags"
      ] :
      one([
        for statement in jsondecode(aws_iam_role_policy.ec2_ecs_agent.policy).Statement :
        statement
        if try(statement.Sid, "") == sid
      ]) ==
      one([
        for statement in jsondecode(local.ec2_ssm_permissions_json).Statement :
        statement
        if try(statement.Sid, "") == sid
      ])
    ])

    error_message = "EC2 ECS agent permissions must exactly match the corresponding ECS statements in the EC2 permissions boundary."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(aws_iam_role_policy.ec2_ecs_agent.policy).Statement :
        statement
        if statement.Sid == "ECSClusterRegistrationAndReporting"
        ]).Resource == [
        "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cluster/${aws_ecs_cluster.application.name}"
      ] &&
      one([
        for statement in jsondecode(aws_iam_role_policy.ec2_ecs_agent.policy).Statement :
        statement
        if statement.Sid == "ECSContainerInstanceCommunication"
        ]).Resource == [
        "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:container-instance/${aws_ecs_cluster.application.name}/*"
      ] &&
      one([
        for statement in jsondecode(aws_iam_role_policy.ec2_ecs_agent.policy).Statement :
        statement
        if statement.Sid == "ECSListTaskAndContainerInstanceTags"
        ]).Resource == [
        "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:task/${aws_ecs_cluster.application.name}/*",
        "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:container-instance/${aws_ecs_cluster.application.name}/*"
      ]
    )

    error_message = "ECS registration, container-instance communication, and tag listing must use their respective cluster-scoped resource ARN patterns."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(aws_iam_role_policy.ec2_ecs_agent.policy).Statement :
        statement
        if statement.Sid == "ECSAgentEndpointDiscovery"
      ]).Resource == "*" &&
      one([
        for statement in jsondecode(aws_iam_role_policy.ec2_ecs_agent.policy).Statement :
        statement
        if statement.Sid == "ECSTagResourceDuringRegistration"
        ]).Condition.StringEquals["ecs:CreateAction"] == [
        "RegisterContainerInstance"
      ]
    )

    error_message = "Only the required ECS discovery/EC2 tag lookup statement may retain a wildcard resource, and registration tagging must retain its creation condition."
  }

  # The EC2 host may pull only this account's project ECR repository.
  assert {
    condition = (
      one([
        for statement in jsondecode(local.ec2_ssm_permissions_json).Statement :
        statement
        if try(statement.Sid, "") == "EC2ECRImagePull"
        ]).Resource == [
        "arn:${data.aws_partition.current.partition}:ecr:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:repository/${aws_ecr_repository.document_api.name}"
      ]
    )

    error_message = "The EC2 permissions boundary must restrict image pulls to the project ECR repository in the current account and region."
  }

  assert {
    condition = (
      length(local.ecs_application_container_definition.secrets) == 1 &&
      local.ecs_application_container_definition.secrets[0].name == "ECS_TLS_BUNDLE" &&
      local.ecs_application_container_definition.secrets[0].valueFrom == aws_secretsmanager_secret.ecs_tls.arn
    )

    error_message = "The ECS container must receive only the expected TLS bundle from the exact Secrets Manager secret."
  }

  assert {
    condition = (
      local.ecs_application_container_definition.user == "10001:10001" &&
      local.ecs_application_container_definition.readonlyRootFilesystem == true &&
      contains(local.ecs_application_container_definition.dockerSecurityOptions, "no-new-privileges:true") &&
      contains(local.ecs_application_container_definition.linuxParameters.capabilities.drop, "ALL")
    )

    error_message = "The ECS container must remain non-root, read-only, drop all Linux capabilities, and prohibit privilege escalation."
  }

  assert {
    condition = (
      length(local.ecs_application_container_definition.linuxParameters.tmpfs) == 1 &&
      local.ecs_application_container_definition.linuxParameters.tmpfs[0].containerPath == "/tmp" &&
      local.ecs_application_container_definition.linuxParameters.tmpfs[0].size == 64 &&
      contains(local.ecs_application_container_definition.linuxParameters.tmpfs[0].mountOptions, "noexec") &&
      contains(local.ecs_application_container_definition.linuxParameters.tmpfs[0].mountOptions, "nosuid") &&
      contains(local.ecs_application_container_definition.linuxParameters.tmpfs[0].mountOptions, "nodev")
    )

    error_message = "TLS runtime files must use the restricted 64 MiB /tmp tmpfs mount."
  }

  assert {
    condition = (
      local.ecs_application_container_definition.healthCheck.command == ["CMD", "python", "-m", "app.tls_healthcheck"] &&
      local.ecs_application_container_definition.healthCheck.interval == 30 &&
      local.ecs_application_container_definition.healthCheck.timeout == 5 &&
      local.ecs_application_container_definition.healthCheck.retries == 3 &&
      local.ecs_application_container_definition.healthCheck.startPeriod == 60
    )

    error_message = "The ECS container must use the HTTPS TLS health check with the expected timing and retry configuration."
  }

  # Every required interface endpoint must span both private Availability Zones.
  assert {
    condition = (
      aws_vpc_endpoint.ecs.service_name == "com.amazonaws.ap-south-1.ecs" &&
      aws_vpc_endpoint.ecs.vpc_endpoint_type == "Interface" &&
      aws_vpc_endpoint.ecs.private_dns_enabled &&
      toset(aws_vpc_endpoint.ecs.subnet_ids) == toset([
        aws_subnet.private_a.id,
        aws_subnet.private_b.id
      ]) &&

      aws_vpc_endpoint.ecs_agent.service_name == "com.amazonaws.ap-south-1.ecs-agent" &&
      aws_vpc_endpoint.ecs_agent.vpc_endpoint_type == "Interface" &&
      aws_vpc_endpoint.ecs_agent.private_dns_enabled &&
      toset(aws_vpc_endpoint.ecs_agent.subnet_ids) == toset([
        aws_subnet.private_a.id,
        aws_subnet.private_b.id
      ]) &&

      aws_vpc_endpoint.ecs_telemetry.service_name == "com.amazonaws.ap-south-1.ecs-telemetry" &&
      aws_vpc_endpoint.ecs_telemetry.vpc_endpoint_type == "Interface" &&
      aws_vpc_endpoint.ecs_telemetry.private_dns_enabled &&
      toset(aws_vpc_endpoint.ecs_telemetry.subnet_ids) == toset([
        aws_subnet.private_a.id,
        aws_subnet.private_b.id
      ]) &&

      aws_vpc_endpoint.logs.service_name == "com.amazonaws.ap-south-1.logs" &&
      aws_vpc_endpoint.logs.vpc_endpoint_type == "Interface" &&
      aws_vpc_endpoint.logs.private_dns_enabled &&
      toset(aws_vpc_endpoint.logs.subnet_ids) == toset([
        aws_subnet.private_a.id,
        aws_subnet.private_b.id
      ]) &&

      aws_vpc_endpoint.secretsmanager.service_name == "com.amazonaws.ap-south-1.secretsmanager" &&
      aws_vpc_endpoint.secretsmanager.vpc_endpoint_type == "Interface" &&
      aws_vpc_endpoint.secretsmanager.private_dns_enabled &&
      toset(aws_vpc_endpoint.secretsmanager.subnet_ids) == toset([
        aws_subnet.private_a.id,
        aws_subnet.private_b.id
      ]) &&
      toset(aws_vpc_endpoint.secretsmanager.security_group_ids) == toset([
        aws_security_group.ecs_endpoints.id
      ]) &&

      aws_vpc_endpoint.ssm.service_name == "com.amazonaws.ap-south-1.ssm" &&
      aws_vpc_endpoint.ssm.vpc_endpoint_type == "Interface" &&
      aws_vpc_endpoint.ssm.private_dns_enabled &&
      toset(aws_vpc_endpoint.ssm.subnet_ids) == toset([
        aws_subnet.private_a.id,
        aws_subnet.private_b.id
      ]) &&

      aws_vpc_endpoint.ssmmessages.service_name == "com.amazonaws.ap-south-1.ssmmessages" &&
      aws_vpc_endpoint.ssmmessages.vpc_endpoint_type == "Interface" &&
      aws_vpc_endpoint.ssmmessages.private_dns_enabled &&
      toset(aws_vpc_endpoint.ssmmessages.subnet_ids) == toset([
        aws_subnet.private_a.id,
        aws_subnet.private_b.id
      ]) &&

      aws_vpc_endpoint.ecr_api.service_name == "com.amazonaws.ap-south-1.ecr.api" &&
      aws_vpc_endpoint.ecr_api.vpc_endpoint_type == "Interface" &&
      aws_vpc_endpoint.ecr_api.private_dns_enabled &&
      toset(aws_vpc_endpoint.ecr_api.subnet_ids) == toset([
        aws_subnet.private_a.id,
        aws_subnet.private_b.id
      ]) &&

      aws_vpc_endpoint.ecr_dkr.service_name == "com.amazonaws.ap-south-1.ecr.dkr" &&
      aws_vpc_endpoint.ecr_dkr.vpc_endpoint_type == "Interface" &&
      aws_vpc_endpoint.ecr_dkr.private_dns_enabled &&
      toset(aws_vpc_endpoint.ecr_dkr.subnet_ids) == toset([
        aws_subnet.private_a.id,
        aws_subnet.private_b.id
      ])
    )

    error_message = "All nine required interface endpoints must use private DNS and have endpoint ENIs in both private Availability Zones."
  }

  assert {
    condition = (
      aws_vpc_security_group_ingress_rule.ecs_endpoints_from_hosts.referenced_security_group_id == aws_security_group.app.id &&
      aws_vpc_security_group_ingress_rule.ecs_endpoints_from_hosts.from_port == 443 &&
      aws_vpc_security_group_ingress_rule.ecs_endpoints_from_hosts.to_port == 443 &&
      aws_vpc_security_group_ingress_rule.ecs_endpoints_from_hosts.ip_protocol == "tcp" &&
      aws_vpc_security_group_egress_rule.app_to_ecs_endpoints.referenced_security_group_id == aws_security_group.ecs_endpoints.id &&
      aws_vpc_security_group_egress_rule.app_to_ecs_endpoints.from_port == 443 &&
      aws_vpc_security_group_egress_rule.app_to_ecs_endpoints.to_port == 443 &&
      aws_vpc_security_group_egress_rule.app_to_ecs_endpoints.ip_protocol == "tcp"
    )

    error_message = "Only ECS container instances may reach the Secrets Manager endpoint, over HTTPS TCP 443."
  }


  # ----------------------------------------------------------
  # ECS CONTAINER INSTANCE BOOTSTRAP
  # ----------------------------------------------------------

  assert {
    condition = (
      strcontains(
        base64decode(aws_launch_template.application.user_data),
        "ECS_CLUSTER=${aws_ecs_cluster.application.name}"
      ) &&
      strcontains(
        base64decode(aws_launch_template.application.user_data),
        "ECS_AWSVPC_BLOCK_IMDS=true"
      ) &&
      strcontains(
        base64decode(aws_launch_template.application.user_data),
        "ECS_ENABLE_TASK_IAM_ROLE=true"
      ) &&
      strcontains(
        base64decode(aws_launch_template.application.user_data),
        "ECS_ENABLE_TASK_IAM_ROLE_NETWORK_HOST=false"
      ) &&
      strcontains(
        base64decode(aws_launch_template.application.user_data),
        "ECS_ENABLE_AWSLOGS_EXECUTIONROLE_OVERRIDE=true"
      )
    )

    error_message = "ECS bootstrap must configure the cluster, task metadata isolation, task IAM behavior, and awslogs execution-role override."
  }

  # ----------------------------------------------------------
  # ALB TO ECS TASK NETWORK BOUNDARY
  # ----------------------------------------------------------

  assert {
    condition = (
      aws_vpc_security_group_egress_rule.alb_to_ecs_tasks.referenced_security_group_id
      == aws_security_group.ecs_tasks.id &&
      aws_vpc_security_group_egress_rule.alb_to_ecs_tasks.from_port == 8080 &&
      aws_vpc_security_group_egress_rule.alb_to_ecs_tasks.to_port == 8080 &&
      aws_vpc_security_group_egress_rule.alb_to_ecs_tasks.ip_protocol == "tcp" &&
      aws_vpc_security_group_ingress_rule.ecs_tasks_from_alb.referenced_security_group_id
      == aws_security_group.alb.id &&
      aws_vpc_security_group_ingress_rule.ecs_tasks_from_alb.from_port == 8080 &&
      aws_vpc_security_group_ingress_rule.ecs_tasks_from_alb.to_port == 8080 &&
      aws_vpc_security_group_ingress_rule.ecs_tasks_from_alb.ip_protocol == "tcp"
    )

    error_message = "ALB-to-task traffic must use reciprocal security-group references restricted to TCP 8080."
  }

  # ----------------------------------------------------------
  # ECS GATEWAY ENDPOINT POLICY RESTRICTIONS

  assert {
    condition = (
      length(jsondecode(aws_vpc_endpoint.s3.policy).Statement) == 3 &&
      one([for statement in jsondecode(aws_vpc_endpoint.s3.policy).Statement : statement if statement.Sid == "ECSApplicationDocuments"]).Effect == "Allow" &&
      one([for statement in jsondecode(aws_vpc_endpoint.s3.policy).Statement : statement if statement.Sid == "ECSApplicationDocuments"]).Principal.AWS == aws_iam_role.ecs_task.arn &&
      toset(one([for statement in jsondecode(aws_vpc_endpoint.s3.policy).Statement : statement if statement.Sid == "ECSApplicationDocuments"]).Action) == toset([
        "s3:GetObject",
        "s3:GetObjectVersion",
        "s3:PutObject",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.s3.policy).Statement : statement if statement.Sid == "ECSApplicationDocuments"]).Resource == "${aws_s3_bucket.application.arn}/tenants/*" &&
      one([for statement in jsondecode(aws_vpc_endpoint.s3.policy).Statement : statement if statement.Sid == "ECSApplicationJWKS"]).Effect == "Allow" &&
      one([for statement in jsondecode(aws_vpc_endpoint.s3.policy).Statement : statement if statement.Sid == "ECSApplicationJWKS"]).Principal.AWS == aws_iam_role.ecs_task.arn &&
      toset(one([for statement in jsondecode(aws_vpc_endpoint.s3.policy).Statement : statement if statement.Sid == "ECSApplicationJWKS"]).Action) == toset([
        "s3:GetObject",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.s3.policy).Statement : statement if statement.Sid == "ECSApplicationJWKS"]).Resource == "${aws_s3_bucket.identity_metadata.arn}/security/jwks.json" &&
      one([for statement in jsondecode(aws_vpc_endpoint.s3.policy).Statement : statement if statement.Sid == "ECRImageLayerDownloads"]).Effect == "Allow" &&
      one([for statement in jsondecode(aws_vpc_endpoint.s3.policy).Statement : statement if statement.Sid == "ECRImageLayerDownloads"]).Principal == "*" &&
      toset(one([for statement in jsondecode(aws_vpc_endpoint.s3.policy).Statement : statement if statement.Sid == "ECRImageLayerDownloads"]).Action) == toset([
        "s3:GetObject",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.s3.policy).Statement : statement if statement.Sid == "ECRImageLayerDownloads"]).Resource == "arn:aws:s3:::prod-ap-south-1-starport-layer-bucket/*"
    )

    error_message = "The S3 gateway endpoint must enforce the exact expected principals, actions, resources, and statement count."
  }

  assert {
    condition = (
      length(jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement) == 9 &&
      toset([
        for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement :
        statement.Sid
        ]) == toset([
        "ECSSubmissionsTable",
        "ECSSubmissionsIndexes",
        "ECSTenantMembershipsTable",
        "ECSTenantMembershipsIndex",
        "ECSTenantsTable",
        "ECSAuditEventsTable",
        "ECSAuditEventsIndex",
        "ECSInvitationsTable",
        "ECSInvitationsIndex",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSSubmissionsTable"]).Effect == "Allow" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSSubmissionsTable"]).Principal == "*" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSSubmissionsTable"]).Condition.ArnEquals["aws:PrincipalArn"] == aws_iam_role.ecs_task.arn &&
      toset(one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSSubmissionsTable"]).Action) == toset([
        "dynamodb:GetItem",
        "dynamodb:BatchGetItem",
        "dynamodb:PutItem",
        "dynamodb:UpdateItem",
        "dynamodb:Query",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSSubmissionsTable"]).Resource == aws_dynamodb_table.submissions.arn &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSSubmissionsIndexes"]).Effect == "Allow" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSSubmissionsIndexes"]).Principal == "*" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSSubmissionsIndexes"]).Condition.ArnEquals["aws:PrincipalArn"] == aws_iam_role.ecs_task.arn &&
      toset(one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSSubmissionsIndexes"]).Action) == toset([
        "dynamodb:Query",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSSubmissionsIndexes"]).Resource == [
        "${aws_dynamodb_table.submissions.arn}/index/OwnerIndex",
        "${aws_dynamodb_table.submissions.arn}/index/TenantDocumentIndex",
      ] &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantMembershipsTable"]).Effect == "Allow" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantMembershipsTable"]).Principal == "*" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantMembershipsTable"]).Condition.ArnEquals["aws:PrincipalArn"] == aws_iam_role.ecs_task.arn &&
      toset(one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantMembershipsTable"]).Action) == toset([
        "dynamodb:GetItem",
        "dynamodb:Query",
        "dynamodb:PutItem",
        "dynamodb:UpdateItem",
        "dynamodb:ConditionCheckItem",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantMembershipsTable"]).Resource == aws_dynamodb_table.tenant_memberships.arn &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantMembershipsIndex"]).Effect == "Allow" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantMembershipsIndex"]).Principal == "*" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantMembershipsIndex"]).Condition.ArnEquals["aws:PrincipalArn"] == aws_iam_role.ecs_task.arn &&
      toset(one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantMembershipsIndex"]).Action) == toset([
        "dynamodb:Query",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantMembershipsIndex"]).Resource == "${aws_dynamodb_table.tenant_memberships.arn}/index/TenantMembersIndex" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantsTable"]).Effect == "Allow" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantsTable"]).Principal == "*" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantsTable"]).Condition.ArnEquals["aws:PrincipalArn"] == aws_iam_role.ecs_task.arn &&
      toset(one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantsTable"]).Action) == toset([
        "dynamodb:PutItem",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSTenantsTable"]).Resource == aws_dynamodb_table.tenants.arn &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSAuditEventsTable"]).Effect == "Allow" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSAuditEventsTable"]).Principal == "*" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSAuditEventsTable"]).Condition.ArnEquals["aws:PrincipalArn"] == aws_iam_role.ecs_task.arn &&
      toset(one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSAuditEventsTable"]).Action) == toset([
        "dynamodb:PutItem",
        "dynamodb:Query",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSAuditEventsTable"]).Resource == aws_dynamodb_table.audit_events.arn &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSAuditEventsIndex"]).Effect == "Allow" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSAuditEventsIndex"]).Principal == "*" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSAuditEventsIndex"]).Condition.ArnEquals["aws:PrincipalArn"] == aws_iam_role.ecs_task.arn &&
      toset(one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSAuditEventsIndex"]).Action) == toset([
        "dynamodb:Query",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSAuditEventsIndex"]).Resource == "${aws_dynamodb_table.audit_events.arn}/index/TenantAuditIndex" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSInvitationsTable"]).Effect == "Allow" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSInvitationsTable"]).Principal == "*" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSInvitationsTable"]).Condition.ArnEquals["aws:PrincipalArn"] == aws_iam_role.ecs_task.arn &&
      toset(one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSInvitationsTable"]).Action) == toset([
        "dynamodb:GetItem",
        "dynamodb:PutItem",
        "dynamodb:UpdateItem",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSInvitationsTable"]).Resource == aws_dynamodb_table.invitations.arn &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSInvitationsIndex"]).Effect == "Allow" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSInvitationsIndex"]).Principal == "*" &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSInvitationsIndex"]).Condition.ArnEquals["aws:PrincipalArn"] == aws_iam_role.ecs_task.arn &&
      toset(one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSInvitationsIndex"]).Action) == toset([
        "dynamodb:Query",
      ]) &&
      one([for statement in jsondecode(aws_vpc_endpoint.dynamodb.policy).Statement : statement if statement.Sid == "ECSInvitationsIndex"]).Resource == "${aws_dynamodb_table.invitations.arn}/index/TenantInvitationsIndex"
    )

    error_message = "The DynamoDB gateway endpoint must enforce the exact expected ECS role, actions, table/index resources, and statement count."
  }

  # ECS TASK GATEWAY ENDPOINT EGRESS
  # ----------------------------------------------------------

  assert {
    condition = (
      aws_vpc_security_group_egress_rule.ecs_tasks_to_s3.prefix_list_id
      == aws_vpc_endpoint.s3.prefix_list_id &&
      aws_vpc_security_group_egress_rule.ecs_tasks_to_s3.from_port == 443 &&
      aws_vpc_security_group_egress_rule.ecs_tasks_to_s3.to_port == 443 &&
      aws_vpc_security_group_egress_rule.ecs_tasks_to_s3.ip_protocol == "tcp" &&
      aws_vpc_security_group_egress_rule.ecs_tasks_to_dynamodb.prefix_list_id
      == aws_vpc_endpoint.dynamodb.prefix_list_id &&
      aws_vpc_security_group_egress_rule.ecs_tasks_to_dynamodb.from_port == 443 &&
      aws_vpc_security_group_egress_rule.ecs_tasks_to_dynamodb.to_port == 443 &&
      aws_vpc_security_group_egress_rule.ecs_tasks_to_dynamodb.ip_protocol == "tcp"
    )

    error_message = "ECS task egress must be restricted to S3 and DynamoDB gateway endpoint prefix lists over TCP 443."
  }
  # ----------------------------------------------------------
  # DOCUMENT FINALIZATION LAMBDA IAM

  assert {
    condition = (
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-finalization-lambda-role.json.tftpl"), "dynamodb:Query") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-finalization-lambda-role.json.tftpl"), "$${pending_cleanup_index_arn}") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-finalization-lambda-role.json.tftpl"), "dynamodb:UpdateItem") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-finalization-lambda-role.json.tftpl"), "dynamodb:DeleteItem") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-finalization-lambda-role.json.tftpl"), "s3:ListBucketVersions") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-finalization-lambda-role.json.tftpl"), "tenants/*") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-finalization-lambda-role.json.tftpl"), "logs:PutLogEvents") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-finalization-lambda-role.json.tftpl"), "sqs:SendMessage") &&
      strcontains(file("${path.module}/document-finalization.tf"), "document_finalization_lambda_permissions_json = templatefile(") &&
      strcontains(file("${path.module}/document-finalization.tf"), "failure_queue_arn") &&
      strcontains(file("${path.module}/document-finalization.tf"), "aws_sqs_queue.document_finalization_lambda_failures.arn") &&
      strcontains(file("${path.module}/document-finalization.tf"), "policy = local.document_finalization_lambda_permissions_json") &&
      strcontains(file("${path.module}/boundary-administration/iam-permissions-boundaries.tf"), "policy      = module.shared_iam_policy_documents.document_finalization_lambda_permissions_json")
    )

    error_message = "Finalization Lambda permissions must retain all six scoped statements and share one dynamic policy template between the inline policy and permissions boundary."
  }

  # DOCUMENT EXPIRY LAMBDA TRANSACTION IAM

  assert {
    condition = (
      strcontains(
        file("${path.module}/../../modules/shared-iam-policy-documents/templates/CloudSec-Boundary-cloudsec-document-expiry-lambda-role.json.tftpl"),
        "\"Action\": \"dynamodb:TransactWriteItems\""
      ) &&
      strcontains(
        file("${path.module}/../../modules/shared-iam-policy-documents/templates/CloudSec-Boundary-cloudsec-document-expiry-lambda-role.json.tftpl"),
        "\"Resource\": \"$${submissions_table_arn}\""
      ) &&
      strcontains(
        file("${path.module}/iam-governance/shared-iam-policy-documents.tf"),
        "submissions_table_arn                             = var.foundation_submissions_table_arn"
      ) &&
      strcontains(
        file("${path.module}/iam-governance/document-expiry.tf"),
        "policy = module.shared_iam_policy_documents.document_expiry_lambda_permissions_json"
      ) &&
      strcontains(
        file("${path.module}/boundary-administration/iam-permissions-boundaries.tf"),
        "policy      = module.shared_iam_policy_documents.document_expiry_lambda_permissions_json"
      )
    )

    error_message = "The active expiry Lambda inline policy and boundary must share the dynamic template scoped to the submissions table."
  }

  # DOCUMENT EXPIRY SCHEDULER IAM

  assert {
    condition = (
      strcontains(file("${path.module}/document-expiry.tf"), "scheduler.amazonaws.com") &&
      strcontains(file("${path.module}/document-expiry.tf"), "aws:SourceAccount") &&
      strcontains(file("${path.module}/document-expiry.tf"), "document_expiry_scheduler_permissions_json = templatefile(") &&
      strcontains(file("${path.module}/document-expiry.tf"), "lambda_function_arn = aws_lambda_function.document_expiry.arn") &&
      strcontains(file("${path.module}/document-expiry.tf"), "policy = local.document_expiry_scheduler_permissions_json") &&
      strcontains(file("${path.module}/boundary-administration/iam-permissions-boundaries.tf"), "policy      = module.shared_iam_policy_documents.document_expiry_scheduler_permissions_json")
    )

    error_message = "The expiry Scheduler must retain restricted trust and share its dynamically scoped policy between the inline policy and permissions boundary."
  }

  # DOCUMENT FINALIZATION SCHEDULER IAM

  assert {
    condition = (
      strcontains(file("${path.module}/document-finalization.tf"), "scheduler.amazonaws.com") &&
      strcontains(file("${path.module}/document-finalization.tf"), "aws:SourceAccount") &&
      strcontains(file("${path.module}/document-finalization.tf"), "aws:SourceArn") &&
      strcontains(file("${path.module}/document-finalization.tf"), "document_finalization_scheduler_permissions_json = templatefile(") &&
      strcontains(file("${path.module}/document-finalization.tf"), "aws_lambda_function.document_finalization.arn") &&
      strcontains(file("${path.module}/document-finalization.tf"), "aws_sqs_queue.document_finalization_scheduler_dlq.arn") &&
      strcontains(file("${path.module}/document-finalization.tf"), "policy = local.document_finalization_scheduler_permissions_json") &&
      strcontains(file("${path.module}/boundary-administration/iam-permissions-boundaries.tf"), "policy      = module.shared_iam_policy_documents.document_finalization_scheduler_permissions_json") &&
      length(jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-finalization-scheduler-role.json.tftpl")).Statement) == 2
    )

    error_message = "Finalization Scheduler must retain restricted trust and share its two dynamically scoped permissions between the inline policy and boundary."
  }

  # DOCUMENT VERSION HYGIENE LAMBDA IAM

  assert {
    condition = (
      length(jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role.json.tftpl")).Statement) == 6 &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role.json.tftpl"), "$${pending_expiry_index_arn}") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role.json.tftpl"), "$${tenant_objects_arn}") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role.json.tftpl"), "s3:ListBucketVersions") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role.json.tftpl"), "tenants/*") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role.json.tftpl"), "s3:DeleteObjectVersion") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role.json.tftpl"), "logs:PutLogEvents") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role.json.tftpl"), "sqs:SendMessage") &&
      strcontains(file("${path.module}/document-version-hygiene.tf"), "document_version_hygiene_lambda_permissions_json = templatefile(") &&
      strcontains(file("${path.module}/document-version-hygiene.tf"), "aws_s3_bucket.application.arn}/tenants/*") &&
      strcontains(file("${path.module}/document-version-hygiene.tf"), "policy = local.document_version_hygiene_lambda_permissions_json") &&
      strcontains(file("${path.module}/boundary-administration/iam-permissions-boundaries.tf"), "policy      = module.shared_iam_policy_documents.document_version_hygiene_lambda_permissions_json")
    )

    error_message = "Version Hygiene Lambda must preserve all six scoped permissions and share one dynamic policy template between its inline policy and boundary."
  }

  # DOCUMENT VERSION HYGIENE SCHEDULER IAM

  assert {
    condition = (
      strcontains(file("${path.module}/document-version-hygiene.tf"), "scheduler.amazonaws.com") &&
      strcontains(file("${path.module}/document-version-hygiene.tf"), "aws:SourceAccount") &&
      strcontains(file("${path.module}/document-version-hygiene.tf"), "aws:SourceArn") &&
      strcontains(file("${path.module}/document-version-hygiene.tf"), "document_version_hygiene_scheduler_permissions_json = templatefile(") &&
      strcontains(file("${path.module}/document-version-hygiene.tf"), "aws_lambda_function.document_version_hygiene.arn") &&
      strcontains(file("${path.module}/document-version-hygiene.tf"), "aws_sqs_queue.document_version_hygiene_scheduler_dlq.arn") &&
      strcontains(file("${path.module}/document-version-hygiene.tf"), "policy = local.document_version_hygiene_scheduler_permissions_json") &&
      strcontains(file("${path.module}/boundary-administration/iam-permissions-boundaries.tf"), "policy      = module.shared_iam_policy_documents.document_version_hygiene_scheduler_permissions_json") &&
      length(jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-version-hygiene-scheduler-role.json.tftpl")).Statement) == 2
    )

    error_message = "Version Hygiene Scheduler must retain restricted trust and share its two dynamically scoped permissions between the inline policy and boundary."
  }

  # JWKS LAMBDA POLICY AND PERMISSIONS BOUNDARY
  # ----------------------------------------------------------

  assert {
    condition = (
      jsondecode(aws_iam_role.jwks_sync_lambda.assume_role_policy).Statement[0].Principal.Service
      == "lambda.amazonaws.com"
    )

    error_message = "The JWKS Lambda role must trust only the Lambda service."
  }

  assert {
    condition = (
      length(jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl")).Statement) == 5 &&
      length(toset([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl")).Statement :
        statement.Sid
      ])) == 5
    )

    error_message = "The JWKS Lambda policy template must contain exactly five uniquely identified statements."
  }

  assert {
    condition = (
      toset(flatten([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl")).Statement :
        try(tolist(statement.Action), [statement.Action])
        ])) == toset([
        "s3:GetObject",
        "s3:PutObject",
        "s3:ListBucket",
        "logs:CreateLogStream",
        "logs:PutLogEvents",
        "cloudwatch:PutMetricData",
        "sqs:SendMessage"
      ])
    )

    error_message = "The JWKS Lambda policy template must contain exactly the seven approved actions."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl")).Statement :
        statement if statement.Sid == "JWKSObjectAccess"
      ]).Resource == "$${identity_metadata_bucket_arn}/security/jwks.json" &&

      one([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl")).Statement :
        statement if statement.Sid == "JWKSObjectExistenceCheck"
      ]).Resource == "$${identity_metadata_bucket_arn}" &&

      one([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl")).Statement :
        statement if statement.Sid == "JWKSObjectExistenceCheck"
      ]).Condition.StringEquals["s3:prefix"] == "security/jwks.json"
    )

    error_message = "JWKS S3 permissions must use the dynamic bucket ARN placeholders and exact JWKS object prefix."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl")).Statement :
        statement if statement.Sid == "LambdaLogging"
      ]).Resource == "$${jwks_sync_log_group_arn}:*" &&

      one([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl")).Statement :
        statement if statement.Sid == "SendFailureRecordsToSQS"
      ]).Resource == "$${jwks_sync_failure_queue_arn}"
    )

    error_message = "JWKS Lambda logging and SQS permissions must use their dynamic Terraform resource ARN placeholders."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl")).Statement :
        statement if statement.Sid == "JWKSHeartbeatMetric"
      ]).Action == "cloudwatch:PutMetricData" &&

      one([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl")).Statement :
        statement if statement.Sid == "JWKSHeartbeatMetric"
      ]).Resource == "*" &&

      one([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl")).Statement :
        statement if statement.Sid == "JWKSHeartbeatMetric"
      ]).Condition.StringEquals["cloudwatch:namespace"] == "CloudSec/JWKS" &&

      alltrue([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl")).Statement :
        !contains(
          try(tolist(statement.Resource), [statement.Resource]),
          "*"
        ) || statement.Sid == "JWKSHeartbeatMetric"
      ])
    )

    error_message = "Only PutMetricData may use a wildcard resource, restricted to the CloudSec/JWKS namespace."
  }

  # ----------------------------------------------------------
  # EVENTBRIDGE SCHEDULER IAM POLICY AND BOUNDARY
  # ----------------------------------------------------------

  assert {
    condition = (
      length(jsondecode(aws_iam_role.jwks_scheduler.assume_role_policy).Statement) == 1 &&
      jsondecode(aws_iam_role.jwks_scheduler.assume_role_policy).Statement[0].Principal.Service == "scheduler.amazonaws.com" &&
      jsondecode(aws_iam_role.jwks_scheduler.assume_role_policy).Statement[0].Action == "sts:AssumeRole" &&
      jsondecode(aws_iam_role.jwks_scheduler.assume_role_policy).Statement[0].Condition.StringEquals["aws:SourceAccount"] == data.aws_caller_identity.current.account_id &&
      jsondecode(aws_iam_role.jwks_scheduler.assume_role_policy).Statement[0].Condition.ArnEquals["aws:SourceArn"] == "arn:${data.aws_partition.current.partition}:scheduler:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:schedule-group/default" &&
      aws_iam_role.jwks_scheduler.permissions_boundary == data.aws_iam_policy.boundary_jwks_scheduler.arn
    )

    error_message = "The Scheduler role must trust only EventBridge Scheduler from this account's default schedule group and use its dedicated permissions boundary."
  }

  assert {
    condition = (
      length(regexall(
        "policy\\s*=\\s*local\\.jwks_scheduler_permissions_json",
        file("${path.module}/jwks-sync.tf")
      )) == 1 &&
      strcontains(
        file("${path.module}/boundary-administration/iam-permissions-boundaries.tf"),
        "policy      = module.shared_iam_policy_documents.jwks_scheduler_permissions_json"
      ) &&
      strcontains(
        file("${path.module}/jwks-sync.tf"),
        "jwks_sync_lambda_arn             = aws_lambda_function.jwks_sync.arn"
      ) &&
      strcontains(
        file("${path.module}/jwks-sync.tf"),
        "jwks_scheduler_failure_queue_arn = aws_sqs_queue.jwks_scheduler_failures.arn"
      )
    )

    error_message = "The Scheduler inline policy and permissions boundary must share one policy local wired to the exact Lambda and DLQ resources."
  }

  assert {
    condition = (
      length(jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-scheduler-role.json.tftpl")).Statement) == 2 &&
      length(toset([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-scheduler-role.json.tftpl")).Statement :
        statement.Sid
      ])) == 2 &&
      toset(flatten([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-scheduler-role.json.tftpl")).Statement :
        try(tolist(statement.Action), [statement.Action])
        ])) == toset([
        "lambda:InvokeFunction",
        "sqs:SendMessage"
      ])
    )

    error_message = "The Scheduler permissions template must contain exactly two uniquely identified statements and only the approved Lambda invocation and SQS delivery actions."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-scheduler-role.json.tftpl")).Statement :
        statement if statement.Sid == "InvokeJWKSFunction"
      ]).Resource == "$${jwks_sync_lambda_arn}" &&
      one([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-scheduler-role.json.tftpl")).Statement :
        statement if statement.Sid == "SendSchedulerFailuresToDLQ"
      ]).Resource == "$${jwks_scheduler_failure_queue_arn}" &&
      !strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-scheduler-role.json.tftpl"), "117088935455") &&
      !strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-jwks-scheduler-role.json.tftpl"), "ap-south-1")
    )

    error_message = "Scheduler permissions must use dynamic Lambda and DLQ ARN placeholders, not hardcoded account or region values."
  }


  assert {
    condition = (
      strcontains(file("${path.module}/cloudtrail.tf"), "data \"aws_iam_policy_document\" \"cloudtrail_assume_role\"") &&
      strcontains(file("${path.module}/cloudtrail.tf"), "identifiers = [\"cloudtrail.amazonaws.com\"]") &&
      strcontains(file("${path.module}/cloudtrail.tf"), "actions = [\"sts:AssumeRole\"]") &&
      strcontains(file("${path.module}/cloudtrail.tf"), "variable = \"aws:SourceAccount\"") &&
      strcontains(file("${path.module}/cloudtrail.tf"), "variable = \"aws:SourceArn\"") &&
      strcontains(file("${path.module}/cloudtrail.tf"), "values   = [local.cloudtrail_trail_arn]") &&
      strcontains(file("${path.module}/cloudtrail.tf"), "permissions_boundary = data.aws_iam_policy.boundary_cloudtrail_cloudwatch.arn") &&
      strcontains(file("${path.module}/cloudtrail.tf"), "assume_role_policy   = data.aws_iam_policy_document.cloudtrail_assume_role.json")
    )
    error_message = "CloudTrail trust source must restrict assumption to the CloudTrail service, source account, exact trail ARN, and dedicated permissions boundary."
  }

  assert {
    condition = (
      strcontains(file("${path.module}/iam-governance/data-sources.tf"), "data \"aws_iam_policy_document\" \"cloudtrail_assume_role\"") &&
      strcontains(file("${path.module}/iam-governance/data-sources.tf"), "identifiers = [\"cloudtrail.amazonaws.com\"]") &&
      strcontains(file("${path.module}/iam-governance/data-sources.tf"), "actions = [\"sts:AssumeRole\"]") &&
      strcontains(file("${path.module}/iam-governance/data-sources.tf"), "variable = \"aws:SourceAccount\"") &&
      strcontains(file("${path.module}/iam-governance/data-sources.tf"), "values   = [data.aws_caller_identity.current.account_id]") &&
      strcontains(file("${path.module}/iam-governance/data-sources.tf"), "variable = \"aws:SourceArn\"") &&
      strcontains(file("${path.module}/iam-governance/data-sources.tf"), "trail/cloudsec-account-audit-trail") &&
      strcontains(file("${path.module}/iam-governance/cloudtrail.tf"), "permissions_boundary = var.boundary_cloudtrail_cloudwatch_arn") &&
      strcontains(file("${path.module}/iam-governance/cloudtrail.tf"), "assume_role_policy   = data.aws_iam_policy_document.cloudtrail_assume_role.json")
    )

    error_message = "Active CloudTrail IAM role must trust only the CloudTrail service with exact source-account and trail restrictions and its dedicated permissions boundary."
  }

  assert {
    condition = (
      length(jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-CloudTrailCloudWatchLogsRole.json.tftpl")).Statement) == 2 &&
      toset([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-CloudTrailCloudWatchLogsRole.json.tftpl")).Statement :
        statement.Action
      ]) == toset(["logs:CreateLogStream", "logs:PutLogEvents"]) &&
      alltrue([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-CloudTrailCloudWatchLogsRole.json.tftpl")).Statement :
        statement.Resource == "$${cloudtrail_log_stream_arn}"
      ]) &&
      !strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-CloudTrailCloudWatchLogsRole.json.tftpl"), "117088935455") &&
      !strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-CloudTrailCloudWatchLogsRole.json.tftpl"), "ap-south-1")
    )
    error_message = "CloudTrail boundary must contain exactly the two approved log delivery actions, scoped to the dynamic log stream ARN."
  }

  assert {
    condition = (
      strcontains(file("${path.module}/cloudtrail-cloudwatch.tf"), "policy = local.cloudtrail_cloudwatch_permissions_json") &&
      strcontains(file("${path.module}/boundary-administration/iam-permissions-boundaries.tf"), "policy      = module.shared_iam_policy_documents.cloudtrail_cloudwatch_permissions_json") &&
      strcontains(file("${path.module}/cloudtrail-cloudwatch.tf"), "cloudtrail_log_stream_arn = \"$${local.cloudtrail_log_group_arn}:log-stream:$${data.aws_caller_identity.current.account_id}_CloudTrail_*\"")
    )
    error_message = "CloudTrail inline policy and permissions boundary must share one dynamically scoped policy document."
  }

  assert {
    condition = (
      strcontains(file("${path.module}/document-cleanup.tf"), "Principal = {") &&
      strcontains(file("${path.module}/document-cleanup.tf"), "Service = \"lambda.amazonaws.com\"") &&
      strcontains(file("${path.module}/document-cleanup.tf"), "Action = \"sts:AssumeRole\"") &&
      strcontains(file("${path.module}/document-cleanup.tf"), "permissions_boundary = data.aws_iam_policy.boundary_document_cleanup_lambda.arn")
    )
    error_message = "Document Cleanup Lambda must trust only the Lambda service and use its dedicated permissions boundary."
  }

  assert {
    condition = (
      length(jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-lambda-role.json.tftpl")).Statement) == 6 &&
      toset([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-lambda-role.json.tftpl")).Statement :
        statement.Sid
        ]) == toset([
        "QueryPendingDocumentCleanupIndex",
        "UpdateDocumentCleanupState",
        "ListTenantObjectVersions",
        "DeleteTenantObjectVersions",
        "LambdaLogging",
        "SendLambdaFailureRecordsToSQS"
      ]) &&
      toset(flatten([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-lambda-role.json.tftpl")).Statement :
        try(tolist(statement.Action), [statement.Action])
        ])) == toset([
        "dynamodb:Query",
        "dynamodb:UpdateItem",
        "s3:ListBucketVersions",
        "s3:DeleteObjectVersion",
        "logs:CreateLogStream",
        "logs:PutLogEvents",
        "sqs:SendMessage"
      ])
    )
    error_message = "Document Cleanup permissions template must preserve exactly the six approved statements and seven actions."
  }

  assert {
    condition = (
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-lambda-role.json.tftpl"), "$${pending_cleanup_index_arn}") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-lambda-role.json.tftpl"), "$${application_tenant_objects_arn}") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-lambda-role.json.tftpl"), "$${failure_queue_arn}") &&
      !strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-lambda-role.json.tftpl"), "117088935455") &&
      !strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-lambda-role.json.tftpl"), "ap-south-1")
    )
    error_message = "Document Cleanup policy resources must use dynamic ARN placeholders without hardcoded account or region values."
  }

  assert {
    condition = (
      strcontains(file("${path.module}/document-cleanup.tf"), "policy = local.document_cleanup_lambda_permissions_json") &&
      strcontains(file("${path.module}/boundary-administration/iam-permissions-boundaries.tf"), "policy      = module.shared_iam_policy_documents.document_cleanup_lambda_permissions_json") &&
      strcontains(file("${path.module}/document-cleanup.tf"), "aws_dynamodb_table.submissions.arn}/index/PendingDocumentCleanupIndex") &&
      strcontains(file("${path.module}/document-cleanup.tf"), "aws_s3_bucket.application.arn}/tenants/*")
    )
    error_message = "Document Cleanup inline policy and boundary must share one dynamically scoped policy document."
  }


  assert {
    condition = (
      strcontains(file("${path.module}/document-cleanup.tf"), "Service = \"scheduler.amazonaws.com\"") &&
      strcontains(file("${path.module}/document-cleanup.tf"), "Action = \"sts:AssumeRole\"") &&
      strcontains(file("${path.module}/document-cleanup.tf"), "\"aws:SourceAccount\"") &&
      strcontains(file("${path.module}/document-cleanup.tf"), "\"aws:SourceArn\"") &&
      strcontains(file("${path.module}/document-cleanup.tf"), "permissions_boundary = data.aws_iam_policy.boundary_document_cleanup_scheduler.arn")
    )
    error_message = "Document Cleanup Scheduler must trust only EventBridge Scheduler with source account, schedule-group, and boundary restrictions."
  }

  assert {
    condition = (
      length(jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role.json.tftpl")).Statement) == 2 &&
      toset([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role.json.tftpl")).Statement :
        statement.Sid
      ]) == toset(["InvokeDocumentCleanupLambda", "SendSchedulerFailuresToSQS"]) &&
      toset([
        for statement in jsondecode(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role.json.tftpl")).Statement :
        statement.Action
      ]) == toset(["lambda:InvokeFunction", "sqs:SendMessage"])
    )
    error_message = "Document Cleanup Scheduler boundary must contain exactly the approved Lambda invocation and SQS failure-delivery permissions."
  }

  assert {
    condition = (
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role.json.tftpl"), "$${lambda_function_arn}") &&
      strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role.json.tftpl"), "$${failure_queue_arn}") &&
      !strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role.json.tftpl"), "117088935455") &&
      !strcontains(file("${path.module}/permissions-boundaries/CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role.json.tftpl"), "ap-south-1")
    )
    error_message = "Document Cleanup Scheduler boundary must use dynamic resource ARNs without hardcoded account or region values."
  }

  assert {
    condition = (
      strcontains(file("${path.module}/document-cleanup.tf"), "policy = local.document_cleanup_scheduler_permissions_json") &&
      strcontains(file("${path.module}/boundary-administration/iam-permissions-boundaries.tf"), "policy      = module.shared_iam_policy_documents.document_cleanup_scheduler_permissions_json") &&
      strcontains(file("${path.module}/document-cleanup.tf"), "lambda_function_arn = aws_lambda_function.document_cleanup.arn") &&
      strcontains(file("${path.module}/document-cleanup.tf"), "failure_queue_arn   = aws_sqs_queue.document_cleanup_scheduler_dlq.arn")
    )
    error_message = "Document Cleanup Scheduler inline policy and boundary must share one dynamically scoped policy document."
  }


  assert {
    condition = (
      aws_autoscaling_group.application.max_size == 3 &&
      aws_autoscaling_group.application.protect_from_scale_in &&
      aws_autoscaling_group.application.instance_refresh[0].preferences[0].scale_in_protected_instances == "Refresh" &&
      aws_ecs_capacity_provider.application.auto_scaling_group_provider[0].managed_termination_protection == "ENABLED" &&
      aws_ecs_capacity_provider.application.auto_scaling_group_provider[0].managed_draining == "ENABLED" &&
      aws_launch_template.application.monitoring[0].enabled == false
    )
    error_message = "ECS termination protection, managed draining, and instance refresh replacement must be coordinated; EC2 detailed monitoring remains disabled as an explicit cost decision."
  }


}
