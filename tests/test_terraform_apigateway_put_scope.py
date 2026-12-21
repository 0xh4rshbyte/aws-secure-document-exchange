from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[1]
APPLY_POLICY_FILE = (
    ROOT / "terraform/bootstrap/terraform-execution-apply-managed-policies.tf"
)


def test_api_gateway_put_wildcard_is_region_restricted():
    source = APPLY_POLICY_FILE.read_text()
    sid = 'sid       = "RegionRestrictedAPIGatewayPUT"'

    assert source.count(sid) == 1, (
        "Expected exactly one regional API Gateway PUT exception."
    )

    sid_position = source.index(sid)
    statement_start = source.rfind("  statement {", 0, sid_position)
    statement_end_match = re.search(
        r"(?m)^  }",
        source[sid_position:],
    )

    assert statement_start >= 0 and statement_end_match, (
        "Could not isolate the API Gateway PUT statement."
    )

    statement_end = sid_position + statement_end_match.end()
    statement = source[statement_start:statement_end]

    expected_properties = (
        'sid       = "RegionRestrictedAPIGatewayPUT"',
        'effect    = "Allow"',
        'actions   = ["apigateway:PUT"]',
        'resources = ["*"]',
        'test     = "StringEquals"',
        'variable = "aws:RequestedRegion"',
        "values   = [var.aws_region]",
    )

    for expected in expected_properties:
        assert expected in statement, (
            f"API Gateway PUT exception changed: missing {expected!r}"
        )

    assert statement.count("condition {") == 1, (
        "The wildcard PUT exception must have exactly one condition."
    )
