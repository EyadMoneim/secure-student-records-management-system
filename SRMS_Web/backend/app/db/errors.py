"""Translation of pyodbc / SQL Server errors into safe HTTP-mapped exceptions."""

from __future__ import annotations

import re

import pyodbc

_CONFLICT_ERROR_NUMBERS = {
    50083,  # Username already exists
    50093,  # Already have a pending role request
    50123,  # Role request already reviewed
}

_CONNECTIVITY_SQLSTATES = {
    "08001",
    "08S01",
    "08004",
    "HYT00",
    "HYT01",
    "IM002",
}


class DatabaseError(Exception):
    """Base safe database exception carrying an HTTP status and user-safe message."""

    def __init__(self, detail: str, http_status: int = 500) -> None:
        super().__init__(detail)
        self.detail = detail
        self.http_status = http_status


class InvalidCredentialsError(DatabaseError):
    """SQL Server or sec.usp_Authenticate rejected the provided credentials."""

    def __init__(self, detail: str = "Invalid username or password.") -> None:
        super().__init__(detail=detail, http_status=401)


class AccessDeniedError(DatabaseError):
    """SQL Server GRANT/DENY or a procedure access check refused the operation."""

    def __init__(self, detail: str = "Access denied.") -> None:
        super().__init__(detail=detail, http_status=403)


class BusinessRuleError(DatabaseError):
    """Safe business-rule rejection from a SQL Server THROW (>= 50000)."""

    def __init__(self, detail: str, http_status: int = 400) -> None:
        super().__init__(detail=detail, http_status=http_status)


class DatabaseUnavailableError(DatabaseError):
    """SQL Server could not be reached or failed with an internal error."""

    def __init__(
        self,
        detail: str = "The database is unavailable. Please try again.",
    ) -> None:
        super().__init__(detail=detail, http_status=503)


def _sqlstate(error: pyodbc.Error) -> str:
    return str(error.args[0]) if error.args else ""


def _clean_message(error: pyodbc.Error) -> str:
    text = str(error.args[1]) if len(error.args) > 1 else str(error)
    text = re.sub(r"^(?:\[[^\]]*\]\s*)+", "", text)
    return re.sub(r"\s*\(\d{3,6}\)\s*(?:\(\w+\))?\s*$", "", text).strip()


def _native_number(error: pyodbc.Error) -> int:
    for arg in error.args:
        if isinstance(arg, int):
            return arg
    match = re.search(r"\((\d{3,6})\)", str(error))
    return int(match.group(1)) if match else 0


def is_login_failure(error: pyodbc.Error) -> bool:
    """Return True when SQL Server refused the login credentials."""
    number = _native_number(error)
    if number in (18456, 233):
        return True
    state = _sqlstate(error)
    if state in ("28000", "28001"):
        return True
    return number == 0 and state == "08S01" and "Login failed" in str(error)


def translate_odbc_error(error: pyodbc.Error) -> DatabaseError:
    """Translate a pyodbc.Error into a safe DatabaseError without leaking internals."""
    if is_login_failure(error):
        return InvalidCredentialsError()

    number = _native_number(error)
    state = _sqlstate(error)
    message = _clean_message(error)

    if state in _CONNECTIVITY_SQLSTATES and number != 233:
        return DatabaseUnavailableError()

    if number in (229, 230) or "permission was denied" in message.lower():
        return AccessDeniedError(message or "Access denied.")

    if message.lower().startswith("access denied"):
        return AccessDeniedError(message)

    if number in _CONFLICT_ERROR_NUMBERS:
        return BusinessRuleError(message, http_status=409)

    if number >= 50000:
        return BusinessRuleError(message, http_status=400)

    if state in ("42000", "P0001", "S0001", "01000") and message:
        return BusinessRuleError(message, http_status=400)

    return DatabaseUnavailableError()
