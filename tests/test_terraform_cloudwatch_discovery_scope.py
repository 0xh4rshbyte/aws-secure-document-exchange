from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[1]
PLAN_POLICY_FILE = ROOT / "terraform/bootstrap/terraform-execution-policies.tf"
APPLY_POLICY_FILE = (
    ROOT / "terraform/bootstrap/terraform-execution-apply-managed-policies.tf"
)


def test_cloudwatch_log_group_discovery_is_region_restricted():
    source = PLAN_POLICY_FILE.read_text() + "\n" + APPLY_POLICY_FILE.read_text()
    marker = "sid       = " + chr(34) + "DiscoverCloudWatchLogGroups" + chr(34)
    positions = [m.start() for m in re.finditer(re.escape(marker), source)]

    assert len(positions) == 2, (
        f"Expected Plan and Apply statements, found {len(positions)}."
    )

    for position in positions:
        start = source.rfind("  statement {", 0, position)
        end_match = re.search(r"(?m)^  }", source[position:])
        assert start >= 0 and end_match, "Could not isolate statement."

        statement = source[start : position + end_match.end()]
        assert "effect    = " + chr(34) + "Allow" + chr(34) in statement
        assert (
            "actions   = [" + chr(34) + "logs:DescribeLogGroups" + chr(34) + "]"
            in statement
        )
        assert "resources = [" + chr(34) + "*" + chr(34) + "]" in statement
        assert "test     = " + chr(34) + "StringEquals" + chr(34) in statement
        assert "variable = " + chr(34) + "aws:RequestedRegion" + chr(34) in statement
        assert "values   = [var.aws_region]" in statement
        assert statement.count("condition {") == 1
