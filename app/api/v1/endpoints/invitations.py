from typing import Annotated

from fastapi import APIRouter, Depends, Header, Query, Response, status

from app.core.authorization import (
    TenantMembership,
    require_tenant_admin,
)
from app.core.config import Settings, get_settings
from app.core.jwks import JWKSProvider
from app.core.security import (
    AuthenticatedUser,
    get_current_user,
    get_jwks_provider,
    verify_verified_email_id_token,
)
from app.repositories.invitations import DynamoDBInvitationRepository
from app.schemas.invitations import (
    AcceptInvitationRequest,
    CreateInvitationRequest,
    InvitationAcceptanceResponse,
    InvitationCreateResponse,
    InvitationListResponse,
    InvitationMutationResponse,
)
from app.services.invitations import (
    accept_invitation,
    create_invitation,
    list_invitations,
    revoke_invitation,
)

admin_router = APIRouter(prefix="/tenants", tags=["Invitations"])
accept_router = APIRouter(prefix="/invitations", tags=["Invitations"])


def get_invitation_repository(
    settings: Annotated[Settings, Depends(get_settings)],
) -> DynamoDBInvitationRepository:
    return DynamoDBInvitationRepository(settings)


@admin_router.post(
    "/{tenant_id}/invitations",
    response_model=InvitationCreateResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_invitation_endpoint(
    request: CreateInvitationRequest,
    response: Response,
    membership: Annotated[
        TenantMembership,
        Depends(require_tenant_admin),
    ],
    repository: Annotated[
        DynamoDBInvitationRepository,
        Depends(get_invitation_repository),
    ],
) -> InvitationCreateResponse:
    result = await create_invitation(
        membership=membership,
        request=request,
        repository=repository,
    )
    response.headers["Cache-Control"] = "no-store"
    response.headers["Pragma"] = "no-cache"
    return result


@admin_router.get(
    "/{tenant_id}/invitations",
    response_model=InvitationListResponse,
)
async def list_invitations_endpoint(
    membership: Annotated[
        TenantMembership,
        Depends(require_tenant_admin),
    ],
    repository: Annotated[
        DynamoDBInvitationRepository,
        Depends(get_invitation_repository),
    ],
    limit: int = Query(default=50, ge=1, le=100),
    cursor: str | None = Query(default=None, max_length=4096),
) -> InvitationListResponse:
    return await list_invitations(
        membership=membership,
        repository=repository,
        limit=limit,
        cursor=cursor,
    )


@admin_router.post(
    "/{tenant_id}/invitations/{invitation_id}/revoke",
    response_model=InvitationMutationResponse,
)
async def revoke_invitation_endpoint(
    invitation_id: str,
    membership: Annotated[
        TenantMembership,
        Depends(require_tenant_admin),
    ],
    repository: Annotated[
        DynamoDBInvitationRepository,
        Depends(get_invitation_repository),
    ],
) -> InvitationMutationResponse:
    return await revoke_invitation(
        membership=membership,
        invitation_id=invitation_id,
        repository=repository,
    )


@accept_router.post(
    "/accept",
    response_model=InvitationAcceptanceResponse,
)
async def accept_invitation_endpoint(
    request: AcceptInvitationRequest,
    current_user: Annotated[
        AuthenticatedUser,
        Depends(get_current_user),
    ],
    id_token: Annotated[
        str,
        Header(alias="X-Cognito-ID-Token", min_length=1, max_length=16384),
    ],
    settings: Annotated[Settings, Depends(get_settings)],
    jwks_provider: Annotated[JWKSProvider, Depends(get_jwks_provider)],
    repository: Annotated[
        DynamoDBInvitationRepository,
        Depends(get_invitation_repository),
    ],
) -> InvitationAcceptanceResponse:
    verified_email = await verify_verified_email_id_token(
        token=id_token,
        expected_sub=current_user.sub,
        settings=settings,
        jwks_provider=jwks_provider,
    )

    return await accept_invitation(
        user_id=current_user.sub,
        verified_email=verified_email,
        request=request,
        repository=repository,
    )
