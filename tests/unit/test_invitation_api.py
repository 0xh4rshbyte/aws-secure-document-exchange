import time
from datetime import UTC, datetime
from unittest.mock import MagicMock

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from httpx import ASGITransport, AsyncClient

from app.api.v1.endpoints.invitations import get_invitation_repository
from app.core.authorization import get_membership_repository
from app.core.config import Settings, get_settings
from app.core.jwks import JWKSProvider
from app.core.security import (
    AuthenticatedUser,
    get_current_user,
    get_jwks_provider,
)
from app.main import app

KID = "invitation-api-test-key"
USER_ID = "invitation-admin-123"
TENANT_ID = "tenant-invitation-test"


@pytest.fixture
def anyio_backend():
    return "asyncio"


@pytest.fixture
def signing_keys():
    private_key = rsa.generate_private_key(
        public_exponent=65537,
        key_size=2048,
    )

    public_numbers = private_key.public_key().public_numbers()

    jwks = {
        "keys": [
            {
                "kty": "RSA",
                "use": "sig",
                "alg": "RS256",
                "kid": KID,
                "n": jwt.utils.to_base64url_uint(public_numbers.n).decode(),
                "e": jwt.utils.to_base64url_uint(public_numbers.e).decode(),
            }
        ]
    }

    return private_key, jwks


@pytest.fixture
def configured_settings():
    return Settings(
        aws_region="ap-south-1",
        jwks_bucket_name="test-jwks-bucket",
        jwks_object_key="security/jwks.json",
        cognito_region="ap-south-1",
        cognito_user_pool_id="ap-south-1_TESTPOOL",
        cognito_api_client_id="test-api-client",
    )


@pytest.fixture
def jwks_provider(signing_keys):
    _, jwks = signing_keys

    provider = JWKSProvider(
        aws_region="ap-south-1",
        bucket_name="test-jwks-bucket",
        object_key="security/jwks.json",
        s3_client=MagicMock(),
    )

    provider._read_snapshot = lambda: (
        jwks,
        datetime.now(UTC),
    )

    return provider


@pytest.fixture
def membership_repository():
    repository = MagicMock()
    repository.get_membership.return_value = {
        "user_id": USER_ID,
        "tenant_id": TENANT_ID,
        "role": "TENANT_ADMIN",
        "status": "ACTIVE",
    }
    return repository


@pytest.fixture
def invitation_repository():
    return MagicMock()


@pytest.fixture
async def client():
    original_overrides = app.dependency_overrides.copy()

    try:
        app.dependency_overrides.clear()

        transport = ASGITransport(app=app)

        async with AsyncClient(
            transport=transport,
            base_url="http://test",
        ) as test_client:
            yield test_client
    finally:
        app.dependency_overrides.clear()
        app.dependency_overrides.update(original_overrides)


def configure_dependencies(
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
    *,
    user_id=USER_ID,
):
    app.dependency_overrides[get_current_user] = lambda: AuthenticatedUser(
        sub=user_id,
        client_id="test-api-client",
        token_use="access",
        scope="openid email cloudsec-api/access",
    )

    app.dependency_overrides[get_settings] = lambda: configured_settings

    app.dependency_overrides[get_jwks_provider] = lambda: jwks_provider

    app.dependency_overrides[get_membership_repository] = lambda: membership_repository

    app.dependency_overrides[get_invitation_repository] = lambda: invitation_repository


def create_id_token(private_key, settings, **overrides):
    now = int(time.time())

    claims = {
        "iss": settings.cognito_issuer,
        "sub": USER_ID,
        "aud": settings.cognito_api_client_id,
        "token_use": "id",
        "iat": now,
        "exp": now + 300,
        "email": "invitee@example.com",
        "email_verified": True,
    }

    claims.update(overrides)

    return jwt.encode(
        claims,
        private_key,
        algorithm="RS256",
        headers={"kid": KID},
    )


def configure_admin(
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    configure_dependencies(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )


def pending_invitation(**overrides):
    invitation = {
        "entity_type": "INVITATION",
        "invitation_id": "invitation-123",
        "tenant_id": TENANT_ID,
        "email": "invitee@example.com",
        "role": "REVIEWER",
        "status": "PENDING",
        "created_by": USER_ID,
        "created_at": "2026-12-01T10:00:00Z",
        "expires_at": int(time.time()) + 3600,
        "token_hash": "a" * 64,
    }
    invitation.update(overrides)
    return invitation


@pytest.mark.anyio
async def test_create_invitation_as_tenant_admin(
    client,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    response = await client.post(
        f"/api/v1/tenants/{TENANT_ID}/invitations",
        json={
            "email": " Invitee@Example.com ",
            "role": "REVIEWER",
            "expires_in_hours": 24,
        },
    )

    assert response.status_code == 201
    assert response.headers["cache-control"] == "no-store"
    assert response.headers["pragma"] == "no-cache"

    body = response.json()
    assert body["tenant_id"] == TENANT_ID
    assert body["email"] == "invitee@example.com"
    assert body["role"] == "REVIEWER"
    assert body["status"] == "PENDING"
    assert len(body["token"]) >= 32
    assert body["invitation_id"]

    invitation_repository.create_invitation.assert_called_once()


@pytest.mark.anyio
async def test_create_invitation_rejects_non_admin(
    client,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    membership_repository.get_membership.return_value["role"] = "SUBMITTER"

    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    response = await client.post(
        f"/api/v1/tenants/{TENANT_ID}/invitations",
        json={
            "email": "invitee@example.com",
            "role": "REVIEWER",
        },
    )

    assert response.status_code == 403
    invitation_repository.create_invitation.assert_not_called()


@pytest.mark.anyio
async def test_create_invitation_rejects_missing_membership(
    client,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    membership_repository.get_membership.return_value = None

    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    response = await client.post(
        f"/api/v1/tenants/{TENANT_ID}/invitations",
        json={
            "email": "invitee@example.com",
            "role": "REVIEWER",
        },
    )

    assert response.status_code == 403
    invitation_repository.create_invitation.assert_not_called()


@pytest.mark.anyio
async def test_create_invitation_rejects_cross_tenant_membership(
    client,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    membership_repository.get_membership.return_value["tenant_id"] = "different-tenant"

    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    response = await client.post(
        f"/api/v1/tenants/{TENANT_ID}/invitations",
        json={
            "email": "invitee@example.com",
            "role": "REVIEWER",
        },
    )

    assert response.status_code == 403
    invitation_repository.create_invitation.assert_not_called()


@pytest.mark.anyio
async def test_create_invitation_rejects_invalid_request(
    client,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    response = await client.post(
        f"/api/v1/tenants/{TENANT_ID}/invitations",
        json={
            "email": "not-an-email",
            "role": "TENANT_ADMIN",
            "unexpected": "field",
        },
    )

    assert response.status_code == 422
    invitation_repository.create_invitation.assert_not_called()


@pytest.mark.anyio
async def test_list_invitations_does_not_expose_token_material(
    client,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    invitation_repository.list_tenant_invitations.return_value = {
        "items": [pending_invitation()],
        "last_evaluated_key": None,
    }

    response = await client.get(f"/api/v1/tenants/{TENANT_ID}/invitations")

    assert response.status_code == 200

    body = response.json()
    assert len(body["items"]) == 1

    item = body["items"][0]
    assert item["invitation_id"] == "invitation-123"
    assert item["email"] == "invitee@example.com"
    assert "token" not in item
    assert "token_hash" not in item
    assert "raw_token" not in item


@pytest.mark.anyio
async def test_list_invitations_rejects_invalid_limit(
    client,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    response = await client.get(f"/api/v1/tenants/{TENANT_ID}/invitations?limit=101")

    assert response.status_code == 422
    invitation_repository.list_tenant_invitations.assert_not_called()


@pytest.mark.anyio
async def test_list_invitations_rejects_non_admin(
    client,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    membership_repository.get_membership.return_value["role"] = "REVIEWER"

    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    response = await client.get(f"/api/v1/tenants/{TENANT_ID}/invitations")

    assert response.status_code == 403
    invitation_repository.list_tenant_invitations.assert_not_called()


@pytest.mark.anyio
async def test_revoke_invitation_as_tenant_admin(
    client,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    invitation_repository.get_invitation_by_id.return_value = pending_invitation()

    response = await client.post(
        f"/api/v1/tenants/{TENANT_ID}/invitations/invitation-123/revoke"
    )

    assert response.status_code == 200
    body = response.json()
    assert body["invitation_id"] == "invitation-123"
    assert body["tenant_id"] == TENANT_ID
    assert body["status"] == "REVOKED"
    assert "token" not in body
    assert "token_hash" not in body

    invitation_repository.revoke_invitation.assert_called_once()


@pytest.mark.anyio
async def test_revoke_invitation_rejects_non_admin(
    client,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    membership_repository.get_membership.return_value["role"] = "SUBMITTER"

    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    response = await client.post(
        f"/api/v1/tenants/{TENANT_ID}/invitations/invitation-123/revoke"
    )

    assert response.status_code == 403
    invitation_repository.get_invitation_by_id.assert_not_called()
    invitation_repository.revoke_invitation.assert_not_called()


@pytest.mark.anyio
async def test_accept_invitation_requires_identity_token(
    client,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    response = await client.post(
        "/api/v1/invitations/accept",
        json={"token": "x" * 43},
    )

    assert response.status_code == 422
    invitation_repository.get_invitation.assert_not_called()


@pytest.mark.anyio
async def test_accept_invitation_rejects_subject_mismatch(
    client,
    signing_keys,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    private_key, _ = signing_keys
    id_token = create_id_token(
        private_key,
        configured_settings,
        sub="different-user",
    )

    response = await client.post(
        "/api/v1/invitations/accept",
        json={"token": "x" * 43},
        headers={"X-Cognito-ID-Token": id_token},
    )

    assert response.status_code == 401
    invitation_repository.get_invitation.assert_not_called()


@pytest.mark.anyio
async def test_accept_invitation_rejects_unverified_email(
    client,
    signing_keys,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    private_key, _ = signing_keys
    id_token = create_id_token(
        private_key,
        configured_settings,
        email_verified=False,
    )

    response = await client.post(
        "/api/v1/invitations/accept",
        json={"token": "x" * 43},
        headers={"X-Cognito-ID-Token": id_token},
    )

    assert response.status_code == 401
    invitation_repository.get_invitation.assert_not_called()


@pytest.mark.anyio
async def test_accept_invitation_rejects_email_mismatch(
    client,
    signing_keys,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    invitation_repository.get_invitation.return_value = pending_invitation(
        email="someone-else@example.com"
    )

    private_key, _ = signing_keys
    id_token = create_id_token(
        private_key,
        configured_settings,
    )

    response = await client.post(
        "/api/v1/invitations/accept",
        json={"token": "x" * 43},
        headers={"X-Cognito-ID-Token": id_token},
    )

    assert response.status_code == 404
    invitation_repository.accept_invitation.assert_not_called()


@pytest.mark.anyio
async def test_accept_invitation_success(
    client,
    signing_keys,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    invitation_repository.get_invitation.return_value = pending_invitation()

    private_key, _ = signing_keys
    id_token = create_id_token(
        private_key,
        configured_settings,
    )

    response = await client.post(
        "/api/v1/invitations/accept",
        json={"token": "x" * 43},
        headers={"X-Cognito-ID-Token": id_token},
    )

    assert response.status_code == 200

    body = response.json()
    assert body["tenant_id"] == TENANT_ID
    assert body["role"] == "REVIEWER"
    assert body["status"] == "ACTIVE"
    assert body["accepted_at"]

    invitation_repository.accept_invitation.assert_called_once()

    call_args = invitation_repository.accept_invitation.call_args
    membership = call_args.args[1]
    assert membership["user_id"] == USER_ID
    assert membership["tenant_id"] == TENANT_ID
    assert membership["role"] == "REVIEWER"
    assert membership["status"] == "ACTIVE"


@pytest.mark.anyio
async def test_accept_invitation_rejects_invalid_request_fields(
    client,
    configured_settings,
    jwks_provider,
    membership_repository,
    invitation_repository,
):
    configure_admin(
        configured_settings,
        jwks_provider,
        membership_repository,
        invitation_repository,
    )

    response = await client.post(
        "/api/v1/invitations/accept",
        json={
            "token": "x" * 43,
            "tenant_id": "attacker-selected-tenant",
            "role": "TENANT_ADMIN",
        },
        headers={"X-Cognito-ID-Token": "not-used"},
    )

    assert response.status_code == 422
    invitation_repository.get_invitation.assert_not_called()
