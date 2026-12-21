import boto3
import pytest
from boto3.dynamodb.types import TypeSerializer
from botocore.exceptions import ClientError
from botocore.stub import Stubber

from app.core.config import Settings
from app.repositories.submission import (
    DynamoDBSubmissionRepository,
    SubmissionActorAuthorizationError,
    SubmissionAlreadyExistsError,
)

_serializer = TypeSerializer()


def serialize_map(values):
    return {name: _serializer.serialize(value) for name, value in values.items()}


@pytest.fixture
def dynamodb_stubber(monkeypatch):
    session = boto3.Session(
        aws_access_key_id="testing",
        aws_secret_access_key="testing",
        region_name="ap-south-1",
    )

    dynamodb = session.resource("dynamodb")
    transaction_client = session.client("dynamodb")

    stubber = Stubber(transaction_client)
    stubber.activate()

    monkeypatch.setattr(
        "app.repositories.submission.boto3.resource",
        lambda *service_name, **kwargs: dynamodb,
    )
    monkeypatch.setattr(
        "app.repositories.submission.boto3.client",
        lambda *service_name, **kwargs: transaction_client,
    )

    yield stubber

    stubber.deactivate()


@pytest.fixture
def settings():
    return Settings(
        _env_file=None,
        aws_region="ap-south-1",
        submissions_table_name="cloudsec-submissions-dev",
        memberships_table_name="cloudsec-tenant-memberships-dev",
    )


@pytest.fixture
def submission():
    return {
        "PK": "TENANT#tenant-a",
        "SK": "SUBMISSION#submission-123",
        "GSI1PK": "TENANT#tenant-a#USER#user-123",
        "GSI1SK": (
            "CREATED#2026-11-12T10:00:00Z#TENANT#tenant-a#SUBMISSION#submission-123"
        ),
        "GSI2PK": "TENANT#tenant-a#STATUS#DRAFT",
        "GSI2SK": "CREATED#2026-11-12T10:00:00Z#SUBMISSION#submission-123",
        "entity_type": "SUBMISSION",
        "tenant_id": "tenant-a",
        "submission_id": "submission-123",
        "owner_id": "user-123",
        "title": "Vendor Onboarding",
        "description": None,
        "status": "DRAFT",
        "created_at": "2026-11-12T10:00:00Z",
        "updated_at": "2026-11-12T10:00:00Z",
        "version": 1,
    }


def expected_transaction(submission, audit_event=None):
    items = [
        {
            "Put": {
                "TableName": "cloudsec-submissions-dev",
                "Item": submission,
                "ConditionExpression": (
                    "attribute_not_exists(PK) AND attribute_not_exists(SK)"
                ),
            }
        },
        {
            "ConditionCheck": {
                "TableName": "cloudsec-tenant-memberships-dev",
                "Key": {
                    "PK": "USER#user-123",
                    "SK": "TENANT#tenant-a",
                },
                "ConditionExpression": (
                    "#role = :actor_role "
                    "AND #status = :active "
                    "AND user_id = :actor_id "
                    "AND tenant_id = :tenant_id"
                ),
                "ExpressionAttributeNames": {
                    "#role": "role",
                    "#status": "status",
                },
                "ExpressionAttributeValues": {
                    ":actor_role": "SUBMITTER",
                    ":active": "ACTIVE",
                    ":actor_id": "user-123",
                    ":tenant_id": "tenant-a",
                },
            }
        },
    ]

    if audit_event is not None:
        items.append(
            {
                "Put": {
                    "TableName": "cloudsec-audit-events-dev",
                    "Item": audit_event,
                    "ConditionExpression": (
                        "attribute_not_exists(PK) AND attribute_not_exists(SK)"
                    ),
                }
            }
        )

    for transaction_item in items:
        _, details = next(iter(transaction_item.items()))

        for field in ("Key", "Item", "ExpressionAttributeValues"):
            if field in details:
                details[field] = serialize_map(details[field])

    return {"TransactItems": items}


def make_transaction_error(reasons):
    return ClientError(
        {
            "Error": {
                "Code": "TransactionCanceledException",
                "Message": "Transaction cancelled",
            },
            "CancellationReasons": reasons,
        },
        "TransactWriteItems",
    )


def test_create_submission_checks_membership_atomically(
    dynamodb_stubber,
    settings,
    submission,
):
    repository = DynamoDBSubmissionRepository(settings)

    dynamodb_stubber.add_response(
        "transact_write_items",
        {},
        expected_transaction(submission),
    )

    repository.create_submission(submission, "user-123")

    dynamodb_stubber.assert_no_pending_responses()


def test_create_submission_rejects_duplicate(
    dynamodb_stubber,
    settings,
    submission,
):
    repository = DynamoDBSubmissionRepository(settings)

    dynamodb_stubber.add_client_error(
        "transact_write_items",
        service_error_code="TransactionCanceledException",
        service_message="Transaction cancelled",
        modeled_fields={
            "CancellationReasons": [
                {"Code": "ConditionalCheckFailed"},
                {"Code": "None"},
            ]
        },
        expected_params=expected_transaction(submission),
    )

    with pytest.raises(SubmissionAlreadyExistsError):
        repository.create_submission(submission, "user-123")

    dynamodb_stubber.assert_no_pending_responses()


def test_create_submission_rejects_inactive_or_changed_membership(
    dynamodb_stubber,
    settings,
    submission,
):
    repository = DynamoDBSubmissionRepository(settings)

    dynamodb_stubber.add_client_error(
        "transact_write_items",
        service_error_code="TransactionCanceledException",
        service_message="Transaction cancelled",
        modeled_fields={
            "CancellationReasons": [
                {"Code": "None"},
                {"Code": "ConditionalCheckFailed"},
            ]
        },
        expected_params=expected_transaction(submission),
    )

    with pytest.raises(SubmissionActorAuthorizationError):
        repository.create_submission(submission, "user-123")

    dynamodb_stubber.assert_no_pending_responses()


def test_create_submission_rejects_actor_owner_mismatch(
    settings,
    submission,
):
    repository = DynamoDBSubmissionRepository(settings)

    with pytest.raises(ValueError):
        repository.create_submission(submission, "another-user")


def test_create_submission_includes_conditional_audit_put(
    dynamodb_stubber,
    settings,
    submission,
):
    repository = DynamoDBSubmissionRepository(settings)
    audit_event = {
        "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
        "SK": "EVENT#2026-11-12T10:01:00Z#event-created",
        "entity_type": "AUDIT_EVENT",
        "event_type": "SUBMISSION_CREATED",
        "tenant_id": "tenant-a",
        "submission_id": "submission-123",
        "event_id": "event-created",
        "actor_id": "user-123",
        "actor_role": "SUBMITTER",
        "timestamp": "2026-11-12T10:01:00Z",
        "request_id": "request-123",
    }

    dynamodb_stubber.add_response(
        "transact_write_items",
        {},
        expected_transaction(submission, audit_event),
    )

    repository.create_submission(
        submission,
        "user-123",
        audit_event=audit_event,
    )

    dynamodb_stubber.assert_no_pending_responses()


def test_create_submission_propagates_audit_write_failure(
    dynamodb_stubber,
    settings,
    submission,
):
    repository = DynamoDBSubmissionRepository(settings)
    audit_event = {
        "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
        "SK": "EVENT#2026-11-12T10:01:00Z#event-created",
        "entity_type": "AUDIT_EVENT",
        "event_type": "SUBMISSION_CREATED",
        "tenant_id": "tenant-a",
        "submission_id": "submission-123",
        "event_id": "event-created",
        "actor_id": "user-123",
        "actor_role": "SUBMITTER",
        "timestamp": "2026-11-12T10:01:00Z",
        "request_id": "request-123",
    }

    dynamodb_stubber.add_client_error(
        "transact_write_items",
        service_error_code="TransactionCanceledException",
        service_message="Transaction cancelled",
        modeled_fields={
            "CancellationReasons": [
                {"Code": "None"},
                {"Code": "None"},
                {"Code": "ConditionalCheckFailed"},
            ]
        },
        expected_params=expected_transaction(submission, audit_event),
    )

    with pytest.raises(ClientError) as exc_info:
        repository.create_submission(
            submission,
            "user-123",
            audit_event=audit_event,
        )

    assert exc_info.value.response["Error"]["Code"] == ("TransactionCanceledException")
    dynamodb_stubber.assert_no_pending_responses()
