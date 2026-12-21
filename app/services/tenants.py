from datetime import UTC, datetime
from uuid import uuid4

from fastapi import HTTPException, status
from starlette.concurrency import run_in_threadpool

from app.core.logging import request_id_context
from app.repositories.tenant import (
    TenantCreationConflictError,
    TenantRepository,
)
from app.schemas.tenant import CreateTenantRequest, CreateTenantResponse


def _timestamp() -> str:
    return datetime.now(UTC).isoformat(timespec="seconds").replace("+00:00", "Z")


async def create_tenant(
    *,
    user_id: str,
    request: CreateTenantRequest,
    repository: TenantRepository,
) -> CreateTenantResponse:
    """Create a tenant and its initial administrator atomically."""

    tenant_id = str(uuid4())
    event_id = str(uuid4())
    timestamp = _timestamp()
    request_id = request_id_context.get()

    tenant = {
        "PK": f"TENANT#{tenant_id}",
        "SK": "METADATA",
        "entity_type": "TENANT",
        "tenant_id": tenant_id,
        "name": request.name,
        "created_by": user_id,
        "created_at": timestamp,
        "status": "ACTIVE",
    }

    membership = {
        "PK": f"USER#{user_id}",
        "SK": f"TENANT#{tenant_id}",
        "GSI1PK": f"TENANT#{tenant_id}",
        "GSI1SK": f"USER#{user_id}",
        "entity_type": "TENANT_MEMBERSHIP",
        "user_id": user_id,
        "tenant_id": tenant_id,
        "role": "TENANT_ADMIN",
        "status": "ACTIVE",
        "created_at": timestamp,
        "updated_at": timestamp,
    }

    audit_event = {
        "PK": f"TENANT#{tenant_id}#TENANT",
        "SK": f"EVENT#{timestamp}#{event_id}",
        "GSI1PK": f"TENANT#{tenant_id}",
        "GSI1SK": f"EVENT#{timestamp}#{event_id}",
        "entity_type": "AUDIT_EVENT",
        "event_id": event_id,
        "tenant_id": tenant_id,
        "actor_id": user_id,
        "actor_role": "TENANT_ADMIN",
        "event_type": "TENANT_CREATED",
        "tenant_name": request.name,
        "timestamp": timestamp,
        "request_id": request_id,
    }

    try:
        await run_in_threadpool(
            repository.create_tenant,
            tenant,
            membership,
            audit_event,
        )

    except TenantCreationConflictError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Tenant creation conflicted with an existing record",
        ) from exc

    return CreateTenantResponse(
        tenant_id=tenant_id,
        name=request.name,
        role="TENANT_ADMIN",
        status="ACTIVE",
        created_at=timestamp,
    )
