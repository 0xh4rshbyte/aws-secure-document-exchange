from types import SimpleNamespace
from unittest.mock import MagicMock

import pytest
from boto3.dynamodb.types import TypeSerializer
from botocore.exceptions import ClientError

from app.repositories.invitations import (
    DynamoDBInvitationRepository,
    InvitationActorAuthorizationError,
    InvitationStateConflictError,
)

_serializer = TypeSerializer()


def av(values):
    return {key: _serializer.serialize(value) for key, value in values.items()}


@pytest.fixture
def repository(monkeypatch):
    table = MagicMock()
    table.name = "cloudsec-test-invitations"

    dynamodb = SimpleNamespace(Table=MagicMock(return_value=table))

    monkeypatch.setattr(
        "app.repositories.invitations.boto3.resource",
        MagicMock(return_value=dynamodb),
    )
    monkeypatch.setattr(
        "app.repositories.invitations.boto3.client",
        lambda *args, **kwargs: table.meta.client,
    )

    settings = SimpleNamespace(
        aws_region="ap-south-1",
        dynamodb_endpoint_url=None,
        invitations_table_name="cloudsec-test-invitations",
        memberships_table_name="cloudsec-test-memberships",
        audit_events_table_name="cloudsec-test-audit-events",
    )

    return DynamoDBInvitationRepository(settings), table


@pytest.fixture
def invitation_items():
    token_hash = "a" * 64

    common = {
        "invitation_id": "inv-123",
        "tenant_id": "tenant-a",
        "email": "member@example.com",
        "role": "SUBMITTER",
        "status": "PENDING",
        "created_at": "2026-12-01T10:00:00Z",
        "expires_at": 1796205600,
        "created_by": "admin-a",
        "token_hash": token_hash,
    }

    token_item = {
        **common,
        "PK": f"TOKEN#{token_hash}",
        "SK": "INVITATION",
    }

    index_item = {
        **common,
        "PK": "INVITATION#inv-123",
        "SK": "TENANT#tenant-a",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": "CREATED#2026-12-01T10:00:00Z#INVITATION#inv-123",
    }

    return token_item, index_item


@pytest.fixture
def audit_event():
    return {
        "PK": "TENANT#tenant-a#INVITATION#inv-123",
        "SK": "EVENT#2026-12-01T10:00:00Z#event-123",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": "EVENT#2026-12-01T10:00:00Z#event-123",
        "entity_type": "AUDIT_EVENT",
        "event_id": "event-123",
        "event_type": "INVITATION_CREATED",
        "tenant_id": "tenant-a",
        "actor_id": "admin-a",
        "actor_role": "TENANT_ADMIN",
        "invitation_id": "inv-123",
        "email": "member@example.com",
        "role": "SUBMITTER",
        "timestamp": "2026-12-01T10:00:00Z",
    }


def make_client_error(code, cancellation_reasons=None):
    response = {
        "Error": {
            "Code": code,
            "Message": "Test error",
        }
    }

    if cancellation_reasons is not None:
        response["CancellationReasons"] = cancellation_reasons

    return ClientError(response, "TransactWriteItems")


def test_create_invitation_uses_atomic_transaction(
    repository,
    invitation_items,
    audit_event,
):
    repo, table = repository
    token_item, index_item = invitation_items

    repo.create_invitation(
        token_item=token_item,
        index_item=index_item,
        actor_id="admin-a",
        audit_event=audit_event,
    )

    table.meta.client.transact_write_items.assert_called_once()

    transactions = table.meta.client.transact_write_items.call_args.kwargs[
        "TransactItems"
    ]

    assert len(transactions) == 4

    actor_check = transactions[0]["ConditionCheck"]

    assert actor_check["Key"] == av(
        {
            "PK": "USER#admin-a",
            "SK": "TENANT#tenant-a",
        }
    )

    assert actor_check["ExpressionAttributeValues"] == av(
        {
            ":tenant_admin": "TENANT_ADMIN",
            ":active": "ACTIVE",
            ":actor_id": "admin-a",
            ":tenant_id": "tenant-a",
        }
    )

    token_put = transactions[1]["Put"]
    index_put = transactions[2]["Put"]
    audit_put = transactions[3]["Put"]

    assert token_put["TableName"] == table.name
    assert token_put["Item"] == av(token_item)

    assert index_put["TableName"] == table.name
    assert index_put["Item"] == av(index_item)

    assert audit_put["TableName"] == "cloudsec-test-audit-events"
    assert audit_put["Item"] == av(audit_event)

    for operation in (token_put, index_put, audit_put):
        assert operation["ConditionExpression"] == (
            "attribute_not_exists(PK) AND attribute_not_exists(SK)"
        )


def test_create_invitation_rejects_invalid_token_hash(
    repository,
    invitation_items,
    audit_event,
):
    repo, table = repository
    token_item, index_item = invitation_items
    token_item["token_hash"] = "not-a-valid-hash"

    with pytest.raises(ValueError):
        repo.create_invitation(
            token_item,
            index_item,
            "admin-a",
            audit_event,
        )

    table.meta.client.transact_write_items.assert_not_called()


def test_create_invitation_rejects_mismatched_index_record(
    repository,
    invitation_items,
    audit_event,
):
    repo, table = repository
    token_item, index_item = invitation_items
    index_item["token_hash"] = "b" * 64

    with pytest.raises(ValueError):
        repo.create_invitation(
            token_item,
            index_item,
            "admin-a",
            audit_event,
        )

    table.meta.client.transact_write_items.assert_not_called()


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("email", "other@example.com"),
        ("role", "REVIEWER"),
    ],
)
def test_create_invitation_rejects_audit_metadata_mismatch(
    repository,
    invitation_items,
    audit_event,
    field,
    value,
):
    repo, table = repository
    token_item, index_item = invitation_items
    mismatched_event = {**audit_event, field: value}

    with pytest.raises(ValueError, match="audit event"):
        repo.create_invitation(
            token_item,
            index_item,
            "admin-a",
            mismatched_event,
        )

    table.meta.client.transact_write_items.assert_not_called()


def test_get_invitation_uses_consistent_read(repository):
    repo, table = repository
    expected = {"invitation_id": "inv-123"}
    table.get_item.return_value = {"Item": expected}

    result = repo.get_invitation("a" * 64)

    assert result == expected
    table.get_item.assert_called_once_with(
        Key={
            "PK": f"TOKEN#{'a' * 64}",
            "SK": "INVITATION",
        },
        ConsistentRead=True,
    )


def test_get_invitation_rejects_invalid_hash(repository):
    repo, table = repository

    with pytest.raises(ValueError):
        repo.get_invitation("invalid")

    table.get_item.assert_not_called()


def test_get_invitation_by_id_uses_consistent_read(repository):
    repo, table = repository
    expected = {"invitation_id": "inv-123"}
    table.get_item.return_value = {"Item": expected}

    result = repo.get_invitation_by_id("inv-123", "tenant-a")

    assert result == expected
    table.get_item.assert_called_once_with(
        Key={
            "PK": "INVITATION#inv-123",
            "SK": "TENANT#tenant-a",
        },
        ConsistentRead=True,
    )


def test_list_tenant_invitations_queries_tenant_index(repository):
    repo, table = repository
    items = [{"invitation_id": "inv-123"}]
    last_key = {"PK": "INVITATION#inv-123", "SK": "TENANT#tenant-a"}

    table.query.return_value = {
        "Items": items,
        "LastEvaluatedKey": last_key,
    }

    result = repo.list_tenant_invitations(
        "tenant-a",
        limit=25,
        exclusive_start_key={"PK": "previous"},
    )

    assert result == {
        "items": items,
        "last_evaluated_key": last_key,
    }

    kwargs = table.query.call_args.kwargs

    assert kwargs["IndexName"] == "TenantInvitationsIndex"
    assert kwargs["Limit"] == 25
    assert kwargs["ScanIndexForward"] is False
    assert kwargs["ExclusiveStartKey"] == {"PK": "previous"}


@pytest.mark.parametrize("limit", [0, 101, -1, True, 1.5])
def test_list_tenant_invitations_rejects_invalid_limit(repository, limit):
    repo, table = repository

    with pytest.raises(ValueError):
        repo.list_tenant_invitations("tenant-a", limit=limit)

    table.query.assert_not_called()


def test_revoke_invitation_updates_both_records_atomically(
    repository,
    invitation_items,
    audit_event,
):
    repo, table = repository
    _, index_item = invitation_items

    table.get_item.return_value = {"Item": index_item}

    repo.revoke_invitation(
        invitation_id="inv-123",
        tenant_id="tenant-a",
        actor_id="admin-a",
        now_epoch=1796200000,
        updated_at="2026-12-01T11:00:00Z",
        audit_event={
            **audit_event,
            "event_type": "INVITATION_REVOKED",
            "event_id": "event-revoke",
            "timestamp": "2026-12-01T11:00:00Z",
            "SK": "EVENT#2026-12-01T11:00:00Z#event-revoke",
            "GSI1SK": "EVENT#2026-12-01T11:00:00Z#event-revoke",
        },
    )

    transactions = table.meta.client.transact_write_items.call_args.kwargs[
        "TransactItems"
    ]

    assert len(transactions) == 4
    assert "ConditionCheck" in transactions[0]

    token_update = transactions[1]["Update"]
    index_update = transactions[2]["Update"]

    assert token_update["Key"] == av(
        {
            "PK": f"TOKEN#{'a' * 64}",
            "SK": "INVITATION",
        }
    )

    assert index_update["Key"] == av(
        {
            "PK": "INVITATION#inv-123",
            "SK": "TENANT#tenant-a",
        }
    )

    expected_metadata_conditions = (
        "expires_at = :expires_at",
        "invitation_id = :invitation_id",
        "tenant_id = :tenant_id",
        "email = :email",
        "#role = :role",
        "created_at = :created_at",
        "created_by = :created_by",
        "token_hash = :token_hash",
    )

    for update in (token_update, index_update):
        assert "#status = :pending" in update["ConditionExpression"]
        assert "expires_at > :now_epoch" in update["ConditionExpression"]
        for condition in expected_metadata_conditions:
            assert condition in update["ConditionExpression"]
        assert update["ExpressionAttributeNames"] == {
            "#status": "status",
            "#role": "role",
        }
        assert update["ExpressionAttributeValues"] == av(
            {
                ":revoked": "REVOKED",
                ":pending": "PENDING",
                ":updated_at": "2026-12-01T11:00:00Z",
                ":actor_id": "admin-a",
                ":now_epoch": 1796200000,
                ":expires_at": 1796205600,
                ":invitation_id": "inv-123",
                ":tenant_id": "tenant-a",
                ":email": "member@example.com",
                ":role": "SUBMITTER",
                ":created_at": "2026-12-01T10:00:00Z",
                ":created_by": "admin-a",
                ":token_hash": "a" * 64,
            }
        )


def test_revoke_invitation_rejects_missing_invitation(repository, audit_event):
    repo, table = repository
    table.get_item.return_value = {}

    with pytest.raises(InvitationStateConflictError):
        repo.revoke_invitation(
            "inv-123",
            "tenant-a",
            "admin-a",
            1796200000,
            "2026-12-01T11:00:00Z",
            audit_event,
        )

    table.meta.client.transact_write_items.assert_not_called()


def test_accept_invitation_updates_records_and_creates_membership(
    repository,
    invitation_items,
    audit_event,
):
    repo, _ = repository
    token_item, _ = invitation_items

    membership = {
        "PK": "USER#user-b",
        "SK": "TENANT#tenant-a",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": "USER#user-b",
        "user_id": "user-b",
        "tenant_id": "tenant-a",
        "role": "SUBMITTER",
        "status": "ACTIVE",
    }

    repo.accept_invitation(
        invitation=token_item,
        membership=membership,
        now_epoch=1796200000,
        accepted_at="2026-12-01T11:00:00Z",
        audit_event={
            **audit_event,
            "event_type": "INVITATION_ACCEPTED",
            "event_id": "event-accept",
            "timestamp": "2026-12-01T11:00:00Z",
            "actor_id": "user-b",
            "actor_role": "SUBMITTER",
            "SK": "EVENT#2026-12-01T11:00:00Z#event-accept",
            "GSI1SK": "EVENT#2026-12-01T11:00:00Z#event-accept",
        },
    )

    transactions = repo._client.transact_write_items.call_args.kwargs["TransactItems"]

    assert len(transactions) == 4

    token_update = transactions[0]["Update"]
    index_update = transactions[1]["Update"]
    membership_put = transactions[2]["Put"]
    audit_put = transactions[3]["Put"]

    assert token_update["Key"] == av(
        {
            "PK": f"TOKEN#{'a' * 64}",
            "SK": "INVITATION",
        }
    )

    assert index_update["Key"] == av(
        {
            "PK": "INVITATION#inv-123",
            "SK": "TENANT#tenant-a",
        }
    )

    expected_metadata_conditions = (
        "expires_at = :expires_at",
        "invitation_id = :invitation_id",
        "tenant_id = :tenant_id",
        "email = :email",
        "#role = :role",
        "created_at = :created_at",
        "created_by = :created_by",
        "token_hash = :token_hash",
    )

    expected_values = av(
        {
            ":accepted": "ACCEPTED",
            ":pending": "PENDING",
            ":accepted_at": "2026-12-01T11:00:00Z",
            ":now_epoch": 1796200000,
            ":expires_at": 1796205600,
            ":invitation_id": "inv-123",
            ":tenant_id": "tenant-a",
            ":email": "member@example.com",
            ":role": "SUBMITTER",
            ":created_at": "2026-12-01T10:00:00Z",
            ":created_by": "admin-a",
            ":token_hash": "a" * 64,
            ":user_id": "user-b",
        }
    )

    for update in (token_update, index_update):
        assert "#status = :pending" in update["ConditionExpression"]
        assert "expires_at > :now_epoch" in update["ConditionExpression"]
        for condition in expected_metadata_conditions:
            assert condition in update["ConditionExpression"]
        assert update["ExpressionAttributeNames"] == {
            "#status": "status",
            "#role": "role",
        }
        assert update["ExpressionAttributeValues"] == expected_values

    assert membership_put["TableName"] == "cloudsec-test-memberships"
    assert membership_put["Item"] == av(membership)

    assert audit_put["TableName"] == "cloudsec-test-audit-events"


def test_accept_invitation_rejects_membership_role_mismatch(
    repository,
    invitation_items,
    audit_event,
):
    repo, table = repository
    token_item, _ = invitation_items

    membership = {
        "PK": "USER#user-b",
        "SK": "TENANT#tenant-a",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": "USER#user-b",
        "user_id": "user-b",
        "tenant_id": "tenant-a",
        "role": "REVIEWER",
        "status": "ACTIVE",
    }

    with pytest.raises(ValueError):
        repo.accept_invitation(
            token_item,
            membership,
            1796200000,
            "2026-12-01T11:00:00Z",
            audit_event,
        )

    table.meta.client.transact_write_items.assert_not_called()


def test_actor_condition_failure_becomes_authorization_error(
    repository,
    invitation_items,
    audit_event,
):
    repo, table = repository
    token_item, index_item = invitation_items

    table.meta.client.transact_write_items.side_effect = make_client_error(
        "TransactionCanceledException",
        [
            {"Code": "ConditionalCheckFailed"},
            {"Code": "None"},
            {"Code": "None"},
            {"Code": "None"},
        ],
    )

    with pytest.raises(InvitationActorAuthorizationError):
        repo.create_invitation(
            token_item,
            index_item,
            "admin-a",
            audit_event,
        )


def test_acceptance_condition_failure_becomes_state_conflict(
    repository,
    invitation_items,
    audit_event,
):
    repo, table = repository
    token_item, _ = invitation_items

    membership = {
        "PK": "USER#user-b",
        "SK": "TENANT#tenant-a",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": "USER#user-b",
        "user_id": "user-b",
        "tenant_id": "tenant-a",
        "role": "SUBMITTER",
        "status": "ACTIVE",
    }

    table.meta.client.transact_write_items.side_effect = make_client_error(
        "TransactionCanceledException",
        [
            {"Code": "ConditionalCheckFailed"},
            {"Code": "None"},
            {"Code": "None"},
            {"Code": "None"},
        ],
    )

    with pytest.raises(InvitationStateConflictError):
        repo.accept_invitation(
            token_item,
            membership,
            1796200000,
            "2026-12-01T11:00:00Z",
            {
                **audit_event,
                "event_type": "INVITATION_ACCEPTED",
                "actor_id": "user-b",
                "actor_role": "SUBMITTER",
            },
        )


def test_revoke_actor_condition_failure_becomes_authorization_error(
    repository,
    invitation_items,
    audit_event,
):
    repo, table = repository
    _, index_item = invitation_items
    table.get_item.return_value = {"Item": index_item}

    table.meta.client.transact_write_items.side_effect = make_client_error(
        "TransactionCanceledException",
        [
            {"Code": "ConditionalCheckFailed"},
            {"Code": "None"},
            {"Code": "None"},
            {"Code": "None"},
        ],
    )

    with pytest.raises(InvitationActorAuthorizationError):
        repo.revoke_invitation(
            "inv-123",
            "tenant-a",
            "admin-a",
            1796200000,
            "2026-12-01T11:00:00Z",
            audit_event,
        )


def test_transaction_target_condition_failure_becomes_conflict(
    repository,
    invitation_items,
    audit_event,
):
    repo, table = repository
    token_item, index_item = invitation_items

    table.meta.client.transact_write_items.side_effect = make_client_error(
        "TransactionCanceledException",
        [
            {"Code": "None"},
            {"Code": "ConditionalCheckFailed"},
            {"Code": "None"},
            {"Code": "None"},
        ],
    )

    with pytest.raises(InvitationStateConflictError):
        repo.create_invitation(
            token_item,
            index_item,
            "admin-a",
            audit_event,
        )


def test_validate_invitation_rejects_unhashable_role(repository, invitation_items):
    repo, table = repository
    token_item, _ = invitation_items
    token_item["role"] = ["SUBMITTER"]

    with pytest.raises(ValueError):
        repo._validate_invitation(token_item)

    table.meta.client.transact_write_items.assert_not_called()


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("email", "attacker@example.com"),
        ("role", "REVIEWER"),
    ],
)
def test_revoke_invitation_rejects_audit_invitation_mismatch(
    repository, invitation_items, audit_event, field, value
):
    repo, table = repository
    _, index_item = invitation_items
    table.get_item.return_value = {"Item": index_item}

    event = {
        **audit_event,
        "event_type": "INVITATION_REVOKED",
        "event_id": "event-revoke",
        "timestamp": "2026-12-01T11:00:00Z",
        "SK": "EVENT#2026-12-01T11:00:00Z#event-revoke",
        "GSI1SK": "EVENT#2026-12-01T11:00:00Z#event-revoke",
        "email": index_item["email"],
        "role": index_item["role"],
    }
    event[field] = value

    with pytest.raises(ValueError):
        repo.revoke_invitation(
            "inv-123",
            "tenant-a",
            "admin-a",
            1796200000,
            "2026-12-01T11:00:00Z",
            event,
        )

    table.meta.client.transact_write_items.assert_not_called()


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("email", "attacker@example.com"),
        ("role", "REVIEWER"),
    ],
)
def test_accept_invitation_rejects_audit_invitation_mismatch(
    repository, invitation_items, audit_event, field, value
):
    repo, table = repository
    token_item, _ = invitation_items

    membership = {
        "PK": "USER#user-b",
        "SK": "TENANT#tenant-a",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": "USER#user-b",
        "user_id": "user-b",
        "tenant_id": "tenant-a",
        "role": token_item["role"],
        "status": "ACTIVE",
    }

    event = {
        **audit_event,
        "event_type": "INVITATION_ACCEPTED",
        "event_id": "event-accept",
        "timestamp": "2026-12-01T11:00:00Z",
        "actor_id": "user-b",
        "actor_role": token_item["role"],
        "SK": "EVENT#2026-12-01T11:00:00Z#event-accept",
        "GSI1SK": "EVENT#2026-12-01T11:00:00Z#event-accept",
        "email": token_item["email"],
        "role": token_item["role"],
    }
    event[field] = value

    with pytest.raises(ValueError):
        repo.accept_invitation(
            token_item,
            membership,
            1796200000,
            "2026-12-01T11:00:00Z",
            event,
        )

    table.meta.client.transact_write_items.assert_not_called()


@pytest.mark.parametrize(
    "cancellation_reasons",
    [
        None,
        {},
        [],
        [None],
        ["invalid"],
        [{"Code": "None"}, None],
    ],
)
def test_malformed_invitation_cancellation_reasons_preserve_original_error(
    cancellation_reasons,
):
    original_error = ClientError(
        {
            "Error": {
                "Code": "TransactionCanceledException",
                "Message": "Test error",
            },
            "CancellationReasons": cancellation_reasons,
        },
        "TransactWriteItems",
    )

    with pytest.raises(ClientError) as exc_info:
        DynamoDBInvitationRepository._raise_transaction_error(
            original_error,
            actor_check_index=0,
        )

    assert exc_info.value is original_error


def test_unclassified_invitation_cancellation_preserves_original_error():
    original_error = ClientError(
        {
            "Error": {
                "Code": "TransactionCanceledException",
                "Message": "Test error",
            },
            "CancellationReasons": [
                {"Code": "None"},
                {"Code": "None"},
            ],
        },
        "TransactWriteItems",
    )

    with pytest.raises(ClientError) as exc_info:
        DynamoDBInvitationRepository._raise_transaction_error(
            original_error,
            actor_check_index=0,
        )

    assert exc_info.value is original_error
