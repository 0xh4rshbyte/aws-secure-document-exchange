from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[1]
APPLY_POLICY_FILE = (
    ROOT / "terraform/bootstrap/terraform-execution-apply-managed-policies.tf"
)


def test_s3_flow_logs_delivery_permissions_are_apply_only():
    source = APPLY_POLICY_FILE.read_text()

    data_marker = (
        'data "aws_iam_policy_document" "terraform_apply_managed_flow_logs_delivery"'
    )
    policy_marker = (
        'resource "aws_iam_policy" "terraform_apply_managed_flow_logs_delivery"'
    )
    attachment_marker = 'resource "aws_iam_role_policy_attachment" "terraform_apply_managed_flow_logs_delivery"'

    assert source.count(data_marker) == 1
    assert source.count(policy_marker) == 1
    assert source.count(attachment_marker) == 1
    assert "terraform_plan_flow_logs_delivery" not in source

    start = source.index(data_marker)
    end = source.index("\n}", start) + 2
    policy = source[start:end]

    assert 'sid    = "ManageS3FlowLogsDelivery"' in policy
    assert 'effect = "Allow"' in policy
    assert 'resources = ["*"]' in policy

    actions_match = re.search(
        r"actions\s*=\s*\[(.*?)\]",
        policy,
        re.DOTALL,
    )
    assert actions_match, "Missing delivery actions."

    actions = re.findall(r"logs:[A-Za-z]+", actions_match.group(1))
    assert actions == [
        "logs:CreateLogDelivery",
        "logs:DeleteLogDelivery",
    ]

    policy_start = source.index(policy_marker)
    policy_end = source.index("\n}", policy_start) + 2
    managed_policy = source[policy_start:policy_end]

    assert (
        "policy      = data.aws_iam_policy_document."
        "terraform_apply_managed_flow_logs_delivery.json"
    ) in managed_policy

    attachment_start = source.index(attachment_marker)
    attachment_end = source.index("\n}", attachment_start) + 2
    attachment = source[attachment_start:attachment_end]

    assert "role       = aws_iam_role.terraform_apply.name" in attachment
    assert (
        "policy_arn = aws_iam_policy.terraform_apply_managed_flow_logs_delivery.arn"
    ) in attachment
