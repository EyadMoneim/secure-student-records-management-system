"""Pre-authentication Origin validation and authenticated CSRF / Origin-Referer guards."""

from __future__ import annotations

import secrets
from urllib.parse import urlsplit

from fastapi import HTTPException, Request

from app.auth.session_store import SessionRecord
from app.config import settings


def normalize_origin(header_value: str | None) -> str | None:
    """Extract normalized scheme://host[:port] from an Origin or Referer header."""
    if not header_value:
        return None
    parsed = urlsplit(header_value.strip())
    if parsed.scheme.lower() not in ("http", "https") or not parsed.netloc:
        return None
    return f"{parsed.scheme.lower()}://{parsed.netloc.lower()}"


def verify_login_origin(request: Request) -> None:
    """Enforce strict Origin header validation for pre-authentication login requests.

    POST /api/auth/login runs before an authenticated session or session CSRF token
    exists, so it requires a valid Origin header matching SRMS_ALLOWED_ORIGINS.
    """
    origin = normalize_origin(request.headers.get("origin"))
    if origin is None or origin not in settings.allowed_origins_set:
        raise HTTPException(
            status_code=403,
            detail="Origin validation failed.",
        )


def verify_authenticated_mutation(request: Request, session: SessionRecord) -> None:
    """Enforce Origin/Referer validation and session CSRF token verification
    for all authenticated state-changing requests (POST/PUT/PATCH/DELETE).
    """
    origin_header = request.headers.get("origin")
    referer_header = request.headers.get("referer")

    candidate_origin = normalize_origin(origin_header)
    if candidate_origin is None and origin_header is None:
        candidate_origin = normalize_origin(referer_header)

    if candidate_origin is None or candidate_origin not in settings.allowed_origins_set:
        raise HTTPException(
            status_code=403,
            detail="Origin or Referer validation failed.",
        )

    provided_token = request.headers.get("x-csrf-token")
    if not provided_token or not secrets.compare_digest(
        provided_token,
        session.csrf_token,
    ):
        raise HTTPException(
            status_code=403,
            detail="CSRF token validation failed.",
        )
