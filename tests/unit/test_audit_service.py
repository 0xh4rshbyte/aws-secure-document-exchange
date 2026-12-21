import asyncio
from unittest.mock import AsyncMock, MagicMock

import pytest
from fastapi import HTTPException

from app.core.authorization import TenantMembership, TenantRole
from app.schemas.workflow import AuditEventListResponse
from app.services import audit


@pytest.fixture
def submitter():
    return TenantMembership(
        user_id="user-a",
        tenant_id="tenant-a",
        role=TenantRole.SUBMITTER,
        status="ACTIVE",
    )


@pytest.fixture
def submission_repository():
    return MagicMock()


@pytest.fixture
def audit_repository():
    repo = MagicMock()
    repo.list_submission_events.return_value = {
        "Items": [
            {
                "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
                "SK": "EVENT#2026-11-12T12:00:00Z#event-123",
                "GSI1PK": "TENANT#tenant-a",
                "GSI1SK": "EVENT#2026-11-12T10:00:00Z#event-123",
                "event_id": "event-123",
                "event_type": "SUBMISSION_STATUS_CHANGED",
                "tenant_id": "tenant-a",
                "submission_id": "submission-123",
                "entity_type": "AUDIT_EVENT",
                "actor_id": "user-a",
                "actor_role": "SUBMITTER",
                "previous_status": "DRAFT",
                "new_status": "SUBMITTED",
                "previous_version": 1,
                "new_version": 2,
                "timestamp": "2026-11-12T12:00:00Z",
                "request_id": "request-123",
            }
        ]
    }
    return repo


def run_async(coroutine):
    return asyncio.run(coroutine)


def test_authorization_occurs_before_audit_query(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
):
    authorization = AsyncMock(return_value=MagicMock())

    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        authorization,
    )

    result = run_async(
        audit.get_submission_audit_history(
            tenant_id="tenant-a",
            submission_id="submission-123",
            membership=submitter,
            submission_repository=submission_repository,
            audit_repository=audit_repository,
        )
    )

    authorization.assert_awaited_once()

    audit_repository.list_submission_events.assert_called_once_with(
        "tenant-a",
        "submission-123",
        20,
        None,
    )

    assert isinstance(result, AuditEventListResponse)
    assert len(result.items) == 1
    assert result.items[0].event_id == "event-123"


def test_authorization_failure_prevents_audit_query(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
):
    authorization = AsyncMock(
        side_effect=HTTPException(
            status_code=404,
            detail="Submission not found",
        )
    )

    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        authorization,
    )

    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_submission_audit_history(
                tenant_id="tenant-a",
                submission_id="submission-123",
                membership=submitter,
                submission_repository=submission_repository,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 404
    audit_repository.list_submission_events.assert_not_called()


def test_tenant_mismatch_prevents_authorization_and_query(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
):
    authorization = AsyncMock()

    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        authorization,
    )

    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_submission_audit_history(
                tenant_id="tenant-b",
                submission_id="submission-123",
                membership=submitter,
                submission_repository=submission_repository,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 403
    authorization.assert_not_awaited()
    audit_repository.list_submission_events.assert_not_called()


@pytest.mark.parametrize(
    "cursor",
    [
        "",
        "not-valid-base64!",
        "e30",
        "eyJQSyI6ICJ3cm9uZyIsICJTSyI6ICJFVkVOVCN4In0",
    ],
)
def test_invalid_cursor_is_rejected(
    cursor,
):
    with pytest.raises(HTTPException) as exc:
        audit.decode_audit_cursor(
            cursor,
            "tenant-a",
            "submission-123",
        )

    assert exc.value.status_code == 400


def test_cursor_cannot_reference_another_submission():
    cursor = audit.encode_audit_cursor(
        {
            "PK": "TENANT#tenant-b#SUBMISSION#submission-999",
            "SK": "EVENT#2026-11-12T12:00:00Z#event-123",
        }
    )

    with pytest.raises(HTTPException) as exc:
        audit.decode_audit_cursor(
            cursor,
            "tenant-a",
            "submission-123",
        )

    assert exc.value.status_code == 400


def test_cursor_round_trip():
    original = {
        "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
        "SK": "EVENT#2026-11-12T12:00:00Z#event-123",
    }

    encoded = audit.encode_audit_cursor(original)

    decoded = audit.decode_audit_cursor(
        encoded,
        "tenant-a",
        "submission-123",
    )

    assert decoded == original


def test_next_cursor_is_returned(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
):
    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        AsyncMock(return_value=MagicMock()),
    )

    last_key = {
        "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
        "SK": "EVENT#2026-11-12T12:00:00Z#event-123",
    }

    audit_repository.list_submission_events.return_value["LastEvaluatedKey"] = last_key

    result = run_async(
        audit.get_submission_audit_history(
            tenant_id="tenant-a",
            submission_id="submission-123",
            membership=submitter,
            submission_repository=submission_repository,
            audit_repository=audit_repository,
        )
    )

    assert result.next_cursor is not None

    assert (
        audit.decode_audit_cursor(
            result.next_cursor,
            "tenant-a",
            "submission-123",
        )
        == last_key
    )


def test_invalid_audit_event_data_is_rejected(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
):
    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        AsyncMock(return_value=MagicMock()),
    )

    audit_repository.list_submission_events.return_value = {
        "Items": [
            {
                "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
                "SK": "EVENT#2026-11-12T12:00:00Z#event-123",
                "GSI1PK": "TENANT#tenant-a",
                "GSI1SK": "EVENT#2026-11-12T10:00:00Z#event-123",
                "event_id": "event-123",
                "event_type": "SUBMISSION_STATUS_CHANGED",
                "tenant_id": "tenant-b",
                "submission_id": "submission-123",
                "entity_type": "AUDIT_EVENT",
                "actor_id": "user-a",
                "actor_role": "SUBMITTER",
                "previous_status": "DRAFT",
                "new_status": "SUBMITTED",
                "previous_version": 1,
                "new_version": 2,
                "timestamp": "2026-11-12T12:00:00Z",
                "request_id": "request-123",
            }
        ]
    }

    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_submission_audit_history(
                tenant_id="tenant-a",
                submission_id="submission-123",
                membership=submitter,
                submission_repository=submission_repository,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 500


def test_audit_cursor_is_passed_to_repository(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
):
    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        AsyncMock(return_value=MagicMock()),
    )

    cursor_data = {
        "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
        "SK": "EVENT#2026-11-12T12:00:00Z#event-123",
    }

    cursor = audit.encode_audit_cursor(cursor_data)

    run_async(
        audit.get_submission_audit_history(
            tenant_id="tenant-a",
            submission_id="submission-123",
            membership=submitter,
            submission_repository=submission_repository,
            audit_repository=audit_repository,
            limit=10,
            cursor=cursor,
        )
    )

    audit_repository.list_submission_events.assert_called_once_with(
        "tenant-a",
        "submission-123",
        10,
        cursor_data,
    )


@pytest.mark.parametrize(
    "invalid_result",
    [
        None,
        [],
        "invalid",
        {"Items": {}},
        {"Items": "invalid"},
    ],
)
def test_malformed_repository_response_is_rejected(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
    invalid_result,
):
    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        AsyncMock(return_value=MagicMock()),
    )
    audit_repository.list_submission_events.return_value = invalid_result

    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_submission_audit_history(
                tenant_id="tenant-a",
                submission_id="submission-123",
                membership=submitter,
                submission_repository=submission_repository,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 500


@pytest.mark.parametrize(
    "invalid_item",
    [
        None,
        [],
        "invalid",
        {},
    ],
)
def test_malformed_audit_item_is_rejected(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
    invalid_item,
):
    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        AsyncMock(return_value=MagicMock()),
    )
    audit_repository.list_submission_events.return_value = {
        "Items": [invalid_item],
    }

    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_submission_audit_history(
                tenant_id="tenant-a",
                submission_id="submission-123",
                membership=submitter,
                submission_repository=submission_repository,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 500


@pytest.mark.parametrize(
    "key_changes",
    [
        {"PK": "TENANT#tenant-b#SUBMISSION#submission-123"},
        {"SK": "EVENT#2026-11-12T12:00:00Z#another-event"},
        {"SK": "OTHER#2026-11-12T12:00:00Z#event-123"},
        {"SK": "EVENT##event-123"},
        {"SK": "EVENT#2026-11-12T12:00:00Z#"},
    ],
)
def test_audit_event_key_must_match_event_identity(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
    key_changes,
):
    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        AsyncMock(return_value=MagicMock()),
    )

    item = dict(audit_repository.list_submission_events.return_value["Items"][0])
    item.update(key_changes)

    audit_repository.list_submission_events.return_value = {
        "Items": [item],
    }

    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_submission_audit_history(
                tenant_id="tenant-a",
                submission_id="submission-123",
                membership=submitter,
                submission_repository=submission_repository,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 500


@pytest.mark.parametrize(
    "invalid_key",
    [
        {},
        {
            "PK": "TENANT#tenant-b#SUBMISSION#submission-123",
            "SK": "EVENT#2026-11-12T12:00:00Z#event-123",
        },
        {"PK": "TENANT#tenant-a#SUBMISSION#submission-123", "SK": "OTHER#event-123"},
        {"PK": "TENANT#tenant-a#SUBMISSION#submission-123", "SK": "EVENT##event-123"},
        {
            "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
            "SK": "EVENT#2026-11-12T12:00:00Z#",
        },
    ],
)
def test_invalid_last_evaluated_key_is_rejected(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
    invalid_key,
):
    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        AsyncMock(return_value=MagicMock()),
    )

    audit_repository.list_submission_events.return_value = {
        "Items": [],
        "LastEvaluatedKey": invalid_key,
    }

    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_submission_audit_history(
                tenant_id="tenant-a",
                submission_id="submission-123",
                membership=submitter,
                submission_repository=submission_repository,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 500


@pytest.mark.parametrize("limit", [0, -1, 101, True, 1.5, "20", None])
def test_invalid_audit_limit_is_rejected_before_repository_query(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
    limit,
):
    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        AsyncMock(return_value=MagicMock()),
    )

    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_submission_audit_history(
                tenant_id="tenant-a",
                submission_id="submission-123",
                membership=submitter,
                submission_repository=submission_repository,
                audit_repository=audit_repository,
                limit=limit,
            )
        )

    assert exc.value.status_code == 422
    audit_repository.list_submission_events.assert_not_called()


def test_valid_audit_limit_boundaries_are_accepted(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
):
    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        AsyncMock(return_value=MagicMock()),
    )

    for limit in (1, 100):
        run_async(
            audit.get_submission_audit_history(
                tenant_id="tenant-a",
                submission_id="submission-123",
                membership=submitter,
                submission_repository=submission_repository,
                audit_repository=audit_repository,
                limit=limit,
            )
        )

    assert audit_repository.list_submission_events.call_count == 2


def test_missing_last_evaluated_key_means_no_next_page(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
):
    monkeypatch.setattr(
        audit,
        "get_authorized_submission",
        AsyncMock(return_value=MagicMock()),
    )

    audit_repository.list_submission_events.return_value = {
        "Items": [],
        "LastEvaluatedKey": None,
    }

    result = run_async(
        audit.get_submission_audit_history(
            tenant_id="tenant-a",
            submission_id="submission-123",
            membership=submitter,
            submission_repository=submission_repository,
            audit_repository=audit_repository,
        )
    )

    assert result.items == []
    assert result.next_cursor is None


@pytest.fixture
def tenant_admin():
    return TenantMembership(
        user_id="admin-a",
        tenant_id="tenant-a",
        role=TenantRole.TENANT_ADMIN,
        status="ACTIVE",
    )


def tenant_submission_event():
    timestamp = "2026-11-12T12:00:00Z"
    event_id = "event-123"

    return {
        "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
        "SK": f"EVENT#{timestamp}#{event_id}",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": f"EVENT#{timestamp}#{event_id}",
        "entity_type": "AUDIT_EVENT",
        "event_id": event_id,
        "event_type": "SUBMISSION_STATUS_CHANGED",
        "tenant_id": "tenant-a",
        "submission_id": "submission-123",
        "actor_id": "user-a",
        "actor_role": "SUBMITTER",
        "previous_status": "DRAFT",
        "new_status": "SUBMITTED",
        "previous_version": 1,
        "new_version": 2,
        "timestamp": timestamp,
        "request_id": "request-123",
    }


def tenant_membership_event():
    timestamp = "2026-11-12T13:00:00Z"
    event_id = "event-membership-123"

    return {
        "PK": "TENANT#tenant-a#MEMBERSHIP#user-b",
        "SK": f"EVENT#{timestamp}#{event_id}",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": f"EVENT#{timestamp}#{event_id}",
        "entity_type": "AUDIT_EVENT",
        "event_id": event_id,
        "event_type": "MEMBERSHIP_ROLE_CHANGED",
        "tenant_id": "tenant-a",
        "target_user_id": "user-b",
        "actor_id": "admin-a",
        "actor_role": "TENANT_ADMIN",
        "previous_role": "SUBMITTER",
        "new_role": "REVIEWER",
        "timestamp": timestamp,
        "request_id": "request-456",
    }


def tenant_admin_provisioned_event():
    timestamp = "2026-12-01T10:00:00Z"
    event_id = "event-admin-provisioned-123"

    return {
        "PK": "TENANT#tenant-a#MEMBERSHIP#user-admin",
        "SK": f"EVENT#{timestamp}#{event_id}",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": f"EVENT#{timestamp}#{event_id}",
        "entity_type": "AUDIT_EVENT",
        "event_id": event_id,
        "event_type": "TENANT_ADMIN_PROVISIONED",
        "tenant_id": "tenant-a",
        "target_user_id": "user-admin",
        "actor_id": "arn:aws:iam::117088935455:role/TenantProvisioner",
        "actor_role": "PROVISIONING_OPERATOR",
        "new_role": "TENANT_ADMIN",
        "new_status": "ACTIVE",
        "timestamp": timestamp,
        "request_id": "request-provision-123",
    }


def test_tenant_admin_provisioning_audit_event_is_accepted():
    event = tenant_admin_provisioned_event()

    result = audit._validate_tenant_audit_event(event, "tenant-a")

    assert result == event


@pytest.mark.parametrize(
    ("field", "invalid_value"),
    [
        ("actor_role", "TENANT_ADMIN"),
        ("new_role", "SUBMITTER"),
        ("new_status", "INACTIVE"),
    ],
)
def test_invalid_tenant_admin_provisioning_event_is_rejected(
    field,
    invalid_value,
):
    event = tenant_admin_provisioned_event()
    event[field] = invalid_value

    with pytest.raises(ValueError):
        audit._validate_tenant_audit_event(event, "tenant-a")


def test_tenant_admin_provisioning_event_cannot_cross_tenants():
    event = tenant_admin_provisioned_event()
    event["tenant_id"] = "tenant-b"

    with pytest.raises(ValueError):
        audit._validate_tenant_audit_event(event, "tenant-a")


def test_tenant_admin_provisioning_event_requires_matching_partition():
    event = tenant_admin_provisioned_event()
    event["PK"] = "TENANT#tenant-a#MEMBERSHIP#another-user"

    with pytest.raises(ValueError):
        audit._validate_tenant_audit_event(event, "tenant-a")


def test_tenant_admin_can_retrieve_mixed_audit_events(
    tenant_admin,
    audit_repository,
):
    audit_repository.list_tenant_events.return_value = {
        "Items": [
            tenant_submission_event(),
            tenant_membership_event(),
        ],
    }

    result = run_async(
        audit.get_tenant_audit_history(
            tenant_id="tenant-a",
            membership=tenant_admin,
            audit_repository=audit_repository,
        )
    )

    assert len(result.items) == 2
    assert result.items[0].event_type == "SUBMISSION_STATUS_CHANGED"
    assert result.items[1].event_type == "MEMBERSHIP_ROLE_CHANGED"

    audit_repository.list_tenant_events.assert_called_once_with(
        "tenant-a",
        20,
        None,
    )


def test_non_admin_cannot_retrieve_tenant_audit_events(
    submitter,
    audit_repository,
):
    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_tenant_audit_history(
                tenant_id="tenant-a",
                membership=submitter,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 403
    audit_repository.list_tenant_events.assert_not_called()


def test_tenant_mismatch_prevents_tenant_audit_query(
    tenant_admin,
    audit_repository,
):
    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_tenant_audit_history(
                tenant_id="tenant-b",
                membership=tenant_admin,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 403
    audit_repository.list_tenant_events.assert_not_called()


def test_inactive_tenant_admin_cannot_retrieve_audit_events(
    audit_repository,
):
    inactive_admin = TenantMembership(
        user_id="admin-a",
        tenant_id="tenant-a",
        role=TenantRole.TENANT_ADMIN,
        status="INACTIVE",
    )

    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_tenant_audit_history(
                tenant_id="tenant-a",
                membership=inactive_admin,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 403
    audit_repository.list_tenant_events.assert_not_called()


def test_tenant_audit_cursor_round_trip():
    original = {
        "PK": "TENANT#tenant-a#MEMBERSHIP#user-b",
        "SK": "EVENT#2026-11-12T13:00:00Z#event-123",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": "EVENT#2026-11-12T13:00:00Z#event-123",
    }

    encoded = audit.encode_audit_cursor(original)

    decoded = audit.decode_tenant_audit_cursor(
        encoded,
        "tenant-a",
    )

    assert decoded == original


def test_tenant_audit_cursor_cannot_cross_tenant():
    cursor = audit.encode_audit_cursor(
        {
            "PK": "TENANT#tenant-b#SUBMISSION#submission-123",
            "SK": "EVENT#2026-11-12T12:00:00Z#event-123",
            "GSI1PK": "TENANT#tenant-b",
            "GSI1SK": "EVENT#2026-11-12T12:00:00Z#event-123",
        }
    )

    with pytest.raises(HTTPException) as exc:
        audit.decode_tenant_audit_cursor(cursor, "tenant-a")

    assert exc.value.status_code == 400


def test_tenant_audit_pagination_passes_cursor_to_repository(
    tenant_admin,
    audit_repository,
):
    last_key = {
        "PK": "TENANT#tenant-a#MEMBERSHIP#user-b",
        "SK": "EVENT#2026-11-12T13:00:00Z#event-123",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": "EVENT#2026-11-12T13:00:00Z#event-123",
    }

    audit_repository.list_tenant_events.return_value = {
        "Items": [],
        "LastEvaluatedKey": last_key,
    }

    result = run_async(
        audit.get_tenant_audit_history(
            tenant_id="tenant-a",
            membership=tenant_admin,
            audit_repository=audit_repository,
            limit=10,
        )
    )

    assert result.next_cursor is not None
    assert (
        audit.decode_tenant_audit_cursor(
            result.next_cursor,
            "tenant-a",
        )
        == last_key
    )

    audit_repository.list_tenant_events.assert_called_once_with(
        "tenant-a",
        10,
        None,
    )


@pytest.mark.parametrize(
    "limit",
    [0, -1, 101, True, 1.5, "20"],
)
def test_invalid_tenant_audit_limit_is_rejected(
    tenant_admin,
    audit_repository,
    limit,
):
    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_tenant_audit_history(
                tenant_id="tenant-a",
                membership=tenant_admin,
                audit_repository=audit_repository,
                limit=limit,
            )
        )

    assert exc.value.status_code == 422
    audit_repository.list_tenant_events.assert_not_called()


@pytest.mark.parametrize(
    "key_changes",
    [
        {"GSI1PK": "TENANT#tenant-b"},
        {"GSI1SK": "EVENT#2026-11-12T13:00:00Z#different-event"},
        {"PK": "TENANT#tenant-b#MEMBERSHIP#user-b"},
        {"SK": "EVENT#2026-11-12T13:00:00Z#different-event"},
    ],
)
def test_tenant_audit_event_key_must_match_identity(
    tenant_admin,
    audit_repository,
    key_changes,
):
    event = tenant_membership_event()
    event.update(key_changes)

    audit_repository.list_tenant_events.return_value = {
        "Items": [event],
    }

    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_tenant_audit_history(
                tenant_id="tenant-a",
                membership=tenant_admin,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 500


def _new_submission_audit_event(event_type):
    timestamp = "2026-11-24T12:00:00Z"
    event_id = f"event-{event_type.lower()}"

    event = {
        "PK": "TENANT#tenant-a#SUBMISSION#submission-123",
        "SK": f"EVENT#{timestamp}#{event_id}",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": f"EVENT#{timestamp}#{event_id}",
        "entity_type": "AUDIT_EVENT",
        "event_id": event_id,
        "event_type": event_type,
        "tenant_id": "tenant-a",
        "submission_id": "submission-123",
        "actor_id": "user-a",
        "actor_role": "SUBMITTER",
        "timestamp": timestamp,
        "request_id": "request-123",
    }

    if event_type in {
        "DOCUMENT_UPLOAD_RESERVED",
        "DOCUMENT_UPLOAD_COMPLETED",
    }:
        event.update(
            {
                "document_id": "document-456",
                "size_bytes": 1024,
                "content_type": "application/pdf",
            }
        )

    elif event_type == "DOCUMENT_DOWNLOAD_AUTHORIZED":
        event.update(
            {
                "document_id": "document-456",
            }
        )

    return event


@pytest.mark.parametrize(
    "event_type",
    [
        "SUBMISSION_CREATED",
        "DOCUMENT_UPLOAD_RESERVED",
        "DOCUMENT_UPLOAD_COMPLETED",
        "DOCUMENT_DOWNLOAD_AUTHORIZED",
    ],
)
def test_new_document_audit_events_are_validated(
    tenant_admin,
    audit_repository,
    event_type,
):
    event = _new_submission_audit_event(event_type)
    audit_repository.list_tenant_events.return_value = {
        "Items": [event],
    }

    result = run_async(
        audit.get_tenant_audit_history(
            tenant_id="tenant-a",
            membership=tenant_admin,
            audit_repository=audit_repository,
        )
    )

    assert len(result.items) == 1
    assert result.items[0].event_type == event_type


@pytest.mark.parametrize(
    ("event_type", "field", "invalid_value"),
    [
        ("SUBMISSION_CREATED", "actor_role", "REVIEWER"),
        ("DOCUMENT_UPLOAD_RESERVED", "actor_role", "TENANT_ADMIN"),
        ("DOCUMENT_UPLOAD_COMPLETED", "actor_role", "REVIEWER"),
        ("DOCUMENT_DOWNLOAD_AUTHORIZED", "actor_role", "TENANT_ADMIN"),
        ("DOCUMENT_UPLOAD_RESERVED", "document_id", ""),
        ("DOCUMENT_UPLOAD_COMPLETED", "document_id", ""),
        ("DOCUMENT_DOWNLOAD_AUTHORIZED", "document_id", ""),
        ("DOCUMENT_UPLOAD_RESERVED", "size_bytes", True),
        ("DOCUMENT_UPLOAD_COMPLETED", "size_bytes", 0),
        ("DOCUMENT_UPLOAD_RESERVED", "size_bytes", 10 * 1024 * 1024 + 1),
        ("DOCUMENT_UPLOAD_COMPLETED", "content_type", "text/plain"),
        ("DOCUMENT_UPLOAD_RESERVED", "content_type", "image/gif"),
    ],
)
def test_new_submission_audit_events_reject_invalid_fields(
    tenant_admin,
    audit_repository,
    event_type,
    field,
    invalid_value,
):
    event = _new_submission_audit_event(event_type)
    event[field] = invalid_value

    audit_repository.list_tenant_events.return_value = {
        "Items": [event],
    }

    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_tenant_audit_history(
                tenant_id="tenant-a",
                membership=tenant_admin,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 500


@pytest.mark.parametrize(
    "event_type",
    [
        "SUBMISSION_CREATED",
        "DOCUMENT_UPLOAD_RESERVED",
        "DOCUMENT_UPLOAD_COMPLETED",
        "DOCUMENT_DOWNLOAD_AUTHORIZED",
    ],
)
def test_new_submission_audit_events_reject_wrong_partition(
    tenant_admin,
    audit_repository,
    event_type,
):
    event = _new_submission_audit_event(event_type)
    event["PK"] = "TENANT#tenant-b#SUBMISSION#submission-123"

    audit_repository.list_tenant_events.return_value = {
        "Items": [event],
    }

    with pytest.raises(HTTPException) as exc:
        run_async(
            audit.get_tenant_audit_history(
                tenant_id="tenant-a",
                membership=tenant_admin,
                audit_repository=audit_repository,
            )
        )

    assert exc.value.status_code == 500


@pytest.mark.parametrize(
    "event_type",
    [
        "SUBMISSION_CREATED",
        "DOCUMENT_UPLOAD_RESERVED",
        "DOCUMENT_UPLOAD_COMPLETED",
        "DOCUMENT_DOWNLOAD_AUTHORIZED",
    ],
)
def test_new_events_are_supported_in_submission_audit_history(
    submitter,
    submission_repository,
    audit_repository,
    monkeypatch,
    event_type,
):
    authorization = AsyncMock(return_value=MagicMock())
    monkeypatch.setattr(audit, "get_authorized_submission", authorization)

    event = _new_submission_audit_event(event_type)
    audit_repository.list_submission_events.return_value = {
        "Items": [event],
    }

    result = run_async(
        audit.get_submission_audit_history(
            tenant_id="tenant-a",
            submission_id="submission-123",
            membership=submitter,
            submission_repository=submission_repository,
            audit_repository=audit_repository,
        )
    )

    assert len(result.items) == 1
    assert result.items[0].event_type == event_type
    authorization.assert_awaited_once()


def tenant_invitation_event(event_type="INVITATION_CREATED"):
    timestamp = "2026-12-01T12:00:00Z"
    event_id = "event-invitation-123"
    invitation_id = "invitation-123"

    if event_type == "INVITATION_ACCEPTED":
        actor_id = "user-b"
        actor_role = "SUBMITTER"
    else:
        actor_id = "admin-a"
        actor_role = "TENANT_ADMIN"

    return {
        "PK": f"TENANT#tenant-a#INVITATION#{invitation_id}",
        "SK": f"EVENT#{timestamp}#{event_id}",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": f"EVENT#{timestamp}#{event_id}",
        "entity_type": "AUDIT_EVENT",
        "event_id": event_id,
        "event_type": event_type,
        "tenant_id": "tenant-a",
        "invitation_id": invitation_id,
        "email": "member@example.com",
        "role": "SUBMITTER",
        "actor_id": actor_id,
        "actor_role": actor_role,
        "timestamp": timestamp,
        "request_id": "request-invitation-123",
    }


@pytest.mark.parametrize(
    "event_type",
    [
        "INVITATION_CREATED",
        "INVITATION_REVOKED",
        "INVITATION_ACCEPTED",
    ],
)
def test_tenant_invitation_audit_events_are_accepted(event_type):
    event = tenant_invitation_event(event_type)

    result = audit._validate_tenant_audit_event(event, "tenant-a")

    assert result == event


@pytest.mark.parametrize(
    ("event_type", "actor_role"),
    [
        ("INVITATION_CREATED", "SUBMITTER"),
        ("INVITATION_REVOKED", "REVIEWER"),
        ("INVITATION_ACCEPTED", "TENANT_ADMIN"),
    ],
)
def test_tenant_invitation_audit_rejects_invalid_actor_roles(
    event_type,
    actor_role,
):
    event = tenant_invitation_event(event_type)
    event["actor_role"] = actor_role

    with pytest.raises(ValueError):
        audit._validate_tenant_audit_event(event, "tenant-a")


@pytest.mark.parametrize(
    "sensitive_field",
    ["token", "raw_token", "token_hash", "invitation_token"],
)
def test_tenant_invitation_audit_rejects_token_material(sensitive_field):
    event = tenant_invitation_event()
    event[sensitive_field] = "must-not-be-recorded"

    with pytest.raises(ValueError, match="Sensitive invitation token"):
        audit._validate_tenant_audit_event(event, "tenant-a")


def test_tenant_invitation_audit_rejects_cross_tenant_partition():
    event = tenant_invitation_event()
    event["PK"] = "TENANT#tenant-b#INVITATION#invitation-123"

    with pytest.raises(ValueError, match="partition key mismatch"):
        audit._validate_tenant_audit_event(event, "tenant-a")


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("invitation_id", ""),
        ("invitation_id", "x" * 129),
        ("invitation_id", " invitation-123"),
        ("invitation_id", "invitation-123 "),
        ("email", "Member@example.com"),
        ("email", " member@example.com"),
        ("email", "member@example.com "),
        ("email", "memberexample.com"),
        ("email", "member@@example.com"),
        ("email", "member@"),
        ("email", "@example.com"),
        ("email", "member @example.com"),
        ("actor_id", ""),
        ("actor_id", "   "),
    ],
)
def test_tenant_invitation_audit_rejects_invalid_metadata(field, value):
    event = tenant_invitation_event()
    event[field] = value

    with pytest.raises(ValueError):
        audit._validate_tenant_audit_event(event, "tenant-a")


def test_tenant_invitation_audit_rejects_missing_actor_id():
    event = tenant_invitation_event()
    event.pop("actor_id")

    with pytest.raises(ValueError, match="actor identity"):
        audit._validate_tenant_audit_event(event, "tenant-a")


def test_tenant_invitation_audit_cursor_round_trip():
    original = {
        "PK": "TENANT#tenant-a#INVITATION#invitation-123",
        "SK": "EVENT#2026-12-01T12:00:00Z#event-invitation-123",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": "EVENT#2026-12-01T12:00:00Z#event-invitation-123",
    }

    encoded = audit.encode_audit_cursor(original)
    decoded = audit.decode_tenant_audit_cursor(encoded, "tenant-a")

    assert decoded == original
