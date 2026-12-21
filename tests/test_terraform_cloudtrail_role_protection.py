from pathlib import Path
import re


POLICY_FILE = (
    Path(__file__).resolve().parents[1]
    / "terraform/bootstrap/terraform-execution-policies.tf"
)


def _extract_block(source: str, declaration: str) -> str:
    match = re.search(re.escape(declaration) + r"\s*\{", source)
    assert match, f"Missing block: {declaration}"

    opening = source.find("{", match.start())
    depth = 0

    for index in range(opening, len(source)):
        if source[index] == "{":
            depth += 1
        elif source[index] == "}":
            depth -= 1
            if depth == 0:
                return source[match.start() : index + 1]

    raise AssertionError(f"Unbalanced block: {declaration}")


def test_apply_boundary_protects_cloudtrail_logging_role_trust_and_lifecycle():
    source = POLICY_FILE.read_text()
    boundary = _extract_block(
        source,
        'data "aws_iam_policy_document" "terraform_apply_boundary"',
    )
    sid = 'sid    = "DenyCloudTrailLoggingRoleTrustAndLifecycleChanges"'
    sid_position = boundary.find(sid)
    assert sid_position >= 0, "Missing CloudTrail protection statement"

    statement_start = boundary.rfind("  statement {", 0, sid_position)
    assert statement_start >= 0, "Missing enclosing Terraform statement"

    statement = _extract_block(
        boundary[statement_start:],
        "  statement",
    )

    assert re.search(r'(?m)^\s*effect\s*=\s*"Deny"\s*$', statement)

    actions_match = re.search(r"(?s)actions\s*=\s*\[(.*?)\]", statement)
    assert actions_match
    actions = set(re.findall(r'"([^"]+)"', actions_match.group(1)))
    assert actions == {
        "iam:UpdateAssumeRolePolicy",
        "iam:DeleteRole",
    }

    resources_match = re.search(r"(?s)resources\s*=\s*\[(.*?)\]", statement)
    assert resources_match
    resources = re.findall(r'"([^"]+)"', resources_match.group(1))
    assert resources == [
        "arn:${data.aws_partition.current.partition}:iam::"
        "${data.aws_caller_identity.current.account_id}:"
        "role/CloudTrailCloudWatchLogsRole"
    ]


def test_apply_boundary_prevents_cloudtrail_logging_shutdown_and_deletion():
    source = POLICY_FILE.read_text()
    boundary = _extract_block(
        source,
        'data "aws_iam_policy_document" "terraform_apply_boundary"',
    )
    sid = 'sid    = "DenyCloudTrailLoggingShutdownAndDeletion"'
    sid_position = boundary.find(sid)
    assert sid_position >= 0, "Missing CloudTrail shutdown/deletion protection"

    statement_start = boundary.rfind("  statement {", 0, sid_position)
    assert statement_start >= 0

    statement = _extract_block(
        boundary[statement_start:],
        "  statement",
    )

    assert re.search(r'(?m)^\s*effect\s*=\s*"Deny"\s*$', statement)

    actions_match = re.search(r"(?s)actions\s*=\s*\[(.*?)\]", statement)
    assert actions_match
    actions = set(re.findall(r'"([^"]+)"', actions_match.group(1)))
    assert actions == {
        "cloudtrail:StopLogging",
        "cloudtrail:DeleteTrail",
    }

    resources_match = re.search(r"(?s)resources\s*=\s*\[(.*?)\]", statement)
    assert resources_match
    resources = re.findall(r'"([^"]+)"', resources_match.group(1))
    assert resources == [
        "arn:${data.aws_partition.current.partition}:cloudtrail:"
        "${var.aws_region}:${data.aws_caller_identity.current.account_id}:"
        "trail/cloudsec-account-audit-trail"
    ]


def test_active_cloudtrail_resource_prevents_terraform_destruction():
    resource_file = (
        Path(__file__).resolve().parents[1]
        / "terraform/environments/dev/workloads/cloudtrail.tf"
    )
    source = resource_file.read_text()
    resource = _extract_block(
        source,
        'resource "aws_cloudtrail" "account"',
    )
    lifecycle = _extract_block(resource, "lifecycle")

    assert re.search(
        r"(?m)^\s*prevent_destroy\s*=\s*true\s*$",
        lifecycle,
    )
