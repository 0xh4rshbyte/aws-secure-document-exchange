from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[1]
POLICY_FILE = ROOT / "terraform/bootstrap/terraform-execution-policies.tf"


def test_both_boundaries_deny_creation_of_additional_oidc_providers():
    source = POLICY_FILE.read_text()

    for boundary in ("terraform_plan_boundary", "terraform_apply_boundary"):
        marker = (
            "data "
            + chr(34)
            + "aws_iam_policy_document"
            + chr(34)
            + " "
            + chr(34)
            + boundary
            + chr(34)
        )
        assert source.count(marker) == 1

        start = source.index(marker)
        next_block = source.find(
            "data " + chr(34) + "aws_iam_policy_document" + chr(34),
            start + len(marker),
        )
        block = source[start : next_block if next_block >= 0 else len(source)]

        sid = "DenyCreationOfAdditionalOIDCProviders"
        assert block.count(sid) == 1

        statement_start = block.index(sid)
        statement_start = block.rfind("  statement {", 0, statement_start)
        statement_end = re.search(r"(?m)^  }", block[statement_start:])
        assert statement_start >= 0 and statement_end

        statement = block[statement_start : statement_start + statement_end.end()]

        assert re.search(r'(?m)^\s*effect\s*=\s*"Deny"\s*$', statement)
        assert re.search(
            r'(?m)^\s*actions\s*=\s*\[\s*"iam:CreateOpenIDConnectProvider"\s*\]\s*$',
            statement,
        )
        assert "oidc-provider/*" in statement
        assert "data.aws_caller_identity.current.account_id" in statement
        assert "data.aws_partition.current.partition" in statement

        legacy_sid = "DenyBootstrapIdentityAndStateAdministration"
        assert block.count(legacy_sid) == 1
        legacy_position = block.index(legacy_sid)
        legacy_start = block.rfind("  statement {", 0, legacy_position)
        legacy_end = re.search(r"(?m)^  }", block[legacy_start:])
        assert legacy_start >= 0 and legacy_end

        legacy_statement = block[legacy_start : legacy_start + legacy_end.end()]
        assert "iam:CreateOpenIDConnectProvider" not in legacy_statement
