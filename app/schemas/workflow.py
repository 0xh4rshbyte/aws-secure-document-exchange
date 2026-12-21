from enum import Enum
from typing import Annotated, Literal

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    field_validator,
    model_validator,
)


class SubmissionStatus(str, Enum):
    DRAFT = "DRAFT"
    SUBMITTED = "SUBMITTED"
    IN_REVIEW = "IN_REVIEW"
    APPROVED = "APPROVED"
    REJECTED = "REJECTED"
    NEEDS_CHANGES = "NEEDS_CHANGES"
    CLOSED = "CLOSED"


SubmissionActorRole = Literal["SUBMITTER", "REVIEWER"]
TenantAdminActorRole = Literal["TENANT_ADMIN"]
MembershipRole = Literal["SUBMITTER", "REVIEWER"]
MembershipStatus = Literal["ACTIVE", "INACTIVE"]


class SubmissionTransitionRequest(BaseModel):
    model_config = ConfigDict(
        extra="forbid",
        str_strip_whitespace=True,
    )

    target_status: SubmissionStatus
    expected_version: int = Field(strict=True, ge=1)
    reason: str | None = Field(default=None, min_length=1, max_length=2000)

    @field_validator("reason")
    @classmethod
    def normalize_reason(cls, value: str | None) -> str | None:
        if value is not None and not value.strip():
            raise ValueError("Reason cannot be blank")

        return value


class SubmissionTransitionResponse(BaseModel):
    tenant_id: str
    submission_id: str
    previous_status: SubmissionStatus
    status: SubmissionStatus
    version: int
    updated_at: str


class AuditEventResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    event_id: str
    event_type: Literal[
        "SUBMISSION_STATUS_CHANGED",
        "SUBMISSION_CREATED",
        "DOCUMENT_UPLOAD_RESERVED",
        "DOCUMENT_UPLOAD_COMPLETED",
        "DOCUMENT_DOWNLOAD_AUTHORIZED",
    ]
    tenant_id: str
    submission_id: str
    actor_id: str
    actor_role: str
    timestamp: str
    request_id: str

    previous_status: SubmissionStatus | None = None
    new_status: SubmissionStatus | None = None
    previous_version: int | None = None
    new_version: int | None = None
    reason: str | None = None

    document_id: str | None = None
    size_bytes: int | None = Field(default=None, strict=True, gt=0, le=10 * 1024 * 1024)
    content_type: (
        Literal[
            "application/pdf",
            "image/jpeg",
            "image/png",
        ]
        | None
    ) = None

    @model_validator(mode="after")
    def validate_event_fields(self):
        event_rules = {
            "SUBMISSION_STATUS_CHANGED": (
                {"SUBMITTER", "REVIEWER"},
                {
                    "previous_status",
                    "new_status",
                    "previous_version",
                    "new_version",
                    "reason",
                },
                {
                    "previous_status",
                    "new_status",
                    "previous_version",
                    "new_version",
                },
            ),
            "SUBMISSION_CREATED": (
                {"SUBMITTER"},
                set(),
                set(),
            ),
            "DOCUMENT_UPLOAD_RESERVED": (
                {"SUBMITTER"},
                {"document_id", "size_bytes", "content_type"},
                {"document_id", "size_bytes", "content_type"},
            ),
            "DOCUMENT_UPLOAD_COMPLETED": (
                {"SUBMITTER"},
                {"document_id", "size_bytes", "content_type"},
                {"document_id", "size_bytes", "content_type"},
            ),
            "DOCUMENT_DOWNLOAD_AUTHORIZED": (
                {"SUBMITTER", "REVIEWER"},
                {"document_id"},
                {"document_id"},
            ),
        }

        allowed_roles, allowed_fields, required_fields = event_rules[self.event_type]

        if self.actor_role not in allowed_roles:
            raise ValueError("Invalid actor role for audit event")

        for field_name in required_fields:
            if getattr(self, field_name) is None:
                raise ValueError(f"{field_name} is required for {self.event_type}")

        optional_event_fields = {
            "previous_status",
            "new_status",
            "previous_version",
            "new_version",
            "reason",
            "document_id",
            "size_bytes",
            "content_type",
        }

        for field_name in optional_event_fields - allowed_fields:
            if getattr(self, field_name) is not None:
                raise ValueError(f"{field_name} is not valid for {self.event_type}")

        return self


class AuditEventListResponse(BaseModel):
    items: list[AuditEventResponse]
    next_cursor: str | None = None


class TenantAuditEventBase(BaseModel):
    event_id: str
    tenant_id: str
    actor_id: str
    actor_role: str
    timestamp: str
    request_id: str


class TenantSubmissionAuditEvent(TenantAuditEventBase):
    actor_role: SubmissionActorRole
    event_type: Literal["SUBMISSION_STATUS_CHANGED"]
    submission_id: str
    previous_status: SubmissionStatus
    new_status: SubmissionStatus
    previous_version: int
    new_version: int
    reason: str | None = None


class TenantSubmissionCreatedAuditEvent(TenantAuditEventBase):
    actor_role: Literal["SUBMITTER"]
    event_type: Literal["SUBMISSION_CREATED"]
    submission_id: str


class TenantDocumentUploadReservedAuditEvent(TenantAuditEventBase):
    actor_role: Literal["SUBMITTER"]
    event_type: Literal["DOCUMENT_UPLOAD_RESERVED"]
    submission_id: str
    document_id: str
    size_bytes: int = Field(strict=True, gt=0, le=10 * 1024 * 1024)
    content_type: Literal[
        "application/pdf",
        "image/jpeg",
        "image/png",
    ]


class TenantDocumentUploadCompletedAuditEvent(TenantAuditEventBase):
    actor_role: Literal["SUBMITTER"]
    event_type: Literal["DOCUMENT_UPLOAD_COMPLETED"]
    submission_id: str
    document_id: str
    size_bytes: int = Field(strict=True, gt=0, le=10 * 1024 * 1024)
    content_type: Literal[
        "application/pdf",
        "image/jpeg",
        "image/png",
    ]


class TenantDocumentDownloadAuthorizedAuditEvent(TenantAuditEventBase):
    actor_role: SubmissionActorRole
    event_type: Literal["DOCUMENT_DOWNLOAD_AUTHORIZED"]
    submission_id: str
    document_id: str


class TenantMembershipRoleAuditEvent(TenantAuditEventBase):
    actor_role: TenantAdminActorRole
    event_type: Literal["MEMBERSHIP_ROLE_CHANGED"]
    target_user_id: str
    previous_role: MembershipRole
    new_role: MembershipRole


class TenantMembershipDeactivationAuditEvent(TenantAuditEventBase):
    actor_role: TenantAdminActorRole
    event_type: Literal["MEMBERSHIP_DEACTIVATED"]
    target_user_id: str
    previous_status: MembershipStatus
    new_status: MembershipStatus


class TenantCreatedAuditEvent(TenantAuditEventBase):
    model_config = ConfigDict(extra="forbid")

    actor_role: Literal["TENANT_ADMIN"]
    event_type: Literal["TENANT_CREATED"]
    tenant_name: str = Field(min_length=2, max_length=100)


class TenantAdminProvisionedAuditEvent(TenantAuditEventBase):
    actor_role: Literal["PROVISIONING_OPERATOR"]
    event_type: Literal["TENANT_ADMIN_PROVISIONED"]
    target_user_id: str
    new_role: Literal["TENANT_ADMIN"]
    new_status: Literal["ACTIVE"]


class TenantInvitationCreatedAuditEvent(TenantAuditEventBase):
    model_config = ConfigDict(extra="forbid")

    actor_role: TenantAdminActorRole
    event_type: Literal["INVITATION_CREATED"]
    invitation_id: str = Field(min_length=1, max_length=128)
    email: str = Field(min_length=3, max_length=254)
    role: MembershipRole


class TenantInvitationRevokedAuditEvent(TenantAuditEventBase):
    model_config = ConfigDict(extra="forbid")

    actor_role: TenantAdminActorRole
    event_type: Literal["INVITATION_REVOKED"]
    invitation_id: str = Field(min_length=1, max_length=128)
    email: str = Field(min_length=3, max_length=254)
    role: MembershipRole


class TenantInvitationAcceptedAuditEvent(TenantAuditEventBase):
    model_config = ConfigDict(extra="forbid")

    actor_role: MembershipRole
    event_type: Literal["INVITATION_ACCEPTED"]
    invitation_id: str = Field(min_length=1, max_length=128)
    email: str = Field(min_length=3, max_length=254)
    role: MembershipRole


TenantAuditEvent = Annotated[
    TenantSubmissionAuditEvent
    | TenantSubmissionCreatedAuditEvent
    | TenantDocumentUploadReservedAuditEvent
    | TenantDocumentUploadCompletedAuditEvent
    | TenantDocumentDownloadAuthorizedAuditEvent
    | TenantMembershipRoleAuditEvent
    | TenantMembershipDeactivationAuditEvent
    | TenantAdminProvisionedAuditEvent
    | TenantCreatedAuditEvent
    | TenantInvitationCreatedAuditEvent
    | TenantInvitationRevokedAuditEvent
    | TenantInvitationAcceptedAuditEvent,
    Field(discriminator="event_type"),
]


class TenantAuditEventListResponse(BaseModel):
    items: list[TenantAuditEvent]
    next_cursor: str | None = None
