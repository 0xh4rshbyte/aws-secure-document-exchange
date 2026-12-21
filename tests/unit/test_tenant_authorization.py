import pytest
from fastapi import HTTPException
from httpx import ASGITransport, AsyncClient

from app.core.authorization import (
    TenantMembership,
    TenantRole,
    get_membership_repository,
    require_tenant_admin,
)
from app.core.security import AuthenticatedUser, get_current_user
from app.main import app
from app.repositories.membership import (
    MembershipActorAuthorizationError,
    MembershipStateConflictError,
)
from app.services.memberships import (
    decode_tenant_member_cursor,
    decode_user_membership_cursor,
    encode_tenant_member_cursor,
    encode_user_membership_cursor,
)


class FakeMembershipRepository:
    def __init__(self, membership=None):
        self.membership = membership
        self.calls = []
        self.list_calls = []
        self.tenant_member_calls = []
        self.membership_last_evaluated_key = None
        self.tenant_members_last_evaluated_key = None
        self.tenant_members = []
        self.mutation_calls = []

    def get_membership(self, user_id, tenant_id):
        self.calls.append((user_id, tenant_id))
        return self.membership

    def list_memberships(
        self,
        user_id,
        limit,
        exclusive_start_key=None,
    ):
        self.list_calls.append(
            {
                "user_id": user_id,
                "limit": limit,
                "exclusive_start_key": exclusive_start_key,
            }
        )

        result = {
            "Items": [self.membership] if self.membership is not None else [],
        }

        if self.membership_last_evaluated_key is not None:
            result["LastEvaluatedKey"] = self.membership_last_evaluated_key

        return result

    def list_tenant_members(
        self,
        tenant_id,
        limit,
        exclusive_start_key=None,
    ):
        self.tenant_member_calls.append(
            {
                "tenant_id": tenant_id,
                "limit": limit,
                "exclusive_start_key": exclusive_start_key,
            }
        )

        result = {"Items": self.tenant_members}

        if self.tenant_members_last_evaluated_key is not None:
            result["LastEvaluatedKey"] = self.tenant_members_last_evaluated_key

        return result

    def change_member_role(
        self,
        tenant_id,
        actor_id,
        target_user_id,
        expected_role,
        new_role,
        updated_at,
        audit_event,
    ):
        if actor_id == target_user_id:
            raise MembershipActorAuthorizationError

        self.mutation_calls.append(
            {
                "operation": "change_role",
                "tenant_id": tenant_id,
                "actor_id": actor_id,
                "target_user_id": target_user_id,
                "expected_role": expected_role,
                "new_role": new_role,
                "updated_at": updated_at,
                "audit_event": audit_event,
            }
        )

        if hasattr(self, "mutation_error"):
            raise self.mutation_error

    def deactivate_member(
        self,
        tenant_id,
        actor_id,
        target_user_id,
        expected_role,
        updated_at,
        audit_event,
    ):
        if actor_id == target_user_id:
            raise MembershipActorAuthorizationError

        self.mutation_calls.append(
            {
                "operation": "deactivate",
                "tenant_id": tenant_id,
                "actor_id": actor_id,
                "target_user_id": target_user_id,
                "expected_role": expected_role,
                "updated_at": updated_at,
                "audit_event": audit_event,
            }
        )

        if hasattr(self, "mutation_error"):
            raise self.mutation_error


@pytest.fixture
def anyio_backend():
    return "asyncio"


@pytest.fixture
def authenticated_user():
    return AuthenticatedUser(
        sub="user-123",
        client_id="test-client",
        token_use="access",
        scope="openid email cloudsec-api/access",
    )


@pytest.fixture
def fake_repository():
    return FakeMembershipRepository(
        {
            "user_id": "user-123",
            "tenant_id": "tenant-a",
            "role": "SUBMITTER",
            "status": "ACTIVE",
        }
    )


@pytest.fixture
def override_dependencies(authenticated_user, fake_repository):
    original_overrides = app.dependency_overrides.copy()

    try:
        app.dependency_overrides[get_current_user] = lambda: authenticated_user
        app.dependency_overrides[get_membership_repository] = lambda: fake_repository
        yield fake_repository
    finally:
        app.dependency_overrides.clear()
        app.dependency_overrides.update(original_overrides)


@pytest.mark.anyio
async def test_active_submitter_can_access_tenant(override_dependencies):
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/context")
        assert response.status_code == 200
        assert response.json()["tenant_id"] == "tenant-a"
        assert response.json()["user_id"] == "user-123"
        assert response.json()["role"] == "SUBMITTER"


@pytest.mark.anyio
async def test_active_reviewer_can_access_tenant(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "REVIEWER"
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/context")

    assert response.status_code == 200
    assert response.json()["role"] == "REVIEWER"


@pytest.mark.anyio
async def test_missing_membership_is_denied(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership = None
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/context")

    assert response.status_code == 403


@pytest.mark.anyio
@pytest.mark.parametrize(
    "malformed_membership",
    [
        [],
        "not-a-dictionary",
        123,
    ],
)
async def test_malformed_membership_repository_response_is_denied(
    override_dependencies,
    fake_repository,
    malformed_membership,
):
    fake_repository.membership = malformed_membership

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/context")

    assert response.status_code == 403


@pytest.mark.anyio
async def test_inactive_membership_is_denied(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["status"] = "INACTIVE"
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/context")

    assert response.status_code == 403


@pytest.mark.anyio
async def test_membership_for_another_user_is_denied(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["user_id"] = "another-user"
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/context")

    assert response.status_code == 403


@pytest.mark.anyio
async def test_membership_for_another_tenant_is_denied(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["tenant_id"] = "tenant-b"
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/context")

    assert response.status_code == 403


@pytest.mark.anyio
async def test_unknown_role_is_denied(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "SUPERUSER"
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/context")

    assert response.status_code == 403


@pytest.mark.anyio
async def test_missing_role_is_denied(
    override_dependencies,
    fake_repository,
):
    del fake_repository.membership["role"]
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/context")

    assert response.status_code == 403


@pytest.mark.anyio
async def test_membership_lookup_uses_authenticated_identity(
    override_dependencies,
    fake_repository,
):
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        await client.get("/api/v1/tenants/tenant-a/context")
    assert fake_repository.calls == [("user-123", "tenant-a")]


@pytest.mark.anyio
async def test_user_cannot_access_another_tenant(
    override_dependencies,
    fake_repository,
):
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-b/context")
    assert response.status_code == 403
    assert fake_repository.calls == [("user-123", "tenant-b")]


@pytest.mark.anyio
async def test_user_can_discover_active_tenants(
    override_dependencies,
    fake_repository,
):
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants")

    assert response.status_code == 200
    assert response.json() == {
        "items": [
            {
                "tenant_id": "tenant-a",
                "role": "SUBMITTER",
            }
        ],
        "next_cursor": None,
    }


@pytest.mark.anyio
async def test_tenant_discovery_uses_authenticated_identity(
    override_dependencies,
    fake_repository,
):
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants")

    assert response.status_code == 200
    assert fake_repository.list_calls == [
        {
            "user_id": "user-123",
            "limit": 20,
            "exclusive_start_key": None,
        }
    ]
    assert fake_repository.list_calls[0]["limit"] == 20
    assert fake_repository.list_calls[0]["exclusive_start_key"] is None


@pytest.mark.anyio
async def test_tenant_discovery_excludes_inactive_memberships(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["status"] = "INACTIVE"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants")

    assert response.status_code == 200
    assert response.json() == {
        "items": [],
        "next_cursor": None,
    }


@pytest.mark.anyio
async def test_tenant_discovery_does_not_expose_internal_fields(
    override_dependencies,
    fake_repository,
):
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants")

    result = response.json()

    assert set(result.keys()) == {"items", "next_cursor"}
    assert set(result["items"][0].keys()) == {"tenant_id", "role"}


@pytest.mark.anyio
async def test_tenant_admin_dependency_accepts_tenant_admin():
    membership = TenantMembership(
        user_id="user-123",
        tenant_id="tenant-a",
        role=TenantRole.TENANT_ADMIN,
        status="ACTIVE",
    )

    result = await require_tenant_admin(membership)

    assert result == membership


@pytest.mark.anyio
@pytest.mark.parametrize(
    "role",
    [
        TenantRole.SUBMITTER,
        TenantRole.REVIEWER,
    ],
)
async def test_non_admin_roles_are_denied_tenant_admin_access(role):
    membership = TenantMembership(
        user_id="user-123",
        tenant_id="tenant-a",
        role=role,
        status="ACTIVE",
    )

    with pytest.raises(HTTPException) as exc_info:
        await require_tenant_admin(membership)

    assert exc_info.value.status_code == 403


@pytest.mark.anyio
async def test_tenant_admin_can_discover_tenant(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants")

    assert response.status_code == 200
    assert response.json() == {
        "items": [
            {
                "tenant_id": "tenant-a",
                "role": "TENANT_ADMIN",
            }
        ],
        "next_cursor": None,
    }


@pytest.mark.anyio
async def test_tenant_admin_can_list_tenant_members(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    fake_repository.tenant_members = [
        {
            "user_id": "user-123",
            "tenant_id": "tenant-a",
            "role": "TENANT_ADMIN",
            "status": "ACTIVE",
            "created_at": "2026-11-17T10:00:00Z",
            "PK": "USER#user-123",
            "SK": "TENANT#tenant-a",
            "GSI1PK": "TENANT#tenant-a",
        },
        {
            "user_id": "user-456",
            "tenant_id": "tenant-a",
            "role": "REVIEWER",
            "status": "INACTIVE",
            "created_at": "2026-11-17T10:05:00Z",
            "PK": "USER#user-456",
            "SK": "TENANT#tenant-a",
            "GSI1PK": "TENANT#tenant-a",
        },
    ]

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/members")

    assert response.status_code == 200

    assert response.json() == {
        "items": [
            {
                "user_id": "user-123",
                "tenant_id": "tenant-a",
                "role": "TENANT_ADMIN",
                "status": "ACTIVE",
                "created_at": "2026-11-17T10:00:00Z",
            },
            {
                "user_id": "user-456",
                "tenant_id": "tenant-a",
                "role": "REVIEWER",
                "status": "INACTIVE",
                "created_at": "2026-11-17T10:05:00Z",
            },
        ],
        "next_cursor": None,
    }

    assert len(fake_repository.tenant_member_calls) == 1
    assert fake_repository.tenant_member_calls[0]["tenant_id"] == "tenant-a"
    assert fake_repository.tenant_member_calls[0]["limit"] == 20
    assert fake_repository.tenant_member_calls[0]["exclusive_start_key"] is None


@pytest.mark.anyio
@pytest.mark.parametrize(
    "role",
    ["SUBMITTER", "REVIEWER"],
)
async def test_non_admin_cannot_list_tenant_members(
    override_dependencies,
    fake_repository,
    role,
):
    fake_repository.membership["role"] = role

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/members")

    assert response.status_code == 403

    assert (
        getattr(
            fake_repository,
            "tenant_member_calls",
            [],
        )
        == []
    )


@pytest.mark.anyio
async def test_tenant_admin_cannot_list_another_tenants_members(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-b/members")

    assert response.status_code == 403

    assert (
        getattr(
            fake_repository,
            "tenant_member_calls",
            [],
        )
        == []
    )


@pytest.mark.anyio
async def test_tenant_member_listing_filters_invalid_records(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    fake_repository.tenant_members = [
        {
            "user_id": "valid-user",
            "tenant_id": "tenant-a",
            "role": "SUBMITTER",
            "status": "ACTIVE",
            "PK": "internal-key",
        },
        {
            "user_id": "other-tenant-user",
            "tenant_id": "tenant-b",
            "role": "REVIEWER",
            "status": "ACTIVE",
        },
        {
            "user_id": "invalid-role-user",
            "tenant_id": "tenant-a",
            "role": "SUPERUSER",
            "status": "ACTIVE",
        },
        {
            "user_id": "invalid-status-user",
            "tenant_id": "tenant-a",
            "role": "REVIEWER",
            "status": "DELETED",
        },
        {
            "user_id": "invalid-type-user",
            "tenant_id": "tenant-a",
            "role": [],
            "status": "ACTIVE",
        },
        {
            "tenant_id": "tenant-a",
            "role": "SUBMITTER",
            "status": "ACTIVE",
        },
    ]

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/members")

    assert response.status_code == 200

    result = response.json()

    assert len(result["items"]) == 1
    assert result["items"][0]["user_id"] == "valid-user"

    assert set(result["items"][0]) == {
        "user_id",
        "tenant_id",
        "role",
        "status",
        "created_at",
    }

    assert result["items"][0]["created_at"] is None
    assert result["next_cursor"] is None


@pytest.mark.anyio
async def test_tenant_admin_can_change_member_role(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.patch(
            "/api/v1/tenants/tenant-a/members/user-456/role",
            json={
                "expected_role": "SUBMITTER",
                "new_role": "REVIEWER",
            },
        )

    assert response.status_code == 200

    result = response.json()

    assert result["user_id"] == "user-456"
    assert result["tenant_id"] == "tenant-a"
    assert result["role"] == "REVIEWER"
    assert result["status"] == "ACTIVE"
    assert result["updated_at"]

    call = fake_repository.mutation_calls[0]

    assert call["operation"] == "change_role"
    assert call["actor_id"] == "user-123"
    assert call["target_user_id"] == "user-456"
    assert call["expected_role"] == "SUBMITTER"
    assert call["new_role"] == "REVIEWER"

    event = call["audit_event"]

    assert event["event_type"] == "MEMBERSHIP_ROLE_CHANGED"
    assert event["GSI1PK"] == "TENANT#tenant-a"
    assert event["GSI1SK"].startswith("EVENT#")
    assert event["actor_id"] == "user-123"
    assert event["actor_role"] == "TENANT_ADMIN"
    assert event["target_user_id"] == "user-456"
    assert event["previous_role"] == "SUBMITTER"
    assert event["new_role"] == "REVIEWER"
    assert event["tenant_id"] == "tenant-a"


@pytest.mark.anyio
async def test_tenant_admin_can_deactivate_member(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.post(
            "/api/v1/tenants/tenant-a/members/user-456/deactivate",
            json={
                "expected_role": "REVIEWER",
            },
        )

    assert response.status_code == 200

    result = response.json()

    assert result["user_id"] == "user-456"
    assert result["tenant_id"] == "tenant-a"
    assert result["role"] == "REVIEWER"
    assert result["status"] == "INACTIVE"
    assert result["updated_at"]

    call = fake_repository.mutation_calls[0]

    assert call["operation"] == "deactivate"
    assert call["actor_id"] == "user-123"
    assert call["target_user_id"] == "user-456"
    assert call["expected_role"] == "REVIEWER"

    event = call["audit_event"]

    assert event["event_type"] == "MEMBERSHIP_DEACTIVATED"
    assert event["GSI1PK"] == "TENANT#tenant-a"
    assert event["GSI1SK"].startswith("EVENT#")
    assert event["previous_status"] == "ACTIVE"
    assert event["new_status"] == "INACTIVE"
    assert "previous_role" not in event
    assert "new_role" not in event


@pytest.mark.anyio
@pytest.mark.parametrize(
    "role",
    ["SUBMITTER", "REVIEWER"],
)
async def test_non_admin_cannot_change_member_role(
    override_dependencies,
    fake_repository,
    role,
):
    fake_repository.membership["role"] = role

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.patch(
            "/api/v1/tenants/tenant-a/members/user-456/role",
            json={
                "expected_role": "SUBMITTER",
                "new_role": "REVIEWER",
            },
        )

    assert response.status_code == 403
    assert getattr(fake_repository, "mutation_calls", []) == []


@pytest.mark.anyio
async def test_tenant_admin_cannot_modify_another_tenants_member(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.patch(
            "/api/v1/tenants/tenant-b/members/user-456/role",
            json={
                "expected_role": "SUBMITTER",
                "new_role": "REVIEWER",
            },
        )

    assert response.status_code == 403
    assert getattr(fake_repository, "mutation_calls", []) == []


@pytest.mark.anyio
async def test_tenant_admin_cannot_change_own_role(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.patch(
            "/api/v1/tenants/tenant-a/members/user-123/role",
            json={
                "expected_role": "SUBMITTER",
                "new_role": "REVIEWER",
            },
        )

    assert response.status_code == 403


@pytest.mark.anyio
async def test_tenant_admin_cannot_deactivate_self(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.post(
            "/api/v1/tenants/tenant-a/members/user-123/deactivate",
            json={
                "expected_role": "REVIEWER",
            },
        )

    assert response.status_code == 403


@pytest.mark.anyio
@pytest.mark.parametrize(
    "payload",
    [
        {
            "expected_role": "TENANT_ADMIN",
            "new_role": "REVIEWER",
        },
        {
            "expected_role": "SUBMITTER",
            "new_role": "TENANT_ADMIN",
        },
        {
            "expected_role": "SUBMITTER",
            "new_role": "SUBMITTER",
        },
        {
            "expected_role": "INVALID",
            "new_role": "REVIEWER",
        },
        {
            "expected_role": "SUBMITTER",
            "new_role": "REVIEWER",
            "actor_id": "attacker",
        },
    ],
)
async def test_invalid_role_change_request_is_rejected(
    override_dependencies,
    fake_repository,
    payload,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.patch(
            "/api/v1/tenants/tenant-a/members/user-456/role",
            json=payload,
        )

    assert response.status_code == 422
    assert getattr(fake_repository, "mutation_calls", []) == []


@pytest.mark.anyio
@pytest.mark.parametrize(
    "payload",
    [
        {"expected_role": "TENANT_ADMIN"},
        {"expected_role": "INVALID"},
        {
            "expected_role": "REVIEWER",
            "actor_id": "attacker",
        },
    ],
)
async def test_invalid_deactivation_request_is_rejected(
    override_dependencies,
    fake_repository,
    payload,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.post(
            "/api/v1/tenants/tenant-a/members/user-456/deactivate",
            json=payload,
        )

    assert response.status_code == 422
    assert getattr(fake_repository, "mutation_calls", []) == []


@pytest.mark.anyio
async def test_stale_membership_role_returns_conflict(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"
    fake_repository.mutation_error = MembershipStateConflictError()

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.patch(
            "/api/v1/tenants/tenant-a/members/user-456/role",
            json={
                "expected_role": "SUBMITTER",
                "new_role": "REVIEWER",
            },
        )

    assert response.status_code == 409
    assert len(fake_repository.mutation_calls) == 1


@pytest.mark.anyio
async def test_actor_losing_admin_privileges_returns_forbidden(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"
    fake_repository.mutation_error = MembershipActorAuthorizationError()

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.patch(
            "/api/v1/tenants/tenant-a/members/user-456/role",
            json={
                "expected_role": "SUBMITTER",
                "new_role": "REVIEWER",
            },
        )

    assert response.status_code == 403


@pytest.mark.anyio
async def test_user_tenant_pagination_returns_and_accepts_cursor(
    override_dependencies,
    fake_repository,
):
    last_key = {
        "PK": "USER#user-123",
        "SK": "TENANT#tenant-a",
    }
    fake_repository.membership_last_evaluated_key = last_key

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        first = await client.get("/api/v1/tenants?limit=1")

        assert first.status_code == 200
        cursor = first.json()["next_cursor"]
        assert isinstance(cursor, str)
        assert cursor

        fake_repository.membership_last_evaluated_key = None

        second = await client.get(
            "/api/v1/tenants",
            params={"limit": 1, "cursor": cursor},
        )

    assert second.status_code == 200
    assert second.json()["next_cursor"] is None
    assert len(fake_repository.list_calls) == 2
    assert fake_repository.list_calls[0] == {
        "user_id": "user-123",
        "limit": 1,
        "exclusive_start_key": None,
    }
    assert fake_repository.list_calls[1] == {
        "user_id": "user-123",
        "limit": 1,
        "exclusive_start_key": last_key,
    }


@pytest.mark.anyio
async def test_tenant_member_pagination_returns_and_accepts_cursor(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    last_key = {
        "PK": "USER#user-456",
        "SK": "TENANT#tenant-a",
        "GSI1PK": "TENANT#tenant-a",
        "GSI1SK": "USER#user-456",
    }
    fake_repository.tenant_members_last_evaluated_key = last_key

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        first = await client.get(
            "/api/v1/tenants/tenant-a/members",
            params={"limit": 1},
        )

        assert first.status_code == 200
        cursor = first.json()["next_cursor"]
        assert isinstance(cursor, str)
        assert cursor

        fake_repository.tenant_members_last_evaluated_key = None

        second = await client.get(
            "/api/v1/tenants/tenant-a/members",
            params={"limit": 1, "cursor": cursor},
        )

    assert second.status_code == 200
    assert second.json()["next_cursor"] is None
    assert len(fake_repository.tenant_member_calls) == 2
    assert fake_repository.tenant_member_calls[0] == {
        "tenant_id": "tenant-a",
        "limit": 1,
        "exclusive_start_key": None,
    }
    assert fake_repository.tenant_member_calls[1] == {
        "tenant_id": "tenant-a",
        "limit": 1,
        "exclusive_start_key": last_key,
    }


@pytest.mark.anyio
@pytest.mark.parametrize(
    "path",
    [
        "/api/v1/tenants?cursor=not-base64",
        "/api/v1/tenants?cursor=!",
    ],
)
async def test_user_tenant_listing_rejects_malformed_cursor(
    override_dependencies,
    fake_repository,
    path,
):
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get(path)

    assert response.status_code == 400
    assert fake_repository.list_calls == []


@pytest.mark.anyio
async def test_tenant_member_listing_rejects_malformed_cursor(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get(
            "/api/v1/tenants/tenant-a/members?cursor=not-base64"
        )

    assert response.status_code == 400
    assert fake_repository.tenant_member_calls == []


@pytest.mark.anyio
@pytest.mark.parametrize("limit", [0, 101])
async def test_user_tenant_listing_rejects_out_of_range_limit(
    override_dependencies,
    fake_repository,
    limit,
):
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get(
            "/api/v1/tenants",
            params={"limit": limit},
        )

    assert response.status_code == 422
    assert fake_repository.list_calls == []


@pytest.mark.anyio
@pytest.mark.parametrize("limit", [0, 101])
async def test_tenant_member_listing_rejects_out_of_range_limit(
    override_dependencies,
    fake_repository,
    limit,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"

    async with AsyncClient(
        transport=ASGITransport(app),
        base_url="http://test",
    ) as client:
        response = await client.get(
            "/api/v1/tenants/tenant-a/members",
            params={"limit": limit},
        )

    assert response.status_code == 422
    assert fake_repository.tenant_member_calls == []


@pytest.mark.anyio
async def test_user_tenant_listing_rejects_invalid_repository_cursor_key(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership_last_evaluated_key = {
        "PK": "USER#another-user",
        "SK": "TENANT#tenant-a",
    }

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants")

    assert response.status_code == 500


@pytest.mark.anyio
async def test_tenant_member_listing_rejects_invalid_repository_cursor_key(
    override_dependencies,
    fake_repository,
):
    fake_repository.membership["role"] = "TENANT_ADMIN"
    fake_repository.tenant_members_last_evaluated_key = {
        "PK": "USER#user-456",
        "SK": "TENANT#tenant-a",
        "GSI1PK": "TENANT#another-tenant",
        "GSI1SK": "USER#user-456",
    }

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        response = await client.get("/api/v1/tenants/tenant-a/members")

    assert response.status_code == 500


def test_user_membership_cursor_rejects_different_user():
    cursor = encode_user_membership_cursor(
        {
            "PK": "USER#user-123",
            "SK": "TENANT#tenant-a",
        },
        "user-123",
    )

    with pytest.raises(HTTPException) as exc_info:
        decode_user_membership_cursor(cursor, "another-user")

    assert exc_info.value.status_code == 400


@pytest.mark.parametrize(
    "changed_membership",
    [
        TenantMembership(
            user_id="user-123",
            tenant_id="tenant-b",
            role=TenantRole.TENANT_ADMIN,
            status="ACTIVE",
        ),
        TenantMembership(
            user_id="another-user",
            tenant_id="tenant-a",
            role=TenantRole.TENANT_ADMIN,
            status="ACTIVE",
        ),
        TenantMembership(
            user_id="user-123",
            tenant_id="tenant-a",
            role=TenantRole.REVIEWER,
            status="ACTIVE",
        ),
    ],
    ids=["different-tenant", "different-user", "different-role"],
)
def test_tenant_member_cursor_rejects_different_scope(changed_membership):
    original_membership = TenantMembership(
        user_id="user-123",
        tenant_id="tenant-a",
        role=TenantRole.TENANT_ADMIN,
        status="ACTIVE",
    )

    cursor = encode_tenant_member_cursor(
        {
            "PK": "USER#user-456",
            "SK": "TENANT#tenant-a",
            "GSI1PK": "TENANT#tenant-a",
            "GSI1SK": "USER#user-456",
        },
        original_membership,
    )

    with pytest.raises(HTTPException) as exc_info:
        decode_tenant_member_cursor(cursor, changed_membership)

    assert exc_info.value.status_code == 400
