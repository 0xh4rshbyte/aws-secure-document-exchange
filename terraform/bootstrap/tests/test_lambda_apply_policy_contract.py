from pathlib import Path
import re
import unittest


BOOTSTRAP = Path(__file__).resolve().parents[1]
POLICY_FILE = BOOTSTRAP / "terraform-execution-apply-managed-policies.tf"


class LambdaApplyPolicyContract(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = POLICY_FILE.read_text(encoding="utf-8")
        matches = re.findall(
            r'(?ms)^data "aws_iam_policy_document" '
            r'"terraform_apply_managed_ecs" \{.*?^\}',
            cls.source,
        )
        if len(matches) != 1:
            raise AssertionError(
                f"Expected exactly one ECS policy document; found {len(matches)}"
            )
        cls.document = matches[0]

        statements = re.findall(
            r"(?ms)^  statement \{.*?^  \}",
            cls.document,
        )
        cls.lambda_statements = [
            statement
            for statement in statements
            if re.search(
                r'(?m)^\s*sid\s*=\s*"UpdateCloudSecWorkloadLambdaCode"',
                statement,
            )
        ]

    def test_lambda_code_update_is_embedded_in_ecs_policy(self):
        self.assertEqual(len(self.lambda_statements), 1)
        actions = re.search(
            r"(?m)^\s*actions\s*=\s*\[(.*?)\]",
            self.lambda_statements[0],
            re.S,
        )
        self.assertIsNotNone(actions)
        self.assertEqual(
            re.findall(r'"([^"]+)"', actions.group(1)),
            [
                "lambda:GetFunction",
                "lambda:GetFunctionCodeSigningConfig",
                "lambda:ListVersionsByFunction",
                "lambda:UpdateFunctionCode",
            ],
        )

    def test_exactly_five_named_functions_are_scoped(self):
        self.assertEqual(len(self.lambda_statements), 1)
        resources = re.search(
            r"(?m)^\s*resources\s*=\s*\[(.*?)\]",
            self.lambda_statements[0],
            re.S,
        )
        self.assertIsNotNone(resources)

        actual = re.findall(r'"([^"]+)"', resources.group(1))
        expected_names = {
            "cloudsec-document-cleanup",
            "cloudsec-document-expiry",
            "cloudsec-document-finalization",
            "cloudsec-document-version-hygiene",
            "cloudsec-jwks-sync",
        }
        self.assertEqual(len(actual), 5)
        self.assertEqual(
            {item.rsplit(":", 1)[-1].removeprefix("function:") for item in actual},
            expected_names,
        )
        self.assertTrue(all(":lambda:" in item for item in actual))
        self.assertTrue(all("${var.aws_region}" in item for item in actual))
        self.assertTrue(
            all(
                "${data.aws_caller_identity.current.account_id}" in item
                for item in actual
            )
        )
        self.assertNotIn('"*"', resources.group(1))

    def test_code_signing_config_read_is_exactly_scoped(self):
        statements = re.findall(
            r"(?ms)^  statement \{.*?^  \}",
            self.document,
        )
        matches = [
            statement
            for statement in statements
            if re.search(
                r'(?m)^\s*sid\s*=\s*"ReadWorkloadLambdaCodeSigningConfig"',
                statement,
            )
        ]

        self.assertEqual(len(matches), 1)
        statement = matches[0]

        actions = re.search(
            r"(?m)^\s*actions\s*=\s*\[(.*?)\]",
            statement,
            re.S,
        )
        self.assertIsNotNone(actions)
        self.assertEqual(
            re.findall(r'"([^"]+)"', actions.group(1)),
            ["lambda:GetCodeSigningConfig"],
        )

        resources = re.search(
            r"(?m)^\s*resources\s*=\s*\[(.*?)\]",
            statement,
            re.S,
        )
        self.assertIsNotNone(resources)

        actual = re.findall(r'"([^"]+)"', resources.group(1))
        self.assertEqual(len(actual), 1)
        self.assertEqual(
            actual[0],
            "arn:${data.aws_partition.current.partition}:lambda:${var.aws_region}:${data.aws_caller_identity.current.account_id}:code-signing-config:csc-04e8011d01e3390ea",
        )
        self.assertNotIn('"*"', resources.group(1))

    def test_signed_artifact_read_is_scoped_to_version_reads(self):
        statements = re.findall(
            r"(?ms)^  statement \{.*?^  \}",
            self.document,
        )
        matches = [
            statement
            for statement in statements
            if re.search(
                r'(?m)^\s*sid\s*=\s*"ReadSignedLambdaReleaseArtifactsForApply"',
                statement,
            )
        ]

        self.assertEqual(len(matches), 1)
        statement = matches[0]

        actions = re.search(
            r"(?m)^\s*actions\s*=\s*\[(.*?)\]",
            statement,
            re.S,
        )
        self.assertIsNotNone(actions)
        self.assertEqual(
            re.findall(r'"([^"]+)"', actions.group(1)),
            ["s3:GetObjectVersion"],
        )

        self.assertIn(
            "cloudsec-lambda-signing-${data.aws_caller_identity.current.account_id}-*/signed/*",
            statement,
        )
        self.assertIn('variable = "s3:ResourceAccount"', statement)
        self.assertIn(
            "values   = [data.aws_caller_identity.current.account_id]",
            statement,
        )

    def test_frontend_response_headers_policy_read_and_update_are_scoped(self):
        statements = re.findall(
            r"(?ms)^  statement \{.*?^  \}",
            self.document,
        )
        matches = [
            statement
            for statement in statements
            if re.search(
                r'(?m)^\s*sid\s*=\s*"UpdateFrontendResponseHeadersPolicy"',
                statement,
            )
        ]

        self.assertEqual(len(matches), 1)
        statement = matches[0]

        actions = re.search(
            r"(?m)^\s*actions\s*=\s*\[(.*?)\]",
            statement,
            re.S,
        )
        self.assertIsNotNone(actions)
        self.assertEqual(
            re.findall(r'"([^"]+)"', actions.group(1)),
            [
                "cloudfront:GetResponseHeadersPolicy",
                "cloudfront:UpdateResponseHeadersPolicy",
            ],
        )

        resources = re.search(
            r"(?m)^\s*resources\s*=\s*\[(.*?)\]",
            statement,
            re.S,
        )
        self.assertIsNotNone(resources)
        self.assertEqual(
            re.findall(r'"([^"]+)"', resources.group(1)),
            [
                "arn:${data.aws_partition.current.partition}:cloudfront::"
                "${data.aws_caller_identity.current.account_id}:"
                "response-headers-policy/bff1d444-e2cf-48f5-8dbf-48b9b0b014a4"
            ],
        )

    def test_standalone_lambda_policy_and_attachment_are_absent(self):
        self.assertNotRegex(
            self.source,
            r'data "aws_iam_policy_document" "terraform_apply_managed_lambda"',
        )
        self.assertNotRegex(
            self.source,
            r'resource "aws_iam_policy" "terraform_apply_managed_lambda"',
        )
        self.assertNotRegex(
            self.source,
            r'resource "aws_iam_role_policy_attachment" '
            r'"terraform_apply_managed_lambda"',
        )


if __name__ == "__main__":
    unittest.main()
