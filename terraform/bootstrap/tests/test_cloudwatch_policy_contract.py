from pathlib import Path
import re
import unittest


POLICY_FILE = (
    Path(__file__).resolve().parents[1]
    / "terraform-execution-apply-managed-policies.tf"
)


class CloudWatchDeliveryPolicyContract(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = POLICY_FILE.read_text(encoding="utf-8")
        cls.sid = "DeleteTaggedFrontendCloudWatchDeliverySource"
        matches = list(
            re.finditer(
                r"(?ms)^  statement \{\n(?:(?!^  \}).)*?^  \}",
                cls.source,
            )
        )
        target_blocks = [
            match.group(0)
            for match in matches
            if re.search(rf'(?m)^\s*sid\s*=\s*"{cls.sid}"\s*$', match.group(0))
        ]
        if len(target_blocks) != 1:
            raise AssertionError(
                f"Expected exactly one {cls.sid} statement; found {len(target_blocks)}"
            )
        cls.statement = target_blocks[0]

    def test_delete_action_is_exact(self):
        actions = re.search(r"(?m)^\s*actions\s*=\s*\[(.*?)\]", self.statement, re.S)
        self.assertIsNotNone(actions, "Missing actions attribute")
        self.assertEqual(
            re.findall(r'"([^"]+)"', actions.group(1)),
            ["logs:DeleteDeliverySource"],
        )

    def test_resource_is_exact_delivery_source_arn(self):
        resources = re.search(
            r"(?m)^\s*resources\s*=\s*\[(.*?)\]", self.statement, re.S
        )
        self.assertIsNotNone(resources, "Missing resources attribute")
        self.assertEqual(
            re.findall(r'"([^"]+)"', resources.group(1)),
            [
                "arn:${data.aws_partition.current.partition}:logs:us-east-1:"
                "${data.aws_caller_identity.current.account_id}:"
                "delivery-source:cloudsec-frontend-access-logs"
            ],
        )
        self.assertNotIn("delivery-destination:", resources.group(1))

    def test_resource_tag_conditions_are_retained(self):
        for tag, value in (
            ("Project", "AWS-Secure-Infrastructure"),
            ("Environment", "dev"),
            ("ManagedBy", "Terraform"),
        ):
            with self.subTest(tag=tag):
                self.assertRegex(
                    self.statement,
                    rf'(?s)variable\s*=\s*"aws:ResourceTag/{tag}".*?values\s*=\s*\["{re.escape(value)}"\]',
                )

    def test_statement_effect_is_allow(self):
        self.assertRegex(self.statement, r'(?m)^\s*effect\s*=\s*"Allow"\s*$')


if __name__ == "__main__":
    unittest.main()
