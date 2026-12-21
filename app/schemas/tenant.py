from pydantic import BaseModel, ConfigDict, Field, field_validator


class CreateTenantRequest(BaseModel):
    model_config = ConfigDict(
        extra="forbid",
        str_strip_whitespace=True,
    )

    name: str = Field(min_length=2, max_length=100)

    @field_validator("name")
    @classmethod
    def validate_name(cls, value: str) -> str:
        if not value.strip():
            raise ValueError("Tenant name cannot be blank")

        return value


class CreateTenantResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    tenant_id: str
    name: str
    role: str
    status: str
    created_at: str
