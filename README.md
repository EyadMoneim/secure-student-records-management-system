# SRMS — Secure Student Records Management System

A database-enforced **Secure Student Records Management System** built with **React 19 + TypeScript + Vite**, **Python FastAPI + pyodbc**, and **Microsoft SQL Server Express**.

In SRMS, the **database engine is the sole authentication and authorization authority**. The web application serves strictly as a per-user presentation and transport layer—every database action connects using the signed-in user's own SQL Server login and executes exclusively through parameterized `sec.usp_*` stored procedures and sanctioned `rpt.vw_*` views.

---

## Core Security Architecture

SRMS implements five database security models directly inside Microsoft SQL Server alongside a role-upgrade request workflow (**Part B**):

1. **Role-Based Access Control (RBAC)**
   - Five database roles: `Admin`, `Instructor`, `TA`, `Student`, and `GuestRole` (mapped cleanly while keeping `Guest` in `tbl.USERS.Role`).
   - Explicit `GRANT`, `REVOKE`, and `DENY` matrix in `SRMS_Database/06_Roles_Permissions.sql` with **zero direct permissions** (`DENY` on `SCHEMA::tbl`) for all roles; access occurs strictly through ownership-chained stored procedures (`sec.*`) and reporting views (`rpt.*`).
2. **Multilevel Security (MLS — Bell–LaPadula)**
   - Four clearance levels enforced by `sec.fn_CurrentClearance()`, `sec.fn_CanRead()`, and `sec.fn_CanWrite()`:
     - `1` — **Unclassified** (`Guest`)
     - `2` — **Confidential** (`Student`)
     - `3` — **Secret** (`TA` / `Instructor`)
     - `4` — **Top Secret** (`Admin`, trusted principal)
   - Enforces **No Read Up** and **No Write Down** on reads and mutations.
3. **Need-to-Know Isolation**
   - **Instructors** access only their assigned courses (`CS101`, `CS102`, `MA101`).
   - **Teaching Assistants** access only courses mapped in `tbl.TA_COURSE` (`CS101`) for attendance tracking, with zero access to grades.
   - **Students** view only their own decrypted profile, attendance, and published grades (`IsPublished = 1`).
4. **Inference Control & Information Flow Discipline**
   - Aggregate grade and attendance reporting enforces **`k >= 3` cohort anonymity** (`HAVING COUNT(DISTINCT StudentID) >= 3`), automatically suppressing small-cohort courses like `MA101` before publication/sufficient size.
   - Restricted views (`rpt.vw_StudentDirectoryLimited`, `rpt.vw_AttendanceStats`, `rpt.vw_MyAttendance`) prevent indirect disclosure, paired with client-side copy/export deterrent banners on `SECRET` views.
5. **Encryption at Rest & Credential Security**
   - SQL Server **Database Master Key → Certificate (`SRMS_Cert`) → AES-256 Symmetric Key (`SRMS_AES_Key`)** encrypts sensitive fields at rest (`StudentID_Enc`, `FullName`, `Email`, `Phone`, `DOB`, `Username_Enc`, and `GradeValue`).
   - Account passwords use random 32-byte per-user salts with one-way `SHA2_512` hashing verified inside `sec.usp_Authenticate`.
6. **Role Upgrade Workflow (Part B)**
   - Authenticated Students and TAs can submit higher-role upgrade requests (`tbl.RoleRequests`), while Admins inspect and approve or deny pending requests via `sec.usp_ReviewRoleRequest`.

---

## What We Built Across the Project

### 1. Database Layer (`SRMS_Database/`)
- Modular, ordered T-SQL scripts (`01_Database_Encryption.sql` through `10_Attendance_Daily_Migration.sql`) plus consolidated `SRMS_Database_Full.sql` and `SRMS.bak`.
- Isolated three-schema separation (`tbl`, `sec`, `rpt`), eight core tables (`USERS`, `STUDENT`, `INSTRUCTOR`, `COURSE`, `GRADES`, `ATTENDANCE`, `RoleRequests`, `TA_COURSE`), operational and GUI stored procedures (`04_Stored_Procedures.sql`), inference-safe views (`05_Views.sql`), and automated T-SQL verification tests (`08_Tests.sql`).

### 2. FastAPI Backend (`SRMS_Web/backend/`)
- **Per-User SQL Connections:** Connects per request using the authenticated user's own SQL Server credentials with `pyodbc.pooling = False` globally so connections and session-scoped `SRMS_AES_Key` handles never leak across users.
- **Session & CSRF Protections:** 256-bit opaque `HttpOnly` / `SameSite=Lax` cookie (`srms_session`) stored in-memory (`--workers 1`), rotated on login with 30-minute idle and 4-hour absolute expiry; strict `Origin` checks pre-auth, plus session-bound `X-CSRF-Token` + `Origin`/`Referer` enforcement on authenticated mutations; `Cache-Control: no-store` response headers and ODBC connection-string brace escaping.
- **Modular API Surface:** Endpoints for authentication & session refresh (`app/routes/auth.py`), health check (`health.py`), public catalog (`public.py`), student self-service (`student.py`), courses/rosters/gradebook/attendance (`courses.py`), role requests (`role_requests.py`), and admin user/role management (`admin.py`).

### 3. React + TypeScript Frontend (`SRMS_Web/frontend/`)
- **Role-Based Dashboards & Workflows:**
  - **Admin (`/admin`, `/admin/users`, `/admin/requests`):** Overview KPIs & role distribution chart, searchable/filterable user directory, account creation modal (with mandatory DBA provisioning notice), direct role updates (`Student` / `TA` / `Instructor`), and Part B role-request approvals/denials.
  - **Instructor (`/instructor`, `/grades`, `/courses`, `/attendance`):** Course analytics (`k >= 3`), 30-day attendance trends, rosters, gradebook entry (`sec.usp_AddGrade`), and daily attendance management.
  - **TA (`/ta`, `/courses`, `/attendance`, `/role-upgrade`):** Scoped `CS101` dashboard, daily attendance roster recording, and TA → Instructor upgrade requests.
  - **Student (`/student`, `/student/profile`, `/role-upgrade`):** Decrypted read-only profile (`Shahd Student`, ID `1001`), attendance summary, published-only grades with `SECRET` deterrent UI, and role upgrade requests.
  - **Guest (`/public/courses`):** Access strictly scoped to the public course catalog (`rpt.vw_CoursePublic`).
- **Unified Light & Dark Theme System:** Centralized `ThemeProvider` (`localStorage["srms-theme"]` with OS `prefers-color-scheme` fallback and pre-paint `<head>` initialization) across the Login page, dashboards, and Developers experience—combining a clean monochrome black/white/grayscale foundation with preserved semantic colors (course categories, attendance status pills, clearance badges, and chart series).
- **Interactive Login Page:** Custom multi-character SVG illustration (`CharacterSquad.tsx`) with smooth cursor-following eye physics, protective turn-away on password focus, sneaky peek on password reveal, and synchronized celebration jumps upon confirmed login.
- **Developers Page — *"SIX MINDS IN ONE ORBIT"* (`/developers`):** Accessible across all five authenticated roles (`Admin`, `Instructor`, `TA`, `Student`, `Guest`) featuring a responsive elliptical orbital stage driven by `requestAnimationFrame`, pointer proximity interaction, a dedicated TA Mentor orbit track connected to student tracks, a quick-select bottom dock, and an interactive radial Contribution Orbit Graph for each member.

### 4. Legacy Desktop Clients (`Legacy_Archive/`)
- Preserved earlier desktop prototypes—`SRMS_Design_Client` (Python / PySide6) and `SRMS_Gui` (C# / .NET 10 WinForms, `SRMS.Phase2.Gui.sln`)—for historical and academic reference.

---

## Team & Member Roles

**Six Minds in One Orbit** — five student engineers and one Teaching Assistant project mentor:

| Member | Role | Core Contributions |
| :--- | :--- | :--- |
| **Eyad Mohamed Ahmed Moneim** | **Team Leader · Full-Stack & Security Architecture** | Led the team and owned the GUI; designed Multilevel Security (Bell–LaPadula *No Read Up* / *No Write Down*), `SECRET` data handling guards, React + TypeScript frontend architecture, and end-to-end FastAPI + SQL Server integration ([GitHub](https://github.com/EyadMoneim)) |
| **Ahmed Esmat Abdelmajed Kandel** | **Database Security & Cryptography Engineer** | Engineered the layered `tbl` / `sec` / `rpt` relational schema (`02_Tables.sql`), AES-256 column encryption at rest (`01_Database_Encryption.sql`), and salted `SHA2_512` credential verification (`sec.usp_Authenticate`) |
| **Sara Hisham Sawi Mahmoud** | **Access Control & Identity Management Engineer** | Authored the five-role SQL RBAC model (`06_Roles_Permissions.sql`), explicit `GRANT` / `REVOKE` / `DENY` privilege matrix, `SCHEMA::tbl` table lockdown, and Admin user-management procedures |
| **Mahmoud Mostafa Elsayed** | **Information Flow & Inference Control Engineer** | Implemented `k >= 3` cohort anonymity suppression on grade and attendance aggregates, restricted reporting views (`05_Views.sql`), and *No Write Down* / information flow controls |
| **Abdelrahman Eslam Ahmed Wageeh** | **Backend Procedures & Quality Assurance Engineer** | Built the Part B role-upgrade workflow (`tbl.RoleRequests`), course-staff operational stored procedures (`04_Stored_Procedures.sql`), and the SQL verification test suite (`08_Tests.sql`) |
| **Eng. Shahd** | **Teaching Assistant · Project Mentor** | Teaching Assistant and Project Mentor guiding academic milestones and supporting evaluation across all five student engineering tracks ([LinkedIn](https://www.linkedin.com/in/shahdashraf2/)) |

---

## Repository Structure

```text
SRMS_Submission_2_Merged/
├── SRMS_Web/
│   ├── frontend/                # React 19 + TypeScript + Vite 6 SPA (src/, public/)
│   ├── backend/                 # FastAPI + pyodbc API (app/, tests/, requirements.txt)
│   ├── README.md                # Detailed setup, security, and testing runbook
│   └── DEMO_GUIDE.md            # Step-by-step evaluator walkthrough
├── SRMS_Database/
│   ├── 01_Database_Encryption.sql ... 10_Attendance_Daily_Migration.sql
│   ├── SRMS_Database_Full.sql   # Consolidated T-SQL deployment script
│   ├── SRMS.bak                 # SQL Server database backup
│   └── README.md                # Database schema & permissions reference
├── Documentation/
│   ├── Architecture/            # SRMS_WEB_ARCHITECTURE_PLAN.md
│   ├── Database/                # MERGE_NOTES.md
│   ├── User_Guide/              # SRMS_COMPLETE_FUNCTIONAL_WALKTHROUGH.md
│   └── Academic_Submission/     # DELIVERABLES.md, PROJECT_STORY.md, TEAM_DIVISION.md, Demo_Script.md
├── Legacy_Archive/              # Archived PySide6 and C#/.NET WinForms clients
├── .gitignore
└── README.md
```

---

## Quick Start (Local Development)

### Prerequisites
- Windows with **Microsoft SQL Server Express (`MSSQL$SQLEXPRESS`)** running in **Mixed Mode** (`SQL Server and Windows Authentication mode`) and the `SRMS` database loaded (`SRMS_Database/SRMS_Database_Full.sql` or `SRMS.bak`).
- **ODBC Driver 17 for SQL Server** (64-bit; `ODBC Driver 18 for SQL Server` is also supported via `SRMS_DRIVER`).
- **Python 3.12+** and **Node.js 20+** (`npm`).

### 1. Start the FastAPI Backend (Terminal 1)
> Always run with `--workers 1` because active sessions are stored in process memory.

```powershell
cd SRMS_Web\backend
# First-time setup:
# python -m venv .venv
# .\.venv\Scripts\python.exe -m pip install -r requirements.txt

.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --workers 1
```

Optional `.env` overrides can be copied from `SRMS_Web/backend/.env.example` (never commit `.env`). Set `SRMS_COOKIE_SECURE=true` for any HTTPS deployment.

### 2. Start the React + Vite Frontend (Terminal 2)

```powershell
cd SRMS_Web\frontend
# First-time setup:
# npm install

npm run dev
```

Open **`http://127.0.0.1:5173`** in your browser. Vite proxies `/api/*` requests to `http://127.0.0.1:8000` on the same origin.

---

## Demo Roles Overview

| Role | SQL Login | Clearance | Scope |
| :--- | :--- | :--- | :--- |
| **Admin** | `srms_admin` | `4` (`Top Secret`) | User directory, role updates, pending role requests, all courses/rosters/grades/attendance, public catalog, developers |
| **Instructor** | `srms_instructor` | `3` (`Secret`) | Assigned courses (`CS101`, `CS102`, `MA101`), gradebook (`IsPublished = 0` entry), attendance, `k >= 3` stats, public catalog, developers |
| **TA** | `srms_ta` | `3` (`Secret`) | Assigned `tbl.TA_COURSE` (`CS101` only), daily attendance, role upgrade request, public catalog, developers (**no grade access**) |
| **Student** | `srms_student` | `2` (`Confidential`) | Own profile (`Shahd Student`, ID `1001`), published grades only (`CS101`, `CS102`), own attendance, role upgrade request, public catalog, developers |
| **Guest** | `srms_guest` | `1` (`Unclassified`) | Public course catalog (`rpt.vw_CoursePublic`) and developers page only |

For local demonstration credentials and step-by-step evaluation scripts, see [SRMS_Web/DEMO_GUIDE.md](SRMS_Web/DEMO_GUIDE.md) and [SRMS_Database/README.md](SRMS_Database/README.md).

---

## Verification & Testing

### Backend Unit & Security Tests (Offline — Zero DB Writes)
```powershell
cd SRMS_Web\backend
.\.venv\Scripts\python.exe -m pytest tests\test_security_units.py -v
```

### Live Read-Only RBAC Tests (Zero DB Writes, Backend Running on `:8000`)
```powershell
cd SRMS_Web\backend
$env:SRMS_LIVE_TEST_URL = "http://127.0.0.1:8000"
.\.venv\Scripts\python.exe -m pytest tests\test_api_rbac.py -v
Remove-Item Env:SRMS_LIVE_TEST_URL
```

### Frontend TypeScript & Production Build
```powershell
cd SRMS_Web\frontend
npm run typecheck
npm run build
```

### Database Verification Suite
Run [SRMS_Database/08_Tests.sql](SRMS_Database/08_Tests.sql) in SSMS or `sqlcmd` to verify encryption at rest, RBAC denials, Bell–LaPadula rules, `k >= 3` inference suppression, and Part B role workflows directly inside SQL Server.

---

## Additional Documentation

- [Web Setup & Security Runbook](SRMS_Web/README.md)
- [University Demonstration Guide](SRMS_Web/DEMO_GUIDE.md)
- [Complete Functional Walkthrough](Documentation/User_Guide/SRMS_COMPLETE_FUNCTIONAL_WALKTHROUGH.md)
- [Web Architecture & Implementation Plan](Documentation/Architecture/SRMS_WEB_ARCHITECTURE_PLAN.md)
- [Database Documentation](SRMS_Database/README.md) & [Attendance Migration Notes](Documentation/Database/MERGE_NOTES.md)
- [Academic Submission Pack](Documentation/Academic_Submission/)
