"""Authentication endpoints: login, logout, and live session refresh (/me)."""

from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException, Request, Response

from app.auth.csrf import verify_login_origin
from app.auth.dependencies import (
    SessionExpiredError,
    clear_session_cookie,
    get_current_session,
    require_authenticated_mutation,
)
from app.auth.session_store import SessionRecord, session_store
from app.config import settings
from app.db.errors import InvalidCredentialsError
from app.db.executor import authenticate_user, query_sanctioned_view
from app.schemas.auth import (
    LoginRequest,
    LogoutResponse,
    UserSessionResponse,
    clearance_label,
)

router = APIRouter(prefix="/auth", tags=["auth"])


def _to_session_response(
    username: str,
    role: str,
    clearance: int,
    csrf_token: str,
) -> UserSessionResponse:
    return UserSessionResponse(
        username=username,
        role=role,
        clearance=clearance,
        clearanceLabel=clearance_label(clearance),
        csrfToken=csrf_token,
    )


@router.post("/login", response_model=UserSessionResponse)
def login(
    payload: LoginRequest,
    request: Request,
    response: Response,
) -> UserSessionResponse:
    """Authenticate via per-user SQL Server login + sec.usp_Authenticate."""
    verify_login_origin(request)

    account = authenticate_user(payload.username, payload.password)
    if account is None:
        raise HTTPException(status_code=401, detail="Invalid username or password.")

    prior_session_id = request.cookies.get(settings.srms_session_cookie_name)
    record = session_store.create(
        username=account["username"],
        password=payload.password,
        role=account["role"],
        clearance=account["clearance"],
        replace_session_id=prior_session_id,
    )

    response.set_cookie(
        key=settings.srms_session_cookie_name,
        value=record.session_id,
        httponly=True,
        samesite=settings.srms_cookie_samesite,
        secure=settings.srms_cookie_secure,
        path="/",
        max_age=settings.srms_session_absolute_hours * 3600,
    )

    return _to_session_response(
        username=record.username,
        role=record.role,
        clearance=record.clearance,
        csrf_token=record.csrf_token,
    )


@router.get("/me", response_model=UserSessionResponse)
def get_me(
    session: SessionRecord = Depends(get_current_session),
) -> UserSessionResponse:
    """Refresh live role and clearance from SQL Server via rpt.vw_CurrentUserSecurity."""
    try:
        rows = query_sanctioned_view(
            session.username,
            session.password,
            "rpt.vw_CurrentUserSecurity",
        )
    except InvalidCredentialsError:
        session_store.delete(session.session_id)
        raise SessionExpiredError("Session credentials are no longer valid.")

    if not rows:
        session_store.delete(session.session_id)
        raise SessionExpiredError("Account is inactive or no longer authorized.")

    current = rows[0]
    live_username = str(current["Username"])
    live_role = str(current["Role"])
    live_clearance = int(current["ClearanceLevel"])

    session_store.update_security_context(
        session.session_id,
        role=live_role,
        clearance=live_clearance,
    )

    return _to_session_response(
        username=live_username,
        role=live_role,
        clearance=live_clearance,
        csrf_token=session.csrf_token,
    )


@router.post("/logout", response_model=LogoutResponse)
def logout(
    response: Response,
    session: SessionRecord = Depends(require_authenticated_mutation),
) -> LogoutResponse:
    """Invalidate the current server-side session (best-effort cleanup) and clear cookie."""
    session_store.delete(session.session_id)
    clear_session_cookie(response)
    return LogoutResponse(ok=True)
