import asyncio
from unittest.mock import MagicMock

import pytest
from fastapi import HTTPException

from app.repositories.tenant import TenantCreationConflictError
from app.schemas.tenant import CreateTenantRequest
from app.services.tenants import create_tenant

USER_ID = "123e4567-e89b-12d3-a456-426614174000"


def test_create_tenant_creates_admin_and_audit_records():
    repository = MagicMock()
    request = CreateTenantRequest(name="Example Organization")

    response = asyncio.run(
        create_tenant(
            user_id=USER_ID,
            request=request,
            repository=repository,
        )
    )

    repository.create_tenant.assert_called_once()

    tenant, membership, audit = repository.create_tenant.call_args.args

    assert response.tenant_id
    assert response.name == "Example Organization"
    assert response.role == "TENANT_ADMIN"
    assert response.status == "ACTIVE"

    assert tenant["tenant_id"] == response.tenant_id
    assert tenant["PK"] == f"TENANT#{response.tenant_id}"
    assert tenant["SK"] == "METADATA"
    assert tenant["created_by"] == USER_ID
    assert tenant["status"] == "ACTIVE"

    assert membership["PK"] == f"USER#{USER_ID}"
    assert membership["SK"] == f"TENANT#{response.tenant_id}"
    assert membership["GSI1PK"] == f"TENANT#{response.tenant_id}"
    assert membership["GSI1SK"] == f"USER#{USER_ID}"
    assert membership["role"] == "TENANT_ADMIN"
    assert membership["status"] == "ACTIVE"

    assert audit["PK"] == f"TENANT#{response.tenant_id}#TENANT"
    assert audit["entity_type"] == "AUDIT_EVENT"
    assert audit["event_type"] == "TENANT_CREATED"
    assert audit["tenant_id"] == response.tenant_id
    assert audit["actor_id"] == USER_ID
    assert audit["actor_role"] == "TENANT_ADMIN"
    assert audit["tenant_name"] == "Example Organization"

    assert tenant["created_at"] == membership["created_at"]
    assert membership["created_at"] == audit["timestamp"]
    assert audit["request_id"] is not None


def test_create_tenant_uses_authenticated_user_as_creator():
    repository = MagicMock()
    another_user = "another-authenticated-user"

    asyncio.run(
        create_tenant(
            user_id=another_user,
            request=CreateTenantRequest(name="Another Organization"),
            repository=repository,
        )
    )

    tenant, membership, audit = repository.create_tenant.call_args.args

    assert tenant["created_by"] == another_user
    assert membership["user_id"] == another_user
    assert membership["role"] == "TENANT_ADMIN"
    assert audit["actor_id"] == another_user


def test_create_tenant_maps_repository_conflict_to_http_409():
    repository = MagicMock()
    repository.create_tenant.side_effect = TenantCreationConflictError(
        "Tenant creation conflict"
    )

    with pytest.raises(HTTPException) as exc:
        asyncio.run(
            create_tenant(
                user_id=USER_ID,
                request=CreateTenantRequest(name="Example Organization"),
                repository=repository,
            )
        )

    assert exc.value.status_code == 409
    repository.create_tenant.assert_called_once()


def test_create_tenant_propagates_unexpected_repository_error():
    repository = MagicMock()
    repository.create_tenant.side_effect = RuntimeError("Unexpected repository failure")

    with pytest.raises(RuntimeError, match="Unexpected repository failure"):
        asyncio.run(
            create_tenant(
                user_id=USER_ID,
                request=CreateTenantRequest(name="Example Organization"),
                repository=repository,
            )
        )

    repository.create_tenant.assert_called_once()
