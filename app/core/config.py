import re
from functools import lru_cache
from urllib.parse import urlsplit

from pydantic import Field, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

AWS_REGION_PATTERN = re.compile(r"^[a-z]{2}(?:-[a-z0-9]+)+-\d$")
COGNITO_IDENTIFIER_PATTERN = re.compile(r"^[A-Za-z0-9]+$")
STAGE_PREFIX_PATTERN = re.compile(r"^/[A-Za-z0-9_-]+(?:/[A-Za-z0-9_-]+)*$")
ALLOWED_LOG_LEVELS = {"DEBUG", "INFO", "WARNING", "ERROR", "CRITICAL"}


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    cors_allowed_origins: list[str] = Field(
        default_factory=lambda: ["http://localhost:5173"]
    )

    app_name: str = "Secure Multi-Tenant Document Exchange Platform"
    app_version: str = "0.1.0"
    environment: str = "production"
    debug: bool = False
    log_level: str = Field(default="INFO")
    api_gateway_stage_prefix: str = ""

    max_documents_per_submission: int = Field(default=10, gt=0)
    max_submission_bytes: int = Field(default=50 * 1024 * 1024, gt=0)

    aws_region: str = "ap-south-1"
    dynamodb_endpoint_url: str | None = None

    submissions_table_name: str = "cloudsec-submissions-dev"
    memberships_table_name: str = "cloudsec-tenant-memberships-dev"
    tenants_table_name: str = "cloudsec-tenants-dev"
    audit_events_table_name: str = "cloudsec-audit-events-dev"
    invitations_table_name: str = "cloudsec-invitations-dev"

    documents_bucket_name: str | None = None
    documents_kms_key_arn: str | None = None

    cognito_region: str | None = None
    cognito_user_pool_id: str | None = None
    cognito_api_client_id: str | None = None

    # Added JWKS configuration fields
    jwks_bucket_name: str | None = None
    jwks_object_key: str = "security/jwks.json"

    @field_validator("log_level", mode="before")
    @classmethod
    def validate_log_level(cls, value: object) -> str:
        if not isinstance(value, str):
            raise ValueError("Log level must be a string")

        normalized = value.strip().upper()

        if normalized not in ALLOWED_LOG_LEVELS:
            raise ValueError(
                "Log level must be DEBUG, INFO, WARNING, ERROR, or CRITICAL"
            )

        return normalized

    @field_validator("api_gateway_stage_prefix", mode="before")
    @classmethod
    def validate_api_gateway_stage_prefix(cls, value: object) -> str:
        if not isinstance(value, str):
            raise ValueError("API Gateway stage prefix must be a string")

        if value == "":
            return value

        if not value.isascii() or not STAGE_PREFIX_PATTERN.fullmatch(value):
            raise ValueError(
                "API Gateway stage prefix must be an empty string or a normalized ASCII path"
            )

        return value

    @field_validator("cors_allowed_origins")
    @classmethod
    def validate_cors_allowed_origins(cls, value: list[str]) -> list[str]:
        for origin in value:
            if (
                not isinstance(origin, str)
                or not origin
                or origin != origin.strip()
                or origin == "*"
                or any(character.isspace() for character in origin)
                or "?" in origin
                or "#" in origin
            ):
                raise ValueError("CORS origins must be explicit HTTP or HTTPS origins")

            try:
                parsed = urlsplit(origin)
                hostname = parsed.hostname
                parsed.port
            except ValueError as exc:
                raise ValueError("CORS origin is invalid") from exc

            if (
                parsed.scheme not in {"http", "https"}
                or not parsed.netloc
                or not hostname
                or parsed.username is not None
                or parsed.password is not None
                or parsed.path != ""
            ):
                raise ValueError(
                    "CORS origins must contain only an HTTP or HTTPS origin"
                )

        return value

    @field_validator("environment", mode="before")
    @classmethod
    def validate_environment(cls, value: object) -> str:
        """Normalize and validate the deployment environment."""

        if not isinstance(value, str):
            raise ValueError("Environment must be a string")  # noqa: TRY004

        normalized = value.strip().lower()
        allowed = {"development", "test", "production"}

        if normalized not in allowed:
            raise ValueError("Environment must be development, test, or production")

        return normalized

    def validate_cognito_configuration(self) -> None:
        """Validate the complete Cognito configuration."""

        region = self.cognito_region
        user_pool_id = self.cognito_user_pool_id
        client_id = self.cognito_api_client_id

        if not region or not user_pool_id or not client_id:
            raise ValueError("Cognito configuration is incomplete")

        if not AWS_REGION_PATTERN.fullmatch(region):
            raise ValueError("Cognito region is invalid")

        if len(user_pool_id) > 128 or "_" not in user_pool_id:
            raise ValueError("Cognito user pool ID is invalid")

        pool_region, pool_suffix = user_pool_id.split("_", 1)

        if pool_region != region or not COGNITO_IDENTIFIER_PATTERN.fullmatch(
            pool_suffix
        ):
            raise ValueError("Cognito user pool ID is invalid")

        if len(client_id) > 128 or not COGNITO_IDENTIFIER_PATTERN.fullmatch(client_id):
            raise ValueError("Cognito app client ID is invalid")

    @property
    def cognito_issuer(self) -> str:
        region = self.cognito_region
        user_pool_id = self.cognito_user_pool_id

        if not region or not user_pool_id:
            raise ValueError("Cognito user pool configuration is missing")

        if not AWS_REGION_PATTERN.fullmatch(region):
            raise ValueError("Cognito region is invalid")

        if len(user_pool_id) > 128 or "_" not in user_pool_id:
            raise ValueError("Cognito user pool ID is invalid")

        pool_region, pool_suffix = user_pool_id.split("_", 1)

        if pool_region != region or not COGNITO_IDENTIFIER_PATTERN.fullmatch(
            pool_suffix
        ):
            raise ValueError("Cognito user pool ID is invalid")

        return f"https://cognito-idp.{region}.amazonaws.com/{user_pool_id}"

    @property
    def cognito_jwks_url(self) -> str:
        return f"{self.cognito_issuer}/.well-known/jwks.json"


@lru_cache
def get_settings() -> Settings:
    return Settings()
