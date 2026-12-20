"""FastAPI dependencies for session resolution and CSRF/Origin protection."""

from __future__ import annotations

from fastapi import Depends, HTTPException, Request, Response

from app.auth.csrf import verify_authenticated_mutation
from app.auth.session_store import SessionRecord, session_store
from app.config import settings


class SessionExpiredError(Exception):
    """Raised when a session cookie is expired or invalidated and should be cleared."""

    def __init__(self, detail: str = "Session expired or invalid.") -> None:
        super().__init__(detail)
        self.detail = detail


def clear_session_cookie(response: Response) -> None:
    """Clear the HttpOnly session cookie on the HTTP response."""
    response.delete_cookie(
        key=settings.srms_session_cookie_name,
        path="/",
        httponly=True,
        samesite=settings.srms_cookie_samesite,
        secure=settings.srms_cookie_secure,
    )


def get_current_session(request: Request) -> SessionRecord:
    """Resolve the active server-side session from the HttpOnly session cookie."""
    session_id = request.cookies.get(settings.srms_session_cookie_name)
    if not session_id:
        raise HTTPException(status_code=401, detail="Authentication required.")

    record = session_store.get(session_id)
    if record is None:
        raise SessionExpiredError("Session expired or invalid.")

    return record


def require_authenticated_mutation(
    request: Request,
    session: SessionRecord = Depends(get_current_session),
) -> SessionRecord:
    """Validate session, Origin/Referer, and X-CSRF-Token on mutating endpoints."""
    verify_authenticated_mutation(request, session)
    return session
