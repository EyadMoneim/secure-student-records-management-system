"""Application configuration for the SRMS Web backend."""

from urllib.parse import urlsplit

from pydantic_settings import BaseSettings, SettingsConfigDict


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
    # False is permitted only for local http://127.0.0.1 development.
    srms_cookie_secure: bool = False
    srms_session_cookie_name: str = "srms_session"
    srms_allowed_origins: str = "http://127.0.0.1:5173,http://localhost:5173"
    srms_session_idle_minutes: int = 30
    srms_session_absolute_hours: int = 4

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    @property
    def allowed_origins_set(self) -> set[str]:
        """Return normalized scheme://host[:port] origins from SRMS_ALLOWED_ORIGINS."""
        origins: set[str] = set()
        for raw in self.srms_allowed_origins.split(","):
            candidate = raw.strip()
            if not candidate:
                continue
            parsed = urlsplit(candidate)
            if parsed.scheme and parsed.netloc:
                origins.add(f"{parsed.scheme.lower()}://{parsed.netloc.lower()}")
        return origins


settings = Settings()
