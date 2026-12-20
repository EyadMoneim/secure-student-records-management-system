"""Per-user pyodbc connection management with pooling disabled and ODBC escaping."""

from __future__ import annotations

from collections.abc import Iterator
from contextlib import contextmanager

import pyodbc

from app.config import settings
from app.db.errors import InvalidCredentialsError, translate_odbc_error

# Disable ODBC connection pooling globally so connections (and any session-scoped
# symmetric keys such as SRMS_AES_Key) are never reused across requests or users.
pyodbc.pooling = False

_FORBIDDEN_CONTROL_CHARS = ("\x00", "\r", "\n")


def escape_odbc_value(value: str) -> str:
    """Safely brace-escape an ODBC connection-string value to prevent attribute injection."""
    if any(ch in value for ch in _FORBIDDEN_CONTROL_CHARS):
        raise ValueError("ODBC value contains forbidden control characters.")
    return "{" + value.replace("}", "}}") + "}"


def build_connection_string(username: str, password: str) -> str:
    """Construct an ODBC connection string for a single user's SQL Server login.

    Never log the returned string.
    """
    return (
        f"DRIVER={escape_odbc_value(settings.srms_driver)};"
        f"SERVER={escape_odbc_value(settings.srms_server)};"
        f"DATABASE={escape_odbc_value(settings.srms_database)};"
        f"UID={escape_odbc_value(username)};"
        f"PWD={escape_odbc_value(password)};"
        "TrustServerCertificate=yes;"
        f"ConnectTimeout={settings.srms_db_connect_timeout};"
        "ApplicationName=SRMS.Web;"
    )


@contextmanager
def open_user_connection(username: str, password: str) -> Iterator[pyodbc.Connection]:
    """Open a short-lived, autocommit SQL Server connection under the user's SQL login."""
    try:
        conn_str = build_connection_string(username, password)
    except ValueError as exc:
        raise InvalidCredentialsError() from exc

    try:
        connection = pyodbc.connect(
            conn_str,
            autocommit=True,
            timeout=settings.srms_db_connect_timeout,
        )
    except pyodbc.Error as exc:
        raise translate_odbc_error(exc) from exc

    connection.timeout = settings.srms_db_query_timeout
    try:
        yield connection
    finally:
        connection.close()
