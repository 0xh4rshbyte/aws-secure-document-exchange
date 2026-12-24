from pathlib import Path
import re

import hcl2


ROOT = Path(__file__).resolve().parents[2]
TERRAFORM = ROOT / "terraform" / "environments" / "dev"

IAM = TERRAFORM / "iam-governance"
BOUNDARY = TERRAFORM / "boundary-administration"
FOUNDATION = TERRAFORM / "foundation"
OIDC = TERRAFORM / "oidc-administration"

EXPECTED_ECR_ACTIONS = {
    "ecr:BatchCheckLayerAvailability",
    "ecr:InitiateLayerUpload",
    "ecr:UploadLayerPart",
    "ecr:CompleteLayerUpload",
    "ecr:PutImage",
    "ecr:DescribeImages",
    "ecr:BatchGetImage",
}


def _load_hcl(path):
    with path.open(encoding="utf-8") as stream:
        return hcl2.load(stream)


def _one(value):
    assert isinstance(value, list) and len(value) == 1, (
        f"Expected one HCL value, received: {value!r}"
    )
    return value[0]


def _load_resource(directory, filename, resource_type, resource_name):
    path = directory / filename
    config = _load_hcl(path)

    matches = [
        block[resource_type][resource_name]
        for block in config.get("resource", [])
        if resource_name in block.get(resource_type, {})
    ]

    assert len(matches) == 1, (
        f"Expected exactly one {resource_type}.{resource_name} "
        f"in {path}; found {len(matches)}"
    )
    return matches[0]


def _load_data(directory, filename, data_type, data_name):
    path = directory / filename
    config = _load_hcl(path)

    matches = [
        block[data_type][data_name]
        for block in config.get("data", [])
        if data_name in block.get(data_type, {})
    ]

    assert len(matches) == 1, (
        f"Expected exactly one data.{data_type}.{data_name} "
        f"in {path}; found {len(matches)}"
    )
    return matches[0]


def _load_output(directory, filename, output_name):
    config = _load_hcl(directory / filename)
    matches = [
        block[output_name] for block in config.get("output", []) if output_name in block
    ]

    assert len(matches) == 1, (
        f"Expected exactly one output.{output_name}; found {len(matches)}"
    )
    return matches[0]


def _read(directory, filename):
    return (directory / filename).read_text(encoding="utf-8")


def _extract_braced_block(source, marker):
    start = source.find(marker)
    assert start >= 0, f"Missing block marker: {marker}"

    opening = source.find("{", start)
    assert opening >= 0, f"Missing opening brace for: {marker}"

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
                return source[start : index + 1]

    raise AssertionError(f"Unterminated block: {marker}")


def test_backend_image_publishing_role_is_feature_gated_and_bounded():
    role = _load_resource(
        IAM,
        "github-backend-image-publishing-iam.tf",
        "aws_iam_role",
        "github_backend_image_publish",
    )

    assert _one(role["count"]) == ("${var.enable_backend_image_publishing ? 1 : 0}")
    assert _one(role["name"]) == "CloudSec-GitHubBackendImagePublishRole"
    assert _one(role["permissions_boundary"]) == (
        "${var.github_backend_image_publish_boundary_arn}"
    )


def test_backend_image_publishing_role_trusts_only_approved_github_environment():
    source = _read(IAM, "github-backend-image-publishing-iam.tf")
    role_block = _extract_braced_block(
        source,
        'resource "aws_iam_role" "github_backend_image_publish"',
    )

    assert "Federated = var.github_actions_oidc_provider_arn" in role_block
    assert 'Action = "sts:AssumeRoleWithWebIdentity"' in role_block
    assert '"token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"' in (
        role_block
    )
    assert (
        '"token.actions.githubusercontent.com:sub" = '
        "local.github_backend_image_oidc_subject"
    ) in role_block


def test_backend_image_publishing_subject_is_exact_environment_subject():
    source = _read(IAM, "locals.tf")
    normalized = re.sub(r"\s+", " ", source)

    assert (
        "github_backend_image_oidc_subject = ( "
        '"repo:0xh4rshbyte@181367948/aws-secure-document-exchange'
        '@1465807272:environment:backend-image-publish" )'
    ) in normalized


def test_backend_image_publishing_inline_policy_is_feature_gated_and_shared():
    policy = _load_resource(
        IAM,
        "github-backend-image-publishing-iam.tf",
        "aws_iam_role_policy",
        "github_backend_image_publish",
    )

    assert _one(policy["count"]) == ("${var.enable_backend_image_publishing ? 1 : 0}")
    assert _one(policy["role"]) == (
        "${aws_iam_role.github_backend_image_publish[0].id}"
    )
    assert _one(policy["policy"]) == (
        "${jsonencode(module.shared_iam_policy_documents."
        "github_backend_image_permissions)}"
    )


def test_backend_image_publishing_boundary_is_feature_gated_and_shared():
    boundary = _load_resource(
        BOUNDARY,
        "github-backend-image-publishing-iam.tf",
        "aws_iam_policy",
        "github_backend_image_publish_boundary",
    )

    assert _one(boundary["count"]) == ("${var.enable_backend_image_publishing ? 1 : 0}")
    assert _one(boundary["name"]) == ("CloudSec-GitHubBackendImagePublishBoundary")
    assert _one(boundary["policy"]) == (
        "${jsonencode(module.shared_iam_policy_documents."
        "github_backend_image_permissions)}"
    )


def test_shared_backend_image_policy_has_exact_least_privilege_permissions():
    source = _read(
        ROOT / "terraform" / "modules" / "shared-iam-policy-documents",
        "main.tf",
    )
    policy = _extract_braced_block(
        source,
        "github_backend_image_permissions =",
    )

    assert 'Sid      = "ECRAuthentication"' in policy
    assert 'Action   = ["ecr:GetAuthorizationToken"]' in policy
    assert 'Resource = "*"' in policy

    assert 'Sid    = "PublishApplicationImages"' in policy
    assert "Resource = var.inputs.ecr_repository_arn" in policy

    for action in EXPECTED_ECR_ACTIONS:
        assert f'"{action}"' in policy

    assert policy.count('"ecr:') == len(EXPECTED_ECR_ACTIONS) + 1

    for forbidden in (
        "ecs:UpdateService",
        "iam:PassRole",
        "sts:AssumeRole",
        "terraform:Apply",
    ):
        assert forbidden not in policy


def test_iam_governance_passes_foundation_ecr_arn_to_shared_policy_module():
    source = _read(IAM, "shared-iam-policy-documents.tf")
    module_block = _extract_braced_block(
        source,
        'module "shared_iam_policy_documents"',
    )

    assert re.search(
        r"\becr_repository_arn\s*=\s*var\.foundation_ecr_repository_arn\b",
        module_block,
    )


def test_foundation_exports_the_owned_ecr_repository_arn():
    repository = _load_resource(
        FOUNDATION,
        "ecr.tf",
        "aws_ecr_repository",
        "document_api",
    )

    assert _one(repository["name"]) == "cloudsec-document-api"
    assert _one(repository["image_tag_mutability"]) == "IMMUTABLE"

    scanning = _one(repository["image_scanning_configuration"])
    assert _one(scanning["scan_on_push"]) is True

    output = _load_output(FOUNDATION, "outputs.tf", "ecr_repository_arn")
    assert _one(output["value"]) == ("${aws_ecr_repository.document_api.arn}")


def test_oidc_administration_reads_bootstrap_owned_github_provider():
    provider = _load_data(
        OIDC,
        "github-frontend-deployment-iam.tf",
        "aws_iam_openid_connect_provider",
        "github_actions",
    )

    assert _one(provider["url"]) == ("https://token.actions.githubusercontent.com")
    assert _one(provider["count"]) == (
        "${var.enable_frontend_hosting || "
        "var.enable_lambda_signing || "
        "var.enable_backend_image_publishing ? 1 : 0}"
    )

    output = _load_output(
        OIDC,
        "outputs.tf",
        "github_actions_oidc_provider_arn",
    )
    assert _one(output["value"]) == (
        "${try(data.aws_iam_openid_connect_provider.github_actions[0].arn,None)}"
    )


def test_iam_governance_requires_valid_oidc_provider_when_github_roles_enabled():
    source = _read(IAM, "variables.tf")
    block = _extract_braced_block(
        source,
        'variable "github_actions_oidc_provider_arn"',
    )

    assert "var.enable_backend_image_publishing" in block
    assert "var.enable_frontend_hosting" in block
    assert "var.enable_lambda_signing" in block
    assert "token\\\\.actions\\\\.githubusercontent\\\\.com" in block


def test_backend_image_publishing_boundary_arn_is_required_when_enabled():
    source = _read(IAM, "variables.tf")
    block = _extract_braced_block(
        source,
        'variable "github_backend_image_publish_boundary_arn"',
    )

    assert "var.enable_backend_image_publishing" in block
    assert "var.github_backend_image_publish_boundary_arn != null" in block
    assert "arn:[^:]+:iam::[0-9]{12}:policy/.+" in block


def test_backend_image_publishing_role_output_is_null_when_disabled():
    output = _load_output(
        IAM,
        "outputs.tf",
        "github_backend_image_publish_role_arn",
    )

    assert _one(output["value"]) == (
        "${var.enable_backend_image_publishing ? "
        "aws_iam_role.github_backend_image_publish[0].arn : None}"
    )
    assert (
        "${aws_iam_role_policy.github_backend_image_publish}" in output["depends_on"][0]
    )
