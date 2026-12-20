"""Self-service role upgrade request endpoints (Student and TA workflows).

Backed by sec.usp_GetMyRoleRequests and sec.usp_SubmitRoleRequest.
SQL Server enforces role grants (GuestRole is denied), higher-role-only
ranking, no Admin self-requests, and max one pending request per user.
"""

from __future__ import annotations

from fastapi import APIRouter, Depends

from app.auth.dependencies import get_current_session, require_authenticated_mutation
from app.auth.session_store import SessionRecord
from app.db.executor import call_procedure_execute, call_procedure_query
from app.schemas.role_requests import (
    MyRoleRequestItem,
    SubmitRoleRequestPayload,
    SubmitRoleRequestResponse,
)
from app.utils.formatting import to_iso_string

router = APIRouter(prefix="/role-requests", tags=["role-requests"])


@router.get("/me", response_model=list[MyRoleRequestItem])
def get_my_role_requests(
    session: SessionRecord = Depends(get_current_session),
) -> list[MyRoleRequestItem]:
    """Return the authenticated user's own role-request history."""
    rows = call_procedure_query(
        session.username,
        session.password,
        "sec.usp_GetMyRoleRequests",
    )

    return [
        MyRoleRequestItem(
            requestId=int(row["RequestID"]),
            currentRole=str(row.get("CurrentRole") or ""),
            requestedRole=str(row.get("RequestedRole") or ""),
            reason=str(row.get("Reason") or ""),
            comments=(
                str(row["Comments"])
                if row.get("Comments") is not None
                else None
            ),
            status=str(row.get("Status") or ""),
            dateSubmitted=to_iso_string(row.get("DateSubmitted")),
            reviewedBy=(
                str(row["ReviewedBy"])
                if row.get("ReviewedBy") is not None
                else None
            ),
            reviewedAt=to_iso_string(row.get("ReviewedAt")),
        )
        for row in rows
    ]


@router.post("", response_model=SubmitRoleRequestResponse, status_code=201)
def submit_role_request(
    payload: SubmitRoleRequestPayload,
    session: SessionRecord = Depends(require_authenticated_mutation),
) -> SubmitRoleRequestResponse:
    """Submit a Pending role-upgrade request for the authenticated user.

    Never alters tbl.USERS.Role directly; an Admin must approve the request.
    """
    call_procedure_execute(
        session.username,
        session.password,
        "sec.usp_SubmitRoleRequest",
        payload.requestedRole,
        payload.reason,
        payload.comments,
    )
    return SubmitRoleRequestResponse(
        submitted=True,
        status="Pending",
        requestedRole=payload.requestedRole,
    )
