from unittest.mock import MagicMock

import pytest
from botocore.exceptions import ClientError

from app.core.config import Settings
from app.repositories.tenant import (
    DynamoDBTenantRepository,
    TenantCreationConflictError,
)

TENANT_ID = "tenant-test"
USER_ID = "123e4567-e89b-12d3-a456-426614174000"

TENANT = {
    "PK": f"TENANT#{TENANT_ID}",
    "SK": "METADATA",
    "tenant_id": TENANT_ID,
    "name": "Example Organization",
    "created_by": USER_ID,
}

MEMBERSHIP = {
    "PK": f"USER#{USER_ID}",
    "SK": f"TENANT#{TENANT_ID}",
    "GSI1PK": f"TENANT#{TENANT_ID}",
    "GSI1SK": f"USER#{USER_ID}",
    "user_id": USER_ID,
    "tenant_id": TENANT_ID,
    "role": "TENANT_ADMIN",
    "status": "ACTIVE",
}

AUDIT = {
    "PK": f"TENANT#{TENANT_ID}#TENANT",
    "SK": "EVENT#2026-12-02T10:00:00Z#event-123",
    "GSI1PK": f"TENANT#{TENANT_ID}",
    "GSI1SK": "EVENT#2026-12-02T10:00:00Z#event-123",
    "entity_type": "AUDIT_EVENT",
    "event_type": "TENANT_CREATED",
    "event_id": "event-123",
    "tenant_id": TENANT_ID,
    "actor_id": USER_ID,
    "actor_role": "TENANT_ADMIN",
    "tenant_name": "Example Organization",
    "timestamp": "2026-12-02T10:00:00Z",
    "request_id": "request-123",
}


@pytest.fixture
def repository(monkeypatch):
    resource = MagicMock()

    def make_table(name):
        table = MagicMock()
        table.name = name
        return table

    resource.Table.side_effect = make_table

    client = MagicMock()

    monkeypatch.setattr(
        "app.repositories.tenant.boto3.resource",
        lambda *args, **kwargs: resource,
    )
    monkeypatch.setattr(
        "app.repositories.tenant.boto3.client",
        lambda *args, **kwargs: client,
    )

    instance = DynamoDBTenantRepository(Settings())

    return instance, client


def test_create_tenant_uses_one_three_item_transaction(repository):
    instance, client = repository

    instance.create_tenant(TENANT, MEMBERSHIP, AUDIT)

    client.transact_write_items.assert_called_once()

    transactions = client.transact_write_items.call_args.kwargs["TransactItems"]

    assert len(transactions) == 3
    assert [next(iter(item)) for item in transactions] == [
        "Put",
        "Put",
        "Put",
    ]

    assert [item["Put"]["TableName"] for item in transactions] == [
        "cloudsec-tenants-dev",
        "cloudsec-tenant-memberships-dev",
        "cloudsec-audit-events-dev",
    ]

    for transaction in transactions:
        assert "attribute_not_exists(PK)" in (transaction["Put"]["ConditionExpression"])


def test_create_tenant_rejects_invalid_membership(repository):
    instance, client = repository

    invalid_membership = {
        **MEMBERSHIP,
        "role": "SUBMITTER",
    }

    with pytest.raises(ValueError, match="administrator membership"):
        instance.create_tenant(TENANT, invalid_membership, AUDIT)

    client.transact_write_items.assert_not_called()


def test_create_tenant_rejects_mismatched_audit_actor(repository):
    instance, client = repository

    invalid_audit = {
        **AUDIT,
        "actor_id": "different-user",
    }

    with pytest.raises(ValueError, match="audit event"):
        instance.create_tenant(TENANT, MEMBERSHIP, invalid_audit)

    client.transact_write_items.assert_not_called()


def test_create_tenant_maps_confirmed_conditional_conflict(repository):
    instance, client = repository

    client.transact_write_items.side_effect = ClientError(
        {
            "Error": {
                "Code": "TransactionCanceledException",
                "Message": "Transaction cancelled",
            },
            "CancellationReasons": [
                {"Code": "ConditionalCheckFailed"},
                {"Code": "None"},
                {"Code": "None"},
            ],
        },
        "TransactWriteItems",
    )

    with pytest.raises(TenantCreationConflictError):
        instance.create_tenant(TENANT, MEMBERSHIP, AUDIT)


@pytest.mark.parametrize(
    "cancellation_reasons",
    [
        None,
        {},
        [],
        [{"Code": "None"}],
        [{"Code": "None"}, {"Code": "None"}],
        [{"Code": "None"}, None, {"Code": "None"}],
        [{"Code": "None"}, {"Code": "None"}, "invalid"],
        [
            {"Code": "None"},
            {"Code": "None"},
            {"Code": "TransactionConflict"},
        ],
    ],
)
def test_create_tenant_preserves_unclassified_or_malformed_cancellation(
    repository,
    cancellation_reasons,
):
    instance, client = repository

    response = {
        "Error": {
            "Code": "TransactionCanceledException",
            "Message": "Transaction cancelled",
        },
        "CancellationReasons": cancellation_reasons,
    }
    original_error = ClientError(response, "TransactWriteItems")
    client.transact_write_items.side_effect = original_error

    with pytest.raises(ClientError) as exc_info:
        instance.create_tenant(TENANT, MEMBERSHIP, AUDIT)

    assert exc_info.value is original_error


def test_create_tenant_propagates_unexpected_aws_errors(repository):
    instance, client = repository

    client.transact_write_items.side_effect = ClientError(
        {
            "Error": {
                "Code": "InternalServerError",
                "Message": "Unexpected failure",
            }
        },
        "TransactWriteItems",
    )

    with pytest.raises(ClientError):
        instance.create_tenant(TENANT, MEMBERSHIP, AUDIT)
