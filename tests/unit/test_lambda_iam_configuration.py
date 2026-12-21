import json
import re
from pathlib import Path

import pytest


ROOT = Path(__file__).resolve().parents[2]
TERRAFORM = ROOT / "terraform" / "environments" / "dev"
IAM = TERRAFORM / "iam-governance"
BOUNDARIES = TERRAFORM / "boundary-administration"
TEMPLATES = ROOT / "terraform" / "modules" / "shared-iam-policy-documents" / "templates"


POLICIES = {
    "document_cleanup_lambda": {
        "file": "CloudSec-Boundary-cloudsec-document-cleanup-lambda-role.json.tftpl",
        "source": "document-cleanup.tf",
        "role": "document_cleanup_lambda",
        "boundary": "document_cleanup_lambda",
        "output": "document_cleanup_lambda_permissions_json",
        "statements": {
            "QueryPendingDocumentCleanupIndex": (
                "dynamodb:Query",
                "${pending_cleanup_index_arn}",
            ),
            "UpdateDocumentCleanupState": (
                "dynamodb:UpdateItem",
                "${submissions_table_arn}",
            ),
            "ListTenantObjectVersions": (
                "s3:ListBucketVersions",
                "${application_bucket_arn}",
            ),
            "DeleteTenantObjectVersions": (
                "s3:DeleteObjectVersion",
                "${application_tenant_objects_arn}",
            ),
            "LambdaLogging": (
                ("logs:CreateLogStream", "logs:PutLogEvents"),
                "${log_stream_arn}",
            ),
            "SendLambdaFailureRecordsToSQS": (
                "sqs:SendMessage",
                "${failure_queue_arn}",
            ),
        },
    },
    "document_cleanup_scheduler": {
        "file": "CloudSec-Boundary-cloudsec-document-cleanup-scheduler-role.json.tftpl",
        "source": "document-cleanup.tf",
        "role": "document_cleanup_scheduler",
        "boundary": "document_cleanup_scheduler",
        "output": "document_cleanup_scheduler_permissions_json",
        "statements": {
            "InvokeDocumentCleanupLambda": (
                "lambda:InvokeFunction",
                "${lambda_function_arn}",
            ),
            "SendSchedulerFailuresToSQS": (
                "sqs:SendMessage",
                "${failure_queue_arn}",
            ),
        },
    },
    "document_expiry_lambda": {
        "file": "CloudSec-Boundary-cloudsec-document-expiry-lambda-role.json.tftpl",
        "source": "document-expiry.tf",
        "role": "document_expiry_lambda",
        "boundary": "document_expiry_lambda",
        "output": "document_expiry_lambda_permissions_json",
        "statements": {
            "QueryPendingDocumentExpiryIndex": (
                "dynamodb:Query",
                "${pending_expiry_index_arn}",
            ),
            "ReconcileExpiredDocumentCounters": (
                "dynamodb:TransactWriteItems",
                "${submissions_table_arn}",
            ),
            "LambdaLogging": (
                ("logs:CreateLogStream", "logs:PutLogEvents"),
                "${log_stream_arn}",
            ),
            "SendLambdaFailureRecordsToSQS": (
                "sqs:SendMessage",
                "${failure_queue_arn}",
            ),
        },
    },
    "document_expiry_scheduler": {
        "file": "CloudSec-Boundary-cloudsec-document-expiry-scheduler-role.json.tftpl",
        "source": "document-expiry.tf",
        "role": "document_expiry_scheduler",
        "boundary": "document_expiry_scheduler",
        "output": "document_expiry_scheduler_permissions_json",
        "statements": {
            "InvokeDocumentExpiryLambda": (
                "lambda:InvokeFunction",
                "${lambda_function_arn}",
            ),
            "SendSchedulerFailuresToSQS": (
                "sqs:SendMessage",
                "${failure_queue_arn}",
            ),
        },
    },
    "document_finalization_lambda": {
        "file": "CloudSec-Boundary-cloudsec-document-finalization-lambda-role.json.tftpl",
        "source": "document-finalization.tf",
        "role": "document_finalization_lambda",
        "boundary": "document_finalization_lambda",
        "output": "document_finalization_lambda_permissions_json",
        "statements": {
            "QueryCompletedDocumentCleanupIndex": (
                "dynamodb:Query",
                "${pending_cleanup_index_arn}",
            ),
            "RequeueDocumentForCleanup": (
                "dynamodb:UpdateItem",
                "${submissions_table_arn}",
            ),
            "DeleteFinalizedDocumentRecord": (
                "dynamodb:DeleteItem",
                "${submissions_table_arn}",
            ),
            "InspectTenantObjectVersions": (
                "s3:ListBucketVersions",
                "${application_bucket_arn}",
            ),
            "LambdaLogging": (
                ("logs:CreateLogStream", "logs:PutLogEvents"),
                "${log_stream_arn}",
            ),
            "SendLambdaFailureRecordsToSQS": (
                "sqs:SendMessage",
                "${failure_queue_arn}",
            ),
        },
    },
    "document_finalization_scheduler": {
        "file": "CloudSec-Boundary-cloudsec-document-finalization-scheduler-role.json.tftpl",
        "source": "document-finalization.tf",
        "role": "document_finalization_scheduler",
        "boundary": "document_finalization_scheduler",
        "output": "document_finalization_scheduler_permissions_json",
        "statements": {
            "InvokeDocumentFinalizationLambda": (
                "lambda:InvokeFunction",
                "${lambda_function_arn}",
            ),
            "SendSchedulerFailuresToSQS": (
                "sqs:SendMessage",
                "${failure_queue_arn}",
            ),
        },
    },
    "document_version_hygiene_lambda": {
        "file": "CloudSec-Boundary-cloudsec-document-version-hygiene-lambda-role.json.tftpl",
        "source": "document-version-hygiene.tf",
        "role": "document_version_hygiene_lambda",
        "boundary": "document_version_hygiene_lambda",
        "output": "document_version_hygiene_lambda_permissions_json",
        "statements": {
            "QueryUploadedDocumentHygieneIndex": (
                "dynamodb:Query",
                "${pending_expiry_index_arn}",
            ),
            "RemoveCompletedHygieneIndexAttributes": (
                "dynamodb:UpdateItem",
                "${submissions_table_arn}",
            ),
            "ListTenantObjectVersions": (
                "s3:ListBucketVersions",
                "${application_bucket_arn}",
            ),
            "DeleteUnacceptedTenantObjectVersions": (
                "s3:DeleteObjectVersion",
                "${tenant_objects_arn}",
            ),
            "LambdaLogging": (
                ("logs:CreateLogStream", "logs:PutLogEvents"),
                "${log_stream_arn}",
            ),
            "SendLambdaFailureRecordsToSQS": (
                "sqs:SendMessage",
                "${failure_queue_arn}",
            ),
        },
    },
    "document_version_hygiene_scheduler": {
        "file": "CloudSec-Boundary-cloudsec-document-version-hygiene-scheduler-role.json.tftpl",
        "source": "document-version-hygiene.tf",
        "role": "document_version_hygiene_scheduler",
        "boundary": "document_version_hygiene_scheduler",
        "output": "document_version_hygiene_scheduler_permissions_json",
        "statements": {
            "InvokeDocumentVersionHygieneLambda": (
                "lambda:InvokeFunction",
                "${lambda_function_arn}",
            ),
            "SendSchedulerFailuresToSQS": (
                "sqs:SendMessage",
                "${failure_queue_arn}",
            ),
        },
    },
    "jwks_sync_lambda": {
        "file": "CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl",
        "source": "jwks-sync.tf",
        "role": "jwks_sync_lambda",
        "boundary": "jwks_sync_lambda",
        "output": "jwks_sync_lambda_permissions_json",
        "statements": {
            "JWKSObjectAccess": (
                ("s3:GetObject", "s3:PutObject"),
                "${identity_metadata_bucket_arn}/security/jwks.json",
            ),
            "JWKSObjectExistenceCheck": (
                "s3:ListBucket",
                "${identity_metadata_bucket_arn}",
            ),
            "LambdaLogging": (
                ("logs:CreateLogStream", "logs:PutLogEvents"),
                "${jwks_sync_log_group_arn}:*",
            ),
            "JWKSHeartbeatMetric": (
                "cloudwatch:PutMetricData",
                "*",
            ),
            "SendFailureRecordsToSQS": (
                "sqs:SendMessage",
                "${jwks_sync_failure_queue_arn}",
            ),
        },
    },
    "jwks_scheduler": {
        "file": "CloudSec-Boundary-cloudsec-jwks-scheduler-role.json.tftpl",
        "source": "jwks-sync.tf",
        "role": "jwks_scheduler",
        "boundary": "jwks_scheduler",
        "output": "jwks_scheduler_permissions_json",
        "statements": {
            "InvokeJWKSFunction": (
                "lambda:InvokeFunction",
                "${jwks_sync_lambda_arn}",
            ),
            "SendSchedulerFailuresToDLQ": (
                "sqs:SendMessage",
                "${jwks_scheduler_failure_queue_arn}",
            ),
        },
    },
}


def _load_policy(filename):
    path = TEMPLATES / filename
    assert path.is_file(), f"Missing canonical policy template: {path}"
    return json.loads(path.read_text())


def _actions(statement):
    value = statement["Action"]
    return set(value if isinstance(value, list) else [value])


@pytest.mark.parametrize("policy_name", tuple(POLICIES))
def test_lambda_and_scheduler_boundary_templates_have_exact_statements(policy_name):
    config = POLICIES[policy_name]
    policy = _load_policy(config["file"])
    statements = policy["Statement"]

    expected = config["statements"]

    assert len(statements) == len(expected)
    assert {item["Sid"] for item in statements} == set(expected)

    for statement in statements:
        expected_actions, expected_resource = expected[statement["Sid"]]
        if isinstance(expected_actions, str):
            expected_actions = (expected_actions,)

        assert _actions(statement) == set(expected_actions)
        assert statement["Resource"] == expected_resource


@pytest.mark.parametrize("policy_name", tuple(POLICIES))
def test_lambda_and_scheduler_policies_use_dynamic_resource_placeholders(policy_name):
    config = POLICIES[policy_name]
    path = TEMPLATES / config["file"]
    source = path.read_text()

    assert "117088935455" not in source
    assert "ap-south-1" not in source

    if policy_name != "jwks_sync_lambda":
        assert "${" in source

    policy = _load_policy(config["file"])
    for statement in policy["Statement"]:
        if statement["Sid"] != "JWKSHeartbeatMetric":
            assert statement["Resource"] != "*"


@pytest.mark.parametrize("policy_name", tuple(POLICIES))
def test_lambda_and_scheduler_inline_policies_use_shared_boundary_documents(
    policy_name,
):
    config = POLICIES[policy_name]
    source = (IAM / config["source"]).read_text()
    boundary_source = (BOUNDARIES / "iam-permissions-boundaries.tf").read_text()

    assert f'resource "aws_iam_role_policy" "{config["role"]}"' in source
    assert f"policy = module.shared_iam_policy_documents.{config['output']}" in source
    assert (
        f"policy      = module.shared_iam_policy_documents.{config['output']}"
        in boundary_source
    )


@pytest.mark.parametrize(
    ("filename", "role", "service", "boundary_variable"),
    [
        (
            "document-cleanup.tf",
            "document_cleanup_lambda",
            "lambda.amazonaws.com",
            "boundary_document_cleanup_lambda_arn",
        ),
        (
            "document-cleanup.tf",
            "document_cleanup_scheduler",
            "scheduler.amazonaws.com",
            "boundary_document_cleanup_scheduler_arn",
        ),
        (
            "document-expiry.tf",
            "document_expiry_lambda",
            "lambda.amazonaws.com",
            "boundary_document_expiry_lambda_arn",
        ),
        (
            "document-expiry.tf",
            "document_expiry_scheduler",
            "scheduler.amazonaws.com",
            "boundary_document_expiry_scheduler_arn",
        ),
        (
            "document-finalization.tf",
            "document_finalization_lambda",
            "lambda.amazonaws.com",
            "boundary_document_finalization_lambda_arn",
        ),
        (
            "document-finalization.tf",
            "document_finalization_scheduler",
            "scheduler.amazonaws.com",
            "boundary_document_finalization_scheduler_arn",
        ),
        (
            "document-version-hygiene.tf",
            "document_version_hygiene_lambda",
            "lambda.amazonaws.com",
            "boundary_document_version_hygiene_lambda_arn",
        ),
        (
            "document-version-hygiene.tf",
            "document_version_hygiene_scheduler",
            "scheduler.amazonaws.com",
            "boundary_document_version_hygiene_scheduler_arn",
        ),
        (
            "jwks-sync.tf",
            "jwks_sync_lambda",
            "lambda.amazonaws.com",
            "boundary_jwks_sync_lambda_arn",
        ),
        (
            "jwks-sync.tf",
            "jwks_scheduler",
            "scheduler.amazonaws.com",
            "boundary_jwks_scheduler_arn",
        ),
    ],
)
def test_lambda_and_scheduler_roles_have_service_trust_and_dedicated_boundaries(
    filename, role, service, boundary_variable
):
    source = (IAM / filename).read_text()

    assert f'resource "aws_iam_role" "{role}"' in source
    assert f"permissions_boundary = var.{boundary_variable}" in source
    assert f'Service = "{service}"' in source
    assert 'Action = "sts:AssumeRole"' in source

    if service == "scheduler.amazonaws.com":
        assert '"aws:SourceAccount"' in source
        assert '"aws:SourceArn"' in source


def test_jwks_lambda_policy_restricts_heartbeat_metric_namespace():
    policy = _load_policy(POLICIES["jwks_sync_lambda"]["file"])
    statement = next(
        item for item in policy["Statement"] if item["Sid"] == "JWKSHeartbeatMetric"
    )

    assert statement["Action"] == "cloudwatch:PutMetricData"
    assert statement["Resource"] == "*"
    assert (
        statement["Condition"]["StringEquals"]["cloudwatch:namespace"]
        == "CloudSec/JWKS"
    )

    for item in policy["Statement"]:
        if item["Sid"] != "JWKSHeartbeatMetric":
            assert item["Resource"] != "*"


def test_jwks_lambda_policy_scopes_object_and_bucket_access():
    policy = _load_policy(POLICIES["jwks_sync_lambda"]["file"])
    statements = {item["Sid"]: item for item in policy["Statement"]}

    assert statements["JWKSObjectAccess"]["Resource"] == (
        "${identity_metadata_bucket_arn}/security/jwks.json"
    )
    assert statements["JWKSObjectExistenceCheck"]["Resource"] == (
        "${identity_metadata_bucket_arn}"
    )
    assert (
        statements["JWKSObjectExistenceCheck"]["Condition"]["StringEquals"]["s3:prefix"]
        == "security/jwks.json"
    )


def test_jwks_scheduler_policy_uses_only_lambda_and_dlq_permissions():
    policy = _load_policy(POLICIES["jwks_scheduler"]["file"])
    statements = {item["Sid"]: item for item in policy["Statement"]}

    assert set(statements) == {
        "InvokeJWKSFunction",
        "SendSchedulerFailuresToDLQ",
    }
    assert statements["InvokeJWKSFunction"]["Resource"] == "${jwks_sync_lambda_arn}"
    assert statements["SendSchedulerFailuresToDLQ"]["Resource"] == (
        "${jwks_scheduler_failure_queue_arn}"
    )


def test_cloudtrail_role_trust_is_restricted_to_its_trail_and_account():
    data_sources = (IAM / "data-sources.tf").read_text()
    role_source = (IAM / "cloudtrail.tf").read_text()

    assert 'data "aws_iam_policy_document" "cloudtrail_assume_role"' in data_sources
    assert 'identifiers = ["cloudtrail.amazonaws.com"]' in data_sources
    assert 'actions = ["sts:AssumeRole"]' in data_sources
    assert 'variable = "aws:SourceAccount"' in data_sources
    assert 'variable = "aws:SourceArn"' in data_sources
    assert "trail/cloudsec-account-audit-trail" in data_sources
    assert (
        "permissions_boundary = var.boundary_cloudtrail_cloudwatch_arn" in role_source
    )
    assert (
        "assume_role_policy   = data.aws_iam_policy_document.cloudtrail_assume_role.json"
        in role_source
    )


def test_cloudtrail_inline_policy_and_boundary_share_dynamic_log_permissions():
    policy = _load_policy("CloudSec-Boundary-CloudTrailCloudWatchLogsRole.json.tftpl")
    statements = policy["Statement"]

    assert len(statements) == 2
    assert {item["Sid"] for item in statements} == {
        "AllowCreateCloudTrailLogStreams",
        "AllowPublishCloudTrailEvents",
    }
    assert {item["Action"] for item in statements} == {
        "logs:CreateLogStream",
        "logs:PutLogEvents",
    }
    assert all(
        item["Resource"] == "${cloudtrail_log_stream_arn}" for item in statements
    )

    inline = (IAM / "cloudtrail-cloudwatch.tf").read_text()
    boundary = (BOUNDARIES / "iam-permissions-boundaries.tf").read_text()

    assert (
        "policy = module.shared_iam_policy_documents.cloudtrail_cloudwatch_permissions_json"
        in inline
    )
    assert (
        "policy      = module.shared_iam_policy_documents.cloudtrail_cloudwatch_permissions_json"
        in boundary
    )
    shared_module = (IAM / "shared-iam-policy-documents.tf").read_text()
    module_source = (
        ROOT / "terraform" / "modules" / "shared-iam-policy-documents" / "main.tf"
    ).read_text()

    assert re.search(
        r"cloudtrail_log_group_arn\s*=\s*var\.foundation_cloudtrail_log_group_arn",
        shared_module,
    )
    assert (
        'cloudtrail_log_stream_arn = "${var.inputs.cloudtrail_log_group_arn}:log-stream:${var.inputs.account_id}_CloudTrail_*"'
        in module_source
    )
