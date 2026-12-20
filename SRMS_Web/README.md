# SRMS Web Application

Local web migration of the **Secure Student Records Management System (SRMS)** built for university project demonstration and evaluation. It replaces the desktop clients with a **React + TypeScript** frontend and **FastAPI + pyodbc** backend while keeping the existing local Microsoft SQL Server Express database (`SRMS`) **completely unchanged**.

---

## 1. Project Overview

SRMS enforces database-layer security models inside SQL Server:

- **RBAC** (`Admin`, `Instructor`, `TA`, `Student`, `GuestRole`, `DENY` on `SCHEMA::tbl`).
- **MLS / Bell–LaPadula** (`No Read Up`, `No Write Down`, Clearance levels 1–4).
- **Need-to-Know** (Instructors see assigned courses; TAs see `tbl.TA_COURSE` only; Students see own records only).
- **Inference Control** (`k >= 3` suppression on grade and attendance aggregates).
- **Encryption at Rest** (AES-256 column encryption + salted `SHA2_512` password hashes).
- **Role Upgrade Request Workflow** (Part B).

The web application acts strictly as a presentation and per-user transport layer; SQL Server remains the sole authorization authority.

---

## 2. Architecture Overview

```text
Browser (React + TypeScript, 127.0.0.1:5173)
   │  Same-origin HTTP/JSON via Vite /api proxy
   │  Opaque HttpOnly cookie + X-CSRF-Token on authenticated mutations
   ▼
FastAPI Backend (Single Worker, 127.0.0.1:8000)
   │  In-memory server-side session store
   │  Per-request pyodbc connections (pyodbc.pooling = False)
   ▼
Local SQL Server Express (.\SQLEXPRESS / SRMS — UNCHANGED)
   └─ Per-user SQL Server Authentication -> USER_NAME() + GRANT/DENY
```

- Every database call executes under the authenticated user's own SQL Server login.
- No shared SQL service account, Windows Integrated Security, or SQL impersonation (`EXECUTE AS USER`) is used.
- All mutations and sensitive reads call `sec.usp_*` stored procedures; two sanctioned read-only views explicitly granted to all five roles are queried directly (`rpt.vw_CoursePublic` for cross-role public catalog access and `rpt.vw_CurrentUserSecurity` for live `/api/auth/me` refresh).

---

## 3. Technology Stack

- **Frontend:** React 19, TypeScript 5, Vite 6, React Router 7 (Midnight & Champagne design system).
- **Backend:** Python 3.12+, FastAPI, Uvicorn (single worker), Pydantic v2 / `pydantic-settings`, `pyodbc`.
- **Database:** Existing local Microsoft SQL Server Express (`.\SQLEXPRESS`, database `SRMS`) via `ODBC Driver 17 for SQL Server`.
- **Testing:** `pytest`, `httpx` (dev-only), TypeScript (`tsc --noEmit`), Vite production build (`vite build`).

---

## 4. Prerequisites

- Windows with local Microsoft SQL Server Express (`MSSQL$SQLEXPRESS`) running in **Mixed Mode** (`SQL Server and Windows Authentication mode`) with the existing `SRMS` database intact.
- **ODBC Driver 17 for SQL Server** (64-bit; `ODBC Driver 18 for SQL Server` is also supported via `SRMS_DRIVER`).
- **Python 3.12+** (64-bit).
- **Node.js 20+** and `npm`.

---

## 5. Local Environment Setup

All web application files reside inside `SRMS_Web/` alongside the untouched `SRMS_Database/` directory (with the previous desktop implementations archived under `Legacy_Archive/`). Keep the existing SQL Server instance unchanged.

---

## 6. Backend Installation

```powershell
cd "D:\UNI\Fifth Semester\DBS\project\SRMS_Submission_2_Merged\SRMS_Web\backend"
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install --upgrade pip
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

Optional test dependencies (for running `pytest`):

```powershell
.\.venv\Scripts\python.exe -m pip install -r requirements-dev.txt
```

---

## 7. Frontend Installation

```powershell
cd "D:\UNI\Fifth Semester\DBS\project\SRMS_Submission_2_Merged\SRMS_Web\frontend"
npm install
```

---

## 8. Environment Configuration

Configuration defaults work out of the box for local development. To override settings, copy `.env.example` to `.env` (never commit `.env`):

```env
SRMS_SERVER=.\SQLEXPRESS
SRMS_DATABASE=SRMS
SRMS_DRIVER=ODBC Driver 17 for SQL Server
SRMS_COOKIE_SECURE=false
SRMS_ALLOWED_ORIGINS=http://127.0.0.1:5173,http://localhost:5173
SRMS_SESSION_IDLE_MINUTES=30
SRMS_SESSION_ABSOLUTE_HOURS=4
```

> **HTTPS Note:** Keep `SRMS_COOKIE_SECURE=false` only for local `http://127.0.0.1` development. Set `SRMS_COOKIE_SECURE=true` for any HTTPS deployment.

---

## 9. SQL Server Connection Configuration

- **Instance:** `.\SQLEXPRESS` (local only; do not expose SQL Server to the internet).
- **Database:** `SRMS`.
- **Driver:** `ODBC Driver 17 for SQL Server` (verified installed on the target machine; matches `Legacy_Archive/run_srms_gui.bat`).
- **Pooling:** `pyodbc.pooling = False` is set globally so connections and session-scoped symmetric keys (`SRMS_AES_Key`) are never recycled across requests or users.
- **Connection-string safety:** All ODBC attribute values are brace-escaped and control characters are rejected.

---

## 10. Backend Startup Instructions

Always run FastAPI with **a single worker (`--workers 1`)** because sessions are stored in process memory:

```powershell
cd "D:\UNI\Fifth Semester\DBS\project\SRMS_Submission_2_Merged\SRMS_Web\backend"
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --workers 1
```

---

## 11. Frontend Startup Instructions

Open a second PowerShell terminal:

```powershell
cd "D:\UNI\Fifth Semester\DBS\project\SRMS_Submission_2_Merged\SRMS_Web\frontend"
npm run dev
```

Open **`http://127.0.0.1:5173`** in your browser. Vite proxies `/api/*` to `http://127.0.0.1:8000` on the same origin.

---

## 12. Demo Account Roles (Local Demonstration Only)

The existing `SRMS` database ships with five pre-provisioned SQL Server logins:

| Role | Username | Clearance | Scope |
|---|---|---|---|
| **Admin** | `srms_admin` | `4` (`Top Secret`) | Users, pending role requests, all courses/rosters/grades/attendance, public catalog |
| **Instructor** | `srms_instructor` | `3` (`Secret`) | Assigned courses (`CS101`, `CS102`, `MA101`), gradebook, attendance, `k >= 3` stats, public catalog |
| **TA** | `srms_ta` | `3` (`Secret`) | Assigned `tbl.TA_COURSE` (`CS101` only), attendance, role upgrade request, public catalog (**no grades**) |
| **Student** | `srms_student` | `2` (`Confidential`) | Own profile (`Shahd Student`, ID `1001`), own published grades, own attendance, role upgrade request, public catalog |
| **Guest** | `srms_guest` | `1` (`Unclassified`) | Public course catalog only |

See [DEMO_GUIDE.md](DEMO_GUIDE.md) or [SRMS_Database/README.md](../SRMS_Database/README.md) for the local demonstration passwords. Do not hardcode demo passwords in application source code.

---

## 13. Feature Overview

- **All Five Roles:** Login/logout, live session refresh (`/api/auth/me` via `rpt.vw_CurrentUserSecurity`), Public Course Catalog (`/public/courses` via `rpt.vw_CoursePublic`).
- **Student:** Dashboard overview, read-only decrypted profile, own published grades (with `SECRET` UI deterrent), own attendance, role upgrade requests (`Student → TA / Instructor`).
- **TA:** Dashboard with 30-day attendance trend and Present/Absent breakdown, assigned courses & rosters (`CS101`), daily attendance management, role upgrade requests (`TA → Instructor`).
- **Instructor:** Dashboard with `k >= 3` grade/attendance stats and 30-day attendance trend, assigned courses & rosters, gradebook (unpublished entry via `sec.usp_AddGrade` with overwrite warning), daily attendance management.
- **Admin:** Dashboard overview, searchable/filterable user directory, Add User (`sec.usp_CreateUser` with mandatory DBA provisioning notice), direct role updates (`Student`/`TA`/`Instructor` via `sec.usp_UpdateUserRole`), pending role-request approval/denial (`sec.usp_ReviewRoleRequest`).

---

## 14. Security Architecture

- **Database as enforcement authority:** React `ProtectedRoute` guards are UX conveniences only; SQL Server enforces all permissions via `USER_NAME()` and `GRANT`/`DENY`.
- **Session cookies:** Opaque 256-bit `HttpOnly`, `SameSite=Lax` cookie (`srms_session`), rotated on login, with 30-minute idle and 4-hour absolute expiration.
- **Pre-auth vs. authenticated CSRF protection:**
  - `POST /api/auth/login` enforces strict `Origin` header validation (no session CSRF token exists pre-auth).
  - All authenticated mutating routes (`POST`/`PUT`/`PATCH`/`DELETE`, including logout) require both a session-bound `X-CSRF-Token` header and a valid `Origin` or `Referer` header (requests missing both are rejected with `403`).
- **Credential-in-memory disclosure:** FastAPI keeps active users' SQL credentials in process memory to preserve per-user SQL authentication. Because Python `str` objects are immutable, logout and session expiry perform **best-effort cleanup** (removing the session and releasing references) and cannot guarantee secure RAM erasure. Process-memory compromise may expose active users' SQL credentials; this design is strictly for a controlled local university demo.
- **Response hygiene:** `Cache-Control: no-store` and `Pragma: no-cache` on authenticated API responses; zero SQL credentials in browser storage, responses, or logs.
- **Flow control deterrent:** Browser-side copy/export blocking on `SECRET` screens is strictly a UI deterrent; JSON delivered to the browser can always be inspected via DevTools.

---

## 15. Known Database Limitations

1. **`sec.usp_CreateUser` requires manual DBA provisioning:** Inserts into `tbl.USERS` only; does not create a SQL Server login, database user, or SQL role. Newly created accounts cannot authenticate until a DBA provisions them manually.
2. **`Guest` vs. `GuestRole` SQL mismatch:** `sec.usp_UpdateUserRole` does not map `'Guest'` to `'GuestRole'`. Assigning `Guest` is blocked in the UI/API (would roll back in SQL Server), and promoting `srms_guest` leaves stale `GuestRole` membership (surfaced via explicit warning).
3. **No user deletion/deactivation, course CRUD, or explicit enrollment procedures:** Rosters derive solely from `tbl.GRADES UNION tbl.ATTENDANCE`.
4. **Grade publishing excluded:** `sec.usp_GetCourseGrades` omits `GradeID` and `IsPublished`, and `sec.usp_AddGrade` always saves with `IsPublished = 0` (withdrawing overwritten published grades from student view). No Publish/Unpublish UI exists.
5. **Password change excluded:** `sec.usp_ChangePassword` updates `tbl.USERS` only without `ALTER LOGIN`, which would desync and lock out accounts.
6. **Attendance migration compatibility:** Read-only `srms_admin` inspection confirms `sec.usp_SaveAttendanceRoster` exists with the expected signature and timestamps matching a fresh build, while `tbl.ATTENDANCE` metadata is hidden by SQL metadata visibility. Confirm `COL_LENGTH('tbl.ATTENDANCE', 'AttendanceDate')` in SSMS as `dbo` if restored from an older `SRMS.bak`.
7. **In-memory session constraints:** Sessions are lost on backend restart and require `--workers 1`.

---

## 16. Troubleshooting

- **Backend returns `503` on login:** Verify the Windows service `MSSQL$SQLEXPRESS` is running and Mixed Mode authentication is enabled.
- **Login returns `403 Origin validation failed.`:** Open the app via `http://127.0.0.1:5173` or `http://localhost:5173` (matching `SRMS_ALLOWED_ORIGINS`).
- **Frontend shows `Backend Disconnected`:** Confirm FastAPI is running on `127.0.0.1:8000` with `--workers 1`.
- **New routes return `404` after code updates:** Restart the FastAPI terminal (`Ctrl+C`, then rerun Uvicorn).
- **ODBC Driver error (`IM002`):** Verify `ODBC Driver 17 for SQL Server` is installed, or set `SRMS_DRIVER=ODBC Driver 18 for SQL Server` in `.env`.

---

## 17. Testing Commands

### Backend Unit & Mocked Write Tests (Offline — Zero DB Writes)

```powershell
cd "D:\UNI\Fifth Semester\DBS\project\SRMS_Submission_2_Merged\SRMS_Web\backend"
.\.venv\Scripts\python.exe -m pytest tests\test_security_units.py -v
```

### Safe Live Read-Only & Negative RBAC Tests (Zero DB Writes)

With FastAPI running on `http://127.0.0.1:8000`:

```powershell
cd "D:\UNI\Fifth Semester\DBS\project\SRMS_Submission_2_Merged\SRMS_Web\backend"
$env:SRMS_LIVE_TEST_URL = "http://127.0.0.1:8000"
.\.venv\Scripts\python.exe -m pytest tests\test_api_rbac.py -v
Remove-Item Env:SRMS_LIVE_TEST_URL
```

### Frontend TypeScript & Production Build Checks

```powershell
cd "D:\UNI\Fifth Semester\DBS\project\SRMS_Submission_2_Merged\SRMS_Web\frontend"
npx tsc --noEmit
npm run build
```
