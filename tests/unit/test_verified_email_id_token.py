import asyncio
import time
from datetime import UTC, datetime
from unittest.mock import MagicMock

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi import HTTPException

from app.core.config import Settings
from app.core.jwks import JWKSProvider, JWKSUnavailableError
from app.core.security import verify_verified_email_id_token

KID = "test-id-signing-key"
USER_ID = "test-user-123"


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
def settings():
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


def create_id_token(
    private_key,
    settings,
    **overrides,
):
    now = int(time.time())

    claims = {
        "iss": settings.cognito_issuer,
        "sub": USER_ID,
        "aud": settings.cognito_api_client_id,
        "token_use": "id",
        "iat": now,
        "exp": now + 300,
        "email": "Harsh@example.com",
        "email_verified": True,
    }

    claims.update(overrides)

    return jwt.encode(
        claims,
        private_key,
        algorithm="RS256",
        headers={"kid": KID},
    )


def test_valid_verified_email_id_token(
    signing_keys,
    settings,
    jwks_provider,
):
    private_key, _ = signing_keys

    token = create_id_token(private_key, settings)

    email = asyncio.run(
        verify_verified_email_id_token(
            token,
            USER_ID,
            settings,
            jwks_provider,
        )
    )

    assert email == "harsh@example.com"


@pytest.mark.parametrize(
    "overrides",
    [
        {"iss": "https://invalid-issuer.example.com"},
        {"aud": "another-client"},
        {"token_use": "access"},
        {"sub": "another-user"},
        {"email_verified": False},
        {"email_verified": "true"},
        {"email": ""},
        {"email": "invalid-email"},
        {"email": " invalid@example.com"},
        {"email": "invalid@example.com "},
        {"email": "x" * 250 + "@example.com"},
        {"exp": int(time.time()) - 60},
        {"iat": int(time.time()) + 120},
    ],
)
def test_rejects_invalid_id_token_claims(
    signing_keys,
    settings,
    jwks_provider,
    overrides,
):
    private_key, _ = signing_keys

    token = create_id_token(
        private_key,
        settings,
        **overrides,
    )

    with pytest.raises(HTTPException) as exc:
        asyncio.run(
            verify_verified_email_id_token(
                token,
                USER_ID,
                settings,
                jwks_provider,
            )
        )

    assert exc.value.status_code == 401


def test_rejects_wrong_expected_subject(
    signing_keys,
    settings,
    jwks_provider,
):
    private_key, _ = signing_keys
    token = create_id_token(private_key, settings)

    with pytest.raises(HTTPException) as exc:
        asyncio.run(
            verify_verified_email_id_token(
                token,
                "different-user",
                settings,
                jwks_provider,
            )
        )

    assert exc.value.status_code == 401


def test_rejects_invalid_signature(settings, jwks_provider):
    another_key = rsa.generate_private_key(
        public_exponent=65537,
        key_size=2048,
    )

    token = create_id_token(another_key, settings)

    with pytest.raises(HTTPException) as exc:
        asyncio.run(
            verify_verified_email_id_token(
                token,
                USER_ID,
                settings,
                jwks_provider,
            )
        )

    assert exc.value.status_code == 401


def test_rejects_non_rs256_algorithm(
    signing_keys,
    settings,
    jwks_provider,
):
    _private_key, _ = signing_keys
    now = int(time.time())

    token = jwt.encode(
        {
            "iss": settings.cognito_issuer,
            "sub": USER_ID,
            "aud": settings.cognito_api_client_id,
            "token_use": "id",
            "iat": now,
            "exp": now + 300,
            "email": "user@example.com",
            "email_verified": True,
        },
        "test-secret-key-with-at-least-32-bytes",
        algorithm="HS256",
        headers={"kid": KID},
    )

    with pytest.raises(HTTPException) as exc:
        asyncio.run(
            verify_verified_email_id_token(
                token,
                USER_ID,
                settings,
                jwks_provider,
            )
        )

    assert exc.value.status_code == 401


def test_rejects_missing_required_claim(
    signing_keys,
    settings,
    jwks_provider,
):
    private_key, _ = signing_keys

    token = create_id_token(
        private_key,
        settings,
        sub=None,
    )

    with pytest.raises(HTTPException) as exc:
        asyncio.run(
            verify_verified_email_id_token(
                token,
                USER_ID,
                settings,
                jwks_provider,
            )
        )

    assert exc.value.status_code == 401


def test_rejects_missing_app_client_configuration(
    signing_keys,
    jwks_provider,
):
    private_key, _ = signing_keys
    settings = Settings()

    token = jwt.encode(
        {
            "iss": "https://cognito-idp.ap-south-1.amazonaws.com/ap-south-1_TESTPOOL",
            "sub": USER_ID,
            "aud": "test-client",
            "token_use": "id",
            "iat": int(time.time()),
            "exp": int(time.time()) + 300,
            "email": "user@example.com",
            "email_verified": True,
        },
        private_key,
        algorithm="RS256",
        headers={"kid": KID},
    )

    with pytest.raises(HTTPException) as exc:
        asyncio.run(
            verify_verified_email_id_token(
                token,
                USER_ID,
                settings,
                jwks_provider,
            )
        )

    assert exc.value.status_code == 401


def test_jwks_unavailable_returns_503(signing_keys, settings):
    private_key, _ = signing_keys
    token = create_id_token(private_key, settings)

    class UnavailableJWKSProvider:
        async def get_signing_key(self, kid):
            raise JWKSUnavailableError("Simulated JWKS outage")

    with pytest.raises(HTTPException) as exc:
        asyncio.run(
            verify_verified_email_id_token(
                token,
                USER_ID,
                settings,
                UnavailableJWKSProvider(),
            )
        )

    assert exc.value.status_code == 503


def test_rejects_oversized_token(settings, jwks_provider):
    token = "a" * 20000

    with pytest.raises(HTTPException) as exc:
        asyncio.run(
            verify_verified_email_id_token(
                token,
                USER_ID,
                settings,
                jwks_provider,
            )
        )

    assert exc.value.status_code == 401
