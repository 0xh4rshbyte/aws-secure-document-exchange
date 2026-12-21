from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[1]
POLICY_FILE = ROOT / "terraform/bootstrap/terraform-execution-policies.tf"


def test_cloudtrail_discovery_permissions_are_region_restricted():
    policy_files = {
        "Plan": ROOT / "terraform/bootstrap/terraform-execution-policies.tf",
        "Apply": ROOT
        / "terraform/bootstrap/terraform-execution-apply-managed-policies.tf",
    }

    expected_actions = [
        "cloudtrail:DescribeTrails",
        "cloudtrail:ListTrails",
    ]

    for role, policy_file in policy_files.items():
        source = policy_file.read_text()
        marker = "sid       = " + chr(34) + "DiscoverCloudTrailTrails" + chr(34)
        positions = [m.start() for m in re.finditer(re.escape(marker), source)]

        assert len(positions) == 1, (
            f"{role}: expected exactly one discovery statement, found {len(positions)}."
        )

        position = positions[0]
        start = source.rfind("  statement {", 0, position)
        end_match = re.search(r"(?m)^  }", source[position:])
        assert start >= 0 and end_match, f"{role}: could not isolate statement."

        statement = source[start : position + end_match.end()]
        assert "effect    = " + chr(34) + "Allow" + chr(34) in statement
        assert "resources = [" + chr(34) + "*" + chr(34) + "]" in statement

        actions_match = re.search(
            r"actions\s*=\s*\[(.*?)\]",
            statement,
            re.DOTALL,
        )
        assert actions_match, f"{role}: missing CloudTrail actions."

        actual_actions = re.findall(
            r"cloudtrail:[A-Za-z]+",
            actions_match.group(1),
        )
        assert actual_actions == expected_actions, (
            f"{role}: unexpected CloudTrail discovery actions: {actual_actions}"
        )

        assert "test     = " + chr(34) + "StringEquals" + chr(34) in statement
        assert "variable = " + chr(34) + "aws:RequestedRegion" + chr(34) in statement
        assert "values   = [var.aws_region]" in statement
        assert statement.count("condition {") == 1
