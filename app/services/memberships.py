import base64
import binascii
import json
from datetime import UTC, datetime
from typing import Any
from uuid import uuid4

from fastapi import HTTPException, status
from starlette.concurrency import run_in_threadpool

from app.core.authorization import TenantMembership, TenantRole
from app.core.logging import request_id_context
from app.repositories.membership import (
    MembershipActorAuthorizationError,
    MembershipRepository,
    MembershipStateConflictError,
)
from app.schemas.membership import (
    ChangeMemberRoleRequest,
    DeactivateMemberRequest,
    MembershipMutationResponse,
    TenantMemberListItem,
    TenantMemberListResponse,
    TenantMembershipListItem,
    TenantMembershipListResponse,
)


def _validate_user_membership_cursor_key(
    key: Any,
    user_id: str,
) -> dict[str, Any]:
    if not isinstance(key, dict) or set(key) != {"PK", "SK"}:
        raise ValueError("Invalid membership cursor key")

    pk = key["PK"]
    sk = key["SK"]

    if not isinstance(pk, str) or pk != f"USER#{user_id}":
        raise ValueError("Invalid membership cursor partition")

    if (
        not isinstance(sk, str)
        or not sk.startswith("TENANT#")
        or not sk.removeprefix("TENANT#")
    ):
        raise ValueError("Invalid membership cursor sort key")

    return key


def _validate_tenant_member_cursor_key(
    key: Any,
    tenant_id: str,
) -> dict[str, Any]:
    expected_keys = {"PK", "SK", "GSI1PK", "GSI1SK"}

    if not isinstance(key, dict) or set(key) != expected_keys:
        raise ValueError("Invalid tenant member cursor key")

    pk = key["PK"]
    sk = key["SK"]
    gsi1pk = key["GSI1PK"]
    gsi1sk = key["GSI1SK"]

    if (
        not isinstance(pk, str)
        or not pk.startswith("USER#")
        or not pk.removeprefix("USER#")
    ):
        raise ValueError("Invalid tenant member partition key")

    if not isinstance(sk, str) or sk != f"TENANT#{tenant_id}":
        raise ValueError("Invalid tenant member sort key")

    if not isinstance(gsi1pk, str) or gsi1pk != f"TENANT#{tenant_id}":
        raise ValueError("Invalid tenant member index partition")

    if not isinstance(gsi1sk, str) or gsi1sk != pk:
        raise ValueError("Invalid tenant member index sort key")

    return key


def _encode_membership_cursor(payload: dict[str, Any]) -> str:
    serialized = json.dumps(
        payload,
        separators=(",", ":"),
        sort_keys=True,
    ).encode("utf-8")

    return base64.urlsafe_b64encode(serialized).decode("ascii").rstrip("=")


def _decode_membership_cursor(cursor: str) -> dict[str, Any]:
    if not isinstance(cursor, str) or not cursor or len(cursor) > 4096:
        raise ValueError("Invalid membership cursor")

    padded = cursor + "=" * (-len(cursor) % 4)

    decoded = base64.b64decode(
        padded,
        altchars=b"-_",
        validate=True,
    )

    payload = json.loads(decoded)

    if not isinstance(payload, dict):
        raise TypeError("Invalid membership cursor payload")

    return payload


def encode_user_membership_cursor(
    last_evaluated_key: dict[str, Any],
    user_id: str,
) -> str:
    payload = {
        "version": 1,
        "user_id": user_id,
        "last_evaluated_key": _validate_user_membership_cursor_key(
            last_evaluated_key,
            user_id,
        ),
    }

    return _encode_membership_cursor(payload)


def decode_user_membership_cursor(
    cursor: str,
    user_id: str,
) -> dict[str, Any]:
    try:
        payload = _decode_membership_cursor(cursor)

        if set(payload) != {
            "version",
            "user_id",
            "last_evaluated_key",
        }:
            raise ValueError("Unexpected cursor fields")

        if type(payload["version"]) is not int or payload["version"] != 1:
            raise ValueError("Unsupported cursor version")

        if payload["user_id"] != user_id:
            raise ValueError("Cursor user mismatch")

        return _validate_user_membership_cursor_key(
            payload["last_evaluated_key"],
            user_id,
        )

    except (
        ValueError,
        TypeError,
        KeyError,
        binascii.Error,
        UnicodeDecodeError,
        json.JSONDecodeError,
    ):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid membership pagination cursor",
        )


def encode_tenant_member_cursor(
    last_evaluated_key: dict[str, Any],
    membership: TenantMembership,
) -> str:
    payload = {
        "version": 1,
        "tenant_id": membership.tenant_id,
        "user_id": membership.user_id,
        "role": membership.role.value,
        "last_evaluated_key": _validate_tenant_member_cursor_key(
            last_evaluated_key,
            membership.tenant_id,
        ),
    }

    return _encode_membership_cursor(payload)


def decode_tenant_member_cursor(
    cursor: str,
    membership: TenantMembership,
) -> dict[str, Any]:
    try:
        payload = _decode_membership_cursor(cursor)

        if set(payload) != {
            "version",
            "tenant_id",
            "user_id",
            "role",
            "last_evaluated_key",
        }:
            raise ValueError("Unexpected cursor fields")

        if type(payload["version"]) is not int or payload["version"] != 1:
            raise ValueError("Unsupported cursor version")

        if payload["tenant_id"] != membership.tenant_id:
            raise ValueError("Cursor tenant mismatch")

        if payload["user_id"] != membership.user_id:
            raise ValueError("Cursor user mismatch")

        if payload["role"] != membership.role.value:
            raise ValueError("Cursor role mismatch")

        return _validate_tenant_member_cursor_key(
            payload["last_evaluated_key"],
            membership.tenant_id,
        )

    except (
        ValueError,
        TypeError,
        KeyError,
        binascii.Error,
        UnicodeDecodeError,
        json.JSONDecodeError,
    ):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid tenant member pagination cursor",
        )


def get_timestamp() -> str:
    return datetime.now(UTC).isoformat(timespec="seconds").replace("+00:00", "Z")


def _validate_admin_membership(
    tenant_id: str,
    membership: TenantMembership,
) -> None:
    if (
        membership.tenant_id != tenant_id
        or membership.role != TenantRole.TENANT_ADMIN
        or membership.status != "ACTIVE"
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Tenant administrator privileges required",
        )


def _build_membership_audit_event(
    tenant_id: str,
    target_user_id: str,
    membership: TenantMembership,
    event_type: str,
    timestamp: str,
    **changes: str,
) -> dict:
    event_id = str(uuid4())

    return {
        "PK": (f"TENANT#{tenant_id}#MEMBERSHIP#{target_user_id}"),
        "SK": f"EVENT#{timestamp}#{event_id}",
        "GSI1PK": f"TENANT#{tenant_id}",
        "GSI1SK": f"EVENT#{timestamp}#{event_id}",
        "entity_type": "AUDIT_EVENT",
        "event_id": event_id,
        "event_type": event_type,
        "tenant_id": tenant_id,
        "target_user_id": target_user_id,
        "actor_id": membership.user_id,
        "actor_role": membership.role.value,
        "timestamp": timestamp,
        "request_id": request_id_context.get(),
        **changes,
    }


def _raise_membership_http_error(
    error: Exception,
) -> None:
    if isinstance(error, MembershipActorAuthorizationError):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Tenant administrator privileges required",
        ) from error

    if isinstance(error, MembershipStateConflictError):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Membership state changed. Refresh and retry.",
        ) from error

    raise error


async def list_user_tenants(
    user_id: str,
    repository: MembershipRepository,
    limit: int = 20,
    cursor: str | None = None,
) -> TenantMembershipListResponse:
    if type(limit) is not int or not 1 <= limit <= 100:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Invalid membership listing limit",
        )

    last_evaluated_key = None

    if cursor is not None:
        last_evaluated_key = decode_user_membership_cursor(
            cursor,
            user_id,
        )

    result = await run_in_threadpool(
        repository.list_memberships,
        user_id,
        limit,
        last_evaluated_key,
    )

    if not isinstance(result, dict):
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Invalid membership repository response",
        )

    records = result.get("Items", [])

    if not isinstance(records, list):
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Invalid membership repository response",
        )

    tenants = []

    valid_roles = {role.value for role in TenantRole}

    for record in records:
        if not isinstance(record, dict):
            continue

        if record.get("user_id") != user_id or record.get("status") != "ACTIVE":
            continue

        tenant_id = record.get("tenant_id")
        role = record.get("role")

        if (
            not isinstance(tenant_id, str)
            or not tenant_id
            or not isinstance(role, str)
            or role not in valid_roles
        ):
            continue

        tenants.append(
            TenantMembershipListItem(
                tenant_id=tenant_id,
                role=role,
            )
        )

    next_key = result.get("LastEvaluatedKey")

    if next_key is not None:
        try:
            _validate_user_membership_cursor_key(next_key, user_id)
        except (ValueError, TypeError):
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Invalid membership pagination data",
            )

    return TenantMembershipListResponse(
        items=tenants,
        next_cursor=(
            encode_user_membership_cursor(next_key, user_id) if next_key else None
        ),
    )


async def list_tenant_members(
    tenant_id: str,
    membership: TenantMembership,
    repository: MembershipRepository,
    limit: int = 20,
    cursor: str | None = None,
) -> TenantMemberListResponse:
    _validate_admin_membership(tenant_id, membership)

    if type(limit) is not int or not 1 <= limit <= 100:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Invalid tenant member listing limit",
        )

    last_evaluated_key = None

    if cursor is not None:
        last_evaluated_key = decode_tenant_member_cursor(
            cursor,
            membership,
        )

    result = await run_in_threadpool(
        repository.list_tenant_members,
        tenant_id,
        limit,
        last_evaluated_key,
    )

    if not isinstance(result, dict):
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Invalid membership repository response",
        )

    records = result.get("Items", [])

    if not isinstance(records, list):
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Invalid membership repository response",
        )

    members = []

    valid_roles = {role.value for role in TenantRole}
    valid_statuses = {"ACTIVE", "INACTIVE"}

    for record in records:
        if not isinstance(record, dict):
            continue

        user_id = record.get("user_id")
        record_tenant_id = record.get("tenant_id")
        role = record.get("role")
        member_status = record.get("status")
        created_at = record.get("created_at")

        if (
            not isinstance(user_id, str)
            or not user_id
            or record_tenant_id != tenant_id
            or not isinstance(role, str)
            or role not in valid_roles
            or not isinstance(member_status, str)
            or member_status not in valid_statuses
        ):
            continue

        members.append(
            TenantMemberListItem(
                user_id=user_id,
                tenant_id=tenant_id,
                role=role,
                status=member_status,
                created_at=(created_at if isinstance(created_at, str) else None),
            )
        )

    next_key = result.get("LastEvaluatedKey")

    if next_key is not None:
        try:
            _validate_tenant_member_cursor_key(next_key, tenant_id)
        except (ValueError, TypeError):
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Invalid tenant member pagination data",
            )

    return TenantMemberListResponse(
        items=members,
        next_cursor=(
            encode_tenant_member_cursor(next_key, membership) if next_key else None
        ),
    )


async def change_member_role(
    tenant_id: str,
    target_user_id: str,
    request: ChangeMemberRoleRequest,
    membership: TenantMembership,
    repository: MembershipRepository,
) -> MembershipMutationResponse:
    _validate_admin_membership(tenant_id, membership)

    timestamp = get_timestamp()

    audit_event = _build_membership_audit_event(
        tenant_id=tenant_id,
        target_user_id=target_user_id,
        membership=membership,
        event_type="MEMBERSHIP_ROLE_CHANGED",
        timestamp=timestamp,
        previous_role=request.expected_role,
        new_role=request.new_role,
    )

    try:
        await run_in_threadpool(
            repository.change_member_role,
            tenant_id,
            membership.user_id,
            target_user_id,
            request.expected_role,
            request.new_role,
            timestamp,
            audit_event,
        )
    except (
        MembershipActorAuthorizationError,
        MembershipStateConflictError,
    ) as error:
        _raise_membership_http_error(error)

    return MembershipMutationResponse(
        user_id=target_user_id,
        tenant_id=tenant_id,
        role=request.new_role,
        status="ACTIVE",
        updated_at=timestamp,
    )


async def deactivate_member(
    tenant_id: str,
    target_user_id: str,
    request: DeactivateMemberRequest,
    membership: TenantMembership,
    repository: MembershipRepository,
) -> MembershipMutationResponse:
    _validate_admin_membership(tenant_id, membership)

    timestamp = get_timestamp()

    audit_event = _build_membership_audit_event(
        tenant_id=tenant_id,
        target_user_id=target_user_id,
        membership=membership,
        event_type="MEMBERSHIP_DEACTIVATED",
        timestamp=timestamp,
        previous_status="ACTIVE",
        new_status="INACTIVE",
    )

    try:
        await run_in_threadpool(
            repository.deactivate_member,
            tenant_id,
            membership.user_id,
            target_user_id,
            request.expected_role,
            timestamp,
            audit_event,
        )
    except (
        MembershipActorAuthorizationError,
        MembershipStateConflictError,
    ) as error:
        _raise_membership_http_error(error)

    return MembershipMutationResponse(
        user_id=target_user_id,
        tenant_id=tenant_id,
        role=request.expected_role,
        status="INACTIVE",
        updated_at=timestamp,
    )
