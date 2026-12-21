import pytest
from pydantic import ValidationError

from app.schemas.invitations import CreateInvitationRequest, normalize_email


@pytest.mark.parametrize(
    "email",
    [
        "first.last@example.com",
        "user+tag@example.com",
        "user_name@example.co.in",
        "user@example-domain.com",
    ],
)
def test_normalize_email_accepts_valid_dot_atom_addresses(email: str) -> None:
    assert normalize_email(email) == email


@pytest.mark.parametrize(
    "email",
    [
        ".user@example.com",
        "user.@example.com",
        "first..last@example.com",
    ],
)
def test_normalize_email_rejects_invalid_local_part_dot_placement(
    email: str,
) -> None:
    with pytest.raises(ValueError, match="Invalid email address"):
        normalize_email(email)


@pytest.mark.parametrize(
    "email",
    [
        ".user@example.com",
        "user.@example.com",
        "first..last@example.com",
    ],
)
def test_invitation_request_rejects_invalid_local_part_dot_placement(
    email: str,
) -> None:
    with pytest.raises(ValidationError):
        CreateInvitationRequest(email=email, role="SUBMITTER")


def test_invitation_request_normalizes_email() -> None:
    request = CreateInvitationRequest(
        email="  First.Last@Example.COM  ",
        role="SUBMITTER",
    )

    assert request.email == "first.last@example.com"
