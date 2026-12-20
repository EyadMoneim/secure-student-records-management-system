"""Schemas for Student and TA self-service role upgrade requests."""

from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, Field, field_validator


class SubmitRoleRequestPayload(BaseModel):
    """Payload for POST /api/role-requests -> sec.usp_SubmitRoleRequest.

    Admin and Guest are excluded as invalid self-service upgrade targets.
    SQL Server also enforces higher-role-only and blocks Admin/duplicates.
    """

    requestedRole: Literal["TA", "Instructor"]
    reason: str = Field(..., min_length=1, max_length=500)
    comments: str | None = Field(default=None, max_length=500)

    @field_validator("reason")
    @classmethod
    def _clean_reason(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("A reason is required for the role request.")
        return cleaned

    @field_validator("comments")
    @classmethod
    def _clean_comments(cls, value: str | None) -> str | None:
        if value is None:
            return None
        cleaned = value.strip()
        return cleaned or None


class SubmitRoleRequestResponse(BaseModel):
    """Confirmation payload after sec.usp_SubmitRoleRequest inserts a Pending row."""

    submitted: bool = True
    status: Literal["Pending"] = "Pending"
    requestedRole: str


class MyRoleRequestItem(BaseModel):
    """Own role-request history row returned by sec.usp_GetMyRoleRequests."""

    requestId: int
    currentRole: str
    requestedRole: str
    reason: str
    comments: str | None
    status: str
    dateSubmitted: str | None
    reviewedBy: str | None
    reviewedAt: str | None
