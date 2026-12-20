"""Real SQL Server access for the SRMS design preview.

Mirrors the rules of SRMS.Gui.Data.Sql.Db.cs:

  1. Every operation goes through a stored procedure (sec.usp_*).  The
     client never reads or writes a table, so the database keeps checking
     role / clearance / need-to-know itself.
  2. The connection is opened with the LOGGED-IN user's own SQL login, so
     SQL RBAC applies to every call (the login IS the application account).

Server / database can be overridden with the environment variables
SRMS_SERVER and SRMS_DATABASE (same contract as the WinForms client).

Requires: pyodbc + "ODBC Driver 17 for SQL Server".
"""
import datetime
import os
import re

import pyodbc

DRIVER = os.environ.get("SRMS_DRIVER") or "ODBC Driver 18 for SQL Server"
SERVER = os.environ.get("SRMS_SERVER") or "127.0.0.1,1433"
DATABASE = os.environ.get("SRMS_DATABASE") or "SRMS"

CLEARANCE_LABELS = {
    4: "Top Secret",
    3: "Secret",
    2: "Confidential",
    1: "Unclassified",
}

# Role -> minimum clearance, same table the procedures enforce.
ROLE_CLEARANCE = {"Admin": 4, "Instructor": 3, "TA": 3, "Student": 2, "Guest": 1}


class DbError(Exception):
    """A message that is safe to show the user (THROW >= 50000 or a
    connectivity problem translated to a generic sentence)."""


class AccessDenied(DbError):
    """The GRANT/DENY matrix or an 'Access denied' check rejected the call."""


class LoginRejected(Exception):
    """SQL Server refused the credentials (18456 / 233)."""


class DatabaseUnavailable(DbError):
    """The server could not be reached at all - never 'wrong password'."""


# --------------------------------------------------------------------------
# Session: filled in by authenticate(), exactly like Db.SignIn / Db.SignOut.
# --------------------------------------------------------------------------
_session = {"user": None, "pwd": None, "role": None, "clearance": 0}


def sign_out():
    _session.update(user=None, pwd=None, role=None, clearance=0)


def is_signed_in():
    return _session["user"] is not None


def current_role():
    return _session["role"]


def current_user():
    return _session["user"] or ""


def current_clearance():
    return _session["clearance"] or 0


def _connection():
    if not _session["user"]:
        raise DbError("Sign in is required.")
    return pyodbc.connect(
        "DRIVER={%s};SERVER=%s;DATABASE=%s;UID=%s;PWD=%s;"
        "TrustServerCertificate=yes;ConnectTimeout=10;ApplicationName=SRMS.Preview"
        % (DRIVER, SERVER, DATABASE, _session["user"], _session["pwd"]),
        autocommit=True,   # procedures manage their own transactions
    )


# --------------------------------------------------------------------------
# Error translation (mirrors Db.Translate / Db.IsLoginFailure).
# --------------------------------------------------------------------------
def _sqlstate(error):
    return str(error.args[0]) if error.args else ""


def _message(error):
    text = str(error.args[1]) if len(error.args) > 1 else str(error)
    # "[42000] [Microsoft][ODBC Driver 17 for SQL Server][SQL Server]Actual text"
    text = re.sub(r"^(?:\[[^\]]*\]\s*)+", "", text)
    # trailing " (50093) (SQLExecDirectW)" the driver appends
    return re.sub(r"\s*\(\d{3,6}\)\s*(?:\(\w+\))?\s*$", "", text)


def _native_number(error):
    """Best effort: pyodbc does not expose the native error, but SQL Server
    messages carry it as '(NNNNN)' when one is present."""
    for arg in error.args:
        if isinstance(arg, int):
            return arg
    match = re.search(r"\((\d{3,6})\)", str(error))
    return int(match.group(1)) if match else 0


def _is_login_failure(error):
    number = _native_number(error)
    if number in (18456, 233):
        return True
    state = _sqlstate(error)
    if state in ("28000", "28001"):
        return True
    # Local shared-memory connections can drop mid-handshake: the message
    # names the login failure directly.
    return number == 0 and state == "08S01" and "Login failed" in str(error)


def _translate(error):
    number = _native_number(error)
    state = _sqlstate(error)
    message = _message(error)

    if state in ("08001", "08S01", "08004", "HYT00", "HYT01", "IM002") and number not in (233,):
        return DatabaseUnavailable(
            "The database is unavailable. Please try again.")
    if number in (229, 230) or "permission was denied" in message:
        return AccessDenied(message)
    if message.startswith("Access denied"):
        return AccessDenied(message)
    if number >= 50000:
        return DbError(message)
    if state in ("42000", "P0001", "S0001", "01000"):
        # THROW from a procedure without a parseable number: the text is the
        # business rule and is safe to show.
        return DbError(message)
    if state == "28000":
        return LoginRejected(message)
    return DbError("The database is unavailable. Please try again.")


# --------------------------------------------------------------------------
# Authentication: opening the connection IS step 1 (typed credentials are
# the SQL login), sec.usp_Authenticate is step 2 (salted SHA2_512).
# --------------------------------------------------------------------------
def authenticate(username, password):
    """Returns {"username", "role", "clearance"} or None for bad credentials."""
    username = (username or "").strip()
    sign_out()

    try:
        probe = pyodbc.connect(
            "DRIVER={%s};SERVER=%s;DATABASE=%s;UID=%s;PWD=%s;"
            "TrustServerCertificate=yes;ConnectTimeout=10;ApplicationName=SRMS.Preview"
            % (DRIVER, SERVER, DATABASE, username, password),
            autocommit=True,
        )
    except pyodbc.Error as error:
        if _is_login_failure(error):
            return None                      # wrong username or password
        raise _translate(error) from error

    try:
        with probe.cursor() as cursor:
            cursor.execute("{call sec.usp_Authenticate (?, ?)}", username, password)
            row = cursor.fetchone()
    except pyodbc.Error as error:
        raise _translate(error) from error
    finally:
        probe.close()

    if row is None:
        return None                          # unknown / inactive / bad hash

    account = {"username": row[0], "role": row[1], "clearance": int(row[2])}
    _session.update(user=username, pwd=password,
                    role=account["role"], clearance=account["clearance"])
    return account


# --------------------------------------------------------------------------
# Procedure helpers (mirrors Db.Query / Db.Exec).
# --------------------------------------------------------------------------
def _call(procedure, count):
    if count == 0:
        return "{call %s}" % procedure
    return "{call %s(%s)}" % (procedure, ",".join("?" * count))


def query(procedure, *params):
    """Runs a procedure that returns rows -> list of dicts (column -> value)."""
    connection = _connection()
    try:
        with connection.cursor() as cursor:
            cursor.execute(_call(procedure, len(params)), *params)
            if not cursor.description:
                return []
            columns = [column[0] for column in cursor.description]
            return [dict(zip(columns, row)) for row in cursor.fetchall()]
    except pyodbc.Error as error:
        raise _translate(error) from error
    finally:
        connection.close()


def execute(procedure, *params):
    """Runs a procedure that returns no meaningful result set."""
    connection = _connection()
    try:
        with connection.cursor() as cursor:
            cursor.execute(_call(procedure, len(params)), *params)
            while cursor.nextset():
                pass
    except pyodbc.Error as error:
        raise _translate(error) from error
    finally:
        connection.close()


def query_batch(calls):
    """Runs many (procedure, params) pairs on ONE connection.

    Used by the dashboards (e.g. one attendance roster per day) so a chart
    costs one round trip setup instead of ninety.
    Returns a list with one row-list per call.
    """
    connection = _connection()
    results = []
    try:
        with connection.cursor() as cursor:
            for procedure, params in calls:
                cursor.execute(_call(procedure, len(params)), *params)
                if cursor.description:
                    columns = [column[0] for column in cursor.description]
                    results.append([dict(zip(columns, row))
                                    for row in cursor.fetchall()])
                else:
                    results.append([])
                while cursor.nextset():
                    pass
    except pyodbc.Error as error:
        raise _translate(error) from error
    finally:
        connection.close()
    return results


def clearance_label(level):
    return CLEARANCE_LABELS.get(int(level or 0), "Unclassified")


def iso(value):
    """Date/datetime -> the short form used by the design ('2 December')."""
    if value is None:
        return ""
    if isinstance(value, (datetime.datetime, datetime.date)):
        return value.strftime("%d %B")
    return str(value)
