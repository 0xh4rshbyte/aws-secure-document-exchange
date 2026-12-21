from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[2]
TERRAFORM_ROOT = REPO_ROOT / "terraform" / "environments" / "dev"


def test_workloads_cloudfront_distribution_has_required_ownership_tags():
    source = (TERRAFORM_ROOT / "workloads" / "frontend-hosting.tf").read_text()

    assert 'Project     = "AWS-Secure-Infrastructure"' in source
    assert 'Environment = "dev"' in source
    assert 'Name        = "cloudsec-frontend-distribution"' in source


def test_github_frontend_boundary_restricts_cloudfront_invalidation_by_tags():
    source = (
        TERRAFORM_ROOT / "boundary-administration" / "github-frontend-deployment-iam.tf"
    ).read_text()

    assert 'Sid      = "FrontendCloudFrontInvalidation"' in source
    assert '"aws:ResourceTag/Project"     = "AWS-Secure-Infrastructure"' in source
    assert '"aws:ResourceTag/Environment" = "dev"' in source

    assert '"cloudfront:CreateInvalidation"' in source
    assert '"cloudfront:GetInvalidation"' in source


def test_frontend_boundary_does_not_gain_cloudfront_tag_mutation_permissions():
    source = (
        TERRAFORM_ROOT / "boundary-administration" / "github-frontend-deployment-iam.tf"
    ).read_text()

    assert '"cloudfront:TagResource"' not in source
    assert '"cloudfront:UntagResource"' not in source


def test_iam_governance_validates_required_boundary_policy_arns():
    source = (TERRAFORM_ROOT / "iam-governance" / "variables.tf").read_text()

    assert (
        source.count(
            "The boundary input must be a valid IAM customer-managed policy ARN."
        )
        == 16
    )

    assert '"^arn:[^:]+:iam::[0-9]{12}:policy/.+$"' in source


def test_boundary_scheduler_dlq_arns_are_constructed_deterministically():
    source = (TERRAFORM_ROOT / "boundary-administration" / "main.tf").read_text()

    queues = {
        "document_cleanup_scheduler_dlq_arn": (
            "cloudsec-document-cleanup-scheduler-dlq"
        ),
        "document_expiry_scheduler_dlq_arn": ("cloudsec-document-expiry-scheduler-dlq"),
        "document_finalization_scheduler_dlq_arn": (
            "cloudsec-document-finalization-scheduler-dlq"
        ),
        "document_version_hygiene_scheduler_dlq_arn": (
            "cloudsec-document-version-hygiene-scheduler-dlq"
        ),
        "jwks_scheduler_dlq_arn": "cloudsec-jwks-scheduler-failures",
    }

    for variable, queue_name in queues.items():
        matching_lines = [
            line.strip()
            for line in source.splitlines()
            if line.strip().startswith(f"{variable} ")
        ]
        assert len(matching_lines) == 1

        actual_variable, actual_expression = matching_lines[0].split("=", 1)
        assert actual_variable.strip() == variable

        expected_expression = (
            f'"arn:${{data.aws_partition.current.partition}}:'
            f"sqs:${{data.aws_region.current.region}}:"
            f'${{data.aws_caller_identity.current.account_id}}:{queue_name}"'
        )
        assert actual_expression.strip() == expected_expression


def test_boundary_does_not_consume_scheduler_dlq_variables():
    main = (TERRAFORM_ROOT / "boundary-administration" / "main.tf").read_text()
    variables = (
        TERRAFORM_ROOT / "boundary-administration" / "variables.tf"
    ).read_text()

    names = (
        "document_cleanup_scheduler_dlq_arn",
        "document_expiry_scheduler_dlq_arn",
        "document_finalization_scheduler_dlq_arn",
        "document_version_hygiene_scheduler_dlq_arn",
        "jwks_scheduler_dlq_arn",
    )

    for name in names:
        assert f"var.{name}" not in main
        assert f'variable "{name}"' not in variables


def test_scheduler_dlq_foundation_outputs_remain_available_to_workloads():
    foundation_outputs = (TERRAFORM_ROOT / "foundation" / "outputs.tf").read_text()
    workloads_variables = (TERRAFORM_ROOT / "workloads" / "variables.tf").read_text()

    names = (
        "document_cleanup_scheduler_dlq_arn",
        "document_expiry_scheduler_dlq_arn",
        "document_finalization_scheduler_dlq_arn",
        "document_version_hygiene_scheduler_dlq_arn",
        "jwks_scheduler_dlq_arn",
    )

    for name in names:
        assert f'output "{name}"' in foundation_outputs
        assert f'variable "{name}"' in workloads_variables


def test_iam_governance_retains_foundation_scheduler_dlq_inputs():
    source = (
        TERRAFORM_ROOT / "iam-governance" / "shared-iam-policy-documents.tf"
    ).read_text()

    names = (
        "document_cleanup_scheduler_dlq_arn",
        "document_expiry_scheduler_dlq_arn",
        "document_finalization_scheduler_dlq_arn",
        "document_version_hygiene_scheduler_dlq_arn",
        "jwks_scheduler_dlq_arn",
    )

    for name in names:
        assert f"var.foundation_{name}" in source


def test_api_gateway_boundary_uses_foundation_access_log_arn_unchanged():
    boundary_main = (TERRAFORM_ROOT / "boundary-administration" / "main.tf").read_text()
    boundary_variables = (
        TERRAFORM_ROOT / "boundary-administration" / "variables.tf"
    ).read_text()
    foundation_outputs = (TERRAFORM_ROOT / "foundation" / "outputs.tf").read_text()
    module_main = (
        REPO_ROOT / "terraform" / "modules" / "shared-iam-policy-documents" / "main.tf"
    ).read_text()
    template = (
        REPO_ROOT
        / "terraform"
        / "modules"
        / "shared-iam-policy-documents"
        / "templates"
        / "CloudSec-Boundary-cloudsec-api-gateway-cloudwatch.json.tftpl"
    ).read_text()

    assert 'output "api_gateway_access_log_group_arn"' in foundation_outputs
    assert 'variable "api_gateway_access_log_group_arn"' in boundary_variables
    assert (
        "api_gateway_access_log_group_arn"
        "                  = var.api_gateway_access_log_group_arn"
    ) in boundary_main

    assert (
        "access_log_group_arn    = var.inputs.api_gateway_access_log_group_arn"
    ) in module_main

    assert '"${access_log_group_arn}"' in template
    assert '"${access_log_group_arn}:log-stream:*"' in template
    assert '"${execution_log_group_arn}"' in template
    assert '"${execution_log_group_arn}:log-stream:*"' in template

    # Do not broaden the access-log group ARN itself with :*.
    assert '"${access_log_group_arn}:*"' not in template


def test_dynamodb_endpoint_policy_scopes_all_statements_to_ecs_task_role():
    source = (TERRAFORM_ROOT / "foundation" / "vpc-endpoints.tf").read_text()

    start = source.index('resource "aws_vpc_endpoint" "dynamodb"')
    end = source.index('resource "aws_vpc_endpoint" "ecr_api"', start)
    block = source[start:end]

    role_arn = (
        '"aws:PrincipalArn" = '
        '"arn:${data.aws_partition.current.partition}:iam::'
        "${data.aws_caller_identity.current.account_id}:"
        'role/cloudsec-ecs-application-task-role"'
    )

    assert block.count("Sid       = ") == 9
    assert block.count('Principal = "*"') == 9
    assert block.count(role_arn) == 9

    expected_sids = (
        "ECSSubmissionsTable",
        "ECSSubmissionsIndexes",
        "ECSTenantMembershipsTable",
        "ECSTenantMembershipsIndex",
        "ECSTenantsTable",
        "ECSAuditEventsTable",
        "ECSAuditEventsIndex",
        "ECSInvitationsTable",
        "ECSInvitationsIndex",
    )
    for sid in expected_sids:
        assert f'Sid       = "{sid}"' in block


def test_s3_endpoint_policy_preserves_task_role_and_starport_statements():
    source = (TERRAFORM_ROOT / "foundation" / "vpc-endpoints.tf").read_text()

    start = source.index('resource "aws_vpc_endpoint" "s3"')
    block = source[start:]

    role_arn = (
        '"aws:PrincipalArn" = '
        '"arn:${data.aws_partition.current.partition}:iam::'
        "${data.aws_caller_identity.current.account_id}:"
        'role/cloudsec-ecs-application-task-role"'
    )

    for sid in ("ECSApplicationDocuments", "ECSApplicationJWKS"):
        statement_start = block.index(f'Sid       = "{sid}"')
        next_statement = block.find("Sid       =", statement_start + 1)
        statement = block[
            statement_start : next_statement if next_statement != -1 else len(block)
        ]
        assert 'Principal = "*"' in statement
        assert role_arn in statement
        assert "ArnEquals" in statement

    starport_start = block.index('Sid       = "ECRImageLayerDownloads"')
    starport = block[starport_start:]
    assert 'Principal = "*"' in starport
    assert '"s3:GetObject"' in starport
    assert "prod-ap-south-1-starport-layer-bucket/*" in starport
    assert "aws:PrincipalArn" not in starport


def test_ecs_agent_policy_preserves_all_statements_and_foundation_inputs():
    source = (TERRAFORM_ROOT / "iam-governance" / "ecs-iam.tf").read_text()

    start = source.index('resource "aws_iam_role_policy" "ec2_ecs_agent"')
    end = source.index(
        'resource "aws_iam_role_policy" "ecs_application_permissions"',
        start,
    )
    block = source[start:end]

    expected_sids = (
        "ECSAgentEndpointDiscovery",
        "ECSClusterRegistrationAndReporting",
        "ECSContainerInstanceCommunication",
        "ECSTagResourceDuringRegistration",
        "ECSListTaskAndContainerInstanceTags",
        "EC2ECRAuthorizationToken",
        "EC2ECRImagePull",
    )

    assert block.count("Sid") == len(expected_sids)
    for sid in expected_sids:
        assert f'Sid    = "{sid}"' in block or f'Sid      = "{sid}"' in block

    assert "var.foundation_ecs_cluster_name" in block
    assert "var.foundation_ecr_repository_arn" in block
    assert "cloudsec-ecs-application-task-role" not in block


def test_frontend_boundary_uses_account_scoped_cloudfront_distribution_arn():
    source = (
        TERRAFORM_ROOT / "boundary-administration" / "github-frontend-deployment-iam.tf"
    ).read_text()

    expected = (
        '"arn:${data.aws_partition.current.partition}:cloudfront::'
        '${data.aws_caller_identity.current.account_id}:distribution/*"'
    )

    assert expected in source
    assert "var.foundation_frontend_distribution_arn" not in source
    assert '"aws:ResourceTag/Project"     = "AWS-Secure-Infrastructure"' in source
    assert '"aws:ResourceTag/Environment" = "dev"' in source
