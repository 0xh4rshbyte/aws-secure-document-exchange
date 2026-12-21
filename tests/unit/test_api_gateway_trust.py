from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

ROLE_FILE = ROOT / "terraform/environments/dev/iam-governance/api-gateway.tf"


def test_api_gateway_cloudwatch_trust_is_account_and_api_scoped():
    source = ROLE_FILE.read_text()

    assert 'resource "aws_iam_role" "api_gateway_cloudwatch"' in source
    assert 'Service = "apigateway.amazonaws.com"' in source
    assert 'Action = "sts:AssumeRole"' in source

    assert '"aws:SourceAccount" = data.aws_caller_identity.current.account_id' in source

    assert (
        '"aws:SourceArn" = '
        '"arn:${data.aws_partition.current.partition}:execute-api:'
        "${data.aws_region.current.region}:"
        '${data.aws_caller_identity.current.account_id}:*/*"'
    ) in source

    assert "AllowAccountApiGatewayCloudWatchLogging" in source
