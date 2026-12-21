from types import SimpleNamespace
from unittest.mock import MagicMock

import pytest

from app.core.config import Settings
from app.repositories.submission import DynamoDBSubmissionRepository


@pytest.fixture
def repository(monkeypatch):
    table = MagicMock()
    dynamodb = SimpleNamespace(Table=MagicMock(return_value=table))

    monkeypatch.setattr(
        "app.repositories.submission.boto3.resource",
        lambda *args, **kwargs: dynamodb,
    )
    monkeypatch.setattr(
        "app.repositories.submission.boto3.client",
        lambda *args, **kwargs: table.meta.client,
    )

    settings = Settings(
        aws_region="ap-south-1",
        submissions_table_name="cloudsec-submissions-dev",
    )

    repo = DynamoDBSubmissionRepository(settings)
    return repo, table


def test_submitter_query_uses_owner_index(repository):
    repo, table = repository
    table.query.return_value = {"Items": []}

    result = repo.list_submitter_submissions(
        tenant_id="tenant-a",
        user_id="user-123",
        limit=20,
    )

    assert result == {"Items": []}

    params = table.query.call_args.kwargs
    condition = params["KeyConditionExpression"].get_expression()

    assert params["IndexName"] == "OwnerIndex"
    assert params["Limit"] == 20
    assert params["ScanIndexForward"] is False
    assert condition["values"][1] == "TENANT#tenant-a#USER#user-123"


def test_submitter_query_uses_pagination_cursor(repository):
    repo, table = repository
    table.query.return_value = {"Items": []}

    cursor = {
        "PK": "TENANT#tenant-a",
        "SK": "SUBMISSION#submission-123",
        "GSI1PK": "TENANT#tenant-a#USER#user-123",
        "GSI1SK": (
            "CREATED#2026-11-12T10:00:00Z#TENANT#tenant-a#SUBMISSION#submission-123"
        ),
    }

    repo.list_submitter_submissions(
        tenant_id="tenant-a",
        user_id="user-123",
        limit=10,
        cursor=cursor,
    )

    params = table.query.call_args.kwargs

    assert params["ExclusiveStartKey"] == cursor
    assert params["Limit"] == 10
    assert params["IndexName"] == "OwnerIndex"


def test_reviewer_query_is_tenant_scoped(repository):
    repo, table = repository
    table.query.return_value = {"Items": []}

    result = repo.list_reviewer_submissions(
        tenant_id="tenant-a",
        limit=20,
    )

    assert result == {"Items": []}

    params = table.query.call_args.kwargs
    condition = params["KeyConditionExpression"].get_expression()

    partition_condition = condition["values"][0].get_expression()
    sort_condition = condition["values"][1].get_expression()

    assert partition_condition["values"][1] == "TENANT#tenant-a"
    assert sort_condition["values"][1] == "SUBMISSION#"
    assert params["Limit"] == 20
    assert params["ScanIndexForward"] is False
    assert "IndexName" not in params


def test_reviewer_query_uses_pagination_cursor(repository):
    repo, table = repository
    table.query.return_value = {"Items": []}

    cursor = {
        "PK": "TENANT#tenant-a",
        "SK": "SUBMISSION#submission-123",
    }

    repo.list_reviewer_submissions(
        tenant_id="tenant-a",
        limit=10,
        cursor=cursor,
    )

    params = table.query.call_args.kwargs

    assert params["ExclusiveStartKey"] == cursor
    assert params["Limit"] == 10


def test_submitter_query_returns_pagination_key(repository):
    repo, table = repository

    last_key = {
        "PK": "TENANT#tenant-a",
        "SK": "SUBMISSION#submission-123",
        "GSI1PK": "TENANT#tenant-a#USER#user-123",
        "GSI1SK": (
            "CREATED#2026-11-12T10:00:00Z#TENANT#tenant-a#SUBMISSION#submission-123"
        ),
    }

    table.query.return_value = {
        "Items": [],
        "LastEvaluatedKey": last_key,
    }

    result = repo.list_submitter_submissions(
        tenant_id="tenant-a",
        user_id="user-123",
        limit=1,
    )

    assert result["LastEvaluatedKey"] == last_key


# Global document reviewer parent-submission lookup regression tests.


def test_get_submissions_batch_uses_strongly_consistent_reads(repository):
    from boto3.dynamodb.types import TypeSerializer

    repo, table = repository
    serializer = TypeSerializer()

    item = {
        "PK": serializer.serialize("TENANT#tenant-a"),
        "SK": serializer.serialize("SUBMISSION#submission-123"),
        "tenant_id": serializer.serialize("tenant-a"),
        "submission_id": serializer.serialize("submission-123"),
        "status": serializer.serialize("SUBMITTED"),
    }

    table.meta.client.batch_get_item.return_value = {
        "Responses": {table.name: [item]},
        "UnprocessedKeys": {},
    }

    result = repo.get_submissions_batch("tenant-a", ["submission-123"])

    assert "submission-123" in result
    assert result["submission-123"]["status"] == "SUBMITTED"

    request = table.meta.client.batch_get_item.call_args.kwargs["RequestItems"][
        table.name
    ]

    assert request["ConsistentRead"] is True
    assert len(request["Keys"]) == 1


def test_get_submissions_batch_splits_requests_at_100_keys(repository):
    repo, table = repository
    client = table.meta.client

    client.batch_get_item.return_value = {
        "Responses": {},
        "UnprocessedKeys": {},
    }

    submission_ids = [f"submission-{index}" for index in range(205)]

    result = repo.get_submissions_batch("tenant-a", submission_ids)

    assert result == {}
    assert client.batch_get_item.call_count == 3

    batch_sizes = [
        len(call.kwargs["RequestItems"][table.name]["Keys"])
        for call in client.batch_get_item.call_args_list
    ]

    assert batch_sizes == [100, 100, 5]

    for call in client.batch_get_item.call_args_list:
        request = call.kwargs["RequestItems"][table.name]
        assert request["ConsistentRead"] is True


def test_get_submissions_batch_retries_unprocessed_keys(repository, monkeypatch):
    from boto3.dynamodb.types import TypeSerializer

    repo, table = repository
    client = table.meta.client
    serializer = TypeSerializer()

    item = {
        "PK": serializer.serialize("TENANT#tenant-a"),
        "SK": serializer.serialize("SUBMISSION#submission-123"),
        "tenant_id": serializer.serialize("tenant-a"),
        "submission_id": serializer.serialize("submission-123"),
        "status": serializer.serialize("SUBMITTED"),
    }

    client.batch_get_item.side_effect = [
        {
            "Responses": {},
            "UnprocessedKeys": {
                table.name: {
                    "Keys": [
                        {
                            "PK": serializer.serialize("TENANT#tenant-a"),
                            "SK": serializer.serialize("SUBMISSION#submission-123"),
                        }
                    ],
                    "ConsistentRead": True,
                }
            },
        },
        {
            "Responses": {table.name: [item]},
            "UnprocessedKeys": {},
        },
    ]

    monkeypatch.setattr("time.sleep", lambda _: None)

    result = repo.get_submissions_batch("tenant-a", ["submission-123"])

    assert result["submission-123"]["status"] == "SUBMITTED"
    assert client.batch_get_item.call_count == 2

    retry_request = client.batch_get_item.call_args.kwargs["RequestItems"][table.name]

    assert retry_request["ConsistentRead"] is True
