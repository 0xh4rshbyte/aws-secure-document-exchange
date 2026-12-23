from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[1]
PLAN_POLICY_FILE = ROOT / "terraform/bootstrap/terraform-execution-policies.tf"
APPLY_POLICY_FILE = (
    ROOT / "terraform/bootstrap/terraform-execution-apply-managed-policies.tf"
)


def _get_statement(source: str, sid: str) -> str:
    marker = f'sid    = "{sid}"'
    assert source.count(marker) == 1, (
        f"Expected exactly one statement with SID {sid!r}."
    )

    position = source.index(marker)
    start = source.rfind("  statement {", 0, position)
    end_match = re.search(r"(?m)^  }", source[position:])

    assert start >= 0 and end_match, f"Could not isolate statement {sid!r}."

    return source[start : position + end_match.end()]


def test_ec2_discovery_permissions_are_region_restricted():
    source = PLAN_POLICY_FILE.read_text() + "\n" + APPLY_POLICY_FILE.read_text()

    expected_actions = {
        "ReadProjectEC2Infrastructure": [
            "ec2:DescribeFlowLogs",
            "ec2:DescribeInternetGateways",
            "ec2:DescribeLaunchTemplateVersions",
            "ec2:DescribeLaunchTemplates",
            "ec2:DescribeNetworkAcls",
            "ec2:DescribeNetworkInterfaces",
            "ec2:DescribeRouteTables",
            "ec2:DescribeSecurityGroupRules",
            "ec2:DescribeSecurityGroups",
            "ec2:DescribeSubnets",
            "ec2:DescribeTags",
            "ec2:DescribeVpcAttribute",
            "ec2:DescribeVpcEndpoints",
            "ec2:DescribePrefixLists",
            "ec2:DescribeVpcs",
        ],
        "ReadVpcEndpointsAndFlowLogs": [
            "ec2:DescribeFlowLogs",
            "ec2:DescribeVpcEndpoints",
        ],
    }

    for sid, actions in expected_actions.items():
        statement = _get_statement(source, sid)

        assert 'effect = "Allow"' in statement
        assert 'resources = ["*"]' in statement

        actions_match = re.search(
            r"actions\s*=\s*\[(.*?)\]",
            statement,
            re.DOTALL,
        )
        assert actions_match, f"Missing actions in {sid}."

        actual_actions = re.findall(
            r'"(ec2:[A-Za-z0-9]+)"',
            actions_match.group(1),
        )
        assert actual_actions == actions, (
            f"Unexpected action list in {sid}: {actual_actions!r}"
        )

        expected_condition = (
            "condition {",
            'test     = "StringEquals"',
            'variable = "aws:RequestedRegion"',
            "values   = [var.aws_region]",
        )
        for expected in expected_condition:
            assert expected in statement, (
                f"{sid} is missing regional restriction {expected!r}."
            )

        assert statement.count("condition {") == 1, (
            f"{sid} must have exactly one condition."
        )
