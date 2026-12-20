"""Offline unit, security, and mocked write-path tests for the SRMS Web backend.

Runs without connecting to SQL Server and performs zero database writes.
"""

from __future__ import annotations

import datetime
from unittest.mock import patch

from fastapi.testclient import TestClient
from pydantic import ValidationError
import pyodbc
import pytest

from app.auth.session_store import InMemorySessionStore, session_store
from app.config import DEFAULT_ENV_FILE, Settings, settings
from app.db.connection import build_connection_string, escape_odbc_value
from app.db.errors import (
    AccessDeniedError,
    BusinessRuleError,
    DatabaseUnavailableError,
    InvalidCredentialsError,
    translate_odbc_error,
)
from app.main import create_app
from app.routes.courses import _build_attendance_trend
from app.routes.student import _map_grades
from app.schemas.admin import (
    DBA_PROVISIONING_WARNING,
    DBA_REMOVAL_NOTICE,
    GUEST_PROMOTION_WARNING,
)
from app.utils.formatting import build_grade_buckets, percent, split_course_name

ALLOWED_ORIGIN = "http://127.0.0.1:5173"
VERCEL_ORIGIN = "https://srms-pink.vercel.app"


@pytest.fixture()
def client(monkeypatch: pytest.MonkeyPatch) -> TestClient:
    monkeypatch.setattr(settings, "srms_cookie_secure", False)
    monkeypatch.setattr(settings, "srms_cookie_samesite", "lax")
    monkeypatch.setattr(
        settings,
        "srms_allowed_origins",
        "http://127.0.0.1:5173,http://localhost:5173",
    )
    session_store.clear()
    app = create_app()
    with TestClient(app) as test_client:
        yield test_client
    session_store.clear()


def _mock_login(
    client: TestClient,
    username: str,
    role: str,
    clearance: int,
    password: str = "synthetic_test_secret",
) -> tuple[str, str]:
    with patch(
        "app.routes.auth.authenticate_user",
        return_value={"username": username, "role": role, "clearance": clearance},
    ):
        resp = client.post(
            "/api/auth/login",
            json={"username": username, "password": password},
            headers={"Origin": ALLOWED_ORIGIN},
        )
    assert resp.status_code == 200
    assert password not in resp.text
    set_cookie = resp.headers.get("set-cookie", "")
    assert "httponly" in set_cookie.lower()
    assert "samesite=lax" in set_cookie.lower()
    assert "no-store" in resp.headers.get("cache-control", "").lower()
    data = resp.json()
    return resp.cookies.get("srms_session", ""), data["csrfToken"]


# ---------------------------------------------------------------------------
# 1. ODBC connection-string security & pooling
# ---------------------------------------------------------------------------
def test_pyodbc_pooling_disabled_and_odbc_escaping() -> None:
    assert pyodbc.pooling is False
    assert escape_odbc_value("a;b}c=d") == "{a;b}}c=d}"
    for bad in ("bad\x00val", "bad\rval", "bad\nval"):
        with pytest.raises(ValueError):
            escape_odbc_value(bad)

    conn_str = build_connection_string("demo_u", "p;w}d")
    assert "DRIVER={ODBC Driver 17 for SQL Server};" in conn_str
    assert "SERVER={.\\SQLEXPRESS};" in conn_str
    assert "DATABASE={SRMS};" in conn_str
    assert "UID={demo_u};PWD={p;w}}d};" in conn_str
    assert "TrustServerCertificate=yes;" in conn_str


# ---------------------------------------------------------------------------
# 2. SQL error translation
# ---------------------------------------------------------------------------
def test_sql_error_translation_maps_expected_http_codes() -> None:
    e_login = pyodbc.InterfaceError("28000", "[28000] Login failed for user 'x'. (18456)")
    assert isinstance(translate_odbc_error(e_login), InvalidCredentialsError)
    assert translate_odbc_error(e_login).http_status == 401

    e_perm = pyodbc.ProgrammingError(
        "42000",
        "[42000] The EXECUTE permission was denied on object 'usp_ListUsers'. (229)",
    )
    assert isinstance(translate_odbc_error(e_perm), AccessDeniedError)
    assert translate_odbc_error(e_perm).http_status == 403

    e_denied = pyodbc.ProgrammingError(
        "42000",
        "[42000] Access denied: only Admin can list users. (50130) (SQLExecDirectW)",
    )
    assert isinstance(translate_odbc_error(e_denied), AccessDeniedError)
    assert translate_odbc_error(e_denied).http_status == 403

    for code in (50083, 50093, 50123):
        e_conflict = pyodbc.ProgrammingError("42000", f"[42000] Conflict message. ({code})")
        translated = translate_odbc_error(e_conflict)
        assert isinstance(translated, BusinessRuleError)
        assert translated.http_status == 409

    e_biz = pyodbc.ProgrammingError("42000", "[42000] GradeValue must be between 0 and 100. (50033)")
    assert translate_odbc_error(e_biz).http_status == 400

    e_net = pyodbc.OperationalError("08001", "[08001] Named Pipes Provider: Could not open a connection.")
    assert isinstance(translate_odbc_error(e_net), DatabaseUnavailableError)
    assert translate_odbc_error(e_net).http_status == 503


# ---------------------------------------------------------------------------
# 3. Session store expiration, rotation, and repr redaction
# ---------------------------------------------------------------------------
def test_session_store_idle_absolute_rotation_and_redaction() -> None:
    now = [datetime.datetime(2026, 12, 20, 0, 0, tzinfo=datetime.timezone.utc)]
    store = InMemorySessionStore(idle_minutes=30, absolute_hours=4, clock=lambda: now[0])

    r1 = store.create("srms_student", "synthetic_pw", "Student", 2)
    text_repr = repr(r1)
    assert "synthetic_pw" not in text_repr
    assert r1.session_id not in text_repr
    assert r1.csrf_token not in text_repr

    r2 = store.create("srms_student", "synthetic_pw", "Student", 2, replace_session_id=r1.session_id)
    assert r2.session_id != r1.session_id
    assert r2.csrf_token != r1.csrf_token
    assert store.get(r1.session_id) is None
    assert store.get(r2.session_id) is not None

    # Idle expiry at 30 minutes
    now[0] += datetime.timedelta(minutes=30)
    assert store.get(r2.session_id) is None

    # Absolute expiry at 4 hours even when active every 15 minutes
    r3 = store.create("srms_admin", "synthetic_pw2", "Admin", 4)
    for _ in range(15):
        now[0] += datetime.timedelta(minutes=15)
        assert store.get(r3.session_id) is not None
    now[0] += datetime.timedelta(minutes=15)
    assert store.get(r3.session_id) is None


# ---------------------------------------------------------------------------
# 4. Health, Login Origin, CSRF, Referer, Rotation & /me live refresh
# ---------------------------------------------------------------------------
def test_health_and_auth_security_controls(client: TestClient) -> None:
    assert client.get("/api/health").json() == {"status": "ok"}

    # Pre-auth login requires valid Origin
    r_no_origin = client.post("/api/auth/login", json={"username": "u", "password": "p"})
    assert r_no_origin.status_code == 403

    r_bad_origin = client.post(
        "/api/auth/login",
        json={"username": "u", "password": "p"},
        headers={"Origin": "https://evil.example"},
    )
    assert r_bad_origin.status_code == 403

    # Invalid credentials -> 401
    with patch("app.routes.auth.authenticate_user", return_value=None):
        r_bad = client.post(
            "/api/auth/login",
            json={"username": "u", "password": "wrong"},
            headers={"Origin": ALLOWED_ORIGIN},
        )
    assert r_bad.status_code == 401

    # Valid login + live /api/auth/me refresh via rpt.vw_CurrentUserSecurity
    sid1, csrf1 = _mock_login(client, "srms_student", "Student", 2)
    with patch(
        "app.routes.auth.query_sanctioned_view",
        return_value=[{"Username": "srms_student", "Role": "TA", "ClearanceLevel": 3}],
    ):
        r_me = client.get("/api/auth/me")
    assert r_me.status_code == 200
    assert r_me.json()["role"] == "TA" and r_me.json()["clearance"] == 3

    # Authenticated mutations reject missing CSRF, wrong CSRF, missing Origin+Referer
    assert client.post("/api/auth/logout", headers={"Origin": ALLOWED_ORIGIN}).status_code == 403
    assert (
        client.post(
            "/api/auth/logout",
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": "wrong"},
        ).status_code
        == 403
    )
    assert client.post("/api/auth/logout", headers={"X-CSRF-Token": csrf1}).status_code == 403

    # Rotation on second login invalidates sid1
    sid2, csrf2 = _mock_login(client, "srms_admin", "Admin", 4)
    assert sid2 != sid1 and csrf2 != csrf1
    assert session_store.get(sid1) is None

    # Valid logout via Referer fallback (no Origin) + valid CSRF
    r_out = client.post(
        "/api/auth/logout",
        headers={"Referer": f"{ALLOWED_ORIGIN}/admin", "X-CSRF-Token": csrf2},
    )
    assert r_out.status_code == 200 and r_out.json() == {"ok": True}
    assert session_store.get(sid2) is None


# ---------------------------------------------------------------------------
# 5. Mocked Write-Path Tests (Phases 3, 4, and 5 — ZERO live DB writes)
# ---------------------------------------------------------------------------
def test_mocked_role_request_submission_and_validation(client: TestClient) -> None:
    _, csrf = _mock_login(client, "srms_student", "Student", 2)

    # Invalid targets rejected with 422 before SQL
    for bad in ("Admin", "Guest", "Student"):
        r = client.post(
            "/api/role-requests",
            json={"requestedRole": bad, "reason": "test"},
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
        )
        assert r.status_code == 422

    # Valid mocked submission -> sec.usp_SubmitRoleRequest
    with patch("app.routes.role_requests.call_procedure_execute") as mock_exec:
        r_ok = client.post(
            "/api/role-requests",
            json={"requestedRole": "TA", "reason": "  Lab help  ", "comments": "  Note  "},
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
        )
    assert r_ok.status_code == 201
    assert r_ok.json() == {"submitted": True, "status": "Pending", "requestedRole": "TA"}
    mock_exec.assert_called_once_with(
        "srms_student",
        "synthetic_test_secret",
        "sec.usp_SubmitRoleRequest",
        "TA",
        "Lab help",
        "Note",
    )


def test_mocked_gradebook_and_attendance_writes(client: TestClient) -> None:
    _, csrf = _mock_login(client, "srms_instructor", "Instructor", 3)

    # Grade bounds rejected with 422
    for bad_val in (-1, 101):
        r_bad = client.put(
            "/api/courses/1/grades",
            json={"entries": [{"studentId": 1001, "gradeValue": bad_val}]},
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
        )
        assert r_bad.status_code == 422

    # Valid mocked grade save -> sec.usp_AddGrade, published=False
    with patch("app.routes.courses.call_procedure_execute") as mock_exec:
        r_g = client.put(
            "/api/courses/1/grades",
            json={"entries": [{"studentId": 1001, "gradeValue": 88.5}]},
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
        )
    assert r_g.status_code == 200
    assert r_g.json()["savedCount"] == 1 and r_g.json()["published"] is False
    mock_exec.assert_called_once_with(
        "srms_instructor", "synthetic_test_secret", "sec.usp_AddGrade", 1001, 1, 88.5
    )

    # Future attendance date rejected
    tomorrow = (datetime.date.today() + datetime.timedelta(days=1)).isoformat()
    assert client.get(f"/api/courses/1/attendance?date={tomorrow}").status_code == 400
    assert (
        client.put(
            "/api/courses/1/attendance",
            json={"date": tomorrow, "rows": [{"studentId": 1001, "present": True}]},
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
        ).status_code
        == 422
    )

    # Valid mocked attendance save -> sec.usp_SaveAttendanceRoster with compact JSON
    today = datetime.date.today()
    with patch("app.routes.courses.call_procedure_execute") as mock_exec:
        r_a = client.put(
            "/api/courses/1/attendance",
            json={
                "date": today.isoformat(),
                "rows": [
                    {"studentId": 1001, "present": True},
                    {"studentId": 1002, "present": False},
                ],
            },
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
        )
    assert r_a.status_code == 200 and r_a.json()["savedCount"] == 2
    mock_exec.assert_called_once_with(
        "srms_instructor",
        "synthetic_test_secret",
        "sec.usp_SaveAttendanceRoster",
        1,
        today,
        '[{"id":1001,"p":true},{"id":1002,"p":false}]',
    )


def test_mocked_admin_writes_and_guards(client: TestClient) -> None:
    _, csrf = _mock_login(client, "srms_admin", "Admin", 4)

    # Add User -> sec.usp_CreateUser with DBA notice and no password echo
    with patch("app.routes.admin.call_procedure_execute") as mock_exec:
        r_add = client.post(
            "/api/admin/users",
            json={
                "username": "new_user",
                "password": "synthetic_new_password",
                "role": "Student",
                "clearanceLevel": 2,
            },
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
        )
    assert r_add.status_code == 201
    assert "synthetic_new_password" not in r_add.text
    assert r_add.json()["dbaProvisioningRequired"] is False
    assert r_add.json()["notice"] == DBA_PROVISIONING_WARNING
    mock_exec.assert_called_once_with(
        "srms_admin",
        "synthetic_test_secret",
        "sec.usp_CreateUser",
        "new_user",
        "synthetic_new_password",
        "Student",
        2,
    )

    # Creating a new Admin account is automatically refused (single Admin only)
    with patch("app.routes.admin.call_procedure_execute") as mock_exec:
        r_add_admin = client.post(
            "/api/admin/users",
            json={
                "username": "second_admin",
                "password": "synthetic_new_password",
                "role": "Admin",
                "clearanceLevel": 4,
            },
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
        )
    assert r_add_admin.status_code == 422
    assert mock_exec.call_count == 0

    # Direct role change rejects Admin & Guest (422) and self-change (400)
    for bad in ("Admin", "Guest"):
        assert (
            client.patch(
                "/api/admin/users/srms_student/role",
                json={"newRole": bad},
                headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
            ).status_code
            == 422
        )

    fake_users = [
        {"Username": "srms_admin", "Role": "Admin", "ClearanceLevel": 4, "IsActive": 1},
        {"Username": "srms_guest", "Role": "Guest", "ClearanceLevel": 1, "IsActive": 1},
    ]
    with patch("app.routes.admin.call_procedure_query", return_value=fake_users), patch(
        "app.routes.admin.call_procedure_execute"
    ) as mock_exec:
        r_self = client.patch(
            "/api/admin/users/srms_admin/role",
            json={"newRole": "TA"},
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
        )
        assert r_self.status_code == 400
        assert mock_exec.call_count == 0

        r_guest = client.patch(
            "/api/admin/users/srms_guest/role",
            json={"newRole": "Student"},
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
        )
        assert r_guest.status_code == 200
        assert r_guest.json()["warning"] == GUEST_PROMOTION_WARNING
        mock_exec.assert_called_once_with(
            "srms_admin", "synthetic_test_secret", "sec.usp_UpdateUserRole", "srms_guest", "Student"
        )

    # Role request review (Approved & Denied) -> sec.usp_ReviewRoleRequest
    for decision in ("Approved", "Denied"):
        with patch("app.routes.admin.call_procedure_execute") as mock_exec:
            r_rev = client.post(
                "/api/admin/role-requests/9/review",
                json={"decision": decision, "comments": "Reviewed"},
                headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
            )
        assert r_rev.status_code == 200 and r_rev.json()["decision"] == decision
        mock_exec.assert_called_once_with(
            "srms_admin", "synthetic_test_secret", "sec.usp_ReviewRoleRequest", 9, decision, "Reviewed"
        )

    # Remove user -> blocks self-removal (400), allows removing any other user via sec.usp_DeleteUser
    with patch("app.routes.admin.call_procedure_query", return_value=fake_users), patch(
        "app.routes.admin.call_procedure_execute"
    ) as mock_exec:
        r_del_self = client.delete(
            "/api/admin/users/srms_admin",
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
        )
        assert r_del_self.status_code == 400
        assert mock_exec.call_count == 0

        r_del_other = client.delete(
            "/api/admin/users/eyad",
            headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
        )
        assert r_del_other.status_code == 200
        assert r_del_other.json() == {
            "deleted": True,
            "username": "eyad",
            "notice": DBA_REMOVAL_NOTICE,
        }
        mock_exec.assert_called_once_with(
            "srms_admin", "synthetic_test_secret", "sec.usp_DeleteUser", "eyad"
        )


# ---------------------------------------------------------------------------
# 6. Helper & defense-in-depth checks
# ---------------------------------------------------------------------------
def test_helpers_and_unpublished_grade_defense_in_depth() -> None:
    assert split_course_name("CS101 - Database Security") == ("CS101", "Database Security")
    assert percent(3, 4) == 75 and percent(0, 0) == 0
    assert dict(build_grade_buckets([50, 65, 75, 85, 95])) == {
        "0–59": 1,
        "60–69": 1,
        "70–79": 1,
        "80–89": 1,
        "90–100": 1,
    }

    mapped = _map_grades(
        [
            {"GradeID": 1, "CourseID": 1, "CourseName": "CS101 - DB", "GradeValue": 92.5, "IsPublished": 1},
            {"GradeID": 2, "CourseID": 3, "CourseName": "MA101 - Math", "GradeValue": 81.0, "IsPublished": 0},
        ]
    )
    assert len(mapped) == 1 and mapped[0].gradeId == 1

    today = datetime.date.today()
    trend = _build_attendance_trend(
        [today],
        [1],
        [[{"StudentID": 1001, "Present": True}, {"StudentID": 1002, "Present": False}]],
    )
    assert len(trend) == 1 and trend[0].attendanceRate == 50


# ---------------------------------------------------------------------------
# 7. CORS allowlist, cookie security validation, and .env path resolution
# ---------------------------------------------------------------------------
def test_settings_cookie_security_validation_and_env_path() -> None:
    # Absolute backend/.env resolution independent of shell CWD
    assert DEFAULT_ENV_FILE.is_absolute()
    assert DEFAULT_ENV_FILE.name == ".env"
    assert DEFAULT_ENV_FILE.parent.name == "backend"

    # SameSite=None without Secure=True must be rejected
    with pytest.raises(ValidationError):
        Settings(
            _env_file=None,
            srms_cookie_secure=False,
            srms_cookie_samesite="none",
        )

    # SameSite=None with Secure=True is accepted and case-normalized
    valid_cross_site = Settings(
        _env_file=None,
        srms_cookie_secure=True,
        srms_cookie_samesite="NONE",
        srms_allowed_origins=f"{VERCEL_ORIGIN}/, *, https://*.vercel.app, http://127.0.0.1:5173",
    )
    assert valid_cross_site.srms_cookie_samesite == "none"
    assert valid_cross_site.srms_cookie_secure is True
    # Wildcards are rejected; trailing slashes are normalized away
    assert valid_cross_site.allowed_origins_set == {
        VERCEL_ORIGIN,
        "http://127.0.0.1:5173",
    }


def test_cors_allowed_and_disallowed_origins_and_cross_site_cookies(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setattr(settings, "srms_cookie_secure", True)
    monkeypatch.setattr(settings, "srms_cookie_samesite", "none")
    monkeypatch.setattr(
        settings,
        "srms_allowed_origins",
        f"{VERCEL_ORIGIN},http://127.0.0.1:5173,http://localhost:5173",
    )
    session_store.clear()
    app = create_app()

    try:
        with TestClient(app, base_url="https://testserver") as https_client:
            # Preflight for allowed Vercel production origin succeeds
            preflight_ok = https_client.options(
                "/api/auth/login",
                headers={
                    "Origin": VERCEL_ORIGIN,
                    "Access-Control-Request-Method": "POST",
                    "Access-Control-Request-Headers": "content-type, x-csrf-token",
                },
            )
            assert preflight_ok.status_code == 200
            assert preflight_ok.headers.get("access-control-allow-origin") == VERCEL_ORIGIN
            assert preflight_ok.headers.get("access-control-allow-credentials") == "true"

            # Preflight for disallowed origin is rejected with no ACAO header
            preflight_bad = https_client.options(
                "/api/auth/login",
                headers={
                    "Origin": "https://evil.example",
                    "Access-Control-Request-Method": "POST",
                    "Access-Control-Request-Headers": "content-type",
                },
            )
            assert preflight_bad.status_code == 400
            assert "access-control-allow-origin" not in preflight_bad.headers

            # Normal and 401 error responses include CORS headers only for allowed origins
            r_health_ok = https_client.get("/api/health", headers={"Origin": VERCEL_ORIGIN})
            assert r_health_ok.status_code == 200
            assert r_health_ok.headers.get("access-control-allow-origin") == VERCEL_ORIGIN
            assert r_health_ok.headers.get("access-control-allow-credentials") == "true"

            r_health_bad = https_client.get(
                "/api/health", headers={"Origin": "https://evil.example"}
            )
            assert r_health_bad.status_code == 200
            assert "access-control-allow-origin" not in r_health_bad.headers

            r_me_unauth = https_client.get("/api/auth/me", headers={"Origin": VERCEL_ORIGIN})
            assert r_me_unauth.status_code == 401
            assert r_me_unauth.headers.get("access-control-allow-origin") == VERCEL_ORIGIN
            assert r_me_unauth.headers.get("access-control-allow-credentials") == "true"

            # Disallowed origin is still rejected by verify_login_origin
            r_login_bad_origin = https_client.post(
                "/api/auth/login",
                json={"username": "u", "password": "p"},
                headers={"Origin": "https://evil.example"},
            )
            assert r_login_bad_origin.status_code == 403

            # Login from Vercel origin sets HttpOnly + Secure + SameSite=none cookie
            with patch(
                "app.routes.auth.authenticate_user",
                return_value={"username": "srms_guest", "role": "Guest", "clearance": 1},
            ):
                r_login = https_client.post(
                    "/api/auth/login",
                    json={"username": "srms_guest", "password": "synthetic_test_secret"},
                    headers={"Origin": VERCEL_ORIGIN},
                )
            assert r_login.status_code == 200
            assert r_login.headers.get("access-control-allow-origin") == VERCEL_ORIGIN
            set_cookie = r_login.headers.get("set-cookie", "").lower()
            assert "httponly" in set_cookie
            assert "secure" in set_cookie
            assert "samesite=none" in set_cookie
            csrf_token = r_login.json()["csrfToken"]

            # Session cookie is sent back over HTTPS on /api/auth/me
            with patch(
                "app.routes.auth.query_sanctioned_view",
                return_value=[{"Username": "srms_guest", "Role": "Guest", "ClearanceLevel": 1}],
            ):
                r_me = https_client.get("/api/auth/me", headers={"Origin": VERCEL_ORIGIN})
            assert r_me.status_code == 200
            assert r_me.json()["username"] == "srms_guest"

            # Logout clears cookie with matching HttpOnly + Secure + SameSite=none attributes
            r_logout = https_client.post(
                "/api/auth/logout",
                headers={"Origin": VERCEL_ORIGIN, "X-CSRF-Token": csrf_token},
            )
            assert r_logout.status_code == 200
            clear_cookie = r_logout.headers.get("set-cookie", "").lower()
            assert "httponly" in clear_cookie
            assert "secure" in clear_cookie
            assert "samesite=none" in clear_cookie
    finally:
        session_store.clear()
