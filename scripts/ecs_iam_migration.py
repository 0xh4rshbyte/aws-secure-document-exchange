"""Historical one-time migration; retained for audit purposes only."""

from pathlib import Path
import json

raise SystemExit(
    "This historical migration targets the archived monolithic root. "
    "It is disabled; use the extracted Terraform roots instead."
)

ROOT = Path(__file__).resolve().parents[1]
BOUNDARY = (
    ROOT / "terraform/environments/dev/permissions-boundaries/"
    "CloudSec-Boundary-cloudsec-ec2-ssm-role.json"
)

CHANGES = {}
CREATED = {}


def read(relative):
    path = ROOT / relative
    if not path.is_file():
        raise RuntimeError(f"Required file missing: {relative}")
    return path.read_text()


def replace_once(relative, old, new):
    source = CHANGES.get(relative, read(relative))
    count = source.count(old)
    if count != 1:
        raise RuntimeError(
            f"{relative}: expected exactly one matching block, found {count}"
        )
    CHANGES[relative] = source.replace(old, new, 1)


def create_once(relative, content):
    path = ROOT / relative
    if path.exists():
        raise RuntimeError(f"Refusing to overwrite existing file: {relative}")
    CREATED[relative] = content


def remove_hcl_resource(source, resource_type, resource_name):
    marker = f'resource "{resource_type}" "{resource_name}"'
    start = source.find(marker)

    if start < 0:
        raise RuntimeError(f"Missing HCL resource: {marker}")

    brace = source.find("{", start)
    if brace < 0:
        raise RuntimeError(f"Malformed HCL resource: {marker}")

    depth = 0
    in_string = False
    escaped = False
    in_line_comment = False
    in_block_comment = False
    i = brace

    while i < len(source):
        char = source[i]
        nxt = source[i : i + 2]

        if in_line_comment:
            if char == "\n":
                in_line_comment = False
            i += 1
            continue

        if in_block_comment:
            if nxt == "*/":
                in_block_comment = False
                i += 2
                continue
            i += 1
            continue

        if in_string:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
            i += 1
            continue

        if nxt == "//" or char == "#":
            in_line_comment = True
            i += 2 if nxt == "//" else 1
            continue

        if nxt == "/*":
            in_block_comment = True
            i += 2
            continue

        if char == '"':
            in_string = True
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                end = i + 1
                while end < len(source) and source[end] in " \t":
                    end += 1
                if end < len(source) and source[end] == "\n":
                    end += 1
                return source[:start] + source[end:]

        i += 1

    raise RuntimeError(f"Unclosed HCL resource: {marker}")


# ------------------------------------------------------------
# REBUILD EC2 BOUNDARY: PRESERVE SSM, REMOVE APPLICATION ACCESS
# ------------------------------------------------------------

if not BOUNDARY.is_file():
    raise RuntimeError(f"EC2 boundary JSON not found: {BOUNDARY}")

original_boundary = json.loads(BOUNDARY.read_text())

if "Statement" not in original_boundary:
    raise RuntimeError("EC2 boundary JSON has no Statement list")

if not isinstance(original_boundary["Statement"], list):
    raise RuntimeError("EC2 boundary Statement must be a list")

preserved = []

for statement in original_boundary["Statement"]:
    if "NotAction" in statement:
        raise RuntimeError(
            "EC2 boundary contains NotAction; refusing automatic rewrite"
        )

    actions = statement.get("Action", [])
    if isinstance(actions, str):
        actions = [actions]

    keep = [
        action
        for action in actions
        if action.lower().startswith(
            (
                "ssm:",
                "ssmmessages:",
                "ec2messages:",
            )
        )
    ]

    if keep:
        updated = dict(statement)
        updated["Action"] = keep
        preserved.append(updated)

if not preserved:
    raise RuntimeError(
        "No SSM permissions were preserved from the existing EC2 boundary"
    )

preserved.append(
    {
        "Sid": "AllowECSContainerInstanceOperations",
        "Effect": "Allow",
        "Action": [
            "ec2:DescribeTags",
            "ecs:DeregisterContainerInstance",
            "ecs:DiscoverPollEndpoint",
            "ecs:Poll",
            "ecs:RegisterContainerInstance",
            "ecs:StartTelemetrySession",
            "ecs:UpdateContainerInstancesState",
            "ecs:Submit*",
            "ecs:ListTagsForResource",
            "ecs:TagResource",
        ],
        "Resource": "*",
    }
)

new_ec2_boundary = {
    "Version": original_boundary.get("Version", "2012-10-17"),
    "Statement": preserved,
}

# ------------------------------------------------------------
# REMOVE OLD APPLICATION POLICIES FROM EC2 ROLE
# ------------------------------------------------------------

iam_source = read("terraform/environments/dev/iam-ec2.tf")

for name in (
    "ec2_application_data_access",
    "ec2_jwks_read",
    "ec2_ecr_pull",
):
    iam_source = remove_hcl_resource(
        iam_source,
        "aws_iam_role_policy",
        name,
    )

CHANGES["terraform/environments/dev/iam-ec2.tf"] = iam_source

# ------------------------------------------------------------
# ADD ECS TASK TMPFS TO THE CONTAINER DEFINITION
# ------------------------------------------------------------

ecs_source = read("terraform/environments/dev/ecs.tf")

old = """      readonlyRootFilesystem = true

      linuxParameters = {
        capabilities = {
          drop = ["ALL"]
        }

        initProcessEnabled = true
        maxSwap            = 0
        sharedMemorySize   = 64
      }"""

new = """      readonlyRootFilesystem = true

      linuxParameters = {
        capabilities = {
          drop = ["ALL"]
        }

        initProcessEnabled = true
        maxSwap            = 0
        sharedMemorySize   = 64

        tmpfs = [
          {
            containerPath = "/tmp"
            size          = 64
            mountOptions  = ["noexec", "nosuid", "nodev"]
          }
        ]
      }"""

if ecs_source.count(old) != 1:
    raise RuntimeError("Could not uniquely locate ECS container hardening block")

CHANGES["terraform/environments/dev/ecs.tf"] = ecs_source.replace(old, new, 1)

# ------------------------------------------------------------
# CREATE ECS ROLES, POLICIES AND PERMISSIONS BOUNDARIES
# ------------------------------------------------------------

create_once(
    "terraform/environments/dev/ecs-iam.tf",
    r"""
# ============================================================
# ECS CONTAINER INSTANCE AGENT POLICY
# EC2 HOST ROLE: ECS AGENT + EXISTING SSM ONLY
# ============================================================

resource "aws_iam_role_policy" "ec2_ecs_agent" {
  name = "cloudsec-ec2-ecs-agent"
  role = aws_iam_role.ec2_ssm.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ECSContainerInstanceOperations"
        Effect = "Allow"
        Action = [
          "ec2:DescribeTags",
          "ecs:DeregisterContainerInstance",
          "ecs:DiscoverPollEndpoint",
          "ecs:Poll",
          "ecs:RegisterContainerInstance",
          "ecs:StartTelemetrySession",
          "ecs:UpdateContainerInstancesState",
          "ecs:Submit*",
          "ecs:ListTagsForResource",
          "ecs:TagResource"
        ]
        Resource = "*"
      }
    ]
  })
}

# ============================================================
# ECS TASK EXECUTION ROLE BOUNDARY
# ============================================================

data "aws_iam_policy_document" "ecs_execution_permissions" {
  statement {
    sid    = "ECRAuthentication"
    effect = "Allow"
    actions = [
      "ecr:GetAuthorizationToken"
    ]
    resources = ["*"]
  }

  statement {
    sid    = "ECRImagePull"
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:GetDownloadUrlForLayer",
      "ecr:BatchGetImage"
    ]
    resources = [aws_ecr_repository.document_api.arn]
  }

  statement {
    sid    = "ECSApplicationLogDelivery"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]
    resources = ["${aws_cloudwatch_log_group.ecs_application.arn}:*"]
  }
}

resource "aws_iam_policy" "boundary_ecs_execution" {
  name        = "CloudSec-Boundary-cloudsec-ecs-task-execution"
  description = "Permissions boundary for ECS task execution role"
  policy      = data.aws_iam_policy_document.ecs_execution_permissions.json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
  }
}

resource "aws_iam_role" "ecs_task_execution" {
  name                 = "cloudsec-ecs-task-execution-role"
  description          = "ECS image pull and CloudWatch log delivery role"
  permissions_boundary = aws_iam_policy.boundary_ecs_execution.arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })

  tags = {
    Name        = "cloudsec-ecs-task-execution-role"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role_policy" "ecs_task_execution_permissions" {
  name   = "cloudsec-ecs-task-execution-permissions"
  role   = aws_iam_role.ecs_task_execution.id
  policy = data.aws_iam_policy_document.ecs_execution_permissions.json
}

# ============================================================
# APPLICATION TASK ROLE PERMISSIONS
# ============================================================

data "aws_iam_policy_document" "ecs_application_permissions" {
  statement {
    sid    = "SubmissionItemAccess"
    effect = "Allow"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:PutItem",
      "dynamodb:UpdateItem",
      "dynamodb:Query"
    ]
    resources = [aws_dynamodb_table.submissions.arn]
  }

  statement {
    sid    = "SubmissionIndexQueries"
    effect = "Allow"
    actions = ["dynamodb:Query"]
    resources = [
      "${aws_dynamodb_table.submissions.arn}/index/OwnerIndex",
      "${aws_dynamodb_table.submissions.arn}/index/TenantStatusIndex",
      "${aws_dynamodb_table.submissions.arn}/index/TenantDocumentIndex"
    ]
  }

  statement {
    sid    = "TenantMembershipAccess"
    effect = "Allow"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:Query",
      "dynamodb:PutItem",
      "dynamodb:UpdateItem",
      "dynamodb:ConditionCheckItem"
    ]
    resources = [aws_dynamodb_table.tenant_memberships.arn]
  }

  statement {
    sid    = "TenantMembershipIndexQueries"
    effect = "Allow"
    actions = ["dynamodb:Query"]
    resources = [
      "${aws_dynamodb_table.tenant_memberships.arn}/index/TenantMembersIndex"
    ]
  }

  statement {
    sid    = "TenantRegistryCreation"
    effect = "Allow"
    actions = ["dynamodb:PutItem"]
    resources = [aws_dynamodb_table.tenants.arn]
  }

  statement {
    sid    = "ApplicationAuditAccess"
    effect = "Allow"
    actions = [
      "dynamodb:PutItem",
      "dynamodb:Query"
    ]
    resources = [aws_dynamodb_table.audit_events.arn]
  }

  statement {
    sid    = "TenantAuditIndexQuery"
    effect = "Allow"
    actions = ["dynamodb:Query"]
    resources = [
      "${aws_dynamodb_table.audit_events.arn}/index/TenantAuditIndex"
    ]
  }

  statement {
    sid    = "TenantInvitationItemAccess"
    effect = "Allow"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:PutItem",
      "dynamodb:UpdateItem"
    ]
    resources = [aws_dynamodb_table.invitations.arn]
  }

  statement {
    sid    = "TenantInvitationIndexQuery"
    effect = "Allow"
    actions = ["dynamodb:Query"]
    resources = [
      "${aws_dynamodb_table.invitations.arn}/index/TenantInvitationsIndex"
    ]
  }

  statement {
    sid    = "TransactionalWrites"
    effect = "Allow"
    actions = ["dynamodb:TransactWriteItems"]
    resources = [
      aws_dynamodb_table.submissions.arn,
      aws_dynamodb_table.tenant_memberships.arn,
      aws_dynamodb_table.tenants.arn,
      aws_dynamodb_table.audit_events.arn,
      aws_dynamodb_table.invitations.arn
    ]
  }

  statement {
    sid    = "ApplicationDocumentObjectAccess"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:PutObject"
    ]
    resources = [
      "${aws_s3_bucket.application.arn}/tenants/*"
    ]
  }

  statement {
    sid    = "ApplicationJWKSRead"
    effect = "Allow"
    actions = ["s3:GetObject"]
    resources = [
      "${aws_s3_bucket.identity_metadata.arn}/security/jwks.json"
    ]
  }

  statement {
    sid    = "ApplicationS3KMSAccess"
    effect = "Allow"
    actions = [
      "kms:GenerateDataKey",
      "kms:Decrypt"
    ]
    resources = [aws_kms_key.application.arn]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["s3.ap-south-1.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:EncryptionContext:aws:s3:arn"
      values   = [aws_s3_bucket.application.arn]
    }
  }

  statement {
    sid    = "ApplicationDynamoDBKMSAccess"
    effect = "Allow"
    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:DescribeKey"
    ]
    resources = [aws_kms_key.application.arn]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["dynamodb.ap-south-1.amazonaws.com"]
    }
  }

  statement {
    sid    = "ApplicationDynamoDBKMSGrant"
    effect = "Allow"
    actions = ["kms:CreateGrant"]
    resources = [aws_kms_key.application.arn]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["dynamodb.ap-south-1.amazonaws.com"]
    }

    condition {
      test     = "Bool"
      variable = "kms:GrantIsForAWSResource"
      values   = ["true"]
    }
  }
}

resource "aws_iam_policy" "boundary_ecs_task" {
  name        = "CloudSec-Boundary-cloudsec-ecs-application-task"
  description = "Permissions boundary for ECS application task role"
  policy      = data.aws_iam_policy_document.ecs_application_permissions.json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
  }
}

resource "aws_iam_role" "ecs_task" {
  name                 = "cloudsec-ecs-application-task-role"
  description          = "Application data-access role for ECS tasks"
  permissions_boundary = aws_iam_policy.boundary_ecs_task.arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })

  tags = {
    Name        = "cloudsec-ecs-application-task-role"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role_policy" "ecs_application_permissions" {
  name   = "cloudsec-ecs-application-permissions"
  role   = aws_iam_role.ecs_task.id
  policy = data.aws_iam_policy_document.ecs_application_permissions.json
}
""",
)

# ------------------------------------------------------------
# FINAL PRE-FLIGHT
# ------------------------------------------------------------

json.dumps(new_ec2_boundary, indent=2)

print("Preflight passed.")
print("Existing files to update:")
for relative in sorted(CHANGES):
    print(f"  UPDATE {relative}")

print("New files to create:")
for relative in sorted(CREATED):
    print(f"  CREATE {relative}")

print("EC2 boundary statements retained:", len(preserved))
print("EC2 boundary retained action families: SSM, SSMMessages and EC2Messages")

confirmation = input(
    "\nApply these LOCAL IAM source changes? Type APPLY to continue: "
).strip()

if confirmation != "APPLY":
    print("No files changed.")
    raise SystemExit(0)

for relative, content in CHANGES.items():
    (ROOT / relative).write_text(content)

BOUNDARY.write_text(json.dumps(new_ec2_boundary, indent=2) + "\n")

for relative, content in CREATED.items():
    path = ROOT / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content)
