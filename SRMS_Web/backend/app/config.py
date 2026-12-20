"""Application configuration for the SRMS Web backend."""

from pathlib import Path
from typing import Literal
from urllib.parse import urlsplit

from pydantic import field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

BACKEND_DIR = Path(__file__).resolve().parent.parent
DEFAULT_ENV_FILE = BACKEND_DIR / ".env"


class Settings(BaseSettings):
    """Typed environment settings loaded from environment variables or .env."""

    app_name: str = "SRMS Web API"
    api_prefix: str = "/api"

    # Local SQL Server Express settings (verified ODBC Driver 17 locally)
    srms_server: str = r".\SQLEXPRESS"
    srms_database: str = "SRMS"
    srms_driver: str = "ODBC Driver 17 for SQL Server"
    srms_db_connect_timeout: int = 10
    srms_db_query_timeout: int = 30

    # Cookie and session settings
    # Note: Set SRMS_COOKIE_SECURE=true for any HTTPS deployment.
    # For cross-site HTTPS deployments (e.g., Vercel -> Cloudflare Tunnel),
    # set SRMS_COOKIE_SECURE=true and SRMS_COOKIE_SAMESITE=none.
    # False / lax are permitted only for local http://127.0.0.1 development.
    srms_cookie_secure: bool = False
    srms_cookie_samesite: Literal["lax", "strict", "none"] = "lax"
    srms_session_cookie_name: str = "srms_session"
    srms_allowed_origins: str = "http://127.0.0.1:5173,http://localhost:5173"
    srms_session_idle_minutes: int = 30
    srms_session_absolute_hours: int = 4

    model_config = SettingsConfigDict(
        env_file=DEFAULT_ENV_FILE,
        env_file_encoding="utf-8",
        extra="ignore",
    )

    @field_validator("srms_cookie_samesite", mode="before")
    @classmethod
    def _normalize_cookie_samesite(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip().lower()
        return value

    @model_validator(mode="after")
    def _validate_cookie_security(self) -> "Settings":
        if self.srms_cookie_samesite == "none" and not self.srms_cookie_secure:
            raise ValueError(
                "SRMS_COOKIE_SECURE must be true when SRMS_COOKIE_SAMESITE is 'none'."
            )
        return self

    @property
    def allowed_origins_set(self) -> set[str]:
        """Return normalized scheme://host[:port] origins from SRMS_ALLOWED_ORIGINS.

        Rejects wildcards so credentialed CORS / Origin checks always use an
        explicit allowlist.
        """
        origins: set[str] = set()
        for raw in self.srms_allowed_origins.split(","):
            candidate = raw.strip()
            if not candidate:
                continue
            parsed = urlsplit(candidate)
            if (
                parsed.scheme.lower() in ("http", "https")
                and parsed.netloc
                and "*" not in parsed.netloc
            ):
                origins.add(f"{parsed.scheme.lower()}://{parsed.netloc.lower()}")
        return origins


settings = Settings()
