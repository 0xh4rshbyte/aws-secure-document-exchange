from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

ROLE_FILE = ROOT / "terraform/environments/dev/iam-governance/api-gateway.tf"


def test_api_gateway_cloudwatch_trust_uses_api_gateway_service_principal():
    source = ROLE_FILE.read_text()

    assert 'resource "aws_iam_role" "api_gateway_cloudwatch"' in source
    assert 'Service = "apigateway.amazonaws.com"' in source
    assert 'Action = "sts:AssumeRole"' in source
    assert "Condition = {" not in source
