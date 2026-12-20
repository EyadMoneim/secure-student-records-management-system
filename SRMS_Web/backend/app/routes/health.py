"""Health check endpoint (independent of SQL Server)."""

from fastapi import APIRouter

router = APIRouter(tags=["health"])


@router.get("/health")
def health_check() -> dict[str, str]:
    """Return basic backend liveness status without touching SQL Server."""
    return {"status": "ok"}
