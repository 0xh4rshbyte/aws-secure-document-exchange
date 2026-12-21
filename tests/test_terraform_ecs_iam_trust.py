from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
IAM_FILE = ROOT / "terraform/environments/dev/iam-governance/ecs-iam.tf"


def test_both_ecs_roles_restrict_service_assumption():
    source = IAM_FILE.read_text()

    expected_conditions = (
        "ArnLike = {",
        '"aws:SourceArn" = "arn:${data.aws_partition.current.partition}:ecs:'
        '${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"',
        "StringEquals = {",
        '"aws:SourceAccount" = data.aws_caller_identity.current.account_id',
    )

    # Each role must have its own complete confused-deputy protection.
    role_blocks = (
        source.split('resource "aws_iam_role" "ecs_task" {', 1)[1].split(
            'resource "aws_iam_role" "ecs_task_execution" {', 1
        )[0],
        source.split('resource "aws_iam_role" "ecs_task_execution" {', 1)[1].split(
            'resource "aws_iam_role_policy" "ec2_ecs_agent" {', 1
        )[0],
    )

    for role_block in role_blocks:
        assert 'Service = "ecs-tasks.amazonaws.com"' in role_block
        assert 'Action = "sts:AssumeRole"' in role_block
        for condition in expected_conditions:
            assert condition in role_block
