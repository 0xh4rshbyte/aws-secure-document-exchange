import hashlib
from unittest.mock import MagicMock

import pytest
from fastapi import HTTPException

import app.services.invitations as service
from app.core.authorization import TenantMembership, TenantRole
from app.repositories.invitations import (
    InvitationActorAuthorizationError,
    InvitationStateConflictError,
)
from app.schemas.invitations import (
    AcceptInvitationRequest,
    CreateInvitationRequest,
)

USER_ID = "admin-user-123"
TENANT_ID = "tenant-123"
RAW_TOKEN = "A" * 43


@pytest.fixture
def anyio_backend():
    return "asyncio"


NOW = 1_800_000_000
TIMESTAMP = "2026-12-02T10:00:00Z"


@pytest.fixture
def membership():
    return TenantMembership(
        user_id=USER_ID,
        tenant_id=TENANT_ID,
        role=TenantRole.TENANT_ADMIN,
        status="ACTIVE",
    )


@pytest.fixture
def repository():
    return MagicMock()


@pytest.fixture
def pending_invitation():
    return {
        "entity_type": "INVITATION",
        "invitation_id": "invitation-123",
        "tenant_id": TENANT_ID,
        "email": "user@example.com",
        "role": "REVIEWER",
        "status": "PENDING",
        "created_at": TIMESTAMP,
        "expires_at": NOW + 3600,
        "created_by": USER_ID,
        "token_hash": hashlib.sha256(RAW_TOKEN.encode()).hexdigest(),
        "PK": f"TOKEN#{hashlib.sha256(RAW_TOKEN.encode()).hexdigest()}",
        "SK": "INVITATION",
    }


@pytest.fixture
def freeze_service_clock(monkeypatch):
    monkeypatch.setattr(service.time, "time", lambda: NOW)
    monkeypatch.setattr(service, "_timestamp", lambda: TIMESTAMP)


@pytest.mark.anyio
async def test_create_invitation_returns_raw_token_and_persists_hash(
    membership, repository, monkeypatch, freeze_service_clock
):
    monkeypatch.setattr(service.secrets, "token_urlsafe", lambda _: RAW_TOKEN)
    monkeypatch.setattr(service, "uuid4", lambda: "invitation-123")

    request = CreateInvitationRequest(
        email="  User@Example.com ",
        role="REVIEWER",
        expires_in_hours=24,
    )

    response = await service.create_invitation(
        membership=membership,
        request=request,
        repository=repository,
    )

    assert response.token == RAW_TOKEN
    assert response.email == "user@example.com"
    assert response.status == "PENDING"
    assert response.expires_at == NOW + 86400

    repository.create_invitation.assert_called_once()

    token_item, index_item, actor_id, audit = (
        repository.create_invitation.call_args.args
    )

    expected_hash = hashlib.sha256(RAW_TOKEN.encode()).hexdigest()

    assert token_item["token_hash"] == expected_hash
    assert token_item["PK"] == f"TOKEN#{expected_hash}"
    assert token_item["SK"] == "INVITATION"

    assert index_item["token_hash"] == expected_hash
    assert index_item["PK"] == "INVITATION#invitation-123"
    assert index_item["GSI1PK"] == f"TENANT#{TENANT_ID}"

    assert actor_id == USER_ID
    assert audit["event_type"] == "INVITATION_CREATED"
    assert audit["actor_id"] == USER_ID

    assert "token" not in audit
    assert "raw_token" not in audit
    assert "token_hash" not in audit
    assert RAW_TOKEN not in repr(audit)


@pytest.mark.anyio
async def test_create_invitation_maps_actor_authorization_failure(
    membership, repository, monkeypatch, freeze_service_clock
):
    monkeypatch.setattr(service.secrets, "token_urlsafe", lambda _: RAW_TOKEN)
    repository.create_invitation.side_effect = InvitationActorAuthorizationError()

    request = CreateInvitationRequest(
        email="user@example.com",
        role="SUBMITTER",
    )

    with pytest.raises(HTTPException) as exc:
        await service.create_invitation(
            membership=membership,
            request=request,
            repository=repository,
        )

    assert exc.value.status_code == 403


@pytest.mark.anyio
async def test_create_invitation_maps_transaction_conflict(
    membership, repository, monkeypatch, freeze_service_clock
):
    monkeypatch.setattr(service.secrets, "token_urlsafe", lambda _: RAW_TOKEN)
    repository.create_invitation.side_effect = InvitationStateConflictError()

    request = CreateInvitationRequest(
        email="user@example.com",
        role="SUBMITTER",
    )

    with pytest.raises(HTTPException) as exc:
        await service.create_invitation(
            membership=membership,
            request=request,
            repository=repository,
        )

    assert exc.value.status_code == 409


@pytest.mark.anyio
async def test_list_invitations_returns_safe_items_and_cursor(membership, repository):
    last_key = {
        "PK": "INVITATION#invitation-123",
        "SK": f"TENANT#{TENANT_ID}",
        "GSI1PK": f"TENANT#{TENANT_ID}",
        "GSI1SK": "CREATED#2026-12-02T10:00:00Z#INVITATION#invitation-123",
    }

    repository.list_tenant_invitations.return_value = {
        "items": [
            {
                "invitation_id": "invitation-123",
                "tenant_id": TENANT_ID,
                "email": "user@example.com",
                "role": "REVIEWER",
                "status": "PENDING",
                "created_by": USER_ID,
                "created_at": TIMESTAMP,
                "expires_at": NOW + 3600,
                "token_hash": "must-not-be-returned",
            }
        ],
        "last_evaluated_key": last_key,
    }

    response = await service.list_invitations(
        membership=membership,
        repository=repository,
        limit=25,
        cursor=None,
    )

    assert len(response.items) == 1
    assert response.items[0].invitation_id == "invitation-123"
    assert response.items[0].email == "user@example.com"
    assert response.next_cursor is not None

    serialized = response.model_dump_json()
    assert "token_hash" not in serialized
    assert "must-not-be-returned" not in serialized

    repository.list_tenant_invitations.assert_called_once_with(TENANT_ID, 25, None)


@pytest.mark.anyio
async def test_list_invitations_rejects_cursor_from_another_tenant(
    membership, repository
):
    foreign_key = {
        "PK": "INVITATION#foreign",
        "SK": "TENANT#another-tenant",
        "GSI1PK": "TENANT#another-tenant",
        "GSI1SK": "CREATED#2026-12-02#INVITATION#foreign",
    }

    cursor = service._encode_cursor(foreign_key)

    with pytest.raises(HTTPException) as exc:
        await service.list_invitations(
            membership=membership,
            repository=repository,
            limit=25,
            cursor=cursor,
        )

    assert exc.value.status_code == 400
    repository.list_tenant_invitations.assert_not_called()


@pytest.mark.anyio
async def test_list_invitations_rejects_malformed_cursor(membership, repository):
    with pytest.raises(HTTPException) as exc:
        await service.list_invitations(
            membership=membership,
            repository=repository,
            limit=25,
            cursor="not-a-valid-cursor",
        )

    assert exc.value.status_code == 400
    repository.list_tenant_invitations.assert_not_called()


@pytest.mark.anyio
async def test_revoke_invitation_success(membership, repository, freeze_service_clock):
    repository.get_invitation_by_id.return_value = {
        "invitation_id": "invitation-123",
        "tenant_id": TENANT_ID,
        "email": "user@example.com",
        "role": "REVIEWER",
        "status": "PENDING",
    }

    response = await service.revoke_invitation(
        membership=membership,
        invitation_id="invitation-123",
        repository=repository,
    )

    assert response.status == "REVOKED"
    assert response.tenant_id == TENANT_ID

    repository.revoke_invitation.assert_called_once()

    args = repository.revoke_invitation.call_args.args

    assert args[0] == "invitation-123"
    assert args[1] == TENANT_ID
    assert args[2] == USER_ID
    assert args[3] == NOW
    assert args[5]["event_type"] == "INVITATION_REVOKED"


@pytest.mark.anyio
async def test_revoke_invitation_returns_404_for_unknown_invitation(
    membership, repository
):
    repository.get_invitation_by_id.return_value = None

    with pytest.raises(HTTPException) as exc:
        await service.revoke_invitation(
            membership=membership,
            invitation_id="missing",
            repository=repository,
        )

    assert exc.value.status_code == 404
    repository.revoke_invitation.assert_not_called()


@pytest.mark.anyio
async def test_revoke_invitation_maps_state_conflict(
    membership, repository, freeze_service_clock
):
    repository.get_invitation_by_id.return_value = {
        "invitation_id": "invitation-123",
        "tenant_id": TENANT_ID,
        "email": "user@example.com",
        "role": "REVIEWER",
        "status": "PENDING",
    }
    repository.revoke_invitation.side_effect = InvitationStateConflictError()

    with pytest.raises(HTTPException) as exc:
        await service.revoke_invitation(
            membership=membership,
            invitation_id="invitation-123",
            repository=repository,
        )

    assert exc.value.status_code == 409


@pytest.mark.anyio
async def test_accept_invitation_creates_membership_from_invitation_role(
    repository, pending_invitation, freeze_service_clock
):
    repository.get_invitation.return_value = pending_invitation

    response = await service.accept_invitation(
        user_id="joining-user",
        verified_email="USER@example.com",
        request=AcceptInvitationRequest(token=RAW_TOKEN),
        repository=repository,
    )

    assert response.tenant_id == TENANT_ID
    assert response.role == "REVIEWER"
    assert response.status == "ACTIVE"

    repository.get_invitation.assert_called_once_with(
        hashlib.sha256(RAW_TOKEN.encode()).hexdigest()
    )

    repository.accept_invitation.assert_called_once()

    invitation, membership, now_epoch, accepted_at, audit = (
        repository.accept_invitation.call_args.args
    )

    assert invitation == pending_invitation
    assert membership["user_id"] == "joining-user"
    assert membership["tenant_id"] == TENANT_ID
    assert membership["role"] == "REVIEWER"
    assert membership["status"] == "ACTIVE"
    assert membership["PK"] == "USER#joining-user"
    assert membership["SK"] == f"TENANT#{TENANT_ID}"
    assert now_epoch == NOW
    assert accepted_at == TIMESTAMP
    assert audit["actor_id"] == "joining-user"
    assert audit["event_type"] == "INVITATION_ACCEPTED"
    assert audit["role"] == "REVIEWER"


@pytest.mark.anyio
async def test_accept_invitation_does_not_trust_caller_role(
    repository, pending_invitation, freeze_service_clock
):
    pending_invitation["role"] = "SUBMITTER"
    repository.get_invitation.return_value = pending_invitation

    response = await service.accept_invitation(
        user_id="joining-user",
        verified_email="user@example.com",
        request=AcceptInvitationRequest(token=RAW_TOKEN),
        repository=repository,
    )

    assert response.role == "SUBMITTER"
    membership = repository.accept_invitation.call_args.args[1]
    assert membership["role"] == "SUBMITTER"


@pytest.mark.anyio
async def test_accept_invitation_hides_email_mismatch(repository, pending_invitation):
    repository.get_invitation.return_value = pending_invitation

    with pytest.raises(HTTPException) as exc:
        await service.accept_invitation(
            user_id="joining-user",
            verified_email="attacker@example.com",
            request=AcceptInvitationRequest(token=RAW_TOKEN),
            repository=repository,
        )

    assert exc.value.status_code == 404
    repository.accept_invitation.assert_not_called()


@pytest.mark.anyio
async def test_accept_invitation_rejects_unknown_token(repository):
    repository.get_invitation.return_value = None

    with pytest.raises(HTTPException) as exc:
        await service.accept_invitation(
            user_id="joining-user",
            verified_email="user@example.com",
            request=AcceptInvitationRequest(token=RAW_TOKEN),
            repository=repository,
        )

    assert exc.value.status_code == 404
    repository.accept_invitation.assert_not_called()


@pytest.mark.anyio
async def test_accept_invitation_rejects_expired_invitation(
    repository, pending_invitation, freeze_service_clock
):
    pending_invitation["expires_at"] = NOW

    repository.get_invitation.return_value = pending_invitation

    with pytest.raises(HTTPException) as exc:
        await service.accept_invitation(
            user_id="joining-user",
            verified_email="user@example.com",
            request=AcceptInvitationRequest(token=RAW_TOKEN),
            repository=repository,
        )

    assert exc.value.status_code == 409
    repository.accept_invitation.assert_not_called()


@pytest.mark.anyio
async def test_accept_invitation_rejects_revoked_invitation(
    repository, pending_invitation, freeze_service_clock
):
    pending_invitation["status"] = "REVOKED"
    repository.get_invitation.return_value = pending_invitation

    with pytest.raises(HTTPException) as exc:
        await service.accept_invitation(
            user_id="joining-user",
            verified_email="user@example.com",
            request=AcceptInvitationRequest(token=RAW_TOKEN),
            repository=repository,
        )

    assert exc.value.status_code == 409
    repository.accept_invitation.assert_not_called()


@pytest.mark.anyio
async def test_accept_invitation_rejects_malformed_stored_email(repository):
    invitation = {
        "invitation_id": "invitation-123",
        "tenant_id": TENANT_ID,
        "email": None,
        "role": "REVIEWER",
        "status": "PENDING",
        "expires_at": NOW + 3600,
    }
    repository.get_invitation.return_value = invitation

    with pytest.raises(HTTPException) as exc:
        await service.accept_invitation(
            user_id="joining-user",
            verified_email="user@example.com",
            request=AcceptInvitationRequest(token=RAW_TOKEN),
            repository=repository,
        )

    assert exc.value.status_code == 404
    repository.accept_invitation.assert_not_called()


@pytest.mark.anyio
@pytest.mark.parametrize(
    "field,value",
    [
        ("tenant_id", None),
        ("invitation_id", None),
        ("role", "TENANT_ADMIN"),
        ("expires_at", "not-an-integer"),
        ("expires_at", True),
        ("expires_at", 0),
    ],
)
async def test_accept_invitation_rejects_corrupted_metadata(
    repository, pending_invitation, field, value, freeze_service_clock
):
    pending_invitation[field] = value
    repository.get_invitation.return_value = pending_invitation

    with pytest.raises(HTTPException) as exc:
        await service.accept_invitation(
            user_id="joining-user",
            verified_email="user@example.com",
            request=AcceptInvitationRequest(token=RAW_TOKEN),
            repository=repository,
        )

    assert exc.value.status_code == 404
    repository.accept_invitation.assert_not_called()


@pytest.mark.anyio
async def test_accept_invitation_maps_atomic_state_conflict(
    repository, pending_invitation, freeze_service_clock
):
    repository.get_invitation.return_value = pending_invitation
    repository.accept_invitation.side_effect = InvitationStateConflictError()

    with pytest.raises(HTTPException) as exc:
        await service.accept_invitation(
            user_id="joining-user",
            verified_email="user@example.com",
            request=AcceptInvitationRequest(token=RAW_TOKEN),
            repository=repository,
        )

    assert exc.value.status_code == 409


@pytest.mark.anyio
async def test_revoke_invitation_rejects_malformed_persisted_records(
    membership, repository
):
    malformed_records = [
        {
            "invitation_id": "invitation-123",
            "tenant_id": TENANT_ID,
            "email": None,
            "role": "REVIEWER",
            "status": "PENDING",
        },
        {
            "invitation_id": "invitation-123",
            "tenant_id": TENANT_ID,
            "email": "user@example.com",
            "role": [],
            "status": "PENDING",
        },
        {
            "invitation_id": "different-invitation",
            "tenant_id": TENANT_ID,
            "email": "user@example.com",
            "role": "REVIEWER",
            "status": "PENDING",
        },
    ]

    for record in malformed_records:
        repository.reset_mock()
        repository.get_invitation_by_id.return_value = record

        with pytest.raises(HTTPException) as exc:
            await service.revoke_invitation(
                membership=membership,
                invitation_id="invitation-123",
                repository=repository,
            )

        assert exc.value.status_code == 404
        repository.revoke_invitation.assert_not_called()


@pytest.mark.anyio
async def test_revoke_invitation_rejects_non_pending_record(membership, repository):
    repository.get_invitation_by_id.return_value = {
        "invitation_id": "invitation-123",
        "tenant_id": TENANT_ID,
        "email": "user@example.com",
        "role": "REVIEWER",
        "status": "REVOKED",
    }

    with pytest.raises(HTTPException) as exc:
        await service.revoke_invitation(
            membership=membership,
            invitation_id="invitation-123",
            repository=repository,
        )

    assert exc.value.status_code == 409
    repository.revoke_invitation.assert_not_called()


@pytest.mark.anyio
async def test_accept_invitation_rejects_unhashable_stored_role(
    repository, pending_invitation
):
    pending_invitation["role"] = ["REVIEWER"]
    repository.get_invitation.return_value = pending_invitation

    with pytest.raises(HTTPException) as exc:
        await service.accept_invitation(
            user_id="joining-user",
            verified_email="user@example.com",
            request=AcceptInvitationRequest(token=RAW_TOKEN),
            repository=repository,
        )

    assert exc.value.status_code == 404
    repository.accept_invitation.assert_not_called()
