# SRMS Web Application — Architecture and Implementation Plan

## 1. Executive Summary

This document defines the finalized architecture and phased implementation plan for migrating the **Secure Student Records Management System (SRMS)** desktop clients ([SRMS_Design_Client](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Design_Client) and [SRMS_Gui](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Gui)) into a local web application built with **React, TypeScript, and Python FastAPI**.

The application targets the existing local Microsoft SQL Server Express database (`SRMS`) **completely unchanged** — no tables, stored procedures, views, functions, triggers, schemas, SQL logins, database users, roles, permissions, or SQL Server service settings may be created, altered, or restarted.

Because `SRMS` resolves caller identity via `USER_NAME()` and enforces RBAC, MLS (Bell–LaPadula), need-to-know, and AES column encryption directly inside SQL Server ([03_Security_Context.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/03_Security_Context.sql), [04_Stored_Procedures.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/04_Stored_Procedures.sql), [06_Roles_Permissions.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/06_Roles_Permissions.sql)), the web backend operates as a single-worker local API that authenticates each user under their own SQL Server login and maintains an in-memory server-side session store.

This architecture is **strictly scoped to a controlled local university demonstration** using the **five pre-provisioned SQL-login-backed demo accounts** (`srms_admin`, `srms_instructor`, `srms_ta`, `srms_student`, `srms_guest`). It is not designed for production hosting or internet exposure.

Nothing in this plan has been implemented, installed, or executed. Implementation will not begin until explicit approval is given.

---

## 2. Proposed System Architecture

```text
+--------------------------------------+
|   Browser (React + TypeScript SPA)   |
|   http://127.0.0.1:5173 (Vite dev)   |
|   - Role-aware UI & route guards     |
|   - Opaque HttpOnly session cookie   |
|   - X-CSRF-Token on auth mutations   |
|   - NO SQL credentials stored        |
+------------------+-------------------+
                   | HTTP/JSON (same-origin via Vite /api proxy in dev)
                   v
+--------------------------------------+
|   FastAPI Backend (Single Worker)    |
|   http://127.0.0.1:8000              |
|   - In-memory session store          |
|   - Strict Origin validation (login) |
|   - Session CSRF + Origin/Referer    |
|     validation (auth mutations)      |
|   - Pydantic input validation        |
|   - SQL error -> HTTP translator     |
|   - Per-request pyodbc connector     |
|     (pyodbc.pooling = False)         |
+------------------+-------------------+
                   | TDS / ODBC (Per-User SQL Server Authentication)
                   v
+--------------------------------------+
|   Local SQL Server Express (SRMS)    |
|   .\SQLEXPRESS — UNCHANGED           |
|   - SQL Logins: srms_admin, etc.     |
|   - RBAC: GRANT / REVOKE / DENY      |
|   - sec.usp_* (USER_NAME(), MLS)     |
|   - rpt.vw_CoursePublic              |
|   - rpt.vw_CurrentUserSecurity       |
|   - tbl.* (DENY direct access)       |
+--------------------------------------+
```

### Key Architectural Decisions and Trade-Offs

| Decision | Rationale | Trade-Offs |
|---|---|---|
| **Three-tier architecture (React → FastAPI → SQL Server)** | Browsers never connect directly to SQL Server. FastAPI provides JSON serialization, input validation, error sanitization, and session management while keeping SQL Server local-only. | Requires running two local dev processes (`uvicorn` + `vite`) during the demo. |
| **Per-user SQL Server Authentication (no shared/privileged SQL account)** | Required because every `sec.usp_*` procedure and `rpt.vw_*` view relies on `USER_NAME()` and SQL role `GRANT`/`DENY`. No SQL impersonation (`EXECUTE AS USER`) or shared account is introduced. | FastAPI must hold active users' SQL credentials in process memory; incompatible with stateless JWTs or multi-worker deployments. |
| **Stored-procedure-first data access with two intentional, sanctioned `rpt.*` view exceptions** | All mutations and sensitive reads run through `sec.usp_*` procedures (matching [Db.cs](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Gui/SRMS.Gui/Data/Sql/Db.cs#L11-L13) and [db.py](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Design_Client/db.py#L5-L7)). Two read-only views explicitly granted to all five roles in [06_Roles_Permissions.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/06_Roles_Permissions.sql) are queried directly: `rpt.vw_CoursePublic` (for cross-role public course catalog access) and `rpt.vw_CurrentUserSecurity` (for live session role/clearance refresh). Direct access to `SCHEMA::tbl` remains `DENY`ed and untouched. | Departs slightly from the desktop clients' pure `sec.usp_*`-only pattern on two read-only endpoints, in exchange for meeting cross-role catalog requirements and preventing stale session roles without modifying SQL Server. |
| **Vite `/api` proxy in local development** | Serves frontend and `/api/*` from one origin (`http://127.0.0.1:5173`), keeping `HttpOnly` + `SameSite=Lax` cookies strictly first-party during local development. | Any non-proxied cross-origin deployment would require explicit CORS configuration and HTTPS `Secure` cookies. |

---

## 3. Project Folder Structure

A standalone `SRMS_Web/` folder placed alongside `SRMS_Database/`, `SRMS_Design_Client/`, and `SRMS_Gui/` keeps all existing project deliverables untouched while remaining compact and maintainable for a university evaluation.

```text
SRMS_Submission_2_Merged/
├── SRMS_Database/                 # Existing — UNTOUCHED
├── SRMS_Design_Client/            # Existing — UNTOUCHED
├── SRMS_Gui/                      # Existing — UNTOUCHED
├── SRMS_WEB_ARCHITECTURE_PLAN.md  # This architecture plan
└── SRMS_Web/                      # New web application (planned — NOT yet created)
    ├── README.md                  # Setup, env vars, startup steps, known DB limits
    ├── backend/
    │   ├── requirements.txt       # fastapi, uvicorn, pyodbc, pydantic-settings
    │   ├── .env.example           # SRMS_SERVER, SRMS_DATABASE, SRMS_DRIVER, cookie/TTL settings
    │   └── app/
    │       ├── main.py            # FastAPI app factory, middleware, exception handlers, routers
    │       ├── config.py          # Typed env settings (no hardcoded passwords)
    │       ├── auth/
    │       │   ├── session_store.py   # In-memory session store, TTL, rotation, best-effort cleanup
    │       │   ├── csrf.py            # Pre-auth Origin guard; auth CSRF token + Origin/Referer guard
    │       │   └── dependencies.py    # FastAPI Depends(): current session, CSRF/Origin checks
    │       ├── db/
    │       │   ├── connection.py      # pyodbc per-user connect (pooling=False), ODBC escaping
    │       │   ├── executor.py        # query(), execute(), query_batch(), query_view() helpers
    │       │   └── errors.py          # SQL error -> HTTPException translator (401/403/400/409/503)
    │       ├── schemas/
    │       │   ├── auth.py            # LoginRequest, UserSessionResponse
    │       │   ├── admin.py           # UserItem, CreateUserRequest, UpdateRoleRequest, ReviewRequest, AdminOverview
    │       │   ├── academic.py        # CourseItem, StudentRosterItem, GradeRow, GradeSavePayload, Stats
    │       │   ├── attendance.py      # AttendanceRow, AttendanceSavePayload, SessionTrendPoint
    │       │   ├── student.py         # StudentProfile, StudentGradeItem, StudentAttendanceItem, StudentOverview
    │       │   ├── role_requests.py   # SubmitRoleRequestPayload, MyRoleRequestItem
    │       │   └── public.py          # PublicCourseItem
    │       ├── routes/
    │       │   ├── health.py          # GET /api/health
    │       │   ├── auth.py            # /api/auth/*
    │       │   ├── admin.py           # /api/admin/*
    │       │   ├── courses.py         # /api/courses/*, /api/instructor/*, /api/ta/*
    │       │   ├── student.py         # /api/student/*
    │       │   ├── role_requests.py   # /api/role-requests/*
    │       │   └── public.py          # /api/public/*
    │       └── utils/
    │           └── formatting.py      # Course code/title splitters, attendance window aggregation
    └── frontend/
        ├── package.json
        ├── tsconfig.json
        ├── vite.config.ts         # Dev server on 5173 + /api proxy -> 127.0.0.1:8000
        ├── index.html
        └── src/
            ├── main.tsx
            ├── App.tsx            # BrowserRouter + route definitions
            ├── api/
            │   ├── client.ts      # Fetch wrapper (credentials: "include", X-CSRF-Token, error handling)
            │   ├── auth.ts
            │   ├── admin.ts
            │   ├── courses.ts
            │   ├── student.ts
            │   ├── roleRequests.ts
            │   └── public.ts
            ├── types/
            │   ├── auth.ts
            │   ├── domain.ts      # TypeScript interfaces matching Pydantic schemas
            │   └── api.ts         # Normalized ApiError type
            ├── context/
            │   └── AuthContext.tsx    # Session bootstrap (/api/auth/me), login/logout state, CSRF token
            ├── components/
            │   ├── layout/
            │   │   ├── AppShell.tsx       # Sidebar nav, user/role/clearance badge, Sign Out
            │   │   └── ProtectedRoute.tsx # UX route guard (never security enforcement)
            │   ├── common/
            │   │   ├── HeroBanner.tsx
            │   │   ├── StatCard.tsx
            │   │   ├── DataTable.tsx
            │   │   ├── SecretBanner.tsx   # SECRET notice + Export Blocked modal (UI deterrent)
            │   │   ├── DbaProvisioningNotice.tsx  # Explicit Add User SQL-login warning banner
            │   │   ├── LoadingState.tsx
            │   │   ├── ErrorBanner.tsx
            │   │   └── Toast.tsx
            │   └── charts/
            │       ├── BarChartCard.tsx
            │       ├── DonutChartCard.tsx
            │       └── TrendChartCard.tsx
            ├── pages/
            │   ├── LoginPage.tsx
            │   ├── ForbiddenPage.tsx
            │   ├── admin/
            │   │   ├── AdminOverviewPage.tsx
            │   │   ├── AdminUsersPage.tsx       # User list, role change, Add User modal + DBA notice
            │   │   └── AdminRoleRequestsPage.tsx
            │   ├── instructor/
            │   │   ├── InstructorOverviewPage.tsx
            │   │   └── GradebookPage.tsx        # Grade read + unpublished save only (no publish UI)
            │   ├── ta/
            │   │   └── TAOverviewPage.tsx
            │   ├── shared/
            │   │   ├── CoursesPage.tsx
            │   │   ├── AttendancePage.tsx
            │   │   ├── RoleUpgradePage.tsx
            │   │   └── PublicCatalogPage.tsx    # Accessible to all 5 roles via rpt.vw_CoursePublic
            │   └── student/
            │       ├── StudentOverviewPage.tsx
            │       └── StudentProfilePage.tsx
            └── styles/
                ├── tokens.css     # Midnight & Champagne palette + Lora/Inter tokens
                └── global.css
```

---

## 4. Authentication and Session Design

### 4.1 End-to-End Authentication Flow

1. **Login submission (`POST /api/auth/login`):**
   - The user enters their SQL demo `username` and `password` on `/login`.
   - Because no authenticated session exists yet, the login endpoint **does not require a session CSRF token**; instead, it enforces **strict `Origin` header validation** (Section 4.2).
2. **Two-step SQL verification (matching [SqlAuthRepository.cs](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Gui/SRMS.Gui/Data/Sql/SqlAuthRepository.cs#L24-L84) and [db.py](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Design_Client/db.py#L155-L187)):**
   - FastAPI opens a probe `pyodbc` connection directly using the submitted `username` and `password` against `SRMS`. SQL login failures (`18456`, `233`, SQLSTATE `28000`/`28001`, or dropped local handshake containing `"Login failed"`) return HTTP `401` with a generic `"Invalid username or password."` message.
   - On the open probe connection, FastAPI executes `{call sec.usp_Authenticate (?, ?)}`. If no row is returned (inactive or hash mismatch), FastAPI closes the connection and returns HTTP `401`.
   - FastAPI closes the probe connection immediately.
3. **Server-side session creation & rotation:**
   - If the request carried an existing `srms_session` cookie, FastAPI deletes the prior session record first (prevents session fixation).
   - FastAPI generates a fresh `session_id = secrets.token_urlsafe(32)` (256 bits) and a fresh `csrf_token = secrets.token_urlsafe(32)`.
   - FastAPI stores a `SessionRecord` in a lock-protected in-memory dictionary: `{session_id, username, password, role, clearance, csrf_token, created_at, last_seen_at, expires_at}`.
4. **Opaque cookie issuance:**
   - Returns `{username, role, clearance, clearanceLabel, csrfToken}` in JSON and sets `srms_session=<session_id>` with `HttpOnly=True`, `SameSite=Lax`, `Path=/`, `Max-Age=<ttl>`, and `Secure=True` whenever `SRMS_COOKIE_SECURE=true`.
   - SQL passwords are **never** returned in HTTP responses or stored in React state, cookies, JWTs, `localStorage`, or `sessionStorage`.
5. **Subsequent request resolution & live security refresh (`GET /api/auth/me`):**
   - Every authenticated route resolves `srms_session` server-side, checks both **idle timeout** (30 minutes) and **absolute timeout** (4 hours), updates `last_seen_at`, and executes SQL calls using that session's SQL credentials.
   - Per **Decision 4**, `GET /api/auth/me` does **not** rely solely on cached session metadata. It opens a per-user `pyodbc` connection and executes a read-only query against `rpt.vw_CurrentUserSecurity` (`SELECT Username, Role, ClearanceLevel FROM rpt.vw_CurrentUserSecurity`, granted `SELECT` to all five roles in [06_Roles_Permissions.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/06_Roles_Permissions.sql#L119-L120)).
   - If `rpt.vw_CurrentUserSecurity` returns a row, FastAPI refreshes the session's `role` and `clearance` values and returns the live database values plus `csrfToken`. If it returns no rows (e.g., account deactivated), FastAPI removes the session, clears the cookie, and returns `401`.
6. **Logout (`POST /api/auth/logout`):**
   - Authenticated state-changing request: requires a valid `srms_session` cookie, a matching `X-CSRF-Token` header, and valid `Origin`/`Referer`.
   - Removes the `SessionRecord` from the in-memory store, releases associated Python references/resources as best-effort cleanup, and clears `srms_session` via `delete_cookie`.

### 4.2 Pre-Authentication vs. Authenticated CSRF and Origin Validation

| Request Category | Examples | CSRF Token Required? | Origin / Referer Validation |
|---|---|---|---|
| **Safe / read-only requests** | `GET /api/health`, `GET /api/auth/me`, `GET /api/courses`, `GET /api/public/courses` | No | Standard session cookie check (except public `/api/health`). |
| **Pre-authentication state-changing request** | `POST /api/auth/login` | **No** (no authenticated session exists yet) | **Strict `Origin` header validation required:** request must include an `Origin` header matching `SRMS_ALLOWED_ORIGINS`. Missing or unexpected `Origin` headers are **rejected (`403`)** for browser-based login requests (unless an explicitly documented non-browser testing mechanism is configured). |
| **Authenticated state-changing requests** | `POST /api/auth/logout`, `POST /api/admin/users`, `PATCH /api/admin/users/{username}/role`, `POST /api/admin/role-requests/{id}/review`, `PUT /api/courses/{id}/grades`, `PUT /api/courses/{id}/attendance`, `POST /api/role-requests` | **Yes** — `X-CSRF-Token` header matched against the session's `csrf_token` using `secrets.compare_digest` | **Strict `Origin` / `Referer` validation:** if `Origin` is present it must match `SRMS_ALLOWED_ORIGINS`; otherwise `Referer`'s origin must match `SRMS_ALLOWED_ORIGINS`. **Reject (`403`) when BOTH `Origin` and `Referer` are missing**, unless an explicitly documented non-browser use case requires otherwise. |

### 4.3 Session Security Controls and Honest In-Memory Limitations

- **Cookie attributes:** `HttpOnly=True`, `SameSite=Lax`, `Path=/`, `Max-Age` aligned to session TTL, and `Secure=True` for any HTTPS deployment (`SRMS_COOKIE_SECURE=false` permitted **only** for local `http://127.0.0.1` dev).
- **Logging restrictions:** Never log `/api/auth/login` or `/api/admin/users` request bodies, connection strings, `srms_session` cookies, `X-CSRF-Token`, or decrypted student PII/grades.
- **Honest credential-in-memory disclosure (Python string immutability):**
  - Python `str` objects are **immutable** and managed by CPython's memory allocator and garbage collector. Setting a variable to `None`, deleting a dictionary entry, or dropping a reference does **not** guarantee secure erasure of the original password bytes from RAM.
  - Logout and session expiration therefore perform **best-effort cleanup** (removing the session record and releasing references/resources), **not** guaranteed cryptographic wiping of RAM.
  - Even obfuscating or encrypting passwords with a key held in the same Python process does **not** provide strong protection against process-memory compromise, because an attacker with process read/debugger access obtains both key and ciphertext.
  - **Process-memory compromise may expose active users' SQL credentials.** The practical security boundary in this local demo is host OS user/process isolation.
- **Deployment and scaling constraints:**
  - In-memory sessions are **lost whenever the backend restarts, reloads, or crashes**, requiring users to sign in again.
  - The design requires a **single backend worker** (`uvicorn --workers 1`). Multi-worker or multi-instance deployments would require a different shared session architecture and a redesign of database credential custody.
  - Intended strictly for a **controlled local university demonstration**, not production deployment. SQL Server must never be exposed directly to the internet.

---

## 5. Database Connection Strategy

FastAPI implements a hardened version of the `pyodbc` pattern in [db.py](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Design_Client/db.py):

1. **Selected ODBC driver & local inspection (Decision 5):**
   - Local inspection of this Windows machine (via `Get-OdbcDriver` and 64-bit `.venv` `pyodbc.drivers()`, without connecting to SQL Server) confirmed the following 64-bit SQL Server ODBC drivers are installed:
     - `ODBC Driver 17 for SQL Server` (32-bit and 64-bit)
     - `ODBC Driver 18 for SQL Server` (32-bit and 64-bit)
     - `SQL Server` (legacy Windows driver — unsuitable)
   - **Selected default driver:** `ODBC Driver 17 for SQL Server` against `SRMS_SERVER=.\SQLEXPRESS` and `SRMS_DATABASE=SRMS` (all overridable via environment variables).
   - **Reason for choosing Driver 17:** Verified installed for 64-bit Python on this machine; matches the project's existing verified launcher ([run_srms_gui.bat](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/run_srms_gui.bat#L5-L7)) and [SRMS_Design_Client/README.md](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Design_Client/README.md); avoids Driver 18's stricter default encryption-negotiation differences with local self-signed SQL Express while still setting `TrustServerCertificate=yes`. `ODBC Driver 18 for SQL Server` is also installed locally and remains usable via `SRMS_DRIVER` override.
   - SQL Server network settings and remote access remain **unchanged** (local instance only).
2. **`pyodbc.pooling = False` set globally at startup:**
   - Prevents ODBC connection recycling across users or requests, and specifically neutralizes the unclosed `SRMS_AES_Key` left open by `sec.usp_CreateUser` ([04_Stored_Procedures.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/04_Stored_Procedures.sql#L663-L669)).
   - **Trade-off:** Per-request connection setup adds minor local latency (~10–40 ms); overview endpoints mitigate this by batching multiple read calls on **one** per-request connection (`query_batch`, matching [db.py](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Design_Client/db.py#L229-L254)).
3. **Per-request connection lifecycle & thread safety:**
   - Every connection opens with `autocommit=True` (since SQL procedures manage their own transactions) inside a context manager with guaranteed `conn.close()` in `finally`.
   - All `pyodbc` calls execute in FastAPI's synchronous threadpool (`def` routes or `anyio.to_thread.run_sync`) so blocking ODBC calls never stall the event loop.
4. **Connection-string injection defense:**
   - Unlike raw string interpolation in [db.py](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Design_Client/db.py#L84-L86), FastAPI rejects NUL/control characters in credentials and wraps ODBC attribute values (`DRIVER`, `SERVER`, `DATABASE`, `UID`, `PWD`) using ODBC brace-escaping (`"{" + value.replace("}", "}}") + "}"`).
   - All procedure calls use parameterized ODBC syntax (`{call sec.usp_... (?, ?)}`); the two read-only view queries (`rpt.vw_CoursePublic`, `rpt.vw_CurrentUserSecurity`) use fixed static SQL strings with no user-interpolated SQL.
5. **Transaction boundaries:**
   - `sec.usp_SaveAttendanceRoster`, `sec.usp_ReviewRoleRequest`, and `sec.usp_UpdateUserRole` execute atomically inside SQL Server.
   - Multi-student grade saves invoke `sec.usp_AddGrade` once per modified student (no bulk SQL procedure exists); FastAPI pre-validates all grades (`0 <= value <= 100`) before invoking SQL Server to minimize partial-write risk, while documenting that mid-batch DB errors are non-atomic across multiple students.
6. **SQL error translation (matching [Db.cs](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Gui/SRMS.Gui/Data/Sql/Db.cs#L150-L196) and [db.py](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Design_Client/db.py#L116-L148)):**
   - `18456`, `233`, SQLSTATE `28000`/`28001` → `401 Unauthorized` (generic message).
   - `229`, `230`, `"permission was denied"`, or `THROW` starting with `"Access denied"` → `403 Forbidden`.
   - Other custom `THROW >= 50000` business errors → `400 Bad Request` or `409 Conflict` (sanitized message with ODBC prefixes/suffixes stripped).
   - Connectivity/timeout SQLSTATEs (`08001`, `08S01`, `08004`, `HYT00`, `HYT01`, `IM002`) → `503 Service Unavailable` (generic message).
7. **Prohibited patterns:** Never use Windows Integrated Security, shared SQL accounts, or `EXECUTE AS USER`.

---

## 6. Complete API Endpoint Inventory

All authenticated endpoints require a valid `srms_session` cookie; all authenticated mutating endpoints also require `X-CSRF-Token` + valid `Origin`/`Referer`. `POST /api/auth/login` requires strict `Origin` validation (no session CSRF token). SQL Server enforces all role, clearance, and need-to-know checks via `USER_NAME()`.

### 6.1 Health & Authentication

| # | Method & URL | Allowed Roles | SQL Object(s) | Request Parameters | Response Data | Authorization Restrictions | Known Limitations |
|---|---|---|---|---|---|---|---|
| 1 | `GET /api/health` | Public | None | None | `{status: "ok"}` | Unauthenticated liveness check; does not touch SQL Server. | Confirms FastAPI process health only, not SQL Server reachability. |
| 2 | `POST /api/auth/login` | Public (5 SQL demo logins) | SQL login connect + `sec.usp_Authenticate` | Header: strict `Origin`; JSON `{username, password}` | `{username, role, clearance, clearanceLabel, csrfToken}` + `Set-Cookie: srms_session` | Verified by SQL Server Authentication AND `sec.usp_Authenticate` salted `SHA2_512` hash (`IsActive = 1`). No session CSRF token required pre-auth; missing/invalid `Origin` rejected (`403`). | Only works for accounts with provisioned SQL logins (5 demo accounts unless DBA provisions more). |
| 3 | `POST /api/auth/logout` | Any authenticated | None | Headers: `X-CSRF-Token`, `Origin`/`Referer` | `{ok: true}` + deletes cookie | Requires valid session, CSRF token, and valid `Origin`/`Referer`. | Best-effort removal from in-memory dict; Python string immutability prevents guaranteed RAM erasure. |
| 4 | `GET /api/auth/me` | Any authenticated | `rpt.vw_CurrentUserSecurity` *(Intentional Exception #2 — Decision 4)* | None | `{username, role, clearance, clearanceLabel, csrfToken}` | Executes under user's SQL login; `rpt.vw_CurrentUserSecurity` filters `Username = USER_NAME() AND IsActive = 1` (`GRANT SELECT` to all 5 roles, [06_Roles_Permissions.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/06_Roles_Permissions.sql#L119-L120)). Invalidates session (`401`) if no row returned. | Queries a sanctioned `rpt.*` view rather than a `sec.usp_*` procedure so role/clearance changes refresh live from SQL Server. |

### 6.2 Public Course Catalog (All Five Roles)

| # | Method & URL | Allowed Roles | SQL Object(s) | Request Parameters | Response Data | Authorization Restrictions | Known Limitations |
|---|---|---|---|---|---|---|---|
| 5 | `GET /api/public/courses` | **All 5 roles:** `Admin`, `Instructor`, `TA`, `Student`, `Guest` | Read-only query on `rpt.vw_CoursePublic` *(Intentional Exception #1 — Decision 2)* | None | `[{courseId, courseName, code, title, publicInfo}]` | `rpt.vw_CoursePublic` enforces `WHERE ClearanceLevel = 1` ([05_Views.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/05_Views.sql#L19-L27)) and has `GRANT SELECT` for all 5 roles ([06_Roles_Permissions.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/06_Roles_Permissions.sql#L144-L145)). | Does **not** call `sec.usp_GetPublicCourses` because that procedure is only granted to `Admin` and `GuestRole`. Requires authenticated session (anonymous unauthenticated browsing is not supported without a shared login). |

### 6.3 Admin Endpoints

| # | Method & URL | Allowed Roles | SQL Object(s) | Request Parameters | Response Data | Authorization Restrictions | Known Limitations |
|---|---|---|---|---|---|---|---|
| 6 | `GET /api/admin/overview` | `Admin` | Batched on one connection: `sec.usp_ListUsers`, `sec.usp_ListPendingRoleRequests`, `sec.usp_GetAssignedCourses`, `rpt.vw_CoursePublic`, `sec.usp_GetStudentsInCourse` | None | `{metrics, usersByRole, enrollmentByCourse, requestsThisWeek, recentActivity}` | SQL Server enforces Admin on `usp_ListUsers` (`50130`) and `usp_ListPendingRoleRequests` (`50110`). | Runs `4 + N` queries (`N` = courses) batched over a single per-request connection. |
| 7 | `GET /api/admin/users` | `Admin` | `sec.usp_ListUsers` | Optional query `search`, `role` (filtered in FastAPI/UI after DB fetch) | `[{username, role, clearanceLevel, clearanceLabel, isActive, createdAt}]` | Admin only (`50130`); no password hashes/salts returned. | No SQL pagination or user deactivation/deletion procedure exists. |
| 8 | `POST /api/admin/users` *(Decision 1)* | `Admin` | `sec.usp_CreateUser` | Headers: `X-CSRF-Token`, `Origin`/`Referer`; JSON `{username, password, role, clearanceLevel}` | `{created: true, username, role, clearanceLevel, dbaProvisioningRequired: true, notice: "..."}` | Admin only (`50080`); role in 5 valid values (`50081`); clearance `1..4` (`50082`); rejects duplicate username (`50083`). | **DBA provisioning required:** inserts into `tbl.USERS` only; does NOT create SQL login, DB user, or SQL role membership. Account cannot authenticate until a DBA provisions them manually. Also leaves `SRMS_AES_Key` open (mitigated by `pyodbc.pooling = False` + immediate connection close). |
| 9 | `PATCH /api/admin/users/{username}/role` | `Admin` (clearance 4) | `sec.usp_UpdateUserRole` | Headers: `X-CSRF-Token`, `Origin`/`Referer`; Path `username`; JSON `{newRole: "Instructor" \| "TA" \| "Student"}` | `{username, newRole, warning?: string}` | Admin (clr 4) only (`50150`); blocks self-change (`50154`) and assigning `Admin` (`50153`). | **SQL bug for `Guest`:** FastAPI rejects `newRole = "Guest"` cleanly (because `ALTER ROLE [Guest]` fails & rolls back in SQL Server). Promoting `srms_guest` succeeds but leaves stale `GuestRole` membership in SQL Server (API returns a transparent warning). |
| 10 | `GET /api/admin/role-requests/pending` | `Admin` | `sec.usp_ListPendingRoleRequests` | None | `[{requestId, username, currentRole, requestedRole, reason, comments, status, dateSubmitted}]` | Admin only (`50110`). | Returns `Pending` rows only; no SQL procedure lists historical reviewed requests across all users. |
| 11 | `POST /api/admin/role-requests/{request_id}/review` | `Admin` (clearance 4) | `sec.usp_ReviewRoleRequest` | Headers: `X-CSRF-Token`, `Origin`/`Referer`; Path `request_id`; JSON `{decision: "Approved" \| "Denied", comments?: string}` | `{requestId, decision}` | Admin (clr 4) only (`50120`); rejects already-reviewed requests (`50123`). Atomically updates `tbl.RoleRequests`, `tbl.USERS`, and SQL role membership on approval. | Same `Guest`→`GuestRole` bug if a `Guest` request row ever existed (unreachable via normal flows since `GuestRole` lacks `usp_SubmitRoleRequest`). |
| 12 | `GET /api/students/{student_id}/profile` *(Optional Staff Read)* | `Admin` (clr 4), `Instructor` (clr ≥ 2), `TA` (clr ≥ 2, assigned-course student) | `sec.usp_GetStudentProfile` | Path `student_id` | `{studentId, studentNumber, fullName, email, phone, dob, department, clearanceLevel}` | Enforces owner/Instructor/TA need-to-know/Admin checks (`50011`). | Decrypts full student PII; expose only if staff profile inspection is desired in the UI. |

### 6.4 Instructor & TA Endpoints (Shared Academic Routes + Role Overviews)

| # | Method & URL | Allowed Roles | SQL Object(s) | Request Parameters | Response Data | Authorization Restrictions | Known Limitations |
|---|---|---|---|---|---|---|---|
| 13 | `GET /api/instructor/overview` | `Instructor` (+ `Admin`) | Batched: `sec.usp_GetAssignedCourses`, `sec.usp_GetStudentsInCourse`, `sec.usp_GetGradeStats`, `sec.usp_GetAttendanceSummary`, `sec.usp_GetCourseGrades`, 30-day `sec.usp_GetAttendanceRoster` | Optional query `windowDays` (default 30, max 30) | `{courses, metrics, gradeDistribution, attendanceTrend, studentPerformance, recentActivity}` | SQL Server blocks TA/Student/Guest on grade procedures; Instructor scoped to own courses. | 30-day attendance trend batches `30 × courses` calls on one connection. Courses with `< 3` students (`MA101`) are suppressed in stats by `k >= 3`. |
| 14 | `GET /api/ta/overview` | `TA` (+ `Instructor`, `Admin`) | Batched: `sec.usp_GetAssignedCourses`, `sec.usp_GetStudentsInCourse`, `sec.usp_GetAttendanceSummary`, 30-day `sec.usp_GetAttendanceRoster` | Optional query `windowDays` (default 30, max 30) | `{courses, metrics, attendanceTrend, statusBreakdown, rosterPreview, recentActivity}` | TA scoped strictly to `tbl.TA_COURSE` (`CS101` for `srms_ta`); never touches grade procedures. | Same 30-day batch pattern and `k >= 3` suppression in `usp_GetAttendanceSummary`. |
| 15 | `GET /api/courses` | `Instructor`, `TA`, `Admin` | `sec.usp_GetAssignedCourses` | None | `[{courseId, courseName, code, title, description}]` | Clearance `>= 3` (`50160`); Instructor → `tbl.INSTRUCTOR`, TA → `tbl.TA_COURSE`, Admin → all. | Read-only; no course creation/edit/delete procedures exist in SQL Server. |
| 16 | `GET /api/courses/{course_id}/students` | `Instructor`, `TA`, `Admin` | `sec.usp_GetStudentsInCourse` | Path `course_id` | `[{studentId, fullName, email, department}]` | Instructor/TA must be assigned to `course_id` (`50163`/`50164`); clearance `>= 3`. | Roster derived from `tbl.GRADES UNION tbl.ATTENDANCE`; no explicit enrollment table/proc exists. |
| 17 | `GET /api/courses/{course_id}/grades` | `Instructor`, `Admin` | `sec.usp_GetCourseGrades` | Path `course_id` | `[{studentId, studentName, value, dateEntered}]` | **TA explicitly denied** (`229` + `50165`); Instructor must teach `course_id` (`50167`). | Omits `GradeID` and `IsPublished`. Per **Decision 3**, no publishing workflow or N+1 lookup is implemented. |
| 18 | `PUT /api/courses/{course_id}/grades` | `Instructor`, `Admin` | `sec.usp_AddGrade` (one call per changed student) | Headers: `X-CSRF-Token`, `Origin`/`Referer`; Path `course_id`; JSON `{entries: [{studentId, gradeValue}]}` | `{savedCount, published: false, note: "Grades saved as unpublished."}` | Instructor (own course, clr ≥ 3, `fn_CanWrite(3)=1`) or Admin (`50030`–`50036`). TA/Student/Guest denied. | **Grades remain unpublished (`IsPublished = 0`)** per **Decision 3** (updating an existing published grade withdraws it from student view); returns no `GradeID`; multi-row save is non-atomic across students (pre-validated in FastAPI). |
| 19 | `GET /api/courses/stats/grades` | `Instructor`, `Admin` | `sec.usp_GetGradeStats` | Optional query `courseId` | `[{courseId, gradeCount, studentCount, avgGrade, minGrade, maxGrade}]` | Instructor/Admin (clr ≥ 3, `50070`); Instructor scoped to own courses. TA denied (`229`). | Inference control (`k >= 3`) suppresses courses with fewer than 3 distinct students (`MA101`). |
| 20 | `GET /api/courses/stats/attendance` | `Instructor`, `TA`, `Admin` | `sec.usp_GetAttendanceSummary` | Optional query `courseId` | `[{courseId, totalRecords, studentCount, presentCount, absentCount}]` | Admin/Instructor/TA (clr ≥ 3, `50060`); scoped to assigned courses. | Inference control (`k >= 3`) suppresses courses with fewer than 3 distinct students (`MA101`). |
| 21 | `GET /api/courses/{course_id}/attendance` | `Instructor`, `TA`, `Admin` | `sec.usp_GetAttendanceRoster` | Path `course_id`; Query `date` (`YYYY-MM-DD`, default today; reject future dates) | `[{studentId, studentName, present: boolean \| null}]` | Admin/assigned Instructor/assigned TA (clr ≥ 3, `50168`–`50171`). | `present: null` indicates unmarked for that date. |
| 22 | `PUT /api/courses/{course_id}/attendance` | `Instructor`, `TA`, `Admin` | `sec.usp_SaveAttendanceRoster` | Headers: `X-CSRF-Token`, `Origin`/`Referer`; Path `course_id`; JSON `{date: "YYYY-MM-DD", rows: [{studentId, present: boolean}]}` | `{savedCount, date}` | Admin/assigned Instructor/assigned TA (clr ≥ 3, `fn_CanWrite(3)=1`, `50172`–`50179`). Atomic SQL transaction. | Rejects students not already belonging to the course roster (`50179`); assumes [10_Attendance_Daily_Migration.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/10_Attendance_Daily_Migration.sql) or updated [SRMS_Database_Full.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/SRMS_Database_Full.sql) is active. |

### 6.5 Student & Role-Upgrade Endpoints

| # | Method & URL | Allowed Roles | SQL Object(s) | Request Parameters | Response Data | Authorization Restrictions | Known Limitations |
|---|---|---|---|---|---|---|---|
| 23 | `GET /api/student/overview` | `Student` | Batched: `sec.usp_GetStudentProfile`, `sec.usp_GetStudentGrades`, `sec.usp_GetOwnAttendance` | None | `{profile, metrics, attendanceByCourse, sessionCounts, publishedGrades, recentAttendance}` | All 3 procs bind strictly to `USER_NAME()`; `usp_GetOwnAttendance` rejects non-Student (`50057`). | Only published grades (`IsPublished = 1`) are returned. |
| 24 | `GET /api/student/profile` | `Student` | `sec.usp_GetStudentProfile` (no `@StudentID`) | None | `{studentId, studentNumber, fullName, email, phone, dob, department, clearanceLevel}` | Bound strictly to `USER_NAME()`; read-only (Students cannot edit contact info — `usp_UpdateStudentContact` not granted and throws `50020`). | Works only for users linked in `tbl.STUDENT.UserName` (`srms_student` → `1001`). |
| 25 | `GET /api/student/grades` | `Student` | `sec.usp_GetStudentGrades` (no `@StudentID`) | Optional query `courseId` | `[{gradeId, courseId, courseName, gradeValue, dateEntered, isPublished, publishedAt}]` | Bound to `USER_NAME()`; SQL filters `IsPublished = 1` for Student role. | Unpublished grades (e.g., `MA101` and newly saved marks from `usp_AddGrade`) remain hidden by design. |
| 26 | `GET /api/student/attendance` | `Student` | `sec.usp_GetOwnAttendance` | Optional query `courseId` | `[{attendanceId, courseId, courseName, status, dateRecorded}]` | Student role only (`50057`), bound to `USER_NAME()`. | Read-only. |
| 27 | `GET /api/role-requests/me` | `Student`, `TA`, `Instructor`, `Admin` | `sec.usp_GetMyRoleRequests` | None | `[{requestId, currentRole, requestedRole, reason, comments, status, dateSubmitted, reviewedBy, reviewedAt}]` | Filters `WHERE Username = USER_NAME()`. **`GuestRole` denied (`229`).** | Unavailable to `Guest`. |
| 28 | `POST /api/role-requests` | `Student`, `TA` *(also granted to `Instructor`, `Admin`, though no higher non-Admin role exists)* | `sec.usp_SubmitRoleRequest` | Headers: `X-CSRF-Token`, `Origin`/`Referer`; JSON `{requestedRole: "TA" \| "Instructor", reason: string, comments?: string}` | `{submitted: true, status: "Pending"}` | Enforces higher role only (`50095`), forbids `Admin` (`50096`), max 1 pending request (`50093`). **`GuestRole` denied (`229`).** | Submitting never changes role; requires Admin review. |

---

## 7. Role and Permission Matrix

Reflects **actual SQL Server enforcement** in [04_Stored_Procedures.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/04_Stored_Procedures.sql), [05_Views.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/05_Views.sql), and [06_Roles_Permissions.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/06_Roles_Permissions.sql) combined with the five finalized decisions.

| Capability | Admin (Clr 4) | Instructor (Clr 3) | TA (Clr 3) | Student (Clr 2) | Guest (Clr 1) | Backing SQL Object & Enforcement Notes |
|---|:---:|:---:|:---:|:---:|:---:|---|
| Login (`sec.usp_Authenticate` + SQL login) | Yes | Yes | Yes | Yes | Yes | 5 pre-provisioned SQL demo accounts only |
| Live session refresh (`GET /api/auth/me`) | Yes | Yes | Yes | Yes | Yes | `rpt.vw_CurrentUserSecurity` (`GRANT SELECT` to all 5 roles) |
| Public course catalog (`GET /api/public/courses`) | **Yes** | **Yes** | **Yes** | **Yes** | **Yes** | `rpt.vw_CoursePublic` (`GRANT SELECT` to all 5 roles; Decision 2) |
| List users (`sec.usp_ListUsers`) | Yes | Denied | Denied | Denied | Denied | SQL `229` / `50130` |
| Add User record (`sec.usp_CreateUser`) | Yes* | Denied | Denied | Denied | Denied | *Inserts `tbl.USERS` only; **DBA manual SQL login/user/role required** (Decision 1) |
| Direct role change (`sec.usp_UpdateUserRole`) | Partial* | Denied | Denied | Denied | Denied | *Allowed targets: `Student`, `TA`, `Instructor`; `Guest` blocked (SQL bug), `Admin`/self blocked |
| List & review role requests | Yes | Denied | Denied | Denied | Denied | SQL `229` / `50110` / `50120` |
| Submit & view own role requests | No higher role | No higher role* | Yes (`→ Instructor`) | Yes (`→ TA/Instructor`) | **Denied** | *`EXECUTE` granted, but `Admin` cannot be requested; `GuestRole` has no grant |
| Assigned courses & course rosters | All courses | Own courses | `TA_COURSE` only | Denied | Denied | `USER_NAME()` + `fn_IsCourseStaff` |
| View & enter course grades (unpublished) | All courses | Own courses | **Denied** | Denied (staff sheet) | Denied | TA has no grade grants (`229`); **no publish/unpublish UI** (Decision 3) |
| Grade statistics (`k >= 3`) | All (`k>=3`) | Own (`k>=3`) | Denied | Denied | Denied | `MA101` suppressed (`< 3` students) |
| View & save course attendance | All courses | Own courses | `TA_COURSE` only | Denied | Denied | Atomic daily upsert per course/date |
| Attendance statistics (`k >= 3`) | All (`k>=3`) | Own (`k>=3`) | `TA_COURSE` (`k>=3`) | Denied | Denied | `MA101` suppressed |
| View own student profile / attendance / published grades | Profile by ID | Profile/grades (own courses) | Profile (own course students) | **Yes (own)** | Denied | Student bound to `USER_NAME()`; grades `IsPublished = 1` only |
| Password change (`sec.usp_ChangePassword`) | Excluded | Excluded | Excluded | Excluded | Denied | Excluded from web app — desyncs SQL login password |
| Direct access to `SCHEMA::tbl` | **DENIED** | **DENIED** | **DENIED** | **DENIED** | **DENIED** | Explicit `DENY` on all 5 SQL roles |

---

## 8. Database Limitations and Excluded Features

All nine limitations below are inherent to the unchanged `SRMS` database and are handled transparently without modifying SQL Server:

1. **`sec.usp_CreateUser` does not provision SQL Server logins** ([04_Stored_Procedures.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/04_Stored_Procedures.sql#L629-L670)): Inserts only into `tbl.USERS`; does not create a SQL Server login, database user, or SQL role membership. Newly created users cannot authenticate until a DBA provisions them manually. Per **Decision 1**, Add User is included in the Admin UI/API with a prominent DBA provisioning warning; SQL provisioning is **not** automated.
2. **`sec.usp_ChangePassword` does not synchronize SQL login passwords** ([04_Stored_Procedures.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/04_Stored_Procedures.sql#L694-L722)): Updates `tbl.USERS` hash only without `ALTER LOGIN`, locking users out of two-step login. **Excluded** from the web app.
3. **`Guest` vs. `GuestRole` mismatch in `sec.usp_UpdateUserRole` and `sec.usp_ReviewRoleRequest`** ([06_Roles_Permissions.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/06_Roles_Permissions.sql#L34), [04_Stored_Procedures.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/04_Stored_Procedures.sql#L900-L917), [04_Stored_Procedures.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/04_Stored_Procedures.sql#L1015-L1032)): Demoting a SQL-backed user to `Guest` fails (`ALTER ROLE [Guest]`) and rolls back; promoting `srms_guest` leaves stale `GuestRole` membership. **Handling:** Exclude `Guest` from role-change targets in FastAPI/React and warn if promoting `srms_guest`.
4. **Missing `EXECUTE` permissions on `sec.usp_GetPublicCourses` for `Instructor`, `TA`, and `Student`** ([06_Roles_Permissions.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/06_Roles_Permissions.sql#L187-L238)): Only `Admin` and `GuestRole` can execute the procedure. Per **Decision 2**, `GET /api/public/courses` queries `rpt.vw_CoursePublic` directly (which is `GRANT SELECT` to all 5 roles) as an intentional, documented exception.
5. **Guest role-upgrade permission limitations** ([06_Roles_Permissions.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/06_Roles_Permissions.sql#L236-L238)): `GuestRole` lacks `EXECUTE` on `sec.usp_SubmitRoleRequest` and `sec.usp_GetMyRoleRequests`. **Handling:** No role-upgrade UI for Guest; direct API calls return `403` from SQL Server.
6. **Gradebook publishing limitations (`GradeID` and `IsPublished`)** ([04_Stored_Procedures.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/04_Stored_Procedures.sql#L198-L258), [04_Stored_Procedures.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/04_Stored_Procedures.sql#L342-L370), [04_Stored_Procedures.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/04_Stored_Procedures.sql#L1131-L1170)): `sec.usp_GetCourseGrades` omits `GradeID` and `IsPublished`, `sec.usp_AddGrade` returns no `GradeID` and always sets `IsPublished = 0`, and `sec.usp_GetStudentGrades` throws `50041` for Instructors on ungraded roster students. Per **Decision 3**, grade publishing/unpublishing is **excluded** from the web demo (no Publish/Unpublish button, no N+1 workaround).
7. **Missing user deletion/deactivation, course management, and explicit enrollment procedures:** Rosters derive solely from `tbl.GRADES UNION tbl.ATTENDANCE`. **Excluded** from the web app.
8. **In-memory session limitations:** Sessions are lost on backend restart, require a single worker (`--workers 1`), cannot guarantee RAM erasure on logout due to Python string immutability, and expose active users' SQL credentials if process memory is compromised. **Scoped to local demo only.**
9. **Browser-side copy/export prevention is strictly a UI deterrent:** Any JSON returned to React is inspectable by the user via browser DevTools, Network tab, or `fetch`.

---

## 9. Frontend Architecture

### Visual System
Carries forward the **Midnight and Champagne** palette and typography from [preview.py](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Design_Client/preview.py#L13-L30): warm cream canvas (`#F8F5EE`), elevated cards (`#FFFDF9`), border hairline (`#E6E2D8`), deep navy sidebar/headings (`#17294D`), champagne gold active nav/chips (`#D8B982`), primary blue actions (`#24478F`), terracotta warnings (`#9A5B45`), `Lora` headings/KPIs, and `Inter` UI body text.

### Routing & Role-Aware Navigation

| Route | Page Component | Shown in Sidebar For | Notes |
|---|---|---|---|
| `/login` | `LoginPage` | Unauthenticated | Username + password with show/hide toggle; no demo password hardcoding |
| `/admin` | `AdminOverviewPage` | Admin | KPI cards, role donut, enrollment bars, weekly requests trend, activity feed |
| `/admin/users` | `AdminUsersPage` | Admin | User directory, search/filter, role change (`Student`/`TA`/`Instructor` only), **Add User modal with prominent DBA provisioning warning** (Decision 1) |
| `/admin/requests` | `AdminRoleRequestsPage` | Admin | Pending role requests table, comments viewer, Approve/Deny with confirmation |
| `/instructor` | `InstructorOverviewPage` | Instructor | Assigned courses, grade distribution, attendance trend, student performance |
| `/ta` | `TAOverviewPage` | TA | Assigned courses (`CS101`), attendance trend, Present/Absent donut, roster preview |
| `/courses` | `CoursesPage` | Admin, Instructor, TA | Assigned courses + selected course student roster |
| `/grades` | `GradebookPage` | Instructor, Admin | Editable 0–100 marks (`sec.usp_AddGrade`); **no Publish/Unpublish button** (Decision 3); clear note that saved marks remain unpublished; `SecretBanner` UI deterrent |
| `/attendance` | `AttendancePage` | Instructor, TA, Admin | Course selector, date picker (blocks future dates), live Present/Absent/Not recorded counters, atomic save (`sec.usp_SaveAttendanceRoster`), `SecretBanner` UI deterrent |
| `/student` | `StudentOverviewPage` | Student | Attendance by course, session donut, **published grades only** with `SecretBanner`, recent attendance |
| `/student/profile` | `StudentProfilePage` | Student | Read-only decrypted personal profile |
| `/role-upgrade` | `RoleUpgradePage` | Student, TA | Request higher non-Admin role (`Student → TA/Instructor`, `TA → Instructor`), view own request history |
| `/public/courses` | `PublicCatalogPage` | **All 5 roles** (`Admin`, `Instructor`, `TA`, `Student`, `Guest`) | Public catalog via `GET /api/public/courses` → `rpt.vw_CoursePublic` (Decision 2) |
| `/forbidden` | `ForbiddenPage` | Any authenticated | Shown on route mismatch or `403` |

### Core Frontend Layers
- **`AuthContext`:** Bootstraps by calling `GET /api/auth/me` (refreshing live `role`/`clearance` from `rpt.vw_CurrentUserSecurity` per Decision 4) and holds `{user, csrfToken, status}` in React memory only.
- **`ProtectedRoute`:** Presentation/UX guard only. Redirects unauthenticated users to `/login` and mismatches to `/forbidden` or role home. Never treated as a security boundary.
- **API Client (`src/api/client.ts`):** Uses `fetch(..., { credentials: "include" })`, automatically injects `X-CSRF-Token` on authenticated `POST`/`PUT`/`PATCH`/`DELETE` requests (not on `/api/auth/login`), and maps `401`/`403`/`400`/`409`/`503` responses into typed `ApiError` objects for consistent banners/toasts.
- **UI States & Deterrents:** Dedicated `LoadingState`, `ErrorBanner` (with Retry), empty states, `DbaProvisioningNotice` on Add User, and `SecretBanner` ("Export blocked" modal + disabled copy events — explicitly documented as a UI deterrent only).

---

## 10. Local Development Configuration

### Recommended Ports & Environment Variables

| Component | Local Address | Notes |
|---|---|---|
| Local SQL Server Express | `.\SQLEXPRESS` | Existing `SRMS` DB; local-only, never exposed to browser or internet |
| FastAPI (`uvicorn`) | `http://127.0.0.1:8000` | Must run single-worker (`--workers 1`) |
| React (`vite`) | `http://127.0.0.1:5173` | Proxies `/api/*` → `http://127.0.0.1:8000` |

**Planned `SRMS_Web/backend/.env.example` (zero hardcoded credentials):**
```env
SRMS_SERVER=.\SQLEXPRESS
SRMS_DATABASE=SRMS
SRMS_DRIVER=ODBC Driver 17 for SQL Server
SRMS_COOKIE_SECURE=false
SRMS_ALLOWED_ORIGINS=http://127.0.0.1:5173,http://localhost:5173
SRMS_SESSION_IDLE_MINUTES=30
SRMS_SESSION_ABSOLUTE_HOURS=4
```

### Local Startup Sequence (Once Implemented)
1. **Verify SQL Server Express is running** (`MSSQL$SQLEXPRESS` active; do not alter its configuration or restart it).
2. **Start FastAPI** (single worker): `uvicorn app.main:app --host 127.0.0.1 --port 8000 --workers 1` from `SRMS_Web/backend`.
3. **Start React**: `npm run dev -- --host 127.0.0.1 --port 5173` from `SRMS_Web/frontend`.
4. **Open browser** to `http://127.0.0.1:5173` and authenticate with any of the five pre-provisioned SQL demo accounts.

---

## 11. Implementation Roadmap

Implementation is split into six small, independently testable phases. **Do not start Phase 1 until explicit user approval is given.**

### Phase 1 — Project Skeleton & Basic Frontend/Backend Communication (No DB Calls)
- **Objective:** Create the `SRMS_Web/` skeleton and verify same-origin `/api/health` communication through the Vite proxy.
- **Files expected to be created:** `SRMS_Web/README.md`, `backend/requirements.txt`, `backend/.env.example`, `backend/app/config.py`, `backend/app/main.py`, `backend/app/routes/health.py`, `frontend/package.json`, `frontend/tsconfig.json`, `frontend/vite.config.ts`, `frontend/index.html`, `frontend/src/main.tsx`, `frontend/src/App.tsx`, `frontend/src/api/client.ts`, `frontend/src/styles/{tokens.css,global.css}`.
- **Dependencies:** Python 3.12+ (existing `.venv` or dedicated venv), Node.js 20+.
- **Expected functionality:** FastAPI serves `GET /api/health`; Vite proxies `/api/*` to `127.0.0.1:8000`; React displays a minimal backend connectivity indicator.
- **Verification steps:** Start both servers; open `http://127.0.0.1:5173` and verify `200 {status: "ok"}` in Network tab.
- **Success criteria:** Clean startup, zero TypeScript/Python errors, zero modifications outside `SRMS_Web/`.
- **Potential risks:** Local port conflicts (`8000`/`5173`) or `localhost` vs `127.0.0.1` origin mismatch.

### Phase 2 — Per-User SQL Connector, Session/CSRF/Origin Security & Auth UI
- **Objective:** Implement `pyodbc` per-user connections (`pooling=False`, `ODBC Driver 17 for SQL Server`, brace-escaped connection strings), SQL error translator, in-memory session store, pre-auth `Origin` validation on login, CSRF + `Origin`/`Referer` enforcement on authenticated mutations, live `rpt.vw_CurrentUserSecurity` refresh on `/api/auth/me`, and React login/shell.
- **Files expected to be created:** `backend/app/db/{connection.py,executor.py,errors.py}`, `backend/app/auth/{session_store.py,csrf.py,dependencies.py}`, `backend/app/schemas/auth.py`, `backend/app/routes/auth.py`, `frontend/src/types/{auth.ts,api.ts}`, `frontend/src/api/auth.ts`, `frontend/src/context/AuthContext.tsx`, `frontend/src/components/layout/{AppShell.tsx,ProtectedRoute.tsx}`, `frontend/src/pages/{LoginPage.tsx,ForbiddenPage.tsx}`.
- **Dependencies:** Phase 1; verified `.\SQLEXPRESS` + `ODBC Driver 17 for SQL Server`.
- **Expected functionality:** All 5 demo accounts log in, refresh live role/clearance via `/api/auth/me`, persist across browser refresh, and log out cleanly.
- **Verification steps:** Test all 5 demo accounts, bad password (`401`), login without `Origin` header (`403`), logout without `X-CSRF-Token` (`403`), logout with missing `Origin` & `Referer` (`403`), and confirm `HttpOnly` cookie and zero credentials in browser storage.
- **Success criteria:** All 5 roles authenticate with exact SQL role/clearance; session rotation and best-effort logout cleanup work reliably.
- **Potential risks:** Special characters in passwords requiring careful ODBC brace-escaping; `TrustServerCertificate=yes` handling across drivers.

### Phase 3 — Cross-Role Public Catalog & Student Flows
- **Objective:** Deliver `GET /api/public/courses` via `rpt.vw_CoursePublic` (for all 5 roles), Student dashboard/profile/grades/attendance, and Student/TA role-upgrade endpoints + UI.
- **Files expected to be created:** `backend/app/schemas/{public.py,student.py,role_requests.py}`, `backend/app/routes/{public.py,student.py,role_requests.py}`, `frontend/src/api/{public.ts,student.ts,roleRequests.ts}`, `frontend/src/components/common/{HeroBanner.tsx,StatCard.tsx,DataTable.tsx,SecretBanner.tsx,LoadingState.tsx,ErrorBanner.tsx,Toast.tsx}`, `frontend/src/components/charts/{BarChartCard.tsx,DonutChartCard.tsx}`, `frontend/src/pages/shared/{PublicCatalogPage.tsx,RoleUpgradePage.tsx}`, `frontend/src/pages/student/{StudentOverviewPage.tsx,StudentProfilePage.tsx}`.
- **Dependencies:** Phase 2.
- **Expected functionality:** All 5 roles view the 3 public courses via `rpt.vw_CoursePublic`. Student views decrypted profile (`Shahd Student`), own attendance, own 2 published grades (`MA101` hidden), and submits/views role upgrade requests. Guest receives `403` on `/api/student/*` and `/api/role-requests`.
- **Verification steps:** Verify `/api/public/courses` succeeds for all 5 demo accounts; verify Student self-service data and duplicate-request rejection (`400`/`409`); verify Guest blocked on non-public endpoints (`403`).
- **Success criteria:** Complete Guest & Student parity plus cross-role public catalog without SQL changes.
- **Potential risks:** Leaving an unreviewed test request in `tbl.RoleRequests` (clean up with Admin `Deny` in Phase 5).

### Phase 4 — Instructor & TA Flows (Courses, Rosters, Gradebook, Attendance & Stats)
- **Objective:** Deliver Instructor and TA dashboards, course rosters, unpublished gradebook entry (`sec.usp_AddGrade` — no Publish/Unpublish UI), daily attendance roster & atomic save, and k-anonymous stats.
- **Files expected to be created:** `backend/app/schemas/{academic.py,attendance.py}`, `backend/app/routes/courses.py`, `backend/app/utils/formatting.py`, `frontend/src/api/courses.ts`, `frontend/src/components/charts/TrendChartCard.tsx`, `frontend/src/pages/instructor/{InstructorOverviewPage.tsx,GradebookPage.tsx}`, `frontend/src/pages/ta/TAOverviewPage.tsx`, `frontend/src/pages/shared/{CoursesPage.tsx,AttendancePage.tsx}`.
- **Dependencies:** Phase 2 & Phase 3 shared components.
- **Expected functionality:** Instructor manages assigned courses, enters unpublished grades (`0..100`), views grade/attendance stats (`MA101` suppressed by `k >= 3`), and manages attendance by date. TA manages `CS101` attendance only, submits `TA → Instructor` role upgrade, and is denied all grade operations by SQL Server.
- **Verification steps:** Verify TA sees `CS101` only, gets `403` on `CS102` and all grade endpoints; verify future attendance dates rejected; verify gradebook has no Publish/Unpublish UI and saves grades as unpublished.
- **Success criteria:** Full Instructor & TA parity with SQL Server enforcing need-to-know and k-anonymity.
- **Potential risks:** If the live `SRMS` instance has not had [10_Attendance_Daily_Migration.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/10_Attendance_Daily_Migration.sql) applied, same-day attendance upsert semantics may differ (detect cleanly without altering SQL Server).

### Phase 5 — Admin Flows (Overview, Users, Add User with DBA Notice, Role Changes & Requests)
- **Objective:** Deliver Admin dashboard, user directory, Add User (`sec.usp_CreateUser` with clear DBA provisioning notice), direct role updates (`Student`/`TA`/`Instructor` targets only), and pending role-request approval/denial.
- **Files expected to be created:** `backend/app/schemas/admin.py`, `backend/app/routes/admin.py`, `frontend/src/api/admin.ts`, `frontend/src/components/common/DbaProvisioningNotice.tsx`, `frontend/src/pages/admin/{AdminOverviewPage.tsx,AdminUsersPage.tsx,AdminRoleRequestsPage.tsx}`.
- **Dependencies:** Phases 2–4.
- **Expected functionality:** Admin views overview metrics/charts, lists/filters users, creates `tbl.USERS` entries with explicit DBA provisioning guidance, changes supported roles, and reviews pending requests.
- **Verification steps:** Verify non-Admin roles receive `403` on all `/api/admin/*` routes; verify `Guest` and `Admin` cannot be selected as direct role-change targets; verify self role change rejected; verify Part B round trip (`Student` submits → `Admin` denies).
- **Success criteria:** All Admin capabilities supported by unchanged SQL Server work cleanly with accurate limitation messaging.
- **Potential risks:** Approving a role change or creating test users mutates live demo rows in `SRMS`; verification must use `Deny` for routine tests or explicitly document manual restoration for any approved test change.

### Phase 6 — Automated Verification, Hardening & Demo Readiness
- **Objective:** Add unit and RBAC integration tests, verify security headers/cookies/CSRF/Origin enforcement, polish responsive layouts, and finalize `SRMS_Web/README.md`.
- **Files expected to be created:** `backend/tests/test_security_units.py`, `backend/tests/test_api_rbac.py`, finalized `SRMS_Web/README.md`.
- **Dependencies:** Phases 1–5.
- **Expected functionality:** Repeatable verification suite and clear evaluator runbook.
- **Verification steps:** Run `pytest` unit tests + live RBAC suite, `tsc --noEmit`, `vite build`, and full 5-role browser walkthrough.
- **Success criteria:** All checks pass cleanly; `SRMS` demo data remains clean; all DB limitations accurately documented.
- **Potential risks:** Test scripts forgetting to pass explicit `Origin` / `X-CSRF-Token` headers (tests should exercise both rejected missing-header cases and valid browser-emulated headers).

---

## 12. Testing and Verification Strategy

1. **Backend Unit Tests (Offline — No SQL Server):**
   - ODBC brace-escaping and control-character rejection.
   - SQL error mapping (`18456`/`233` → `401`, `229`/`230`/`Access denied` → `403`, `THROW >= 50000` → `400`/`409`, connectivity → `503`).
   - Session store idle/absolute expiry, login rotation, and best-effort logout removal.
   - Pre-auth `POST /api/auth/login` rejecting missing/unexpected `Origin` (`403`).
   - Authenticated mutations rejecting missing/wrong `X-CSRF-Token` (`403`) and rejecting missing `Origin` + missing `Referer` (`403`).
2. **Live RBAC & Security Verification (Against Unchanged `SRMS`):**
   - Login + `/api/auth/me` (`rpt.vw_CurrentUserSecurity`) verification for all 5 demo accounts.
   - `GET /api/public/courses` (`rpt.vw_CoursePublic`) verification for **all 5 demo accounts**.
   - Cross-role negative tests mirroring [test_db.py](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Design_Client/test_db.py) and [GuiProbe/Program.cs](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Gui/GuiProbe/Program.cs): non-Admin on `/api/admin/*` → `403`; TA on grades or `CS102` → `403`; Guest on `/api/student/*` or `/api/role-requests` → `403`; Student sees only 2 published grades; `MA101` suppressed in stats (`k >= 3`).
   - Non-destructive Part B round trip (`srms_student` submits → `srms_admin` denies).
3. **Frontend Verification:**
   - `tsc --noEmit` and `vite build`.
   - Browser DevTools check across all 5 roles: `HttpOnly` cookie, `Cache-Control: no-store`, zero SQL credentials in storage/network responses, Add User DBA notice visibility, absence of grade Publish/Unpublish buttons.

---

## 13. Security Considerations

- **SQL Server remains the sole authorization authority:** Frontend route guards and hidden buttons are UX conveniences only; every API call runs under the user's SQL Server login (`USER_NAME()`).
- **Pre-auth vs. authenticated CSRF separation:** `POST /api/auth/login` uses strict `Origin` header validation (no session CSRF token); all authenticated mutating requests require both a session-bound `X-CSRF-Token` and valid `Origin`/`Referer` (rejecting requests missing both).
- **Cookie hardening:** `HttpOnly=True`, `SameSite=Lax`, `Secure=True` under HTTPS (`false` only for local HTTP dev), session rotation on login, and bounded idle/absolute TTLs.
- **Honest credential-memory risk:** Python strings are immutable; logout/expiry performs best-effort cleanup (removing session and releasing references), not guaranteed RAM erasure. Process-memory compromise may expose active users' SQL credentials.
- **Local-demo boundary:** Single backend worker (`--workers 1`), sessions lost on restart, SQL Server kept local-only (`.\SQLEXPRESS`) and never exposed to the internet.
- **No caching of sensitive responses:** `Cache-Control: no-store` and `Pragma: no-cache` on authenticated API responses.
- **UI-only Flow Control:** Browser-side copy/export blocking is strictly a visual deterrent; data returned to the browser can always be inspected by the user.
- **Zero credential/PII logging & injection safety:** Never log passwords, cookies, CSRF tokens, connection strings, or decrypted records; use ODBC brace-escaping, `pyodbc.pooling = False`, and parameterized procedure calls.

---

## 14. Finalized Architecture Decisions & Pre-Implementation Notes

All five architecture decisions have been locked in:

1. **Decision 1 — Admin Add User (Option B):** Included via `POST /api/admin/users` → `sec.usp_CreateUser` with a prominent UI/API warning that a DBA must manually provision the SQL Server login, database user, and role before the new account can sign in. No automated SQL provisioning.
2. **Decision 2 — Public Course Catalog (Option B):** Available to all five roles via `GET /api/public/courses` executing a read-only query against `rpt.vw_CoursePublic` (intentional exception to stored-procedure-only access; `sec.usp_GetPublicCourses` is not used here).
3. **Decision 3 — Grade Publishing (Option A):** No Publish or Unpublish UI button, no publish endpoint, and no N+1 `usp_GetStudentGrades`/`usp_PublishGrade` workaround. Grades entered via `sec.usp_AddGrade` remain unpublished.
4. **Decision 4 — Session Refresh (Option A):** `GET /api/auth/me` queries `rpt.vw_CurrentUserSecurity` under the user's SQL login to refresh live role and clearance from SQL Server rather than relying solely on cached session values.
5. **Decision 5 — ODBC Configuration:** Targets `.\SQLEXPRESS` with locally verified 64-bit **`ODBC Driver 17 for SQL Server`** (overridable via `SRMS_DRIVER`; `ODBC Driver 18 for SQL Server` is also verified installed locally). No SQL Server network or remote-access changes.

### Remaining Technical Notes (Non-Blocking for Phase 1)
- **Live migration parity check (defer to Phase 4 verification):** [MERGE_NOTES.md](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/MERGE_NOTES.md#L42) notes that `SRMS.bak` predates [10_Attendance_Daily_Migration.sql](file:///D:/UNI/Fifth%20Semester/DBS/project/SRMS_Submission_2_Merged/SRMS_Database/10_Attendance_Daily_Migration.sql). During Phase 4 testing, attendance behavior will confirm whether the live `SRMS` instance has the updated daily-upsert `sec.usp_SaveAttendanceRoster` (no SQL migration will be run).
- **Automated test header convention (Phase 6):** Because missing `Origin`/`Referer` headers are rejected on mutating requests, `pytest` API tests should send an explicit allowed `Origin` header (and explicitly test that requests omitting `Origin`/`Referer` are rejected with `403`).
