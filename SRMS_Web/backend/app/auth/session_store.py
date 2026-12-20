"""In-memory server-side session store for local single-worker demo operation.

Security & operational notes (per SRMS_WEB_ARCHITECTURE_PLAN.md):
- Requires single backend worker (--workers 1); sessions are lost on restart.
- Python str objects are immutable; removing a session releases references as
  best-effort cleanup and does NOT guarantee secure erasure of password bytes
  from process RAM.
- Process-memory compromise may expose active users' SQL credentials.
"""

from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
import secrets
import threading

from app.config import settings


def _utc_now() -> datetime:
    return datetime.now(timezone.utc)


@dataclass
class SessionRecord:
    """Server-side session state for an authenticated SQL Server login."""

    session_id: str
    username: str
    password: str
    role: str
    clearance: int
    csrf_token: str
    created_at: datetime
    last_seen_at: datetime
    expires_at: datetime

    def __repr__(self) -> str:
        # Never expose passwords, session IDs, or CSRF tokens in repr/logs.
        return (
            f"SessionRecord(username={self.username!r}, role={self.role!r}, "
            f"clearance={self.clearance!r})"
        )


class InMemorySessionStore:
    """Thread-safe in-memory session store with idle/absolute TTL and rotation."""

    def __init__(
        self,
        idle_minutes: int,
        absolute_hours: int,
        clock: Callable[[], datetime] = _utc_now,
    ) -> None:
        self._idle_delta = timedelta(minutes=idle_minutes)
        self._absolute_delta = timedelta(hours=absolute_hours)
        self._clock = clock
        self._lock = threading.RLock()
        self._sessions: dict[str, SessionRecord] = {}

    def _is_expired(self, record: SessionRecord, now: datetime) -> bool:
        if now >= record.expires_at:
            return True
        if (now - record.last_seen_at) >= self._idle_delta:
            return True
        return False

    def _prune_expired_locked(self, now: datetime) -> None:
        expired_ids = [
            sid for sid, rec in self._sessions.items() if self._is_expired(rec, now)
        ]
        for sid in expired_ids:
            self._sessions.pop(sid, None)

    def create(
        self,
        username: str,
        password: str,
        role: str,
        clearance: int,
        replace_session_id: str | None = None,
    ) -> SessionRecord:
        """Create a fresh session, rotating out any prior session ID."""
        now = self._clock()
        with self._lock:
            self._prune_expired_locked(now)
            if replace_session_id:
                self._sessions.pop(replace_session_id, None)

            session_id = secrets.token_urlsafe(32)
            csrf_token = secrets.token_urlsafe(32)
            record = SessionRecord(
                session_id=session_id,
                username=username,
                password=password,
                role=role,
                clearance=clearance,
                csrf_token=csrf_token,
                created_at=now,
                last_seen_at=now,
                expires_at=now + self._absolute_delta,
            )
            self._sessions[session_id] = record
            return record

    def get(self, session_id: str) -> SessionRecord | None:
        """Look up a non-expired session and refresh its idle last_seen_at timestamp."""
        if not session_id:
            return None
        now = self._clock()
        with self._lock:
            self._prune_expired_locked(now)
            record = self._sessions.get(session_id)
            if record is None:
                return None
            if self._is_expired(record, now):
                self._sessions.pop(session_id, None)
                return None
            record.last_seen_at = now
            return record

    def update_security_context(
        self,
        session_id: str,
        role: str,
        clearance: int,
    ) -> None:
        """Refresh cached display role/clearance from rpt.vw_CurrentUserSecurity."""
        with self._lock:
            record = self._sessions.get(session_id)
            if record is not None:
                record.role = role
                record.clearance = clearance

    def delete(self, session_id: str) -> None:
        """Remove a session and release Python references (best-effort cleanup)."""
        if not session_id:
            return
        with self._lock:
            self._sessions.pop(session_id, None)

    def clear(self) -> None:
        """Remove all sessions from memory (best-effort cleanup)."""
        with self._lock:
            self._sessions.clear()


session_store = InMemorySessionStore(
    idle_minutes=settings.srms_session_idle_minutes,
    absolute_hours=settings.srms_session_absolute_hours,
)
