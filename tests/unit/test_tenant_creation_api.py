import time
from datetime import UTC, datetime
from unittest.mock import MagicMock

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from httpx import ASGITransport, AsyncClient

from app.api.v1.endpoints.tenants import get_tenant_repository
from app.core.config import Settings, get_settings
from app.core.jwks import JWKSProvider
from app.core.security import (
    AuthenticatedUser,
    get_current_user,
    get_jwks_provider,
)
from app.main import app

KID = "tenant-api-test-key"
USER_ID = "test-user-123"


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
def repository():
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


def create_id_token(private_key, settings, **overrides):
    now = int(time.time())

    claims = {
        "iss": settings.cognito_issuer,
        "sub": USER_ID,
        "aud": settings.cognito_api_client_id,
        "token_use": "id",
        "iat": now,
        "exp": now + 300,
        "email": "user@example.com",
        "email_verified": True,
    }

    claims.update(overrides)

    return jwt.encode(
        claims,
        private_key,
        algorithm="RS256",
        headers={"kid": KID},
    )


def configure_dependencies(
    configured_settings,
    jwks_provider,
    repository,
):
    app.dependency_overrides[get_current_user] = lambda: AuthenticatedUser(
        sub=USER_ID,
        client_id="test-api-client",
        token_use="access",
        scope="openid email cloudsec-api/access",
    )

    app.dependency_overrides[get_settings] = lambda: configured_settings

    app.dependency_overrides[get_jwks_provider] = lambda: jwks_provider

    app.dependency_overrides[get_tenant_repository] = lambda: repository


@pytest.mark.anyio
async def test_create_tenant_requires_identity_token(
    client,
    configured_settings,
    jwks_provider,
    repository,
):
    configure_dependencies(
        configured_settings,
        jwks_provider,
        repository,
    )

    response = await client.post(
        "/api/v1/tenants",
        json={"name": "Example Organization"},
    )

    assert response.status_code == 422
    repository.create_tenant.assert_not_called()


@pytest.mark.anyio
async def test_create_tenant_rejects_mismatched_identity_subject(
    client,
    signing_keys,
    configured_settings,
    jwks_provider,
    repository,
):
    configure_dependencies(
        configured_settings,
        jwks_provider,
        repository,
    )

    private_key, _ = signing_keys

    token = create_id_token(
        private_key,
        configured_settings,
        sub="different-user",
    )

    response = await client.post(
        "/api/v1/tenants",
        json={"name": "Example Organization"},
        headers={"X-Cognito-ID-Token": token},
    )

    assert response.status_code == 401
    repository.create_tenant.assert_not_called()


@pytest.mark.anyio
async def test_create_tenant_rejects_unverified_email(
    client,
    signing_keys,
    configured_settings,
    jwks_provider,
    repository,
):
    configure_dependencies(
        configured_settings,
        jwks_provider,
        repository,
    )

    private_key, _ = signing_keys

    token = create_id_token(
        private_key,
        configured_settings,
        email_verified=False,
    )

    response = await client.post(
        "/api/v1/tenants",
        json={"name": "Example Organization"},
        headers={"X-Cognito-ID-Token": token},
    )

    assert response.status_code == 401
    repository.create_tenant.assert_not_called()


@pytest.mark.anyio
async def test_create_tenant_success(
    client,
    signing_keys,
    configured_settings,
    jwks_provider,
    repository,
):
    configure_dependencies(
        configured_settings,
        jwks_provider,
        repository,
    )

    private_key, _ = signing_keys

    token = create_id_token(
        private_key,
        configured_settings,
    )

    response = await client.post(
        "/api/v1/tenants",
        json={"name": "Example Organization"},
        headers={"X-Cognito-ID-Token": token},
    )

    assert response.status_code == 201

    body = response.json()

    assert body["tenant_id"]
    assert body["name"] == "Example Organization"
    assert body["role"] == "TENANT_ADMIN"
    assert body["status"] == "ACTIVE"

    repository.create_tenant.assert_called_once()

    tenant, membership, audit = repository.create_tenant.call_args.args

    assert tenant["created_by"] == USER_ID
    assert membership["user_id"] == USER_ID
    assert membership["role"] == "TENANT_ADMIN"
    assert audit["actor_id"] == USER_ID


@pytest.mark.anyio
async def test_create_tenant_rejects_invalid_request(
    client,
    configured_settings,
    jwks_provider,
    repository,
):
    configure_dependencies(
        configured_settings,
        jwks_provider,
        repository,
    )

    response = await client.post(
        "/api/v1/tenants",
        json={"name": "X", "unexpected": "field"},
        headers={"X-Cognito-ID-Token": "invalid"},
    )

    assert response.status_code == 422
    repository.create_tenant.assert_not_called()
