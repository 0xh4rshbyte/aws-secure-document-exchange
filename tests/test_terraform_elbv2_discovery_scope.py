from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[1]
PLAN_POLICY_FILE = ROOT / "terraform/bootstrap/terraform-execution-policies.tf"
APPLY_POLICY_FILE = (
    ROOT / "terraform/bootstrap/terraform-execution-apply-managed-policies.tf"
)


def test_elbv2_discovery_permissions_are_region_restricted():
    source = PLAN_POLICY_FILE.read_text() + "\n" + APPLY_POLICY_FILE.read_text()
    marker = 'sid    = "ReadELBv2ProjectResources"'
    positions = [match.start() for match in re.finditer(re.escape(marker), source)]

    assert len(positions) == 2, (
        f"Expected plan and apply ELBv2 statements, found {len(positions)}."
    )

    expected_actions = [
        "elasticloadbalancing:DescribeLoadBalancers",
        "elasticloadbalancing:DescribeLoadBalancerAttributes",
        "elasticloadbalancing:DescribeListeners",
        "elasticloadbalancing:DescribeListenerAttributes",
        "elasticloadbalancing:DescribeTargetGroups",
        "elasticloadbalancing:DescribeTargetGroupAttributes",
        "elasticloadbalancing:DescribeTags",
    ]

    for position in positions:
        start = source.rfind("  statement {", 0, position)
        end_match = re.search(r"(?m)^  }", source[position:])

        assert start >= 0 and end_match, (
            "Could not isolate an ELBv2 discovery statement."
        )

        statement = source[start : position + end_match.end()]

        assert 'effect = "Allow"' in statement
        assert 'resources = ["*"]' in statement

        actions_match = re.search(
            r"actions\s*=\s*\[(.*?)\]",
            statement,
            re.DOTALL,
        )
        assert actions_match, "Missing ELBv2 discovery actions."

        actual_actions = re.findall(
            r'"(elasticloadbalancing:[A-Za-z0-9]+)"',
            actions_match.group(1),
        )
        assert actual_actions == expected_actions

        assert 'test     = "StringEquals"' in statement
        assert 'variable = "aws:RequestedRegion"' in statement
        assert "values   = [var.aws_region]" in statement
        assert statement.count("condition {") == 1
