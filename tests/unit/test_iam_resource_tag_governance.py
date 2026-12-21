from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]


def resource_block(source, resource_type, label):
    pattern = re.compile(
        r'(?m)^\s*resource\s+"'
        + re.escape(resource_type)
        + r'"\s+"'
        + re.escape(label)
        + r'"\s*\{'
    )
    match = pattern.search(source)
    assert match is not None, f"Missing {resource_type}.{label}"

    opening = source.find("{", match.start())
    depth = 0
    in_string = False
    escaped = False

    for index in range(opening, len(source)):
        char = source[index]

        if in_string:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
        elif char == '"':
            in_string = True
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[match.start() : index + 1]

    raise AssertionError("Unterminated resource block")


def assert_project_tags(block, expected_name):
    assert 'Project     = "AWS-Secure-Infrastructure"' in block
    assert 'Environment = "dev"' in block
    assert f'Name        = "{expected_name}"' in block


def test_github_deployment_roles_have_standard_tags():
    directory = ROOT / "terraform/environments/dev/iam-governance"

    roles = (
        (
            "github_backend_image_publish",
            "github-backend-image-publishing-iam.tf",
            "CloudSec-GitHubBackendImagePublishRole",
        ),
        (
            "github_frontend_deploy",
            "github-frontend-deployment-iam.tf",
            "CloudSec-GitHubFrontendDeployRole",
        ),
        (
            "github_lambda_signing",
            "github-lambda-signing-iam.tf",
            "CloudSec-GitHubLambdaSigningRole",
        ),
    )

    for label, filename, name in roles:
        source = (directory / filename).read_text()
        block = resource_block(source, "aws_iam_role", label)
        assert_project_tags(block, name)


def test_ecs_boundaries_have_standard_tags():
    source = (
        ROOT / "terraform/environments/dev/boundary-administration/ecs-iam.tf"
    ).read_text()

    policies = (
        (
            "boundary_ecs_execution",
            "CloudSec-Boundary-cloudsec-ecs-task-execution",
        ),
        (
            "boundary_ecs_task",
            "CloudSec-Boundary-cloudsec-ecs-application-task",
        ),
    )

    for label, name in policies:
        block = resource_block(source, "aws_iam_policy", label)
        assert_project_tags(block, name)
