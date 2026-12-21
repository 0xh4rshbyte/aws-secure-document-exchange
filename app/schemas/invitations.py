import re
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator

InvitationRole = Literal["SUBMITTER", "REVIEWER"]
InvitationStatus = Literal["PENDING", "ACCEPTED", "REVOKED"]


def normalize_email(value: str) -> str:
    """Normalize and validate an email address for invitation matching."""

    normalized = value.strip().lower()

    if (
        len(normalized) > 254
        or normalized.count("@") != 1
        or any(character.isspace() for character in normalized)
    ):
        raise ValueError("Invalid email address")

    local_part, domain = normalized.rsplit("@", 1)

    if (
        not local_part
        or len(local_part) > 64
        or not domain
        or "." not in domain
        or len(domain) > 253
    ):
        raise ValueError("Invalid email address")

    if (
        not re.fullmatch(r"[a-z0-9.!#$%&'*+/=?^_`{|}~-]+", local_part)
        or local_part.startswith(".")
        or local_part.endswith(".")
        or ".." in local_part
    ):
        raise ValueError("Invalid email address")

    labels = domain.split(".")

    if any(
        not label
        or len(label) > 63
        or label.startswith("-")
        or label.endswith("-")
        or not re.fullmatch(r"[a-z0-9-]+", label)
        for label in labels
    ):
        raise ValueError("Invalid email address")

    return normalized


class CreateInvitationRequest(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    email: str = Field(min_length=3, max_length=254)
    role: InvitationRole
    expires_in_hours: int = Field(default=168, strict=True, ge=1, le=168)

    @field_validator("email")
    @classmethod
    def validate_email(cls, value: str) -> str:
        return normalize_email(value)


class AcceptInvitationRequest(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    token: str = Field(min_length=32, max_length=256)


class RevokeInvitationRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")


class InvitationCreateResponse(BaseModel):
    """The raw token is returned once so the administrator can distribute it."""

    invitation_id: str
    tenant_id: str
    email: str
    role: InvitationRole
    status: Literal["PENDING"]
    created_at: str
    expires_at: int
    token: str


class InvitationListItem(BaseModel):
    invitation_id: str
    tenant_id: str
    email: str
    role: InvitationRole
    status: InvitationStatus
    created_by: str
    created_at: str
    expires_at: int
    accepted_at: str | None = None
    revoked_at: str | None = None


class InvitationListResponse(BaseModel):
    items: list[InvitationListItem]
    next_cursor: str | None = None


class InvitationMutationResponse(BaseModel):
    invitation_id: str
    tenant_id: str
    status: Literal["REVOKED"]
    updated_at: str


class InvitationAcceptanceResponse(BaseModel):
    tenant_id: str
    role: InvitationRole
    status: Literal["ACTIVE"]
    accepted_at: str
