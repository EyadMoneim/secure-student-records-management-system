"""Authentication request and session response schemas."""

from __future__ import annotations

from pydantic import BaseModel, Field, field_validator

CLEARANCE_LABELS: dict[int, str] = {
    1: "Unclassified",
    2: "Confidential",
    3: "Secret",
    4: "Top Secret",
}


def clearance_label(level: int) -> str:
    """Return the MLS clearance label for a clearance integer (1..4)."""
    return CLEARANCE_LABELS.get(level, "Unclassified")


class LoginRequest(BaseModel):
    """Credentials submitted to POST /api/auth/login."""

    username: str = Field(..., min_length=1, max_length=50)
    password: str = Field(..., min_length=1, max_length=128)

    @field_validator("username")
    @classmethod
    def _strip_username(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Username is required.")
        return cleaned


class UserSessionResponse(BaseModel):
    """Safe authenticated user metadata returned to the browser (never passwords)."""

    username: str
    role: str
    clearance: int
    clearanceLabel: str
    csrfToken: str


class LogoutResponse(BaseModel):
    """Confirmation payload for POST /api/auth/logout."""

    ok: bool = True
