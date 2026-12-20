"""Safe live RBAC & read-only integration tests against a running SRMS FastAPI backend.

IMPORTANT:
- Performs strictly read-only queries and safe negative authorization/validation checks.
- Performs ZERO live database writes (never creates users, changes roles, reviews
  requests, saves grades, or saves attendance).
- Skipped by default unless SRMS_LIVE_TEST_URL is set (e.g., http://127.0.0.1:8000).
- Reads local demo credentials dynamically from SRMS_Database/06_Roles_Permissions.sql
  so no demo passwords are hardcoded in SRMS_Web/.
"""

from __future__ import annotations

import datetime
import os
from pathlib import Path
import re

import httpx
import pytest

LIVE_URL = os.environ.get("SRMS_LIVE_TEST_URL", "").strip().rstrip("/")
ALLOWED_ORIGIN = os.environ.get("SRMS_LIVE_TEST_ORIGIN", "http://127.0.0.1:5173")

pytestmark = pytest.mark.skipif(
    not LIVE_URL,
    reason="Set SRMS_LIVE_TEST_URL (e.g. http://127.0.0.1:8000) to run safe live RBAC tests.",
)


def _load_demo_credentials() -> dict[str, str]:
    sql_path = (
        Path(__file__).resolve().parents[3]
        / "SRMS_Database"
        / "06_Roles_Permissions.sql"
    )
    text = sql_path.read_text(encoding="utf-8")
    creds = dict(
        re.findall(r"CREATE LOGIN (srms_\w+)\s+WITH PASSWORD = N'([^']+)'", text)
    )
    assert len(creds) == 5, "Expected 5 pre-provisioned SQL logins in 06_Roles_Permissions.sql"
    return creds


@pytest.fixture(scope="module")
def demo_creds() -> dict[str, str]:
    return _load_demo_credentials()


def _login(client: httpx.Client, username: str, password: str) -> str:
    resp = client.post(
        "/api/auth/login",
        json={"username": username, "password": password},
        headers={"Origin": ALLOWED_ORIGIN},
    )
    assert resp.status_code == 200, f"Login failed for {username}: {resp.status_code}"
    assert password not in resp.text
    set_cookie = resp.headers.get("set-cookie", "")
    assert "httponly" in set_cookie.lower()
    assert "samesite=lax" in set_cookie.lower()
    return resp.json()["csrfToken"]


def _logout(client: httpx.Client, csrf: str) -> None:
    resp = client.post(
        "/api/auth/logout",
        headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
    )
    assert resp.status_code == 200
    assert client.get("/api/auth/me").status_code == 401


def test_health_and_login_origin_guards() -> None:
    with httpx.Client(base_url=LIVE_URL, timeout=15.0) as client:
        assert client.get("/api/health").json() == {"status": "ok"}
        assert (
            client.post(
                "/api/auth/login",
                json={"username": "srms_admin", "password": "wrong"},
            ).status_code
            == 403
        )
        assert (
            client.post(
                "/api/auth/login",
                json={"username": "srms_admin", "password": "wrong"},
                headers={"Origin": ALLOWED_ORIGIN},
            ).status_code
            == 401
        )


@pytest.mark.parametrize(
    ("username", "expected_role", "expected_clearance"),
    [
        ("srms_admin", "Admin", 4),
        ("srms_instructor", "Instructor", 3),
        ("srms_ta", "TA", 3),
        ("srms_student", "Student", 2),
        ("srms_guest", "Guest", 1),
    ],
)
def test_all_five_roles_login_me_and_public_catalog(
    demo_creds: dict[str, str],
    username: str,
    expected_role: str,
    expected_clearance: int,
) -> None:
    with httpx.Client(base_url=LIVE_URL, timeout=20.0) as client:
        csrf = _login(client, username, demo_creds[username])

        me = client.get("/api/auth/me")
        assert me.status_code == 200
        assert me.json()["username"] == username
        assert me.json()["role"] == expected_role
        assert me.json()["clearance"] == expected_clearance

        pub = client.get("/api/public/courses")
        assert pub.status_code == 200
        assert len(pub.json()) == 3

        _logout(client, csrf)


def test_admin_readonly_and_safe_guards(demo_creds: dict[str, str]) -> None:
    with httpx.Client(base_url=LIVE_URL, timeout=20.0) as client:
        csrf = _login(client, "srms_admin", demo_creds["srms_admin"])

        ov = client.get("/api/admin/overview")
        assert ov.status_code == 200
        assert ov.json()["metrics"]["totalUsers"] >= 5
        assert "password" not in ov.text.lower()

        users = client.get("/api/admin/users")
        assert users.status_code == 200 and len(users.json()) >= 5
        assert [u["username"] for u in client.get("/api/admin/users?search=stud").json()] == [
            "srms_student"
        ]
        assert [u["username"] for u in client.get("/api/admin/users?role=TA").json()] == [
            "srms_ta"
        ]
        assert client.get("/api/admin/role-requests/pending").status_code == 200

        # Safe rejections (0 DB writes)
        assert (
            client.post(
                "/api/admin/users",
                json={
                    "username": "second_admin",
                    "password": "synthetic_password",
                    "role": "Admin",
                    "clearanceLevel": 4,
                },
                headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
            ).status_code
            == 422
        )
        for bad_role in ("Admin", "Guest"):
            assert (
                client.patch(
                    "/api/admin/users/srms_student/role",
                    json={"newRole": bad_role},
                    headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
                ).status_code
                == 422
            )
        assert (
            client.patch(
                "/api/admin/users/srms_admin/role",
                json={"newRole": "TA"},
                headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
            ).status_code
            == 400
        )
        assert (
            client.delete(
                "/api/admin/users/srms_admin",
                headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
            ).status_code
            == 400
        )

        _logout(client, csrf)


def test_instructor_readonly_k_anonymity_and_denials(demo_creds: dict[str, str]) -> None:
    today = datetime.date.today().isoformat()
    tomorrow = (datetime.date.today() + datetime.timedelta(days=1)).isoformat()

    with httpx.Client(base_url=LIVE_URL, timeout=20.0) as client:
        csrf = _login(client, "srms_instructor", demo_creds["srms_instructor"])

        assert len(client.get("/api/courses").json()) == 3
        assert len(client.get("/api/courses/1/students").json()) == 4
        assert len(client.get("/api/courses/1/grades").json()) == 4
        assert len(client.get(f"/api/courses/1/attendance?date={today}").json()) == 4
        assert client.get("/api/instructor/overview").status_code == 200

        # k >= 3 suppression (MA101 = courseId 3 suppressed)
        assert {g["courseId"] for g in client.get("/api/courses/stats/grades").json()} == {1, 2}
        assert {a["courseId"] for a in client.get("/api/courses/stats/attendance").json()} == {1, 2}

        # Unauthorized course & Admin denials + future date / bad grade validation
        assert client.get("/api/courses/999/students").status_code == 403
        assert client.get("/api/courses/999/grades").status_code == 403
        assert client.get(f"/api/courses/1/attendance?date={tomorrow}").status_code == 400
        assert (
            client.put(
                "/api/courses/1/grades",
                json={"entries": [{"studentId": 1001, "gradeValue": 105}]},
                headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
            ).status_code
            == 422
        )
        assert client.get("/api/admin/overview").status_code == 403
        assert client.get("/api/admin/users").status_code == 403

        _logout(client, csrf)


def test_ta_scope_and_strict_grade_denial(demo_creds: dict[str, str]) -> None:
    today = datetime.date.today().isoformat()
    with httpx.Client(base_url=LIVE_URL, timeout=20.0) as client:
        csrf = _login(client, "srms_ta", demo_creds["srms_ta"])

        courses = client.get("/api/courses").json()
        assert len(courses) == 1 and courses[0]["courseId"] == 1
        assert client.get("/api/ta/overview").status_code == 200
        assert client.get("/api/courses/1/students").status_code == 200
        assert client.get(f"/api/courses/1/attendance?date={today}").status_code == 200
        assert client.get("/api/role-requests/me").status_code == 200

        # Denied on CS102, ALL grades, student-only, and Admin (0 DB writes)
        assert client.get("/api/courses/2/students").status_code == 403
        assert client.get(f"/api/courses/2/attendance?date={today}").status_code == 403
        assert client.get("/api/courses/1/grades").status_code == 403
        assert client.get("/api/courses/stats/grades").status_code == 403
        assert client.get("/api/instructor/overview").status_code == 403
        assert (
            client.put(
                "/api/courses/1/grades",
                json={"entries": [{"studentId": 1001, "gradeValue": 90}]},
                headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
            ).status_code
            == 403
        )
        assert client.get("/api/admin/users").status_code == 403

        _logout(client, csrf)


def test_student_self_service_and_denials(demo_creds: dict[str, str]) -> None:
    with httpx.Client(base_url=LIVE_URL, timeout=20.0) as client:
        csrf = _login(client, "srms_student", demo_creds["srms_student"])

        prof = client.get("/api/student/profile")
        assert prof.status_code == 200 and prof.json()["studentId"] == 1001

        grades = client.get("/api/student/grades")
        assert grades.status_code == 200
        assert len(grades.json()) == 2 and all(g["isPublished"] for g in grades.json())

        assert client.get("/api/student/attendance").status_code == 200
        assert client.get("/api/student/overview").status_code == 200
        assert client.get("/api/role-requests/me").status_code == 200

        # Denied on staff & Admin
        assert client.get("/api/courses").status_code == 403
        assert client.get("/api/admin/users").status_code == 403

        _logout(client, csrf)


def test_guest_restricted_to_public_catalog(demo_creds: dict[str, str]) -> None:
    with httpx.Client(base_url=LIVE_URL, timeout=20.0) as client:
        csrf = _login(client, "srms_guest", demo_creds["srms_guest"])

        assert len(client.get("/api/public/courses").json()) == 3

        for denied_path in (
            "/api/student/overview",
            "/api/student/profile",
            "/api/student/grades",
            "/api/student/attendance",
            "/api/role-requests/me",
            "/api/courses",
            "/api/instructor/overview",
            "/api/ta/overview",
            "/api/admin/overview",
            "/api/admin/users",
            "/api/admin/role-requests/pending",
        ):
            assert client.get(denied_path).status_code == 403, f"Expected 403 on {denied_path}"

        assert (
            client.post(
                "/api/role-requests",
                json={"requestedRole": "TA", "reason": "Negative guest test"},
                headers={"Origin": ALLOWED_ORIGIN, "X-CSRF-Token": csrf},
            ).status_code
            == 403
        )

        _logout(client, csrf)
