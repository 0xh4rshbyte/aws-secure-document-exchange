from types import SimpleNamespace
from unittest.mock import MagicMock

import pytest
from boto3.dynamodb.types import TypeSerializer
from botocore.exceptions import ClientError

from app.repositories.document import (
    DocumentAlreadyExistsError,
    DocumentNotFoundError,
    DocumentStateConflictError,
    DynamoDBDocumentRepository,
)

_serializer = TypeSerializer()


def av(values):
    """Serialize native values into DynamoDB AttributeValue format."""
    return {key: _serializer.serialize(value) for key, value in values.items()}


@pytest.fixture
def repository(monkeypatch):
    table = MagicMock()
    table.name = "cloudsec-submissions-dev"

    dynamodb = SimpleNamespace(Table=MagicMock(return_value=table))

    monkeypatch.setattr(
        "app.repositories.document.boto3.resource",
        MagicMock(return_value=dynamodb),
    )
    monkeypatch.setattr(
        "app.repositories.document.boto3.client",
        lambda *args, **kwargs: table.meta.client,
    )

    settings = SimpleNamespace(
        aws_region="ap-south-1",
        submissions_table_name="cloudsec-submissions-dev",
        audit_events_table_name="cloudsec-test-audit-events",
        dynamodb_endpoint_url=None,
    )

    return DynamoDBDocumentRepository(settings), table


@pytest.fixture
def sample_document():
    return {
        "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
        "SK": "DOCUMENT#document-456",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": "EVENT#2026-11-17T12:00:00Z#event-123",
        "entity_type": "DOCUMENT",
        "tenant_id": "tenant-a",
        "submission_id": "submission-123",
        "document_id": "document-456",
        "owner_id": "user-123",
        "original_filename": "invoice.pdf",
        "content_type": "application/pdf",
        "size_bytes": 1024,
        "object_key": ("tenants/tenant-a/submissions/submission-123/document-456"),
        "status": "PENDING_UPLOAD",
        "expires_at": "2026-11-14T12:30:00Z",
        "GSI3PK": "PENDING_UPLOAD#02",
        "GSI3SK": "2026-11-14T12:30:00Z#document-456",
        "upload_url_expires_at": "2026-11-14T12:05:00Z",
        "upload_hygiene_after": "2026-11-15T12:05:00Z",
    }


def make_client_error(
    code,
    operation,
    cancellation_reasons=None,
):
    response = {
        "Error": {
            "Code": code,
            "Message": "Test error",
        }
    }

    if cancellation_reasons is not None:
        response["CancellationReasons"] = cancellation_reasons

    return ClientError(response, operation)


def test_create_document_uses_atomic_transaction(
    repository,
    sample_document,
):
    repo, table = repository

    repo.create_document(sample_document)

    client = table.meta.client
    client.transact_write_items.assert_called_once()

    transactions = client.transact_write_items.call_args.kwargs["TransactItems"]

    assert len(transactions) == 2

    update = transactions[0]["Update"]

    assert update["TableName"] == table.name
    assert update["Key"] == av(
        {
            "PK": "TENANT#tenant-a",
            "SK": "SUBMISSION#submission-123",
        }
    )
    assert update["UpdateExpression"] == (
        "ADD pending_document_count :one, "
        "pending_document_bytes :size, "
        "total_document_count :one, "
        "total_document_bytes :size"
    )
    assert "#status = :draft" in update["ConditionExpression"]
    assert "owner_id = :owner" in update["ConditionExpression"]
    assert "total_document_count < :max_documents" in update["ConditionExpression"]
    assert "total_document_bytes <= :max_bytes_before" in update["ConditionExpression"]
    assert update["ExpressionAttributeValues"] == av(
        {
            ":one": 1,
            ":size": 1024,
            ":draft": "DRAFT",
            ":owner": "user-123",
            ":max_documents": 10,
            ":max_bytes_before": 50 * 1024 * 1024 - 1024,
        }
    )

    put = transactions[1]["Put"]

    assert put["TableName"] == table.name
    assert put["Item"] == av(sample_document)
    assert "attribute_not_exists(PK)" in put["ConditionExpression"]

    table.put_item.assert_not_called()


def test_create_document_duplicate(
    repository,
    sample_document,
):
    repo, table = repository

    table.meta.client.transact_write_items.side_effect = make_client_error(
        "TransactionCanceledException",
        "TransactWriteItems",
        [
            {"Code": "None"},
            {"Code": "ConditionalCheckFailed"},
        ],
    )

    with pytest.raises(DocumentAlreadyExistsError):
        repo.create_document(sample_document)


def test_create_document_rejects_submission_state_conflict(
    repository,
    sample_document,
):
    repo, table = repository

    table.meta.client.transact_write_items.side_effect = make_client_error(
        "TransactionCanceledException",
        "TransactWriteItems",
        [
            {"Code": "ConditionalCheckFailed"},
            {"Code": "None"},
        ],
    )

    with pytest.raises(DocumentStateConflictError):
        repo.create_document(sample_document)


def test_create_document_propagates_unclassified_error(
    repository,
    sample_document,
):
    repo, table = repository

    table.meta.client.transact_write_items.side_effect = make_client_error(
        "TransactionCanceledException",
        "TransactWriteItems",
        [
            {"Code": "None"},
            {"Code": "None"},
        ],
    )

    with pytest.raises(ClientError):
        repo.create_document(sample_document)


@pytest.mark.parametrize(
    "cancellation_reasons",
    [
        None,
        [],
        [{"Code": "None"}],
        [None, None],
        [{"Code": "ConditionalCheckFailed"}, None],
        {"Code": "ConditionalCheckFailed"},
    ],
)
def test_create_document_propagates_malformed_cancellation_reasons(
    repository,
    sample_document,
    cancellation_reasons,
):
    repo, table = repository

    error = make_client_error(
        "TransactionCanceledException",
        "TransactWriteItems",
        cancellation_reasons,
    )
    table.meta.client.transact_write_items.side_effect = error

    with pytest.raises(ClientError) as exc_info:
        repo.create_document(sample_document)

    assert exc_info.value is error
    table.get_item.assert_not_called()


def test_get_document_uses_consistent_read(
    repository,
    sample_document,
):
    repo, table = repository

    table.get_item.return_value = {
        "Item": sample_document,
    }

    result = repo.get_document(
        "tenant-a",
        "submission-123",
        "document-456",
    )

    assert result == sample_document

    table.get_item.assert_called_once_with(
        Key={
            "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
            "SK": "DOCUMENT#document-456",
        },
        ConsistentRead=True,
    )


def test_get_document_not_found(repository):
    repo, table = repository
    table.get_item.return_value = {}

    result = repo.get_document(
        "tenant-a",
        "submission-123",
        "missing-document",
    )

    assert result is None


def test_mark_document_uploaded_uses_atomic_transaction(
    repository,
):
    repo, table = repository

    repo.mark_document_uploaded(
        tenant_id="tenant-a",
        submission_id="submission-123",
        document_id="document-456",
        uploaded_at="2026-11-12T12:00:00Z",
        version_id="s3-version-123",
        owner_id="user-123",
        pending_gsi3_pk="PENDING_UPLOAD#02",
        pending_gsi3_sk="2026-11-14T12:30:00Z#document-456",
        uploaded_gsi3_pk="UPLOADED#02",
        uploaded_gsi3_sk="2026-11-15T12:05:00Z#document-456",
        upload_url_expires_at="2026-11-14T12:05:00Z",
        upload_hygiene_after="2026-11-15T12:05:00Z",
        size_bytes=1024,
    )

    client = table.meta.client
    client.transact_write_items.assert_called_once()

    transactions = client.transact_write_items.call_args.kwargs["TransactItems"]

    assert len(transactions) == 2

    submission_update = transactions[0]["Update"]

    assert submission_update["Key"] == av(
        {
            "PK": "TENANT#tenant-a",
            "SK": "SUBMISSION#submission-123",
        }
    )

    assert "pending_document_count - :one" in (submission_update["UpdateExpression"])

    assert "uploaded_document_count + :one" in (submission_update["UpdateExpression"])

    assert (
        "pending_document_count > :zero" in (submission_update["ConditionExpression"])
    )
    assert (
        "pending_document_bytes >= :size" in (submission_update["ConditionExpression"])
    )
    assert "pending_document_bytes - :size" in (submission_update["UpdateExpression"])

    document_update = transactions[1]["Update"]

    assert document_update["Key"] == av(
        {
            "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
            "SK": "DOCUMENT#document-456",
        }
    )

    assert document_update["ExpressionAttributeValues"] == av(
        {
            ":uploaded": "UPLOADED",
            ":pending": "PENDING_UPLOAD",
            ":uploaded_at": "2026-11-12T12:00:00Z",
            ":version_id": "s3-version-123",
            ":owner": "user-123",
            ":tenant": "tenant-a",
            ":submission": "submission-123",
            ":document": "document-456",
            ":size": 1024,
            ":pending_gsi3_pk": "PENDING_UPLOAD#02",
            ":pending_gsi3_sk": "2026-11-14T12:30:00Z#document-456",
            ":uploaded_gsi3_pk": "UPLOADED#02",
            ":uploaded_gsi3_sk": "2026-11-15T12:05:00Z#document-456",
            ":upload_url_expires_at": "2026-11-14T12:05:00Z",
            ":upload_hygiene_after": "2026-11-15T12:05:00Z",
        }
    )

    assert "owner_id = :owner" in (document_update["ConditionExpression"])

    assert ":pending" in document_update["ConditionExpression"]
    assert "attribute_exists(expires_at)" in (document_update["ConditionExpression"])
    assert "expires_at > :uploaded_at" in (document_update["ConditionExpression"])
    assert "GSI3PK = :uploaded_gsi3_pk" in (document_update["UpdateExpression"])
    assert "GSI3SK = :uploaded_gsi3_sk" in (document_update["UpdateExpression"])
    assert "GSI3PK = :pending_gsi3_pk" in (document_update["ConditionExpression"])
    assert "GSI3SK = :pending_gsi3_sk" in (document_update["ConditionExpression"])
    assert (
        "upload_url_expires_at = :upload_url_expires_at"
        in (document_update["ConditionExpression"])
    )
    assert (
        "upload_hygiene_after = :upload_hygiene_after"
        in (document_update["ConditionExpression"])
    )
    assert document_update["ExpressionAttributeValues"][":pending"] == {
        "S": "PENDING_UPLOAD"
    }


@pytest.mark.parametrize(
    "version_id",
    [
        None,
        "",
        "null",
        " null",
        "null ",
        " version-123 ",
        "version-123 ",
    ],
)
def test_mark_document_uploaded_rejects_invalid_version_id(
    repository,
    version_id,
):
    repo, table = repository

    with pytest.raises(ValueError):
        repo.mark_document_uploaded(
            tenant_id="tenant-a",
            submission_id="submission-123",
            document_id="document-456",
            uploaded_at="2026-11-12T12:00:00Z",
            version_id=version_id,
            owner_id="user-123",
            pending_gsi3_pk="PENDING_UPLOAD#02",
            pending_gsi3_sk="2026-11-14T12:30:00Z#document-456",
            uploaded_gsi3_pk="UPLOADED#02",
            uploaded_gsi3_sk="2026-11-15T12:05:00Z#document-456",
            upload_url_expires_at="2026-11-14T12:05:00Z",
            upload_hygiene_after="2026-11-15T12:05:00Z",
            size_bytes=1024,
        )

    table.meta.client.transact_write_items.assert_not_called()


def test_mark_document_uploaded_rejects_submission_conflict(
    repository,
):
    repo, table = repository

    table.meta.client.transact_write_items.side_effect = make_client_error(
        "TransactionCanceledException",
        "TransactWriteItems",
        [
            {"Code": "ConditionalCheckFailed"},
            {"Code": "None"},
        ],
    )

    with pytest.raises(DocumentStateConflictError):
        repo.mark_document_uploaded(
            tenant_id="tenant-a",
            submission_id="submission-123",
            document_id="document-456",
            uploaded_at="2026-11-12T12:00:00Z",
            version_id="s3-version-123",
            owner_id="user-123",
            pending_gsi3_pk="PENDING_UPLOAD#02",
            pending_gsi3_sk="2026-11-14T12:30:00Z#document-456",
            uploaded_gsi3_pk="UPLOADED#02",
            uploaded_gsi3_sk="2026-11-15T12:05:00Z#document-456",
            upload_url_expires_at="2026-11-14T12:05:00Z",
            upload_hygiene_after="2026-11-15T12:05:00Z",
            size_bytes=1024,
        )

    table.get_item.assert_not_called()


@pytest.mark.parametrize(
    ("cancellation_reasons"),
    [
        [
            {"Code": "TransactionConflict"},
            {"Code": "None"},
        ],
        [
            {"Code": "ProvisionedThroughputExceeded"},
            {"Code": "None"},
        ],
        [
            {"Code": "ThrottlingError"},
            {"Code": "None"},
        ],
        [
            {"Code": "ValidationError"},
            {"Code": "None"},
        ],
        None,
        [
            {"Code": "None"},
        ],
    ],
    ids=[
        "transaction-conflict",
        "throughput-exceeded",
        "throttling",
        "validation-error",
        "missing-cancellation-reasons",
        "incomplete-cancellation-reasons",
    ],
)
def test_mark_document_uploaded_propagates_unexpected_cancellations(
    repository,
    cancellation_reasons,
):
    repo, table = repository

    error = make_client_error(
        "TransactionCanceledException",
        "TransactWriteItems",
        cancellation_reasons,
    )
    table.meta.client.transact_write_items.side_effect = error

    with pytest.raises(ClientError) as exc_info:
        repo.mark_document_uploaded(
            tenant_id="tenant-a",
            submission_id="submission-123",
            document_id="document-456",
            uploaded_at="2026-11-12T12:00:00Z",
            version_id="s3-version-123",
            owner_id="user-123",
            pending_gsi3_pk="PENDING_UPLOAD#02",
            pending_gsi3_sk="2026-11-14T12:30:00Z#document-456",
            uploaded_gsi3_pk="UPLOADED#02",
            uploaded_gsi3_sk="2026-11-15T12:05:00Z#document-456",
            upload_url_expires_at="2026-11-14T12:05:00Z",
            upload_hygiene_after="2026-11-15T12:05:00Z",
            size_bytes=1024,
        )

    assert exc_info.value is error
    table.get_item.assert_not_called()


@pytest.mark.parametrize(
    "error_code",
    [
        "ProvisionedThroughputExceededException",
        "ThrottlingException",
        "InternalServerError",
    ],
)
def test_mark_document_uploaded_propagates_non_transaction_errors(
    repository,
    error_code,
):
    repo, table = repository

    error = make_client_error(
        error_code,
        "TransactWriteItems",
    )
    table.meta.client.transact_write_items.side_effect = error

    with pytest.raises(ClientError) as exc_info:
        repo.mark_document_uploaded(
            tenant_id="tenant-a",
            submission_id="submission-123",
            document_id="document-456",
            uploaded_at="2026-11-12T12:00:00Z",
            version_id="s3-version-123",
            owner_id="user-123",
            pending_gsi3_pk="PENDING_UPLOAD#02",
            pending_gsi3_sk="2026-11-14T12:30:00Z#document-456",
            uploaded_gsi3_pk="UPLOADED#02",
            uploaded_gsi3_sk="2026-11-15T12:05:00Z#document-456",
            upload_url_expires_at="2026-11-14T12:05:00Z",
            upload_hygiene_after="2026-11-15T12:05:00Z",
            size_bytes=1024,
        )

    assert exc_info.value is error
    table.get_item.assert_not_called()


def test_mark_document_uploaded_missing_document(repository):
    repo, table = repository

    table.meta.client.transact_write_items.side_effect = make_client_error(
        "TransactionCanceledException",
        "TransactWriteItems",
        [
            {"Code": "None"},
            {"Code": "ConditionalCheckFailed"},
        ],
    )

    table.get_item.return_value = {}

    with pytest.raises(DocumentNotFoundError):
        repo.mark_document_uploaded(
            tenant_id="tenant-a",
            submission_id="submission-123",
            document_id="missing-document",
            uploaded_at="2026-11-12T12:00:00Z",
            version_id="s3-version-123",
            owner_id="user-123",
            pending_gsi3_pk="PENDING_UPLOAD#01",
            pending_gsi3_sk="2026-11-14T12:30:00Z#missing-document",
            uploaded_gsi3_pk="UPLOADED#01",
            uploaded_gsi3_sk="2026-11-15T12:05:00Z#missing-document",
            upload_url_expires_at="2026-11-14T12:05:00Z",
            upload_hygiene_after="2026-11-15T12:05:00Z",
            size_bytes=1024,
        )


def test_mark_document_uploaded_rejects_invalid_state(
    repository,
    sample_document,
):
    repo, table = repository

    table.meta.client.transact_write_items.side_effect = make_client_error(
        "TransactionCanceledException",
        "TransactWriteItems",
        [
            {"Code": "None"},
            {"Code": "ConditionalCheckFailed"},
        ],
    )

    table.get_item.return_value = {
        "Item": sample_document,
    }

    with pytest.raises(DocumentStateConflictError):
        repo.mark_document_uploaded(
            tenant_id="tenant-a",
            submission_id="submission-123",
            document_id="document-456",
            uploaded_at="2026-11-12T12:00:00Z",
            version_id="s3-version-123",
            owner_id="user-123",
            size_bytes=1024,
            pending_gsi3_pk="PENDING_UPLOAD#02",
            pending_gsi3_sk="2026-11-14T12:30:00Z#document-456",
            uploaded_gsi3_pk="UPLOADED#02",
            uploaded_gsi3_sk="2026-11-15T12:05:00Z#document-456",
            upload_url_expires_at="2026-11-14T12:05:00Z",
            upload_hygiene_after="2026-11-15T12:05:00Z",
        )


def test_create_document_rejects_invalid_size(repository, sample_document):
    repo, table = repository
    sample_document["size_bytes"] = 0

    with pytest.raises(ValueError):
        repo.create_document(sample_document)

    table.meta.client.transact_write_items.assert_not_called()


def test_create_document_maps_quota_failure(repository, sample_document):
    repo, table = repository
    table.meta.client.transact_write_items.side_effect = make_client_error(
        "TransactionCanceledException",
        "TransactWriteItems",
        [
            {"Code": "ConditionalCheckFailed"},
            {"Code": "None"},
        ],
    )
    table.get_item.return_value = {
        "Item": {
            "status": "DRAFT",
            "owner_id": "user-123",
            "total_document_count": 10,
            "total_document_bytes": 1024,
        }
    }

    from app.repositories.document import DocumentQuotaExceededError

    with pytest.raises(DocumentQuotaExceededError):
        repo.create_document(sample_document)

    table.get_item.assert_called_once_with(
        Key={"PK": "TENANT#tenant-a", "SK": "SUBMISSION#submission-123"},
        ConsistentRead=True,
    )


def test_list_documents_queries_submission_partition(repository):
    repo, table = repository

    result = {
        "Items": [],
    }
    table.query.return_value = result

    response = repo.list_documents(
        tenant_id="tenant-a",
        submission_id="submission-123",
        limit=20,
    )

    assert response == result

    query = table.query.call_args.kwargs

    assert query["Limit"] == 20
    assert query["ScanIndexForward"] is False
    assert query["ConsistentRead"] is True
    assert "KeyConditionExpression" in query
    assert "ExclusiveStartKey" not in query


def test_list_documents_uses_pagination_cursor(repository):
    repo, table = repository

    cursor = {
        "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
        "SK": "DOCUMENT#document-456",
    }

    table.query.return_value = {
        "Items": [],
    }

    repo.list_documents(
        tenant_id="tenant-a",
        submission_id="submission-123",
        limit=10,
        cursor=cursor,
    )

    query = table.query.call_args.kwargs

    assert query["ExclusiveStartKey"] == cursor
    assert query["Limit"] == 10
    assert query["ConsistentRead"] is True


def _document_audit_event(event_type):
    return {
        "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
        "SK": f"EVENT#2026-11-12T12:00:00Z#{event_type}",
        "entity_type": "AUDIT_EVENT",
        "event_type": event_type,
        "tenant_id": "tenant-a",
        "submission_id": "submission-123",
        "document_id": "document-456",
        "event_id": event_type,
        "actor_id": "user-123",
        "actor_role": "SUBMITTER",
        "timestamp": "2026-11-12T12:00:00Z",
        "request_id": "request-123",
        "size_bytes": 1024,
        "content_type": "application/pdf",
    }


def _assert_conditional_audit_put(transaction, audit_event):
    assert transaction[2] == {
        "Put": {
            "TableName": "cloudsec-test-audit-events",
            "Item": av(audit_event),
            "ConditionExpression": (
                "attribute_not_exists(PK) AND attribute_not_exists(SK)"
            ),
        }
    }


def test_create_document_includes_conditional_audit_put(
    repository,
    sample_document,
):
    repo, table = repository
    audit_event = _document_audit_event("DOCUMENT_UPLOAD_RESERVED")

    repo.create_document(sample_document, audit_event=audit_event)

    transactions = table.meta.client.transact_write_items.call_args.kwargs[
        "TransactItems"
    ]

    assert len(transactions) == 3
    _assert_conditional_audit_put(transactions, audit_event)


def test_create_document_propagates_audit_write_failure(
    repository,
    sample_document,
):
    repo, table = repository
    audit_event = _document_audit_event("DOCUMENT_UPLOAD_RESERVED")
    error = make_client_error(
        "TransactionCanceledException",
        "TransactWriteItems",
        [
            {"Code": "None"},
            {"Code": "None"},
            {"Code": "ConditionalCheckFailed"},
        ],
    )
    table.meta.client.transact_write_items.side_effect = error

    with pytest.raises(ClientError) as exc_info:
        repo.create_document(sample_document, audit_event=audit_event)

    assert exc_info.value is error
    table.get_item.assert_not_called()


def test_mark_document_uploaded_includes_conditional_audit_put(repository):
    repo, table = repository
    audit_event = _document_audit_event("DOCUMENT_UPLOAD_COMPLETED")

    repo.mark_document_uploaded(
        tenant_id="tenant-a",
        submission_id="submission-123",
        document_id="document-456",
        uploaded_at="2026-11-12T12:00:00Z",
        version_id="s3-version-123",
        owner_id="user-123",
        pending_gsi3_pk="PENDING_UPLOAD#02",
        pending_gsi3_sk="2026-11-14T12:30:00Z#document-456",
        uploaded_gsi3_pk="UPLOADED#02",
        uploaded_gsi3_sk="2026-11-15T12:05:00Z#document-456",
        upload_url_expires_at="2026-11-14T12:05:00Z",
        upload_hygiene_after="2026-11-15T12:05:00Z",
        size_bytes=1024,
        audit_event=audit_event,
    )

    transactions = table.meta.client.transact_write_items.call_args.kwargs[
        "TransactItems"
    ]

    assert len(transactions) == 3
    _assert_conditional_audit_put(transactions, audit_event)


def test_mark_document_uploaded_propagates_audit_write_failure(repository):
    repo, table = repository
    error = make_client_error(
        "TransactionCanceledException",
        "TransactWriteItems",
        [
            {"Code": "None"},
            {"Code": "None"},
            {"Code": "ConditionalCheckFailed"},
        ],
    )
    table.meta.client.transact_write_items.side_effect = error

    with pytest.raises(ClientError) as exc_info:
        repo.mark_document_uploaded(
            tenant_id="tenant-a",
            submission_id="submission-123",
            document_id="document-456",
            uploaded_at="2026-11-12T12:00:00Z",
            version_id="s3-version-123",
            owner_id="user-123",
            pending_gsi3_pk="PENDING_UPLOAD#02",
            pending_gsi3_sk="2026-11-14T12:30:00Z#document-456",
            uploaded_gsi3_pk="UPLOADED#02",
            uploaded_gsi3_sk="2026-11-15T12:05:00Z#document-456",
            upload_url_expires_at="2026-11-14T12:05:00Z",
            upload_hygiene_after="2026-11-15T12:05:00Z",
            size_bytes=1024,
            audit_event=_document_audit_event("DOCUMENT_UPLOAD_COMPLETED"),
        )

    assert exc_info.value is error
    table.get_item.assert_not_called()


# Global tenant document index repository regression tests.


def test_list_tenant_documents_queries_tenant_document_index(repository):
    repo, table = repository
    expected = {
        "Items": [{"document_id": "document-123"}],
        "LastEvaluatedKey": None,
    }
    table.query.return_value = expected

    result = repo.list_tenant_documents(
        tenant_id="tenant-a",
        limit=20,
    )

    assert result == expected
    table.query.assert_called_once()

    params = table.query.call_args.kwargs
    assert params["IndexName"] == "TenantDocumentIndex"
    assert params["Limit"] == 20
    assert params["ScanIndexForward"] is False
    condition = params["KeyConditionExpression"].get_expression()
    assert condition["values"][0].name == "GSI5PK"
    assert condition["values"][1] == "TENANT#tenant-a"


def test_list_tenant_documents_passes_pagination_key(repository):
    repo, table = repository
    cursor = {
        "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
        "SK": "DOCUMENT#document-456",
        "GSI5PK": "TENANT#tenant-a",
        "GSI5SK": "CREATED#2026-11-12T12:00:00Z",
    }
    table.query.return_value = {"Items": [], "LastEvaluatedKey": None}

    repo.list_tenant_documents(
        tenant_id="tenant-a",
        limit=10,
        cursor=cursor,
    )

    params = table.query.call_args.kwargs
    assert params["ExclusiveStartKey"] == cursor


def test_list_tenant_documents_omits_cursor_when_not_provided(repository):
    repo, table = repository
    table.query.return_value = {"Items": [], "LastEvaluatedKey": None}

    repo.list_tenant_documents(
        tenant_id="tenant-a",
        limit=7,
    )

    params = table.query.call_args.kwargs
    assert "ExclusiveStartKey" not in params
