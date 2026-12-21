from typing import Annotated

from fastapi import APIRouter, Depends, Header, Query, status

from app.core.authorization import (
    TenantMembership,
    get_membership_repository,
    get_tenant_membership,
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
from app.repositories.membership import MembershipRepository
from app.repositories.tenant import DynamoDBTenantRepository, TenantRepository
from app.schemas.membership import (
    ChangeMemberRoleRequest,
    DeactivateMemberRequest,
    MembershipMutationResponse,
    TenantMemberListResponse,
    TenantMembershipListResponse,
)
from app.schemas.tenant import CreateTenantRequest, CreateTenantResponse
from app.services.memberships import (
    change_member_role as change_member_role_service,
)
from app.services.memberships import (
    deactivate_member as deactivate_member_service,
)
from app.services.memberships import (
    list_tenant_members as list_tenant_members_service,
)
from app.services.memberships import (
    list_user_tenants as list_user_tenants_service,
)
from app.services.tenants import create_tenant as create_tenant_service

router = APIRouter(prefix="/tenants", tags=["Tenants"])


def get_tenant_repository(
    settings: Annotated[Settings, Depends(get_settings)],
) -> TenantRepository:
    return DynamoDBTenantRepository(settings)


@router.post(
    "",
    response_model=CreateTenantResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_tenant_endpoint(
    request: CreateTenantRequest,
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
        TenantRepository,
        Depends(get_tenant_repository),
    ],
) -> CreateTenantResponse:
    await verify_verified_email_id_token(
        token=id_token,
        expected_sub=current_user.sub,
        settings=settings,
        jwks_provider=jwks_provider,
    )

    return await create_tenant_service(
        user_id=current_user.sub,
        request=request,
        repository=repository,
    )


@router.get("/{tenant_id}/context")
async def get_tenant_context(
    membership: Annotated[
        TenantMembership,
        Depends(get_tenant_membership),
    ],
) -> dict[str, str]:
    return {
        "tenant_id": membership.tenant_id,
        "user_id": membership.user_id,
        "role": membership.role.value,
    }


@router.get(
    "/{tenant_id}/members",
    response_model=TenantMemberListResponse,
)
async def list_tenant_members(
    membership: Annotated[
        TenantMembership,
        Depends(require_tenant_admin),
    ],
    repository: Annotated[
        MembershipRepository,
        Depends(get_membership_repository),
    ],
    limit: int = Query(default=20, ge=1, le=100),
    cursor: str | None = Query(default=None, max_length=4096),
) -> TenantMemberListResponse:
    return await list_tenant_members_service(
        tenant_id=membership.tenant_id,
        membership=membership,
        repository=repository,
        limit=limit,
        cursor=cursor,
    )


@router.patch(
    "/{tenant_id}/members/{user_id}/role",
    response_model=MembershipMutationResponse,
)
async def change_tenant_member_role(
    tenant_id: str,
    user_id: str,
    request: ChangeMemberRoleRequest,
    membership: Annotated[
        TenantMembership,
        Depends(require_tenant_admin),
    ],
    repository: Annotated[
        MembershipRepository,
        Depends(get_membership_repository),
    ],
) -> MembershipMutationResponse:
    return await change_member_role_service(
        tenant_id=tenant_id,
        target_user_id=user_id,
        request=request,
        membership=membership,
        repository=repository,
    )


@router.post(
    "/{tenant_id}/members/{user_id}/deactivate",
    response_model=MembershipMutationResponse,
)
async def deactivate_tenant_member(
    tenant_id: str,
    user_id: str,
    request: DeactivateMemberRequest,
    membership: Annotated[
        TenantMembership,
        Depends(require_tenant_admin),
    ],
    repository: Annotated[
        MembershipRepository,
        Depends(get_membership_repository),
    ],
) -> MembershipMutationResponse:
    return await deactivate_member_service(
        tenant_id=tenant_id,
        target_user_id=user_id,
        request=request,
        membership=membership,
        repository=repository,
    )


@router.get(
    "",
    response_model=TenantMembershipListResponse,
)
async def list_user_tenants(
    current_user: Annotated[
        AuthenticatedUser,
        Depends(get_current_user),
    ],
    repository: Annotated[
        MembershipRepository,
        Depends(get_membership_repository),
    ],
    limit: int = Query(default=20, ge=1, le=100),
    cursor: str | None = Query(default=None, max_length=4096),
) -> TenantMembershipListResponse:
    return await list_user_tenants_service(
        user_id=current_user.sub,
        repository=repository,
        limit=limit,
        cursor=cursor,
    )
