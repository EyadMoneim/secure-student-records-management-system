"""FastAPI application entrypoint for the SRMS Web backend."""

from __future__ import annotations

from collections.abc import Awaitable, Callable

from fastapi import FastAPI, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.auth.dependencies import SessionExpiredError, clear_session_cookie
from app.config import settings
from app.db.errors import DatabaseError
from app.routes import admin, auth, courses, health, public, role_requests, student


def create_app() -> FastAPI:
    """Create and configure the FastAPI application instance."""
    application = FastAPI(
        title=settings.app_name,
        version="0.5.0",
    )

    @application.middleware("http")
    async def no_store_api_cache(
        request: Request,
        call_next: Callable[[Request], Awaitable[Response]],
    ) -> Response:
        response = await call_next(request)
        if request.url.path.startswith(settings.api_prefix) and (
            request.url.path != f"{settings.api_prefix}/health"
        ):
            response.headers["Cache-Control"] = "no-store"
            response.headers["Pragma"] = "no-cache"
        return response

    # Registered after no_store_api_cache so CORSMiddleware is the outermost
    # HTTP wrapper: it handles OPTIONS preflights and ensures CORS headers are
    # attached to both normal responses and 401/403/4xx/5xx error responses.
    application.add_middleware(
        CORSMiddleware,
        allow_origins=sorted(settings.allowed_origins_set),
        allow_credentials=True,
        allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
        allow_headers=["Content-Type", "Accept", "X-CSRF-Token"],
    )

    @application.exception_handler(SessionExpiredError)
    async def handle_session_expired(
        _request: Request,
        exc: SessionExpiredError,
    ) -> JSONResponse:
        resp = JSONResponse(
            status_code=401,
            content={"detail": exc.detail},
            headers={
                "Cache-Control": "no-store",
                "Pragma": "no-cache",
            },
        )
        clear_session_cookie(resp)
        return resp

    @application.exception_handler(DatabaseError)
    async def handle_database_error(
        _request: Request,
        exc: DatabaseError,
    ) -> JSONResponse:
        return JSONResponse(
            status_code=exc.http_status,
            content={"detail": exc.detail},
            headers={
                "Cache-Control": "no-store",
                "Pragma": "no-cache",
            },
        )

    application.include_router(health.router, prefix=settings.api_prefix)
    application.include_router(auth.router, prefix=settings.api_prefix)
    application.include_router(admin.router, prefix=settings.api_prefix)
    application.include_router(public.router, prefix=settings.api_prefix)
    application.include_router(student.router, prefix=settings.api_prefix)
    application.include_router(role_requests.router, prefix=settings.api_prefix)
    application.include_router(courses.router, prefix=settings.api_prefix)
    return application


app = create_app()
