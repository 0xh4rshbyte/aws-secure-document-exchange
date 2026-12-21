from pathlib import Path

import pytest


ROOTS = (Path("terraform/environments/dev/foundation"),)


def find_block(root: Path, marker: str) -> str:
    matches = []

    for path in sorted(root.glob("*.tf")):
        lines = path.read_text().splitlines()

        for start, line in enumerate(lines):
            if marker not in line:
                continue

            depth = 0
            opened = False
            result = []

            for current in lines[start:]:
                result.append(current)
                depth += current.count("{") - current.count("}")
                opened |= "{" in current

                if opened and depth == 0:
                    matches.append((path, "\\n".join(result)))
                    break
            else:
                raise AssertionError(f"Unclosed block in {path}: {marker}")

    assert matches, f"Missing Terraform block: {marker}"
    assert len(matches) == 1, (
        f"Expected one block for {marker}, found {[str(path) for path, _ in matches]}"
    )
    return matches[0][1]


@pytest.mark.parametrize("root", ROOTS)
def test_vpc_flow_logs_bucket_uses_dedicated_kms_key(root):
    encryption = find_block(
        root,
        'resource "aws_s3_bucket_server_side_encryption_configuration" "vpc_flow_logs"',
    )

    assert 'sse_algorithm     = "aws:kms"' in encryption
    assert "aws_kms_key.vpc_flow_logs.arn" in encryption
    assert "AES256" not in encryption


@pytest.mark.parametrize("root", ROOTS)
def test_vpc_flow_logs_kms_key_has_rotation_and_dedicated_policy(root):
    key = find_block(root, 'resource "aws_kms_key" "vpc_flow_logs"')
    alias = find_block(root, 'resource "aws_kms_alias" "vpc_flow_logs"')

    assert "enable_key_rotation     = true" in key
    assert "deletion_window_in_days = 7" in key
    assert "data.aws_iam_policy_document.vpc_flow_logs_kms.json" in key
    assert '"alias/cloudsec-vpc-flow-logs"' in alias
    assert "aws_kms_key.vpc_flow_logs.key_id" in alias


@pytest.mark.parametrize("root", ROOTS)
def test_vpc_flow_logs_key_policy_is_restricted(root):
    policy = find_block(
        root,
        'data "aws_iam_policy_document" "vpc_flow_logs_kms"',
    )

    assert '"delivery.logs.amazonaws.com"' in policy

    for action in (
        "kms:Encrypt",
        "kms:Decrypt",
        "kms:ReEncrypt*",
        "kms:GenerateDataKey*",
        "kms:DescribeKey",
    ):
        assert f'"{action}"' in policy

    assert 'variable = "aws:SourceAccount"' in policy
    assert 'variable = "aws:SourceArn"' in policy
    assert "data.aws_caller_identity.current.account_id" in policy
    assert "data.aws_region.current.region" in policy


@pytest.mark.parametrize("root", ROOTS)
def test_vpc_flow_logs_bucket_no_longer_skips_kms_encryption_check(root):
    bucket = find_block(root, 'resource "aws_s3_bucket" "vpc_flow_logs"')
    assert "CKV_AWS_145" not in bucket


@pytest.mark.parametrize("root", ROOTS)
def test_other_s3_buckets_remain_sse_s3(root):
    for name in ("identity_metadata", "lambda_signing_artifacts"):
        encryption = find_block(
            root,
            f'resource "aws_s3_bucket_server_side_encryption_configuration" "{name}"',
        )
        assert 'sse_algorithm = "AES256"' in encryption
