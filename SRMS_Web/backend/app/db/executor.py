"""Parameterized stored procedure and sanctioned read-only view execution helpers."""

from __future__ import annotations

import re
from typing import Any, Literal

import pyodbc

from app.db.connection import open_user_connection
from app.db.errors import InvalidCredentialsError, translate_odbc_error

_PROCEDURE_NAME_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*\.[A-Za-z_][A-Za-z0-9_]*$")

# Strict allowlist for the two sanctioned read-only rpt.* views approved in
# SRMS_WEB_ARCHITECTURE_PLAN.md (Decisions 2 and 4). Direct access to tbl.* is never used.
SanctionedViewName = Literal[
    "rpt.vw_CurrentUserSecurity",
    "rpt.vw_CoursePublic",
]

_SANCTIONED_VIEW_QUERIES: dict[SanctionedViewName, str] = {
    "rpt.vw_CurrentUserSecurity": (
        "SELECT Username, Role, ClearanceLevel FROM rpt.vw_CurrentUserSecurity"
    ),
    "rpt.vw_CoursePublic": (
        "SELECT CourseID, CourseName, PublicInfo FROM rpt.vw_CoursePublic ORDER BY CourseName"
    ),
}


def _build_call_sql(procedure: str, param_count: int) -> str:
    if not _PROCEDURE_NAME_RE.match(procedure):
        raise ValueError(f"Invalid stored procedure identifier: {procedure!r}")
    if param_count == 0:
        return f"{{call {procedure}}}"
    placeholders = ",".join("?" for _ in range(param_count))
    return f"{{call {procedure}({placeholders})}}"


def _fetchall_dicts(cursor: pyodbc.Cursor) -> list[dict[str, Any]]:
    if not cursor.description:
        return []
    columns = [col[0] for col in cursor.description]
    return [dict(zip(columns, row)) for row in cursor.fetchall()]


def call_procedure_query(
    username: str,
    password: str,
    procedure: str,
    *params: Any,
) -> list[dict[str, Any]]:
    """Execute a stored procedure that returns rows under the caller's SQL identity."""
    sql = _build_call_sql(procedure, len(params))
    with open_user_connection(username, password) as connection:
        try:
            with connection.cursor() as cursor:
                cursor.execute(sql, *params)
                return _fetchall_dicts(cursor)
        except pyodbc.Error as exc:
            raise translate_odbc_error(exc) from exc


def call_procedure_execute(
    username: str,
    password: str,
    procedure: str,
    *params: Any,
) -> None:
    """Execute a non-query stored procedure under the caller's SQL identity."""
    sql = _build_call_sql(procedure, len(params))
    with open_user_connection(username, password) as connection:
        try:
            with connection.cursor() as cursor:
                cursor.execute(sql, *params)
                while cursor.nextset():
                    pass
        except pyodbc.Error as exc:
            raise translate_odbc_error(exc) from exc


def call_procedure_batch(
    username: str,
    password: str,
    calls: list[tuple[str, tuple[Any, ...]]],
) -> list[list[dict[str, Any]]]:
    """Execute multiple read procedures over a single per-request SQL connection."""
    results: list[list[dict[str, Any]]] = []
    with open_user_connection(username, password) as connection:
        try:
            with connection.cursor() as cursor:
                for procedure, params in calls:
                    sql = _build_call_sql(procedure, len(params))
                    cursor.execute(sql, *params)
                    results.append(_fetchall_dicts(cursor))
                    while cursor.nextset():
                        pass
        except pyodbc.Error as exc:
            raise translate_odbc_error(exc) from exc
    return results


def query_sanctioned_view(
    username: str,
    password: str,
    view_name: SanctionedViewName,
) -> list[dict[str, Any]]:
    """Execute a fixed read-only query against an approved rpt.* view."""
    sql = _SANCTIONED_VIEW_QUERIES[view_name]
    with open_user_connection(username, password) as connection:
        try:
            with connection.cursor() as cursor:
                cursor.execute(sql)
                return _fetchall_dicts(cursor)
        except pyodbc.Error as exc:
            raise translate_odbc_error(exc) from exc


def authenticate_user(username: str, password: str) -> dict[str, Any] | None:
    """Two-step SQL Server authentication:
    1. Open a SQL Server connection with the user's own SQL login credentials.
    2. Execute sec.usp_Authenticate(@Username, @Password) on that connection.

    Returns {username, role, clearance} or None when credentials are invalid.
    """
    clean_username = username.strip()
    if not clean_username or not password:
        return None

    try:
        with open_user_connection(clean_username, password) as connection:
            try:
                with connection.cursor() as cursor:
                    cursor.execute(
                        "{call sec.usp_Authenticate (?, ?)}",
                        clean_username,
                        password,
                    )
                    row = cursor.fetchone()
            except pyodbc.Error as exc:
                raise translate_odbc_error(exc) from exc
    except InvalidCredentialsError:
        return None

    if row is None:
        return None

    return {
        "username": str(row[0]),
        "role": str(row[1]),
        "clearance": int(row[2]),
    }
