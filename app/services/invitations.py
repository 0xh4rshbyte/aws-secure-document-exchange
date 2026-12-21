import base64
import hashlib
import json
import secrets
import time
from datetime import UTC, datetime
from uuid import uuid4

from fastapi import HTTPException, status
from starlette.concurrency import run_in_threadpool

from app.core.authorization import TenantMembership
from app.core.logging import request_id_context
from app.repositories.invitations import (
    DynamoDBInvitationRepository,
    InvitationActorAuthorizationError,
    InvitationStateConflictError,
)
from app.schemas.invitations import (
    AcceptInvitationRequest,
    CreateInvitationRequest,
    InvitationAcceptanceResponse,
    InvitationCreateResponse,
    InvitationListItem,
    InvitationListResponse,
    InvitationMutationResponse,
    normalize_email,
)


def _timestamp() -> str:
    return datetime.now(UTC).isoformat(timespec="seconds").replace("+00:00", "Z")


def _build_audit_event(
    *,
    tenant_id: str,
    invitation_id: str,
    actor_id: str,
    actor_role: str,
    event_type: str,
    email: str,
    role: str,
    timestamp: str,
) -> dict:
    event_id = str(uuid4())
    sort_key = f"EVENT#{timestamp}#{event_id}"

    return {
        "PK": f"TENANT#{tenant_id}#INVITATION#{invitation_id}",
        "SK": sort_key,
        "GSI1PK": f"TENANT#{tenant_id}",
        "GSI1SK": sort_key,
        "entity_type": "AUDIT_EVENT",
        "event_id": event_id,
        "tenant_id": tenant_id,
        "actor_id": actor_id,
        "actor_role": actor_role,
        "event_type": event_type,
        "invitation_id": invitation_id,
        "email": email,
        "role": role,
        "timestamp": timestamp,
        "request_id": request_id_context.get(),
    }


def _encode_cursor(key: dict | None) -> str | None:
    if key is None:
        return None

    encoded = json.dumps(key, separators=(",", ":"), sort_keys=True).encode()
    return base64.urlsafe_b64encode(encoded).decode().rstrip("=")


def _decode_cursor(cursor: str | None, tenant_id: str) -> dict | None:
    if cursor is None:
        return None

    try:
        if len(cursor) > 4096:
            raise ValueError

        padded = cursor + "=" * (-len(cursor) % 4)
        decoded = base64.b64decode(
            padded,
            altchars=b"-_",
            validate=True,
        )
        key = json.loads(decoded)

        if not isinstance(key, dict):
            raise TypeError("Pagination cursor must contain a dictionary")

        if set(key) != {"PK", "SK", "GSI1PK", "GSI1SK"}:
            raise ValueError

        if (
            not isinstance(key["PK"], str)
            or not key["PK"].startswith("INVITATION#")
            or key["SK"] != f"TENANT#{tenant_id}"
            or key["GSI1PK"] != f"TENANT#{tenant_id}"
            or not isinstance(key["GSI1SK"], str)
            or not key["GSI1SK"].startswith("CREATED#")
        ):
            raise ValueError

        return key

    except (ValueError, TypeError, KeyError, json.JSONDecodeError):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid invitation pagination cursor",
        ) from None


async def create_invitation(
    *,
    membership: TenantMembership,
    request: CreateInvitationRequest,
    repository: DynamoDBInvitationRepository,
) -> InvitationCreateResponse:
    tenant_id = membership.tenant_id
    actor_id = membership.user_id

    invitation_id = str(uuid4())
    raw_token = secrets.token_urlsafe(32)
    token_hash = hashlib.sha256(raw_token.encode()).hexdigest()

    timestamp = _timestamp()
    expires_at = int(time.time()) + request.expires_in_hours * 3600

    common = {
        "entity_type": "INVITATION",
        "invitation_id": invitation_id,
        "tenant_id": tenant_id,
        "email": normalize_email(request.email),
        "role": request.role,
        "status": "PENDING",
        "created_at": timestamp,
        "expires_at": expires_at,
        "created_by": actor_id,
        "token_hash": token_hash,
    }

    token_item = {
        **common,
        "PK": f"TOKEN#{token_hash}",
        "SK": "INVITATION",
    }

    index_item = {
        **common,
        "PK": f"INVITATION#{invitation_id}",
        "SK": f"TENANT#{tenant_id}",
        "GSI1PK": f"TENANT#{tenant_id}",
        "GSI1SK": f"CREATED#{timestamp}#INVITATION#{invitation_id}",
    }

    audit_event = _build_audit_event(
        tenant_id=tenant_id,
        invitation_id=invitation_id,
        actor_id=actor_id,
        actor_role="TENANT_ADMIN",
        event_type="INVITATION_CREATED",
        email=common["email"],
        role=request.role,
        timestamp=timestamp,
    )

    try:
        await run_in_threadpool(
            repository.create_invitation,
            token_item,
            index_item,
            actor_id,
            audit_event,
        )
    except InvitationActorAuthorizationError as exc:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Tenant administrator privileges required",
        ) from exc
    except InvitationStateConflictError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Invitation creation conflicted with an existing record",
        ) from exc

    return InvitationCreateResponse(
        invitation_id=invitation_id,
        tenant_id=tenant_id,
        email=common["email"],
        role=request.role,
        status="PENDING",
        created_at=timestamp,
        expires_at=expires_at,
        token=raw_token,
    )


async def list_invitations(
    *,
    membership: TenantMembership,
    repository: DynamoDBInvitationRepository,
    limit: int,
    cursor: str | None,
) -> InvitationListResponse:
    exclusive_start_key = _decode_cursor(cursor, membership.tenant_id)

    result = await run_in_threadpool(
        repository.list_tenant_invitations,
        membership.tenant_id,
        limit,
        exclusive_start_key,
    )

    return InvitationListResponse(
        items=[
            InvitationListItem(
                invitation_id=item["invitation_id"],
                tenant_id=item["tenant_id"],
                email=item["email"],
                role=item["role"],
                status=item["status"],
                created_by=item["created_by"],
                created_at=item["created_at"],
                expires_at=item["expires_at"],
                accepted_at=item.get("accepted_at"),
                revoked_at=item.get("revoked_at"),
            )
            for item in result["items"]
        ],
        next_cursor=_encode_cursor(result["last_evaluated_key"]),
    )


async def revoke_invitation(
    *,
    membership: TenantMembership,
    invitation_id: str,
    repository: DynamoDBInvitationRepository,
) -> InvitationMutationResponse:
    tenant_id = membership.tenant_id
    actor_id = membership.user_id
    timestamp = _timestamp()

    existing = await run_in_threadpool(
        repository.get_invitation_by_id,
        invitation_id,
        tenant_id,
    )

    if existing is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Invitation not found",
        )

    if not isinstance(existing, dict):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Invitation not found",
        )

    existing_id = existing.get("invitation_id")
    existing_tenant_id = existing.get("tenant_id")
    existing_role = existing.get("role")
    stored_email = existing.get("email")

    if not isinstance(stored_email, str):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Invitation not found",
        )

    try:
        existing_email = normalize_email(stored_email)
    except (TypeError, ValueError):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Invitation not found",
        ) from None

    if (
        existing_id != invitation_id
        or existing_tenant_id != tenant_id
        or not isinstance(existing_role, str)
        or existing_role not in {"SUBMITTER", "REVIEWER"}
    ):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Invitation not found",
        )

    if existing.get("status") != "PENDING":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Invitation cannot be revoked because it is no longer pending",
        )

    audit_event = _build_audit_event(
        tenant_id=tenant_id,
        invitation_id=invitation_id,
        actor_id=actor_id,
        actor_role="TENANT_ADMIN",
        event_type="INVITATION_REVOKED",
        email=existing_email,
        role=existing_role,
        timestamp=timestamp,
    )

    try:
        await run_in_threadpool(
            repository.revoke_invitation,
            invitation_id,
            tenant_id,
            actor_id,
            int(time.time()),
            timestamp,
            audit_event,
        )
    except InvitationActorAuthorizationError as exc:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Tenant administrator privileges required",
        ) from exc
    except InvitationStateConflictError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Invitation cannot be revoked; it may have expired or changed state",
        ) from exc

    return InvitationMutationResponse(
        invitation_id=invitation_id,
        tenant_id=tenant_id,
        status="REVOKED",
        updated_at=timestamp,
    )


async def accept_invitation(
    *,
    user_id: str,
    verified_email: str,
    request: AcceptInvitationRequest,
    repository: DynamoDBInvitationRepository,
) -> InvitationAcceptanceResponse:
    token_hash = hashlib.sha256(request.token.encode()).hexdigest()

    invitation = await run_in_threadpool(
        repository.get_invitation,
        token_hash,
    )

    # Use the same response for unknown tokens and email mismatches.
    # Treat malformed persisted records as unavailable rather than allowing
    # corrupt DynamoDB data to produce an uncontrolled server exception.
    if not isinstance(invitation, dict):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Invitation is invalid or unavailable",
        )

    try:
        invitation_email = normalize_email(invitation.get("email", ""))
    except (AttributeError, TypeError, ValueError):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Invitation is invalid or unavailable",
        ) from None

    if invitation_email != normalize_email(verified_email):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Invitation is invalid or unavailable",
        )

    invitation_id = invitation.get("invitation_id")
    tenant_id = invitation.get("tenant_id")
    role = invitation.get("role")
    expires_at = invitation.get("expires_at")

    if (
        not isinstance(invitation_id, str)
        or not invitation_id.strip()
        or not isinstance(tenant_id, str)
        or not tenant_id.strip()
        or not isinstance(role, str)
        or role not in {"SUBMITTER", "REVIEWER"}
        or isinstance(expires_at, bool)
        or not isinstance(expires_at, int)
        or expires_at <= 0
    ):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Invitation is invalid or unavailable",
        )

    now_epoch = int(time.time())

    if (
        invitation.get("status") != "PENDING"
        or invitation.get("expires_at", 0) <= now_epoch
    ):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Invitation is expired or no longer available",
        )

    tenant_id = invitation["tenant_id"]
    role = invitation["role"]
    timestamp = _timestamp()

    membership = {
        "PK": f"USER#{user_id}",
        "SK": f"TENANT#{tenant_id}",
        "GSI1PK": f"TENANT#{tenant_id}",
        "GSI1SK": f"USER#{user_id}",
        "entity_type": "TENANT_MEMBERSHIP",
        "user_id": user_id,
        "tenant_id": tenant_id,
        "role": role,
        "status": "ACTIVE",
        "created_at": timestamp,
        "updated_at": timestamp,
    }

    audit_event = _build_audit_event(
        tenant_id=tenant_id,
        invitation_id=invitation["invitation_id"],
        actor_id=user_id,
        actor_role=role,
        event_type="INVITATION_ACCEPTED",
        email=invitation["email"],
        role=role,
        timestamp=timestamp,
    )

    try:
        await run_in_threadpool(
            repository.accept_invitation,
            invitation,
            membership,
            now_epoch,
            timestamp,
            audit_event,
        )
    except InvitationStateConflictError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Invitation cannot be accepted; it may have expired, been revoked, or already been used",
        ) from exc

    return InvitationAcceptanceResponse(
        tenant_id=tenant_id,
        role=role,
        status="ACTIVE",
        accepted_at=timestamp,
    )
