# SRMS Web Application — Complete Functional Walkthrough

This document explains how the **Secure Student Records Management System (SRMS) Web Application** (`SRMS_Web/`) works from the user's perspective, grounded directly in the implemented React/TypeScript frontend (`SRMS_Web/frontend/src/`) and Python/FastAPI backend (`SRMS_Web/backend/app/`).

> **Verification Scope Note**
> - Every route, page layout, button label, form field, validation rule, API endpoint, and SQL Server stored procedure/view in this walkthrough was verified directly against the source code.
> - Live **read-only** behavior and negative authorization checks were verified across all five pre-provisioned SQL Server demo accounts via automated `pytest` suites (`tests/test_api_rbac.py`).
> - Live **database write mutations** were **not executed** against the seeded SQL Server database (verified via mocked unit tests in `tests/test_security_units.py` only, to preserve demo records).
> - Live **browser visual rendering** (desktop and narrow viewports) is **Not verified** via automated browser tooling because Chrome remote debugging (`DevToolsActivePort`) was unavailable in the test environment.

---

## 1. Project Overview

SRMS is a university database-security project migrated from desktop clients into a local web application built with **React + TypeScript + Vite** (frontend) and **Python + FastAPI + pyodbc** (backend), connected to an **unchanged** local Microsoft SQL Server Express database (`.\SQLEXPRESS`, database `SRMS`).

The core design principle of SRMS is that **SQL Server is the single source of truth for authentication and authorization**. Instead of connecting to SQL Server with one shared privileged service account, the FastAPI backend opens a short-lived `pyodbc` connection **under each logged-in user's own SQL Server login** (`srms_admin`, `srms_instructor`, `srms_ta`, `srms_student`, or `srms_guest`). Every stored procedure and view enforces role permissions, Multi-Level Security (MLS) clearance levels (1–4), and row-level/need-to-know scoping using SQL Server's native `USER_NAME()` identity and database role grants.

### Key Roles and Seeded Demo Accounts

| Role | SQL Login | MLS Clearance | Primary Purpose in SRMS Web |
| :--- | :--- | :--- | :--- |
| **Admin** | `srms_admin` | Level 4 — Top Secret | System overview, user directory, creating `tbl.USERS` records (with manual DBA caveat), direct role changes, reviewing pending role-upgrade requests, plus full read/academic access across courses, gradebook, attendance, and public catalog. |
| **Instructor** | `srms_instructor` | Level 3 — Secret | Teaching dashboard with k-anonymous statistics and 30-day attendance trend, assigned courses & rosters, gradebook entry (unpublished saves only), daily attendance management, and public catalog. |
| **TA** | `srms_ta` | Level 3 — Secret | Lab/TA dashboard scoped to assigned courses (`tbl.TA_COURSE`, e.g., `CS101` only), assigned course rosters, daily attendance management, role-upgrade requests (to `Instructor`), and public catalog. **Zero access to grades.** |
| **Student** | `srms_student` | Level 2 — Confidential | Student dashboard combining summary KPIs, attendance charts, **published-only** grades, and attendance history; read-only personal profile; role-upgrade requests (to `TA` or `Instructor`); and public catalog. |
| **Guest** | `srms_guest` | Level 1 — Unclassified | Public course catalog (`rpt.vw_CoursePublic`) only. Denied access to all internal student, academic, role-request, and admin endpoints. |

---

## 2. Application Architecture

### End-to-End Request Lifecycle

Every authenticated user interaction follows this six-hop lifecycle:

```text
React Browser UI  ──(1)──▶  Vite Proxy (/api/*)  ──(2)──▶  FastAPI Backend (127.0.0.1:8000)
       ▲                                                              │
       │ (6) Render JSON / Error                                      │ (3) Per-user SQL login
       │                                                              ▼
FastAPI Backend  ◀──(5)──  pyodbc (pooling=False)  ◀──(4)──  SQL Server Express (.\SQLEXPRESS / SRMS)
```

1. **React Frontend (`http://127.0.0.1:5173`):** Renders pages, manages client-side UI state, performs input validation for fast feedback, and calls relative `/api/*` paths through the shared `apiRequest()` wrapper (`frontend/src/api/client.ts`) with `credentials: "include"` and `cache: "no-store"`.
2. **Vite Development Proxy (`frontend/vite.config.ts`):** Forwards every `/api/*` request to `http://127.0.0.1:8000` with `changeOrigin: false`, keeping cookies strictly **same-origin** (`http://127.0.0.1:5173`) and preserving the browser's `Origin` header for backend validation.
3. **FastAPI Backend (`backend/app/main.py`):**
   - Resolves the caller's opaque `HttpOnly` cookie (`srms_session`) in the in-memory `session_store` (`backend/app/auth/session_store.py`).
   - For state-changing requests (`POST`, `PUT`, `PATCH`), verifies `Origin` (or `Referer` fallback) against `SRMS_ALLOWED_ORIGINS` and verifies `X-CSRF-Token` against the session's CSRF token (`backend/app/auth/csrf.py`).
   - Validates request bodies and query/path parameters with Pydantic schemas (`backend/app/schemas/*.py`).
4. **`pyodbc` Connector (`backend/app/db/connection.py` & `executor.py`):**
   - Sets `pyodbc.pooling = False` globally so connections (and SQL session-scoped symmetric encryption keys such as `SRMS_AES_Key`) are never shared or recycled between users or requests.
   - Brace-escapes `UID` and `PWD` values (`}` → `}}`) and rejects control characters (`\x00`, `\r`, `\n`).
   - Opens a short-lived `autocommit=True` connection using `ODBC Driver 17 for SQL Server` under the authenticated user's own SQL Server username and password.
   - Executes only parameterized `{call schema.proc(?, ...)}` stored procedures or one of two fixed allowlisted read-only views (`rpt.vw_CurrentUserSecurity`, `rpt.vw_CoursePublic`). Closes the connection immediately in a `finally` block.
5. **SQL Server Express (`.\SQLEXPRESS`, `SRMS`):** Authenticates the SQL login, executes the procedure/view under `USER_NAME()`, enforces `GRANT`/`DENY` permissions, MLS clearance checks, row-level scoping, and k-anonymity (`k >= 3`), and returns rows or raises a SQL error.
6. **Error Translation & Response (`backend/app/db/errors.py` & `main.py`):**
   - Translates `pyodbc.Error` codes into sanitized HTTP statuses (`401`, `403`, `409`, `400`, `503`) without leaking stack traces or connection strings.
   - Attaches `Cache-Control: no-store` and `Pragma: no-cache` headers to every `/api/*` response except `/api/health`.
   - Returns typed JSON to React, which updates tables, charts, banners, or toasts.

### Why the Browser Does Not Connect Directly to SQL Server

- Browsers cannot speak SQL Server's binary TDS/ODBC protocol directly.
- Exposing SQL Server directly to client code would require sending raw database topology and credentials into browser memory/network tools and would remove server-side session, CSRF, Origin, and input-sanitization controls.
- Routing through FastAPI keeps SQL Server reachable only from local Python (`.\SQLEXPRESS`) while still preserving each user's individual SQL Server identity.

### How Sessions Are Maintained

- Sessions live in a thread-safe Python dictionary (`InMemorySessionStore` in `backend/app/auth/session_store.py`) inside the single FastAPI worker process (`--workers 1`).
- Each `SessionRecord` stores `session_id` (256-bit `secrets.token_urlsafe(32)`), `username`, `password` (needed to open per-user SQL connections), cached `role` and `clearance`, `csrf_token` (256-bit), `created_at`, `last_seen_at`, and `expires_at`.
- Idle timeout defaults to **30 minutes** (`SRMS_SESSION_IDLE_MINUTES=30`); absolute lifetime defaults to **4 hours** (`SRMS_SESSION_ABSOLUTE_HOURS=4`).
- React holds only safe session metadata (`username`, `role`, `clearance`, `clearanceLabel`, `csrfToken`) in React context memory (`AuthContext.tsx`). Nothing is written to `localStorage` or `sessionStorage`.

---

## 3. Login and Authentication

### Login Page (`/login` — `LoginPage.tsx`)

1. **Purpose:** Authenticates a user against SQL Server using their assigned SQL demo account and displays live backend connectivity status.
2. **Allowed Roles:** Unauthenticated users. If an already-authenticated user navigates to `/login`, React immediately redirects them to their role's home route (`ROLE_HOME_PATHS[user.role]`).
3. **Information Displayed:**
   - **Left Hero Panel (Midnight Navy):** SRMS brand mark, headline (*"Knowledge grows where records are protected."*), SQL-backed security summary, and a live backend connectivity indicator pill (`Checking backend...`, `Backend Connected (GET /api/health)`, or `Backend Disconnected`) populated on mount by `fetchHealth()` (`GET /api/health`).
   - **Right Login Card:** Heading *"Welcome back"*, `Username` text input (`maxLength=50`), `Password` input (`maxLength=128`) with a `Show` / `Hide` toggle button, optional inline red error banner (`role="alert"`), and primary `Sign in` submit button.
4. **Visible Buttons & Behavior:**
   - **`Show` / `Hide`** (inside password field): Toggles the password input type between `password` and `text` (`aria-pressed`). Does not call any API.
   - **`Sign in`** (changes to `Signing in...` while disabled during submission): Submits the form.
5. **Validation Rules:**
   - Frontend: Trims `username`; rejects empty username or empty password with `"Enter both your username and password."`.
   - Backend (`LoginRequest` + `verify_login_origin`): Requires `Origin` header matching `SRMS_ALLOWED_ORIGINS` (else HTTP `403`); requires `username` 1–50 chars (non-blank) and `password` 1–128 chars (else HTTP `422`); rejects control characters (`\x00`, `\r`, `\n`).
6. **Success Flow:**
   - Backend runs two-step authentication (`authenticate_user`): opens a SQL Server connection with the user's SQL login credentials, then executes `{call sec.usp_Authenticate (?, ?)}`.
   - Creates a fresh session (rotating out any prior `srms_session` cookie ID), sets `Set-Cookie: srms_session=<opaque>; HttpOnly; SameSite=Lax; Path=/; Max-Age=14400`, and returns `{username, role, clearance, clearanceLabel, csrfToken}`.
   - Frontend clears `password` from React state, stores the returned metadata in `AuthContext`, and navigates to the role's home route (`/admin`, `/instructor`, `/ta`, `/student`, or `/public/courses`).
7. **Failure Flow:**
   - Frontend clears `password` from React state and shows the server's sanitized error message inline (e.g., `"Invalid username or password."` for `401`, `"Origin validation failed."` for `403`, or `"Unable to reach the server..."` on network failure).
8. **Backend Endpoints & SQL Objects:**
   - `GET /api/health` (no SQL call)
   - `POST /api/auth/login` → SQL Server login handshake + `sec.usp_Authenticate(@Username, @Password)`

### Session Bootstrap & Live Refresh (`GET /api/auth/me`)

On initial browser load or page reload, `AuthProvider` (`AuthContext.tsx`) calls `GET /api/auth/me`. While waiting, `ProtectedRoute` renders `"Checking your session..."`. On the backend, `get_me` queries **`rpt.vw_CurrentUserSecurity`** under the user's SQL login to fetch their live `Username`, `Role`, and `ClearanceLevel` from SQL Server, updates the cached values in `session_store`, and returns them to React. If SQL credentials became invalid or the user row is missing/inactive, the backend deletes the session, clears the `srms_session` cookie, and returns HTTP `401`.

### Forbidden / Access Denied Page (`/forbidden` — `ForbiddenPage.tsx`)

1. **Purpose:** Displays a clear restriction notice when an authenticated user manually types or navigates to a frontend route outside their role's `allowedRoles` list.
2. **Allowed Roles:** Any authenticated user redirected by `ProtectedRoute`.
3. **Information Displayed:** Heading *"Access Restricted"*, current role name (`Your current role (<Role>) does not have access to this route. All data authorization is enforced by SQL Server.`), and one link button.
4. **Visible Buttons & Behavior:**
   - **`Return to your dashboard`** (Link): Navigates to `ROLE_HOME_PATHS[user.role]` (or `/login` if unauthenticated). No API call.
5. **Backend / SQL:** None directly (UX guard page only; backend/SQL authorization operates independently on API calls).

---

## 4. Navigation and Application Layout

Once authenticated, all pages render inside **`AppShell.tsx`**, which provides a fixed left Midnight-Navy sidebar (collapsing to full width below `820px`) and a warm-cream main content area (`<Outlet />`).

### Sidebar Structure (`AppShell.tsx`)

- **Top Brand Header:** SRMS monogram (`S`), title `SRMS`, subtitle `Student Records`.
- **Primary Navigation Links** (rendered strictly by `user.role`, with active link highlighted):

| Role | Sidebar Navigation Items (Exact Labels & Routes) |
| :--- | :--- |
| **Admin** | `Overview` (`/admin`), `Users` (`/admin/users`), `Role Requests` (`/admin/requests`), `Courses & Rosters` (`/courses`), `Gradebook` (`/grades`), `Attendance` (`/attendance`), `Public Catalog` (`/public/courses`) |
| **Instructor** | `Overview` (`/instructor`), `Courses & Rosters` (`/courses`), `Gradebook` (`/grades`), `Attendance` (`/attendance`), `Public Catalog` (`/public/courses`) |
| **TA** | `Overview` (`/ta`), `Courses & Rosters` (`/courses`), `Attendance` (`/attendance`), `Role Upgrade` (`/role-upgrade`), `Public Catalog` (`/public/courses`) |
| **Student** | `Overview` (`/student`), `My Profile` (`/student/profile`), `Role Upgrade` (`/role-upgrade`), `Public Catalog` (`/public/courses`) |
| **Guest** | `Public Catalog` (`/public/courses`) |

- **Sidebar Footer:**
  - **User Badge:** Displays `{user.username}` and `{user.role} · {user.clearanceLabel} ({user.clearance})`.
  - **`Sign Out` button** (shows `Signing out...` while in flight): Calls `POST /api/auth/logout` with `X-CSRF-Token`, clears `AuthContext` in a `finally` block regardless of network result, and redirects to `/login`.

### Shared UI Patterns Across Pages

- **`HeroBanner.tsx`:** Page title, subtitle, and classification/role chip.
- **`LoadingState.tsx`:** Centered loading indicator while fetching data.
- **`ErrorBanner.tsx`:** Alert banner with error text and a **`Try again`** button that retries the failed fetch.
- **`Toast.tsx`:** Dismissible top-level notification (`success` or `error` tone) with a close **`×`** (`Dismiss notification`) button.
- **`SecretBanner.tsx`:** Displayed above SECRET tables (**Student Published Grades**, **Gradebook**, **Attendance**). Includes an **`Export`** button that opens a modal titled **"Export blocked"** (*"This information is classified SECRET and has no export, download, or print workflow in SRMS."*) with an **`OK`** button to dismiss. Associated tables also attach `.table-wrap--secret` (`user-select: none`) and `onCopy`/`onCut` `preventDefault()` as UI deterrents.

### Important Note on Combined Pages vs. Standalone Backend Endpoints

The actual frontend **combines** several conceptual views into cohesive pages rather than splitting them into separate routes:
- **Student Overview, Student Grades, and Student Attendance** are combined on **`StudentOverviewPage.tsx`** (`/student`). There are no separate `/student/grades` or `/student/attendance` frontend routes, although standalone backend endpoints `GET /api/student/grades` and `GET /api/student/attendance` (and unused client wrappers in `src/api/student.ts`) exist and are fully functional.
- **Courses and Student Rosters** are combined on **`CoursesPage.tsx`** (`/courses`), where selecting a course card updates the roster table immediately below it.
- **Student and TA Role Requests** share **`RoleUpgradePage.tsx`** (`/role-upgrade`), dynamically showing eligible target roles based on the logged-in user's role.

---

## 5. Student Walkthrough

A logged-in **Student** (`srms_student`, Level 2 — Confidential) lands on `/student` and has access to four navigation items: **Overview**, **My Profile**, **Role Upgrade**, and **Public Catalog**.

### Page 5.1: Student Overview — Combining Overview, Published Grades & Attendance (`/student` — `StudentOverviewPage.tsx`)

1. **Purpose:** Central read-only academic hub showing the student's KPI metrics, attendance visualizations, **published-only grades**, attendance history, and quick navigation actions.
2. **Allowed Roles:** `Student` only (frontend guard + SQL Server enforces Student-only via `sec.usp_GetOwnAttendance` first in the batch).
3. **Information Displayed:**
   - **Hero Banner:** `"Welcome back, <FirstName>"`, Student ID & Department, Clearance chip (`Confidential (2)`).
   - **4 Stat Cards:** `Courses` (distinct courses with grades or attendance), `Attendance` (`%` + `X of Y sessions`), `Published Grades` (count), `Published Average` (1-decimal mean of published grades, or `—`).
   - **Charts:** `Attendance by Course (%)` horizontal bar chart (`BarChartCard`) and `Attendance Sessions` Present vs. Absent donut chart (`DonutChartCard`).
   - **My Published Grades Table:** Preceded by `SecretBanner` (with `Export` button); columns `Course`, `Published Grade`, `Date Entered`. Unreleased grades are omitted by SQL Server and filtered again as defense-in-depth in `_map_grades()`.
   - **My Attendance Records Table:** Columns `Course`, `Date Recorded`, `Status` (`Present` / `Absent` pill).
   - **Quick Actions Card:** Navigation links to `/role-upgrade`, `/student/profile`, and `/public/courses`.
4. **Visible Buttons & Click Actions:**
   - **`Export`** (in `SecretBanner`): Opens the **"Export blocked"** modal; clicking **`OK`** closes it. No API call.
   - **`Request Role Upgrade`** (Link): Navigates to `/role-upgrade`.
   - **`View My Profile`** (Link): Navigates to `/student/profile`.
   - **`Browse Public Catalog`** (Link): Navigates to `/public/courses`.
   - **`Try again`** (shown only inside `ErrorBanner` on load failure): Re-executes `GET /api/student/overview`.
5. **Data Modified:** None (strictly read-only).
6. **Validation Rules:** None (no user inputs; server never accepts a `studentId` parameter—identity comes exclusively from `USER_NAME()`).
7. **Success / Failure:** On success, populates all cards, charts, and tables. On failure (e.g., `404` if no student record exists, `403` for non-students, or network error), displays `ErrorBanner` with `Try again`.
8. **Backend Endpoint & SQL Procedures:**
   - `GET /api/student/overview` → single batched connection executing:
     1. `sec.usp_GetOwnAttendance`
     2. `sec.usp_GetStudentProfile`
     3. `sec.usp_GetStudentGrades`
   - *(Note: Standalone endpoints `GET /api/student/grades?courseId=...` → `sec.usp_GetStudentGrades` and `GET /api/student/attendance?courseId=...` → `sec.usp_GetOwnAttendance` also exist in `backend/app/routes/student.py`, though the React UI loads everything in one batched call via `/api/student/overview`.)*

### Page 5.2: Student Profile (`/student/profile` — `StudentProfilePage.tsx`)

1. **Purpose:** Displays the student's decrypted, read-only confidential personal record.
2. **Allowed Roles:** `Student` only (`ProtectedRoute` restricts route to `Student`; `sec.usp_GetStudentProfile` scopes strictly to `USER_NAME()`).
3. **Information Displayed:**
   - **Hero Banner:** `"My Profile"`, read-only notice, clearance chip.
   - **Identity Card:** Avatar initials, Full Name, Student ID & Department, note to contact an administrator for corrections.
   - **Personal Record Details List:** `Student ID`, `Full Name`, `Email`, `Phone`, `Date of Birth` (formatted localized date), `Department`, `Classification` (`Confidential (Level 2)`).
4. **Visible Buttons & Click Actions:**
   - None in normal state (read-only page).
   - **`Try again`** (only if loading fails): Retries `GET /api/student/profile`.
5. **Data Modified:** None.
6. **Validation Rules:** None (zero client parameters accepted; cannot pass another student's ID).
7. **Success / Failure:** Displays decrypted profile on `200`; displays `ErrorBanner` on `403`/`404`/network error.
8. **Backend Endpoint & SQL Procedure:**
   - `GET /api/student/profile` → `sec.usp_GetStudentProfile` (no arguments; opens `SRMS_AES_Key` internally in SQL Server to decrypt `Email` and `Phone`).

### Page 5.3: Role Upgrade Requests (`/role-upgrade` — `RoleUpgradePage.tsx`)

1. **Purpose:** Allows a **Student** (or **TA**) to request a promotion to a higher non-Admin role and inspect their own request history.
2. **Allowed Roles:** `Student` and `TA` (`ProtectedRoute` + SQL Server grants; `GuestRole` is denied by SQL Server).
3. **Information Displayed:**
   - **Hero Banner:** `"Request a Role Upgrade"`, current role chip.
   - **Your Request Card (Form):**
     - Informational banner if the user already has a `Pending` request (`"SQL Server allows only one pending request per account at a time."`).
     - `Requested Role` dropdown: `TA` and `Instructor` for Students; `Instructor` only for TAs. (`Admin` and `Guest` are never selectable.)
     - `Reason (required)` textarea (`maxLength=500`).
     - `Comments (optional)` textarea (`maxLength=500`).
     - **`Submit Request`** button (`Submitting...` while in flight).
   - **What Happens Next Card:** 3-step explanation clarifying that submission inserts a `Pending` row into `tbl.RoleRequests` and never changes the user's current role without Admin approval.
   - **Your Request History Table:** Columns `Requested Role`, `From Role`, `Reason` (plus optional `Comments` subtext), `Submitted`, `Status` (`Pending` / `Approved` / `Denied` pill).
4. **Visible Buttons & Click Actions:**
   - **`Submit Request`**: Validates `reason`, sends `POST /api/role-requests` with `X-CSRF-Token`.
   - **`×`** (on Toast): Dismisses success/error toast.
   - **`Try again`** (if history fails to load): Retries `GET /api/role-requests/me`.
5. **Data Modified:** Inserts a new `Pending` record in `tbl.RoleRequests`. Does **not** alter `tbl.USERS.Role`.
6. **Validation Rules:**
   - Frontend: Trims `reason` (must be non-empty); verifies `csrfToken` is present.
   - Backend (`SubmitRoleRequestPayload`): `requestedRole` must be `"TA"` or `"Instructor"` (`422` for `"Admin"`/`"Guest"`/other); `reason` 1–500 non-whitespace chars; `comments` optional up to 500 chars.
   - SQL Server (`sec.usp_SubmitRoleRequest`): Enforces higher-role-only ranking (e.g., TA cannot request TA), blocks `Admin`, and rejects duplicate pending requests (error `50093` → HTTP `409 Conflict`).
7. **Success / Failure:**
   - Success (`201`): Clears `reason` and `comments`, shows green Toast (`"Request submitted as Pending..."`), and immediately reloads request history via `GET /api/role-requests/me`.
   - Failure (`400`/`403`/`409`/`422`): Displays exact sanitized API detail in both inline error banner (`role="alert"`) and error Toast.
8. **Backend Endpoints & SQL Procedures:**
   - `GET /api/role-requests/me` → `sec.usp_GetMyRoleRequests`
   - `POST /api/role-requests` → `sec.usp_SubmitRoleRequest(@RequestedRole, @Reason, @Comments)`

### Page 5.4: Public Course Catalog (`/public/courses` — `PublicCatalogPage.tsx`)

Accessible to Students and all other roles; documented in full in **Section 9 (Guest Walkthrough)**.

---

## 6. Instructor Walkthrough

A logged-in **Instructor** (`srms_instructor`, Level 3 — Secret) lands on `/instructor` and has five navigation items: **Overview**, **Courses & Rosters**, **Gradebook**, **Attendance**, and **Public Catalog**. All academic data is scoped by SQL Server to courses assigned to that Instructor.

### Page 6.1: Instructor Overview (`/instructor` — `InstructorOverviewPage.tsx`)

1. **Purpose:** High-level teaching dashboard summarizing assigned courses, roster headcount, k-anonymous grade & attendance statistics, 30-day attendance trend, and recent academic activity.
2. **Allowed Roles:** `Instructor` (frontend guard; backend runs `sec.usp_GetGradeStats` first in the batch so TA, Student, and Guest are immediately denied `403` by SQL Server).
3. **Information Displayed:**
   - **Hero Banner:** `"Your Teaching Day"`, subtitle showing whether today's attendance has been recorded, Clearance chip (`Secret (3)`).
   - **4 Stat Cards:** `Assigned Courses` (count + codes), `Students` (distinct students across assigned rosters), `Class Average` (weighted mean strictly over `k >= 3` eligible courses), `Attendance` (`%` + sessions in 30d).
   - **Charts:** `Grade Distribution (k >= 3 Courses)` score-band bar chart (`0–59`, `60–69`, `70–79`, `80–89`, `90–100`) and `Attendance Trend (Last 30 Days)` SVG line chart (`TrendChartCard`).
   - **Grade Statistics (k ≥ 3) Table:** Columns `Course`, `Students`, `Average`, `Min / Max`. Courses with fewer than 3 distinct students (such as `MA101` in demo data) are suppressed by SQL Server and never back-calculated in React.
   - **Attendance Statistics (k ≥ 3) Table:** Columns `Course`, `Students`, `Present`, `Absent`, `Records`.
   - **Recent Academic Activity List:** Up to 5 most recent grade-entry timestamps from eligible courses (falling back to recent attendance sessions if none exist).
   - **Quick Actions Card:** Shortcut links to Attendance, Gradebook, and Courses & Rosters.
4. **Visible Buttons & Click Actions:**
   - **`Manage Attendance`** (Link): Navigates to `/attendance`.
   - **`Open Gradebook`** (Link): Navigates to `/grades`.
   - **`View Courses & Rosters`** (Link): Navigates to `/courses`.
   - **`Try again`** (on error): Retries `GET /api/instructor/overview?windowDays=30`.
5. **Data Modified:** None (read-only).
6. **Validation Rules:** Query param `windowDays` clamped to `1..30` (default `30`).
7. **Success / Failure:** Populates dashboard on `200`; shows `ErrorBanner` on failure.
8. **Backend Endpoint & SQL Procedures:**
   - `GET /api/instructor/overview?windowDays=30` → two batched connections calling:
     - Batch 1: `sec.usp_GetGradeStats`, `sec.usp_GetAssignedCourses`, `sec.usp_GetAttendanceSummary`
     - Batch 2: `sec.usp_GetStudentsInCourse(cid)` per course + `sec.usp_GetCourseGrades(cid)` for `k >= 3` eligible courses only + `sec.usp_GetAttendanceRoster(cid, day)` across the 30-day window.
   - *(Note: Standalone endpoints `GET /api/courses/stats/grades` → `sec.usp_GetGradeStats` and `GET /api/courses/stats/attendance` → `sec.usp_GetAttendanceSummary` also exist.)*

### Page 6.2: Courses & Student Rosters (`/courses` — `CoursesPage.tsx`)

1. **Purpose:** Lists courses assigned to the user and displays the student roster for the currently selected course.
2. **Allowed Roles:** `Admin`, `Instructor`, and `TA` (`ProtectedRoute` + SQL Server `sec.usp_GetAssignedCourses` & `sec.usp_GetStudentsInCourse`).
3. **Information Displayed:**
   - **Hero Banner:** `"Courses & Student Rosters"`.
   - **Course Selector Grid:** Clickable cards showing course `code`, `title`, and `description`. The first course is auto-selected on load.
   - **Student Roster Section (for selected course):** Heading `"Student Roster — <CourseName>"`, action links, and `DataTable` with columns `Student ID`, `Full Name`, `Email`, `Department`.
4. **Visible Buttons & Click Actions:**
   - **Course Card button** (one per assigned course): Sets `selectedCourseId`, triggering `GET /api/courses/{course_id}/students` to load that course's roster.
   - **`Manage Attendance`** (Link): Navigates to `/attendance?courseId=<id>` with the selected course pre-selected.
   - **`Open Gradebook`** (Link, rendered only for `Instructor` and `Admin`, hidden for `TA`): Navigates to `/grades?courseId=<id>` with the selected course pre-selected.
   - **`Try again`** (in `ErrorBanner` on course or roster load failure): Retries the corresponding fetch.
5. **Data Modified:** None (read-only).
6. **Validation Rules:** `course_id >= 1` path validation; SQL Server rejects unauthorized `course_id` values with `403`.
7. **Success / Failure:** Renders roster rows or empty-state text on `200`; displays `ErrorBanner` on `403`/error.
8. **Backend Endpoints & SQL Procedures:**
   - `GET /api/courses` → `sec.usp_GetAssignedCourses`
   - `GET /api/courses/{course_id}/students` → `sec.usp_GetStudentsInCourse(@CourseID)`

### Page 6.3: Course Gradebook (`/grades` — `GradebookPage.tsx`)

1. **Purpose:** Enables Instructors (and Admins) to view a course's grade sheet and enter or update numeric student grades (`0–100`). Grades are always saved as **unpublished** (`IsPublished = 0`).
2. **Allowed Roles:** `Instructor` and `Admin` (`ProtectedRoute` blocks `TA`/`Student`/`Guest`; SQL Server denies `TA` with `403` on both `sec.usp_GetCourseGrades` and `sec.usp_AddGrade`).
3. **Information Displayed:**
   - **Hero Banner:** `"Course Gradebook"`, SECRET chip.
   - **Unpublished Grade Policy Notice (`role="note"`):** Explains that saved grades have `IsPublished = 0`, overwriting an existing published grade withdraws it from student view, no Publish/Unpublish button exists, and multi-student saves are not atomic across the batch.
   - **Controls Card:** `Course` dropdown (honors `?courseId=` query param) and `Filter Students` search box (filters client-side by Student ID or Full Name).
   - **Grade Sheet Card:** Preceded by `SecretBanner` (`Export` button); table with `Student ID`, `Full Name`, numeric `Grade (0–100)` input (`min=0`, `max=100`, `step="0.01"`), and `Last Entered` timestamp.
   - **Confirmation Modal (`Confirm Unpublished Grade Save`):** Opens before any API write, showing change count, a red warning if `overwriteCount > 0` (explaining withdrawal from student view), and non-atomic batch notice.
4. **Visible Buttons & Click Actions:**
   - **`Export`** (in `SecretBanner`): Opens `"Export blocked"` modal (`OK` closes it).
   - **`Save Grade Changes`** (disabled while saving or when roster is empty): Runs `prepareSave()`, validates all modified non-empty inputs, and opens the **Confirm Unpublished Grade Save** modal (does **not** call the API yet).
   - **`Cancel`** (inside modal): Closes modal without saving.
   - **`Confirm & Save`** (inside modal; changes to `Saving...`): Calls `PUT /api/courses/{course_id}/grades` with `X-CSRF-Token`.
   - **`×`** (on Toast) and **`Try again`** (on `ErrorBanner`).
5. **Data Modified:** Calls `sec.usp_AddGrade(@StudentID, @CourseID, @GradeValue)` sequentially for each modified student, inserting or updating the grade with `IsPublished = 0`. *(Note: Clearing an input to blank `""` is skipped by `prepareSave()` and does not delete a grade.)*
6. **Validation Rules:**
   - Frontend: Accepts `.` or `,` decimal separator; rejects non-finite numbers or values `< 0` or `> 100` with per-student error message; rejects click if zero entries changed (`"No grade changes to save."`); rounds to 2 decimals.
   - Backend (`GradeSavePayload`): Requires at least 1 entry, `studentId >= 1`, finite `gradeValue` in `0..100`, and no duplicate `studentId` values (`422` otherwise).
7. **Success / Failure:**
   - Success (`200`): Closes modal, shows green Toast (`"<N> grade(s) saved as unpublished..."`), and reloads the grade sheet (`GET /api/courses/{course_id}/grades`).
   - Failure (`400`/`403`/`422`/network): Closes modal, shows error both inline and in error Toast. Because multi-student saves execute sequentially, a mid-batch SQL failure leaves earlier entries in the loop already committed (`autocommit=True`).
8. **Backend Endpoints & SQL Procedures:**
   - `GET /api/courses` → `sec.usp_GetAssignedCourses`
   - `GET /api/courses/{course_id}/grades` → `sec.usp_GetCourseGrades(@CourseID)`
   - `PUT /api/courses/{course_id}/grades` → `sec.usp_AddGrade(@StudentID, @CourseID, @GradeValue)` (looped per student)

### Page 6.4: Attendance Management (`/attendance` — `AttendancePage.tsx`)

1. **Purpose:** Allows authorized staff (`Instructor`, `TA`, `Admin`) to inspect and atomically save daily student attendance (`Present` or `Absent`) for today or any past date.
2. **Allowed Roles:** `Instructor`, `TA`, and `Admin` (scoped by SQL Server to assigned courses).
3. **Information Displayed:**
   - **Hero Banner:** `"Attendance Management"`, SECRET chip.
   - **Controls Card:** `Course` dropdown (honors `?courseId=`) and `Attendance Date (today or past)` native date input (`max={todayIso}`).
   - **3 Live Summary Stat Cards:** `Present` (count), `Absent` (count), `Not Recorded` (unmarked count), updating dynamically as dropdowns change.
   - **Attendance Roster Card:** Preceded by `SecretBanner` (`Export` button); table with `Student ID`, `Full Name`, `Status` dropdown (`— Not recorded`, `Present`, `Absent`), and `State` badge (`Present`, `Absent`, or `Unmarked`).
   - **Confirmation Modal (`Confirm Attendance Save`):** Summarizes selected course, date, Present count, Absent count, and Unmarked (skipped) count before saving.
4. **Visible Buttons & Click Actions:**
   - **`Export`** (in `SecretBanner`): Opens `"Export blocked"` modal (`OK` closes it).
   - **`Save Attendance for Date`** (disabled while saving or when roster is empty): Validates date and checks at least one student is marked Present/Absent, then opens **Confirm Attendance Save** modal.
   - **`Cancel`** (inside modal): Closes modal without saving.
   - **`Confirm & Save`** (inside modal; changes to `Saving...`): Sends `PUT /api/courses/{course_id}/attendance` with `X-CSRF-Token`.
   - **`×`** (on Toast) and **`Try again`** (on `ErrorBanner`).
5. **Data Modified:** Sends only students marked `Present` or `Absent` (skipping `Unmarked` rows) as JSON `[{"id": <studentId>, "p": <bool>}, ...]` to `sec.usp_SaveAttendanceRoster`, which executes atomically inside SQL Server.
6. **Validation Rules:**
   - Frontend: Date picker sets `max={todayIso}`; manual entry of a future date displays `"Future attendance dates are not allowed."` and blocks loading/saving; requires at least one student marked `Present` or `Absent`.
   - Backend (`get_course_attendance` & `AttendanceSavePayload`): Rejects future dates (`400` on GET, `422` on PUT); requires non-empty `rows`, `studentId >= 1`, no duplicate `studentId`s.
7. **Success / Failure:**
   - Success (`200`): Closes modal, shows green Toast (`"Attendance saved atomically for <N> student(s) on <date>."`), and reloads the roster for that course/date.
   - Failure (`400`/`403`/`422`/network): Closes modal, displays error inline and in error Toast.
8. **Backend Endpoints & SQL Procedures:**
   - `GET /api/courses` → `sec.usp_GetAssignedCourses`
   - `GET /api/courses/{course_id}/attendance?date=YYYY-MM-DD` → `sec.usp_GetAttendanceRoster(@CourseID, @Date)`
   - `PUT /api/courses/{course_id}/attendance` → `sec.usp_SaveAttendanceRoster(@CourseID, @Date, @Rows)`

---

## 7. TA Walkthrough

A logged-in **TA** (`srms_ta`, Level 3 — Secret) lands on `/ta` and has five navigation items: **Overview**, **Courses & Rosters**, **Attendance**, **Role Upgrade**, and **Public Catalog**. Notice that **Gradebook** is absent from the TA sidebar, blocked by `ProtectedRoute`, and strictly denied (`403`) by SQL Server on all grade endpoints.

### Page 7.1: TA Overview (`/ta` — `TAOverviewPage.tsx`)

1. **Purpose:** TA workspace showing only courses assigned in `tbl.TA_COURSE` (e.g., `CS101` for `srms_ta`), attendance trends, attendance breakdown, and a roster preview—without ever calling any grade stored procedure.
2. **Allowed Roles:** `TA` (`ProtectedRoute`; backend calls `sec.usp_GetAssignedCourses`, `sec.usp_GetAttendanceSummary`, `sec.usp_GetStudentsInCourse`, and `sec.usp_GetAttendanceRoster`).
3. **Information Displayed:**
   - **Hero Banner:** `"Ready for the Lab"`, explicitly notes *"Grades are not part of the Teaching Assistant role."*, Clearance chip (`Secret (3)`).
   - **4 Stat Cards:** `Assigned Courses` (`CS101`), `Students`, `Attendance Rate` (`%`), `Absences`.
   - **Charts:** `Attendance Trend (Last 30 Days)` (`TrendChartCard`) and `Attendance Status Breakdown` Present vs. Absent (`DonutChartCard`).
   - **Assigned Roster Preview Table:** Up to 8 students (`Student ID`, `Full Name`, `Department`) sorted alphabetically.
   - **Recent Activity & Actions Card:** Up to 5 recent attendance sessions and 3 quick-action links.
4. **Visible Buttons & Click Actions:**
   - **`Record Attendance`** (Link): Navigates to `/attendance`.
   - **`View Assigned Courses`** (Link): Navigates to `/courses`.
   - **`Request Instructor Upgrade`** (Link): Navigates to `/role-upgrade` (where only `Instructor` appears in the dropdown).
   - **`Try again`** (on error): Retries `GET /api/ta/overview?windowDays=30`.
5. **Data Modified:** None (read-only).
6. **Validation Rules:** `windowDays` between `1` and `30` (default `30`).
7. **Success / Failure:** Renders TA workspace on `200`; shows `ErrorBanner` on error.
8. **Backend Endpoint & SQL Procedures:**
   - `GET /api/ta/overview?windowDays=30` → batched calls to `sec.usp_GetAssignedCourses`, `sec.usp_GetAttendanceSummary`, `sec.usp_GetStudentsInCourse`, and `sec.usp_GetAttendanceRoster`. **Never invokes `sec.usp_GetCourseGrades`, `sec.usp_AddGrade`, or `sec.usp_GetGradeStats`.**

### TA Access on Shared Pages & Enforced Restrictions

- **Courses & Rosters (`/courses`):** Shows only assigned courses (`CS101` for `srms_ta`); the `Open Gradebook` button is hidden. Attempting `GET /api/courses/2/students` (`CS102`) returns HTTP `403` from SQL Server.
- **Attendance (`/attendance`):** Full attendance viewing and atomic saving for assigned courses (`CS101`); unauthorized courses return HTTP `403`.
- **Role Upgrade (`/role-upgrade`):** Can submit a request to upgrade from `TA` → `Instructor` only.
- **Public Catalog (`/public/courses`):** Full read access to `rpt.vw_CoursePublic`.
- **Blocked Grade Access:** Navigating to `/grades` redirects to `/forbidden`. Direct API calls to `GET /api/courses/1/grades`, `PUT /api/courses/1/grades`, `GET /api/courses/stats/grades`, or `GET /api/instructor/overview` all return HTTP **`403`** enforced by SQL Server.

---

## 8. Admin Walkthrough

A logged-in **Admin** (`srms_admin`, Level 4 — Top Secret) lands on `/admin` and has seven navigation items: **Overview**, **Users**, **Role Requests**, **Courses & Rosters**, **Gradebook**, **Attendance**, and **Public Catalog**.

### Page 8.1: Admin Overview (`/admin` — `AdminOverviewPage.tsx`)

1. **Purpose:** System-wide administrative dashboard displaying user counts, enrollment totals, public course count, pending role-request queue status, and recent database activity.
2. **Allowed Roles:** `Admin` only (`ProtectedRoute`; backend calls `sec.usp_ListUsers` first in the batch so all non-Admin roles immediately receive `403` from SQL Server).
3. **Information Displayed:**
   - **Hero Banner:** `"Administrator Overview"`, subtitle stating pending role-request count, Clearance chip (`Top Secret (4)`).
   - **4 Stat Cards:** `Application Users` (total + roles represented), `Students Enrolled` (distinct students across courses), `Public Courses` (count from `rpt.vw_CoursePublic`), `Pending Requests` (count + oldest pending date).
   - **Charts:** `Users by Role` donut chart (`DonutChartCard`), `Enrollment by Course` bar chart (`BarChartCard`), and `Pending Role Requests This Week` Mon–Sun bar chart (`BarChartCard`).
   - **Recent Activity & Quick Actions Card:** Up to 5 most recent events merged from pending role-request submission dates and account creation dates, plus 3 shortcut links.
4. **Visible Buttons & Click Actions:**
   - **`Review Pending Role Requests`** (Link): Navigates to `/admin/requests`.
   - **`Manage Users & Roles`** (Link): Navigates to `/admin/users`.
   - **`View All Courses & Rosters`** (Link): Navigates to `/courses`.
   - **`Try again`** (on error): Retries `GET /api/admin/overview`.
5. **Data Modified:** None (read-only). Never returns password hashes or salts.
6. **Backend Endpoint & SQL Objects:**
   - `GET /api/admin/overview` → calls `sec.usp_ListUsers`, `sec.usp_ListPendingRoleRequests`, `sec.usp_GetAssignedCourses`, `rpt.vw_CoursePublic`, and `sec.usp_GetStudentsInCourse(cid)` per course.

### Page 8.2: User Management (`/admin/users` — `AdminUsersPage.tsx`)

1. **Purpose:** Searchable/filterable directory of application accounts (`tbl.USERS`), plus modal workflows for **Add Application User** (`sec.usp_CreateUser`) and **Direct Role Change** (`sec.usp_UpdateUserRole`).
2. **Allowed Roles:** `Admin` only.
3. **Information Displayed:**
   - **Hero Banner:** `"User Management"`, noting passwords and hashes are never returned.
   - **Conditional Banners:** Post-creation `DbaProvisioningNotice` (`Manual DBA Provisioning Required — <username>`) and optional `SQL Role Synchronization Warning` (shown if a `Guest` account was promoted).
   - **Controls Card:** `Search by username...` input, `Filter by role` dropdown (`All roles`, `Admin`, `Instructor`, `TA`, `Student`, `Guest`), and **`Add User`** button.
   - **Application Accounts Table:** Columns `Username` (with `(You)` tag on own account), `Role`, `Clearance`, `Status` (`Active` / `Inactive`), `Created`, and `Actions` (`Change Role` button, or disabled `Own Account` button for self).
4. **Visible Buttons & Click Actions:**
   - **`Add User`**: Opens the **Add Application User** modal containing:
     - Mandatory **`DbaProvisioningNotice`** warning BEFORE submission.
     - `Username` input (`maxLength=50`), `Password` input (`maxLength=128`) with **`Show`** / **`Hide`** toggle, `Role` dropdown (`Student`, `TA`, `Instructor`, `Guest`, `Admin` — selecting a role auto-sets the recommended default clearance), `Clearance Level (1–4)` dropdown (`1 — Unclassified` through `4 — Top Secret`).
     - **`Cancel`**: Closes modal.
     - **`Create User Record`** (`Creating...`): Submits `POST /api/admin/users` with `X-CSRF-Token`.
   - **`Change Role`** (per non-self user row; own row shows disabled **`Own Account`**): Opens the **Confirm Direct Role Change** modal containing:
     - Explanation of `tbl.USERS.Role`, `ClearanceLevel`, and SQL database role updates.
     - Extra red warning if target user's current role is `Guest` (stale `GuestRole` membership limitation).
     - `New Role` dropdown restricted strictly to `Student`, `TA`, and `Instructor` (`Admin` and `Guest` are excluded).
     - **`Cancel`**: Closes modal.
     - **`Confirm Change to <Role>`** (`Updating...`): Submits `PATCH /api/admin/users/{username}/role` with `X-CSRF-Token`.
   - **`×`** (on Toast) and **`Try again`** (on `ErrorBanner`).
5. **Data Modified:**
   - Add User: Inserts one row with salted `SHA2_512` hash into `tbl.USERS` via `sec.usp_CreateUser`. **Does NOT create a SQL Server Login, Database User, or SQL role membership.**
   - Direct Role Change: Updates `tbl.USERS.Role`, `ClearanceLevel`, and SQL role membership (where matching DB user exists) via `sec.usp_UpdateUserRole`.
6. **Validation Rules:**
   - Search/filter: `search` up to 50 chars, `role` up to 20 chars; filtered server-side in `GET /api/admin/users`.
   - Add User (`CreateUserRequest`): Non-blank `username` (1–50 chars, no control chars), non-blank `password` (1–128 chars, no control chars), `role` in the 5 valid roles, `clearanceLevel` integer `1..4`. Duplicate username returns SQL `50083` → HTTP `409 Conflict`.
   - Direct Role Change (`UpdateUserRoleRequest` + route guard): `newRole` must be `"Student"`, `"TA"`, or `"Instructor"` (`422` for `"Admin"`/`"Guest"`). Backend executes read-only `sec.usp_ListUsers` **first** (so non-Admins always receive `403` from SQL Server even when targeting themselves), then rejects self-change with HTTP `400` (`"You cannot change your own role."`).
7. **Success / Failure:**
   - Add User success (`201`): Clears password from React state, closes modal, persists post-creation `DbaProvisioningNotice` banner on page, displays success Toast, reloads user table.
   - Role Change success (`200`): Closes modal, displays `roleWarning` banner if target was `Guest`, shows success Toast, reloads user table, and calls `refreshSession()` (`GET /api/auth/me`).
   - Failures display sanitized API errors inside the active modal (`role="alert"`).
8. **Backend Endpoints & SQL Procedures:**
   - `GET /api/admin/users?search=&role=` → `sec.usp_ListUsers`
   - `POST /api/admin/users` → `sec.usp_CreateUser(@Username, @Password, @Role, @ClearanceLevel)`
   - `PATCH /api/admin/users/{username}/role` → `sec.usp_ListUsers` (pre-check) + `sec.usp_UpdateUserRole(@Username, @NewRole)`

### Page 8.3: Pending Role Requests (`/admin/requests` — `AdminRoleRequestsPage.tsx`)

1. **Purpose:** Displays all currently pending role-upgrade submissions and lets an Admin inspect details and **Approve** or **Deny** requests.
2. **Allowed Roles:** `Admin` only.
3. **Information Displayed:**
   - **Hero Banner:** `"Pending Role Requests"`.
   - **3 Stat Cards:** `Pending Queue` (total), `Student → TA` (count), `TA → Instructor` (count). *(Note: A `Student → Instructor` request appears in `Pending Queue` and the table, though it does not increment the two pair-specific cards.)*
   - **Pending Queue Table:** Columns `ID` (`#<id>`), `Username`, `Transition` (`Current → Requested`), `Reason` (+ optional applicant `Comments`), `Submitted`, `Status` (`Pending`), and `Actions` (`Details`, `Approve`, `Deny`).
   - **Request `#<id>` Details Card:** Shows full fields (`Applicant`, `Requested Transition`, `Submitted`, `Reason`, `Comments`) for the selected request.
   - **Confirmation Modal (`Confirm Approval` / `Confirm Denial`):** Explains the exact consequence of approving vs. denying, provides an optional `Reviewer Comments (optional)` textarea (`maxLength=500`), and requires explicit confirmation.
4. **Visible Buttons & Click Actions:**
   - **`Refresh`**: Reloads pending queue (`GET /api/admin/role-requests/pending`).
   - **`Details`** (per row): Selects that request to display in the Details card below (no API call).
   - **`Approve`** (per row): Opens confirmation modal in `"Approved"` mode.
   - **`Deny`** (per row): Opens confirmation modal in `"Denied"` mode.
   - **`Cancel`** (inside modal): Closes modal without submitting.
   - **`Confirm Approval`** / **`Confirm Denial`** (`Submitting...`): Calls unified `POST /api/admin/role-requests/{request_id}/review` with `decision: "Approved"` or `"Denied"` and optional `comments`, plus `X-CSRF-Token`.
   - **`×`** (on Toast) and **`Try again`** (on `ErrorBanner`).
5. **Data Modified:** Calls `sec.usp_ReviewRoleRequest(@RequestID, @Decision, @Comments)`. On `"Approved"`, marks the request `Approved`, updates `tbl.USERS.Role`, raises `ClearanceLevel` to the role minimum, and updates SQL database role membership; on `"Denied"`, marks the request `Denied` without changing the user's role.
6. **Validation Rules:** `request_id >= 1`, `decision` strictly `"Approved"` or `"Denied"`, `comments` optional up to 500 chars. Already-reviewed request raises SQL `50123` → HTTP `409 Conflict`.
7. **Success / Failure:** On `200`, closes modal, displays Toast confirming the decision, and reloads the pending queue. On failure, displays error inside modal.
8. **Backend Endpoints & SQL Procedures:**
   - `GET /api/admin/role-requests/pending` → `sec.usp_ListPendingRoleRequests`
   - `POST /api/admin/role-requests/{request_id}/review` → `sec.usp_ReviewRoleRequest(@RequestID, @Decision, @Comments)` *(Note: SQL Server uses this single unified procedure rather than separate approve/deny procedures; there is also no historical all-users archive procedure in SQL Server.)*

---

## 9. Guest Walkthrough

A logged-in **Guest** (`srms_guest`, Level 1 — Unclassified, SQL role `GuestRole`) lands directly on `/public/courses` and has only one sidebar item: **Public Catalog**.

### Page 9.1: Public Course Catalog (`/public/courses` — `PublicCatalogPage.tsx`)

1. **Purpose:** Read-only catalog of Unclassified public course descriptions visible to all five authenticated roles.
2. **Allowed Roles:** **All five roles** (`Admin`, `Instructor`, `TA`, `Student`, `Guest`).
3. **Information Displayed:**
   - **Hero Banner:** `"Discover our courses"`, chip `"Unclassified · Public Information"`.
   - **Toolbar:** Counter (`"Showing X of Y public courses"`) and client-side `Search courses...` input filtering by `courseName`, `code`, `title`, or `publicInfo`.
   - **Course Cards Grid:** One card per course displaying `code` (e.g., `CS101`), `title`, full `courseName`, and `publicInfo` (e.g., `CS101`, `CS102`, `MA101` in seeded data).
4. **Visible Buttons & Click Actions:**
   - No mutation buttons (read-only catalog).
   - **`Try again`** (only on error): Retries `GET /api/public/courses`.
5. **Data Modified:** None.
6. **Validation Rules:** Authenticated session required; search filtering happens purely in memory in React.
7. **Success / Failure:** Renders course cards (or empty-state card) on `200`; shows `ErrorBanner` on error.
8. **Backend Endpoint & SQL Object:**
   - `GET /api/public/courses` → fixed read-only query `SELECT CourseID, CourseName, PublicInfo FROM rpt.vw_CoursePublic ORDER BY CourseName`.
   - *Design Note (Architecture Decision 2):* Uses `rpt.vw_CoursePublic` directly because SQL Server grants `SELECT` on that view to all five roles, whereas `sec.usp_GetPublicCourses` is only granted to `Admin` and `GuestRole`.

### Enforced Guest Restrictions

- **Frontend:** Attempting to visit `/student`, `/student/profile`, `/role-upgrade`, `/instructor`, `/ta`, `/courses`, `/grades`, `/attendance`, `/admin`, `/admin/users`, or `/admin/requests` redirects immediately to `/forbidden`.
- **Backend & SQL Server:** Direct API requests from a Guest session to Student endpoints, Role-Request endpoints (`GET /api/role-requests/me`, `POST /api/role-requests`), Courses/Rosters, Gradebook, Attendance, Statistics, Instructor/TA Overviews, and all Admin endpoints are rejected with HTTP **`403`** by SQL Server.

---

## 10. Detailed Button and Interaction Reference

| Page / Component | Exact Visible Label | Type | Action / Destination | API Endpoint | SQL Object |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `LoginPage` | `Show` / `Hide` | Button | Toggles password visibility | None | None |
| `LoginPage` | `Sign in` | Submit | Authenticates SQL login & redirects to role home | `POST /api/auth/login` | SQL Login + `sec.usp_Authenticate` |
| `AppShell` | Sidebar nav links (`Overview`, `Users`, etc.) | NavLink | Navigates to role-allowed route | Page's `GET` on mount | Varies by page |
| `AppShell` | `Sign Out` | Button | Invalidates session, clears cookie, navigates `/login` | `POST /api/auth/logout` | None (in-memory store) |
| `ForbiddenPage` | `Return to your dashboard` | Link | Navigates to `ROLE_HOME_PATHS[user.role]` | None | None |
| `ErrorBanner` | `Try again` | Button | Re-runs failed page fetch | Failed `GET` endpoint | Same as page |
| `Toast` | `×` (`Dismiss notification`) | Button | Dismisses toast banner | None | None |
| `SecretBanner` | `Export` | Button | Opens `"Export blocked"` modal | None | None |
| `SecretBanner` modal | `OK` | Button | Closes `"Export blocked"` modal | None | None |
| `StudentOverviewPage` | `Request Role Upgrade` | Link | Navigates to `/role-upgrade` | None | None |
| `StudentOverviewPage` | `View My Profile` | Link | Navigates to `/student/profile` | None | None |
| `StudentOverviewPage` | `Browse Public Catalog` | Link | Navigates to `/public/courses` | None | None |
| `RoleUpgradePage` | `Submit Request` | Submit | Submits Pending upgrade request & reloads history | `POST /api/role-requests` | `sec.usp_SubmitRoleRequest` |
| `InstructorOverviewPage` | `Manage Attendance` | Link | Navigates to `/attendance` | None | None |
| `InstructorOverviewPage` | `Open Gradebook` | Link | Navigates to `/grades` | None | None |
| `InstructorOverviewPage` | `View Courses & Rosters` | Link | Navigates to `/courses` | None | None |
| `TAOverviewPage` | `Record Attendance` | Link | Navigates to `/attendance` | None | None |
| `TAOverviewPage` | `View Assigned Courses` | Link | Navigates to `/courses` | None | None |
| `TAOverviewPage` | `Request Instructor Upgrade` | Link | Navigates to `/role-upgrade` | None | None |
| `CoursesPage` | Course card (`CS101`, etc.) | Button | Selects course & loads its student roster | `GET /api/courses/{id}/students` | `sec.usp_GetStudentsInCourse` |
| `CoursesPage` | `Manage Attendance` | Link | Navigates to `/attendance?courseId=<id>` | None | None |
| `CoursesPage` | `Open Gradebook` | Link | Navigates to `/grades?courseId=<id>` (Instructor/Admin) | None | None |
| `GradebookPage` | `Save Grade Changes` | Button | Validates changed grades & opens confirmation modal | None (modal only) | None |
| `GradebookPage` modal | `Cancel` | Button | Closes grade save modal | None | None |
| `GradebookPage` modal | `Confirm & Save` | Button | Saves changed grades (`IsPublished = 0`) & reloads | `PUT /api/courses/{id}/grades` | `sec.usp_AddGrade` (per row) |
| `AttendancePage` | `Save Attendance for Date` | Button | Validates date/marks & opens confirmation modal | None (modal only) | None |
| `AttendancePage` modal | `Cancel` | Button | Closes attendance modal | None | None |
| `AttendancePage` modal | `Confirm & Save` | Button | Atomically saves marked students & reloads roster | `PUT /api/courses/{id}/attendance` | `sec.usp_SaveAttendanceRoster` |
| `AdminOverviewPage` | `Review Pending Role Requests` | Link | Navigates to `/admin/requests` | None | None |
| `AdminOverviewPage` | `Manage Users & Roles` | Link | Navigates to `/admin/users` | None | None |
| `AdminOverviewPage` | `View All Courses & Rosters` | Link | Navigates to `/courses` | None | None |
| `AdminUsersPage` | `Add User` | Button | Opens Add Application User modal | None | None |
| `AdminUsersPage` modal | `Show` / `Hide` | Button | Toggles new-user password visibility | None | None |
| `AdminUsersPage` modal | `Cancel` | Button | Closes Add User modal | None | None |
| `AdminUsersPage` modal | `Create User Record` | Submit | Creates `tbl.USERS` row (with DBA warning) & reloads | `POST /api/admin/users` | `sec.usp_CreateUser` |
| `AdminUsersPage` row | `Change Role` (`Own Account` disabled) | Button | Opens Direct Role Change confirmation modal | None | None |
| `AdminUsersPage` modal | `Cancel` | Button | Closes Direct Role Change modal | None | None |
| `AdminUsersPage` modal | `Confirm Change to <Role>` | Button | Updates user role, reloads list & refreshes `/auth/me` | `PATCH /api/admin/users/{u}/role` | `sec.usp_ListUsers` + `sec.usp_UpdateUserRole` |
| `AdminRoleRequestsPage` | `Refresh` | Button | Reloads pending requests queue | `GET /api/admin/role-requests/pending` | `sec.usp_ListPendingRoleRequests` |
| `AdminRoleRequestsPage` | `Details` | Button | Displays full request metadata in Details card | None | None |
| `AdminRoleRequestsPage` | `Approve` | Button | Opens Approval confirmation modal | None | None |
| `AdminRoleRequestsPage` | `Deny` | Button | Opens Denial confirmation modal | None | None |
| `AdminRoleRequestsPage` modal | `Cancel` | Button | Closes review modal | None | None |
| `AdminRoleRequestsPage` modal | `Confirm Approval` / `Confirm Denial` | Button | Executes review decision & reloads pending queue | `POST /api/admin/role-requests/{id}/review` | `sec.usp_ReviewRoleRequest` |

---

## 11. End-to-End Workflows

### 1. A User Logs In
- **Frontend (`LoginPage.tsx` → `AuthContext.login`):** Validates non-empty username/password, posts JSON to `POST /api/auth/login` through Vite's `/api` proxy (no CSRF header yet since no session exists; browser sends `Origin: http://127.0.0.1:5173`).
- **Backend (`routes/auth.py`):** `verify_login_origin()` checks `Origin` against `SRMS_ALLOWED_ORIGINS`. `authenticate_user()` opens a fresh `pyodbc` connection with the submitted credentials and calls `sec.usp_Authenticate`. On success, `session_store.create()` generates a 256-bit `session_id` and `csrf_token` (rotating out any prior session cookie), sets `HttpOnly; SameSite=Lax` cookie `srms_session`, and returns `{username, role, clearance, clearanceLabel, csrfToken}`.
- **Database:** SQL Server validates the SQL login, then `sec.usp_Authenticate` verifies the salted `SHA2_512` hash in `tbl.USERS` and returns `(Username, Role, ClearanceLevel)`.
- **Frontend Completion:** Clears the password state, saves metadata in React memory, and redirects to `ROLE_HOME_PATHS[role]`.

### 2. A Student Checks Their Grades
- **Frontend (`StudentOverviewPage.tsx`):** On mount at `/student`, calls `GET /api/student/overview` (sending `srms_session` cookie automatically).
- **Backend (`routes/student.py`):** Resolves `SessionRecord`, opens one connection under `srms_student`, executes `call_procedure_batch` (`sec.usp_GetOwnAttendance`, `sec.usp_GetStudentProfile`, `sec.usp_GetStudentGrades`), applies defense-in-depth `if not bool(row.get("IsPublished")): continue`, computes published average, and returns `StudentOverviewResponse`.
- **Database:** `sec.usp_GetStudentGrades` resolves the student via `USER_NAME()` and returns only `IsPublished = 1` rows (e.g., `CS101` and `CS102` for `srms_student`; unpublished `MA101` is excluded).
- **Frontend Completion:** Renders `Published Grades` count, `Published Average` KPI, and the `My Published Grades` table with `SecretBanner`.

### 3. A Student Checks Attendance
- **Frontend (`StudentOverviewPage.tsx`):** Loaded in the same `GET /api/student/overview` response.
- **Backend (`routes/student.py`):** Groups rows returned by `sec.usp_GetOwnAttendance` into `attendanceByCourse` percentages and `sessionCounts` (`present`, `absent`, `total`).
- **Database:** `sec.usp_GetOwnAttendance` resolves the student via `USER_NAME()` and returns only their own attendance records.
- **Frontend Completion:** Renders the `Attendance` KPI card, `Attendance by Course (%)` bar chart, `Attendance Sessions` donut chart, and `My Attendance Records` table.

### 4. A Student Submits a Role Upgrade Request
- **Frontend (`RoleUpgradePage.tsx`):** Student selects `TA` or `Instructor`, types a required `Reason` (and optional `Comments`), clicks **`Submit Request`**. Sends `POST /api/role-requests` with `X-CSRF-Token`.
- **Backend (`routes/role_requests.py`):** `require_authenticated_mutation` validates session, `Origin`/`Referer`, and `X-CSRF-Token`. Pydantic validates `requestedRole in ("TA", "Instructor")` and non-blank `reason`. Calls `sec.usp_SubmitRoleRequest`.
- **Database:** `sec.usp_SubmitRoleRequest` checks that the caller is not `GuestRole`, that the target is higher than their current role and not `Admin`, and that no `Pending` request already exists (else throws `50093` → `409`), then inserts a `Pending` row into `tbl.RoleRequests`.
- **Frontend Completion:** Clears form, displays green Toast, and re-fetches `GET /api/role-requests/me` so the new `Pending` row appears in `Your Request History`.

### 5. An Instructor Opens a Course and Views Its Students
- **Frontend (`CoursesPage.tsx`):** Loads `GET /api/courses` on mount, auto-selects the first course, and clicking any course card sets `selectedCourseId`, triggering `GET /api/courses/{courseId}/students`.
- **Backend (`routes/courses.py`):** Calls `sec.usp_GetAssignedCourses` and `sec.usp_GetStudentsInCourse(@CourseID)` under `srms_instructor`.
- **Database:** SQL Server verifies the Instructor is assigned to `@CourseID` via `USER_NAME()` and returns the decrypted student roster (`StudentID`, `FullName`, `Email`, `Department`) derived from course grades/attendance.
- **Frontend Completion:** Renders the roster `DataTable` along with `Manage Attendance` and `Open Gradebook` links pre-populated with `?courseId=<id>`.

### 6. An Instructor Saves a Grade
- **Frontend (`GradebookPage.tsx`):** Instructor edits one or more `0–100` inputs and clicks **`Save Grade Changes`**. `prepareSave()` validates modified non-empty rows and opens **Confirm Unpublished Grade Save** (displaying an overwrite warning if any student already had a grade). Clicking **`Confirm & Save`** sends `PUT /api/courses/{courseId}/grades` with `X-CSRF-Token`.
- **Backend (`routes/courses.py`):** Validates session, `Origin`/`Referer`, CSRF, and `GradeSavePayload` (`0..100`, no duplicate `studentId`). Loops over `payload.entries`, calling `sec.usp_AddGrade(@StudentID, @CourseID, @GradeValue)` per entry under `srms_instructor`.
- **Database:** `sec.usp_AddGrade` verifies Instructor course assignment and inserts/updates the grade with **`IsPublished = 0`** (if previously published, it becomes unpublished and disappears from student view).
- **Frontend Completion:** Closes modal, shows Toast noting the grades are unpublished, and reloads `GET /api/courses/{courseId}/grades`.

### 7. An Instructor Records Attendance
- **Frontend (`AttendancePage.tsx`):** Instructor chooses course and a today-or-past date (`GET /api/courses/{id}/attendance?date=...`), sets students to `Present` or `Absent`, clicks **`Save Attendance for Date`**, reviews counts in **Confirm Attendance Save**, and clicks **`Confirm & Save`** (`PUT /api/courses/{id}/attendance` with `X-CSRF-Token`).
- **Backend (`routes/courses.py`):** Validates session, `Origin`/`Referer`, CSRF, non-future date, and unique students; serializes marked rows into compact JSON `[{"id":...,"p":...}]`; calls `sec.usp_SaveAttendanceRoster(@CourseID, @Date, @Rows)`.
- **Database:** Executes one atomic SQL transaction upserting attendance records for the marked students on that date (subject to the migration caveat in Section 15).
- **Frontend Completion:** Closes modal, shows success Toast, and reloads the roster for that date.

### 8. A TA Accesses Their Assigned Course
- **Frontend (`TAOverviewPage.tsx` / `CoursesPage.tsx` / `AttendancePage.tsx`):** Calls `GET /api/ta/overview`, `GET /api/courses`, `GET /api/courses/1/students`, and `GET /api/courses/1/attendance`.
- **Backend (`routes/courses.py`):** Opens connections under `srms_ta` and invokes only non-grade procedures (`sec.usp_GetAssignedCourses`, `sec.usp_GetAttendanceSummary`, `sec.usp_GetStudentsInCourse`, `sec.usp_GetAttendanceRoster`).
- **Database:** SQL Server scopes `srms_ta` strictly via `tbl.TA_COURSE` (`CS101` only). Any request for `CS102` or any grade procedure (`sec.usp_GetCourseGrades`, `sec.usp_AddGrade`, `sec.usp_GetGradeStats`) is rejected by SQL Server → HTTP `403`.
- **Frontend Completion:** Displays `CS101` data and hides the `Gradebook` sidebar item and `Open Gradebook` link.

### 9. An Admin Creates a User
- **Frontend (`AdminUsersPage.tsx`):** Admin clicks **`Add User`**, reads the mandatory `DbaProvisioningNotice`, fills `Username`, `Password`, `Role`, and `Clearance Level (1–4)`, and clicks **`Create User Record`**. Sends `POST /api/admin/users` with `X-CSRF-Token`.
- **Backend (`routes/admin.py`):** Validates session, `Origin`/`Referer`, CSRF, and `CreateUserRequest`. Calls `sec.usp_CreateUser(@Username, @Password, @Role, @ClearanceLevel)` under `srms_admin`. Never logs or returns the password. Returns `CreateUserResponse` with `dbaProvisioningRequired: true` and the DBA warning notice.
- **Database:** Inserts a row with a salted `SHA2_512` hash into `tbl.USERS` (or throws `50083` → `409` on duplicate username). **Does not create a SQL Server Login or Database User.**
- **Frontend Completion:** Clears password from state, closes modal, shows persistent `DbaProvisioningNotice` banner with the new username, displays Toast, and reloads `GET /api/admin/users`.

### 10. An Admin Changes a User's Role
- **Frontend (`AdminUsersPage.tsx`):** Admin clicks **`Change Role`** on another user's row, selects `Student`, `TA`, or `Instructor` in **Confirm Direct Role Change** (viewing a Guest warning if the target is currently `Guest`), and clicks **`Confirm Change to <Role>`**. Sends `PATCH /api/admin/users/{username}/role` with `X-CSRF-Token`.
- **Backend (`routes/admin.py`):** Validates session, `Origin`/`Referer`, CSRF, and `DirectTargetRole` (`Student`/`TA`/`Instructor` only). Calls read-only `sec.usp_ListUsers` first (ensuring SQL Server enforces Admin permission with `403` before any other check and detecting if target was `Guest`), rejects self-modification with `400`, then calls `sec.usp_UpdateUserRole(@Username, @NewRole)`.
- **Database:** Updates `tbl.USERS.Role`, adjusts `ClearanceLevel`, and updates SQL role membership (with the known `GuestRole` drop omission when promoting a `Guest`).
- **Frontend Completion:** Closes modal, displays `SQL Role Synchronization Warning` if `res.warning` is set, shows Toast, reloads `GET /api/admin/users`, and refreshes `GET /api/auth/me`.

### 11. An Admin Approves or Rejects a Role Request
- **Frontend (`AdminRoleRequestsPage.tsx`):** Admin inspects a pending row (optionally clicking **`Details`**), clicks **`Approve`** or **`Deny`**, enters optional `Reviewer Comments`, and clicks **`Confirm Approval`** or **`Confirm Denial`**. Sends `POST /api/admin/role-requests/{requestId}/review` with `X-CSRF-Token`.
- **Backend (`routes/admin.py`):** Validates session, `Origin`/`Referer`, CSRF, and `decision in ("Approved", "Denied")`. Calls `sec.usp_ReviewRoleRequest(@RequestID, @Decision, @Comments)` under `srms_admin`.
- **Database:** Marks the request `Approved` or `Denied` (throwing `50123` → `409` if already reviewed). If `Approved`, also promotes `tbl.USERS.Role`, updates clearance, and updates SQL database role membership.
- **Frontend Completion:** Closes modal, displays Toast confirming the decision, and reloads `GET /api/admin/role-requests/pending`.

### 12. A User Logs Out
- **Frontend (`AppShell.tsx` → `AuthContext.logout`):** User clicks **`Sign Out`**. Sends `POST /api/auth/logout` with `X-CSRF-Token`.
- **Backend (`routes/auth.py`):** Validates session, `Origin`/`Referer`, and CSRF; removes `session_id` from `session_store` (best-effort Python reference cleanup) and sends `Set-Cookie` deletion headers (`clear_session_cookie`).
- **Database:** No SQL call is required.
- **Frontend Completion:** Clears `user` and sets `status: "unauthenticated"` in `finally`, then navigates to `/login`.

### 13. A Session Expires (Idle 30m, Absolute 4h, or Backend Restart)
- **Backend (`auth/dependencies.py` & `main.py`):** On the next API request, `session_store.get(session_id)` detects expiration (or missing entry after restart) and returns `None`, raising `SessionExpiredError`. The global exception handler returns HTTP `401` (`"Session expired or invalid."`) with `Cache-Control: no-store` and clears the `srms_session` cookie.
- **Frontend (`api/client.ts` & `AuthContext.tsx`):** `apiRequest()` intercepts any HTTP `401` on authenticated endpoints (excluding `/api/auth/login` and `/api/auth/me`) and invokes the registered `unauthorizedHandler()`, which immediately resets `user` to `null` and `status` to `"unauthenticated"`.
- **Frontend Completion:** `ProtectedRoute` sees `status !== "authenticated"` and automatically redirects the browser to `/login`.

---

## 12. Security Model (In Plain English)

- **Authentication vs. Authorization:**
  - *Authentication* proves **who you are** (`POST /api/auth/login` verifies your SQL Server login + `sec.usp_Authenticate`).
  - *Authorization* decides **what you are allowed to see or change** (enforced on every request by SQL Server permissions, stored procedures, and views).
- **How the App Identifies the Logged-In User:** After login, the browser sends only an opaque random ID inside an `HttpOnly` cookie (`srms_session`). FastAPI looks up that ID in `session_store` to find the corresponding SQL login credentials.
- **Why Each User Connects with Their Own SQL Identity:** All SRMS stored procedures check `USER_NAME()` and SQL Server database role memberships. If FastAPI used one shared `sa` or admin account, SQL Server could not tell a Student from an Admin and every need-to-know check would break. Per-user connections with `pyodbc.pooling = False` preserve SQL Server's security model faithfully.
- **What RBAC Means Here:** Role-Based Access Control maps each user to a SQL database role (`Admin`, `Instructor`, `TA`, `Student`, `GuestRole`). Permissions are granted to roles on stored procedures and views—not on raw tables (`tbl.*`).
- **What Clearance Levels Mean (MLS):** Multi-Level Security assigns numeric sensitivity labels: **1 = Unclassified** (public catalog), **2 = Confidential** (student personal profile & attendance), **3 = Secret** (course rosters, grades, attendance rosters), **4 = Top Secret** (admin user & role-request governance).
- **How SQL Server Enforces Permissions:** Direct table access is denied; every procedure checks `GRANT EXECUTE` and internal `USER_NAME()` / course-assignment / `k >= 3` inference rules. For example, `srms_ta` cannot execute `sec.usp_GetCourseGrades` (SQL error `229` → HTTP `403`), and `srms_instructor` cannot view `MA101` aggregate stats because `MA101` has fewer than 3 distinct students.
- **What the Session Cookie Does:** `srms_session` is `HttpOnly` (JavaScript cannot read it, mitigating XSS token theft) and `SameSite=Lax` (not sent on cross-site subrequests).
- **What the CSRF Token Does:** Because browsers attach cookies automatically, every authenticated state-changing request (`POST`, `PUT`, `PATCH`) must also carry `X-CSRF-Token` (kept only in React memory) **and** pass `Origin` (or `Referer` fallback) validation against `SRMS_ALLOWED_ORIGINS`. Pre-auth `POST /api/auth/login` runs before a CSRF token exists and is protected by strict `Origin` header validation.
- **Why Frontend Route Guards Are Not the Security Boundary:** `ProtectedRoute.tsx` and sidebar filtering exist solely for clean UX. Anyone can call `/api/*` directly with `curl` or browser DevTools. Even if a user bypasses React completely, FastAPI still requires a valid session + CSRF + Origin, and SQL Server still refuses any unauthorized procedure or course ID with HTTP `403`.
- **What Happens on a Forbidden Attempt:**
  - *In the UI:* Visiting `/admin` as a Student triggers `ProtectedRoute` → redirects to `/forbidden` (*"Access Restricted"*).
  - *At the API:* Calling `GET /api/admin/users` as a Student reaches `sec.usp_ListUsers` under `srms_student`, SQL Server returns permission denied (`229`), `translate_odbc_error()` maps it to `AccessDeniedError`, and FastAPI returns HTTP **`403`** with a sanitized error JSON.

---

## 13. API and Database Interaction

### Complete Implemented Backend Endpoint Inventory

| Method & Path | Allowed Roles | Auth / CSRF Guard | SQL Server Procedure or View | Read / Write |
| :--- | :--- | :--- | :--- | :---: |
| `GET /api/health` | Public | None | None | Read (liveness) |
| `POST /api/auth/login` | Public | Strict `Origin` check | SQL Login + `sec.usp_Authenticate` | Read (auth) |
| `GET /api/auth/me` | All 5 roles | Session cookie | `rpt.vw_CurrentUserSecurity` | Read |
| `POST /api/auth/logout` | All 5 roles | Session + Origin/Referer + CSRF | None | Session delete |
| `GET /api/public/courses` | All 5 roles | Session cookie | `rpt.vw_CoursePublic` | Read |
| `GET /api/student/overview` | Student | Session cookie | `sec.usp_GetOwnAttendance`, `sec.usp_GetStudentProfile`, `sec.usp_GetStudentGrades` | Read |
| `GET /api/student/profile` | Student | Session cookie | `sec.usp_GetStudentProfile` | Read |
| `GET /api/student/grades` | Student | Session cookie | `sec.usp_GetStudentGrades` *(not called by current UI; available via API)* | Read |
| `GET /api/student/attendance` | Student | Session cookie | `sec.usp_GetOwnAttendance` *(not called by current UI; available via API)* | Read |
| `GET /api/role-requests/me` | Student, TA | Session cookie | `sec.usp_GetMyRoleRequests` | Read |
| `POST /api/role-requests` | Student, TA | Session + Origin/Referer + CSRF | `sec.usp_SubmitRoleRequest` | **Write** |
| `GET /api/instructor/overview` | Instructor | Session cookie | `sec.usp_GetGradeStats`, `sec.usp_GetAssignedCourses`, `sec.usp_GetAttendanceSummary`, `sec.usp_GetStudentsInCourse`, `sec.usp_GetCourseGrades`, `sec.usp_GetAttendanceRoster` | Read |
| `GET /api/ta/overview` | TA | Session cookie | `sec.usp_GetAssignedCourses`, `sec.usp_GetAttendanceSummary`, `sec.usp_GetStudentsInCourse`, `sec.usp_GetAttendanceRoster` | Read |
| `GET /api/courses` | Admin, Instructor, TA | Session cookie | `sec.usp_GetAssignedCourses` | Read |
| `GET /api/courses/{course_id}/students` | Admin, Instructor, TA | Session cookie | `sec.usp_GetStudentsInCourse` | Read |
| `GET /api/courses/{course_id}/grades` | Admin, Instructor | Session cookie | `sec.usp_GetCourseGrades` | Read |
| `PUT /api/courses/{course_id}/grades` | Admin, Instructor | Session + Origin/Referer + CSRF | `sec.usp_AddGrade` (per student) | **Write** |
| `GET /api/courses/stats/grades` | Admin, Instructor | Session cookie | `sec.usp_GetGradeStats` *(standalone API; overview uses batched call)* | Read |
| `GET /api/courses/stats/attendance` | Admin, Instructor, TA | Session cookie | `sec.usp_GetAttendanceSummary` *(standalone API; overview uses batched call)* | Read |
| `GET /api/courses/{course_id}/attendance` | Admin, Instructor, TA | Session cookie | `sec.usp_GetAttendanceRoster` | Read |
| `PUT /api/courses/{course_id}/attendance` | Admin, Instructor, TA | Session + Origin/Referer + CSRF | `sec.usp_SaveAttendanceRoster` | **Write** |
| `GET /api/admin/overview` | Admin | Session cookie | `sec.usp_ListUsers`, `sec.usp_ListPendingRoleRequests`, `sec.usp_GetAssignedCourses`, `rpt.vw_CoursePublic`, `sec.usp_GetStudentsInCourse` | Read |
| `GET /api/admin/users` | Admin | Session cookie | `sec.usp_ListUsers` | Read |
| `POST /api/admin/users` | Admin | Session + Origin/Referer + CSRF | `sec.usp_CreateUser` | **Write** |
| `PATCH /api/admin/users/{username}/role` | Admin | Session + Origin/Referer + CSRF | `sec.usp_ListUsers` + `sec.usp_UpdateUserRole` | **Write** |
| `GET /api/admin/role-requests/pending` | Admin | Session cookie | `sec.usp_ListPendingRoleRequests` | Read |
| `POST /api/admin/role-requests/{request_id}/review` | Admin | Session + Origin/Referer + CSRF | `sec.usp_ReviewRoleRequest` | **Write** |

---

## 14. Error Handling and Validation

### SQL Server Error Translation (`backend/app/db/errors.py`)

| SQL Server Signal | Mapped HTTP Status | Example User-Facing Message |
| :--- | :---: | :--- |
| Native `18456` / `233` or SQLSTATE `28000`/`28001` | `401 Unauthorized` | `"Invalid username or password."` |
| Native `229` / `230`, `"permission was denied"`, or `"Access denied..."` | `403 Forbidden` | `"Access denied."` or cleaned SQL denial text |
| Native `50083` (duplicate user), `50093` (pending request exists), `50123` (already reviewed) | `409 Conflict` | Cleaned SQL business-rule message |
| Other custom SQL `THROW` (`>= 50000`) or SQLSTATE `42000`/`P0001`/`S0001`/`01000` | `400 Bad Request` | Cleaned SQL message (ODBC driver prefixes stripped) |
| Connectivity SQLSTATEs (`08001`, `08S01`, `08004`, `HYT00`, `HYT01`, `IM002`) or unknown errors | `503 Service Unavailable` | `"The database is unavailable. Please try again."` |

### Frontend Error Handling (`frontend/src/api/client.ts`)

- **Network Unreachable:** Throws `ApiError("Unable to reach the server. Verify that the FastAPI backend is running.", 0, true)`.
- **Pydantic `422` Arrays:** `extractErrorDetail()` parses FastAPI's `detail: [{msg: "Value error, ..."}]` array and strips the `"Value error, "` prefix so forms display clean sentences.
- **Session Expiration (`401`):** Automatically triggers `AuthContext` logout cleanup on any non-auth endpoint, returning the user to `/login`.
- **Page-Level Loading / Retry:** Every data-fetching page handles React `AbortController` cancellations cleanly and renders `ErrorBanner` with a `Try again` button on failure.

---

## 15. Known Limitations (Verified Against Implementation)

| Limitation | Current Implementation Status |
| :--- | :--- |
| **1. Add User does not provision a SQL Server Login** | **Partially implemented (by design).** `POST /api/admin/users` (`sec.usp_CreateUser`) inserts into `tbl.USERS` only. It does **not** create a SQL Server login, database user, or SQL role. `DbaProvisioningNotice` is displayed both inside the Add User modal before submit and on the page after creation. |
| **2. Guest role transition (`Guest` vs. `GuestRole`)** | **Partially supported / restricted.** Demoting any user to `Guest` is blocked in the UI and schema (`DirectTargetRole` allows only `Student`, `TA`, `Instructor`). Promoting `srms_guest` succeeds in `tbl.USERS`, but SQL Server's `sec.usp_UpdateUserRole` omits dropping `GuestRole`; the app explicitly warns the Admin before and after promoting a `Guest`. |
| **3. No user deletion or deactivation workflow** | **Intentionally unavailable.** No SQL stored procedure exists to delete or deactivate accounts. |
| **4. No course CRUD workflow** | **Intentionally unavailable.** No SQL stored procedures exist to create, edit, or delete courses. |
| **5. No explicit enrollment management workflow** | **Intentionally unavailable.** Rosters are derived from existing course grades/attendance via `sec.usp_GetStudentsInCourse`; no enrollment table/procedure exists. |
| **6. No grade publishing interface** | **Intentionally unavailable (Architecture Decision 3).** `sec.usp_GetCourseGrades` omits `GradeID` and `IsPublished`, so no Publish/Unpublish button or endpoint exists. |
| **7. Saving a grade does not publish it** | **Implemented with explicit warnings.** `sec.usp_AddGrade` always stores `IsPublished = 0`. Both the Gradebook policy banner and save toast explicitly state grades remain unpublished. |
| **8. Overwriting a published grade withdraws student visibility** | **Implemented with explicit modal warning.** Because `sec.usp_AddGrade` resets `IsPublished = 0`, overwriting an existing published grade hides it from the student until re-published in SQL Server. The confirmation modal warns the Instructor whenever `overwriteCount > 0`. Multi-student saves also run sequentially (not atomically across all students). |
| **9. Password changes not supported** | **Intentionally unavailable.** `sec.usp_ChangePassword` only updates `tbl.USERS` and does not synchronize the SQL Server login password, which would break login. |
| **10. Attendance daily-upsert migration caveat** | **Not fully verified at `dbo` level.** Read-only checks under `srms_admin` confirmed `sec.usp_SaveAttendanceRoster(@CourseID, @Date, @Rows)` exists, but SQL metadata visibility hid `tbl.ATTENDANCE` columns/indexes (`OBJECT_ID('tbl.ATTENDANCE') = None`). Confirming whether `10_Attendance_Daily_Migration.sql` was applied requires inspecting `tbl.ATTENDANCE` as `dbo` in SSMS. |
| **11. In-memory sessions require single backend worker** | **Implemented constraint.** `InMemorySessionStore` requires `--workers 1`; sessions are lost on backend restart. Because Python `str` objects are immutable, logout releases references as best-effort cleanup and cannot guarantee zeroing passwords from RAM. Process-memory compromise could expose active credentials. Intended for local demo only. |
| **12. Browser copy/export blocking is UI-only** | **Implemented as deterrent only.** `SecretBanner`'s blocked `Export` modal, CSS `user-select: none`, and `onCopy`/`onCut` prevention mirror the desktop clients as a UI deterrent, **not** a security boundary—data returned to the browser can still be viewed via DevTools/network tab. |

---

## 16. Complete Role and Permission Matrix

| Feature / Page / Endpoint | Admin | Instructor | TA | Student | Guest |
| :--- | :---: | :---: | :---: | :---: | :---: |
| Login / Logout / Live `/api/auth/me` | Yes | Yes | Yes | Yes | Yes |
| Public Course Catalog (`/public/courses`, `rpt.vw_CoursePublic`) | Yes | Yes | Yes | Yes | Yes |
| Student Overview, Profile, Published Grades, Own Attendance (`/student*`) | Denied (`403`) | Denied (`403`) | Denied (`403`) | **Yes (own)** | Denied (`403`) |
| Role Upgrade Requests (`/role-upgrade`, `GET/POST /api/role-requests`) | Hidden / N/A | Hidden / N/A | **Yes (→ Instructor)** | **Yes (→ TA / Instructor)** | Denied (`403`) |
| Instructor Overview (`/instructor`) | Hidden | **Yes** | Denied (`403`) | Denied (`403`) | Denied (`403`) |
| TA Overview (`/ta`) | Hidden | Hidden | **Yes (`CS101`)** | Denied (`403`) | Denied (`403`) |
| Courses & Rosters (`/courses`) | **Yes (all)** | **Yes (assigned)** | **Yes (assigned only)** | Denied (`403`) | Denied (`403`) |
| Gradebook & Grade Stats (`/grades`, `/courses/stats/grades`) | **Yes** | **Yes (assigned; `k>=3` stats)** | **Denied (`403`)** | Denied (`403`) | Denied (`403`) |
| Grade Publishing (Publish/Unpublish) | Unavailable | Unavailable | Unavailable | Unavailable | Unavailable |
| Attendance & Attendance Stats (`/attendance`, `/courses/stats/attendance`) | **Yes** | **Yes (assigned; `k>=3` stats)** | **Yes (assigned; `k>=3` stats)** | Denied (`403`) | Denied (`403`) |
| Admin Overview (`/admin`) | **Yes** | Denied (`403`) | Denied (`403`) | Denied (`403`) | Denied (`403`) |
| Admin User Directory & Add User (`/admin/users`) | **Yes (DBA notice)** | Denied (`403`) | Denied (`403`) | Denied (`403`) | Denied (`403`) |
| Admin Direct Role Change (`PATCH /api/admin/users/{u}/role`) | **Yes (Student/TA/Instructor; no self)** | Denied (`403`) | Denied (`403`) | Denied (`403`) | Denied (`403`) |
| Admin Pending Role Requests & Approve/Deny (`/admin/requests`) | **Yes** | Denied (`403`) | Denied (`403`) | Denied (`403`) | Denied (`403`) |

---

## 17. Suggested Demonstration Sequence

To showcase SRMS cleanly without mutating seeded demo records (refer to `SRMS_Web/DEMO_GUIDE.md` for local demonstration credentials):

1. **Login & Health Check (`/login`):** Point out `"Backend Connected (GET /api/health)"`, demonstrate invalid-password `401` rejection, and toggle `Show` / `Hide`.
2. **Guest (`srms_guest` — Level 1):** Log in, land on `/public/courses`, search public courses, and manually navigate to `/student` or `/admin` to demonstrate redirect to `/forbidden` (plus SQL Server `403` enforcement). Sign out.
3. **Student (`srms_student` — Level 2):** Show `/student` (published grades `CS101` & `CS102` only—unpublished `MA101` hidden; click `Export` on `SecretBanner` to show `"Export blocked"`), view read-only decrypted `/student/profile`, and open `/role-upgrade` to show `TA`/`Instructor` options and request history (do **not** submit a live request if preserving seed data). Sign out.
4. **TA (`srms_ta` — Level 3):** Show `/ta` (`CS101` only, explicit note that grades are excluded), open `/courses` (no `Open Gradebook` button), open `/attendance` (try picking a future date to show validation rejection; do **not** save), and show `/role-upgrade` (`Instructor` only). Sign out.
5. **Instructor (`srms_instructor` — Level 3):** Show `/instructor` (point out `MA101` suppressed by `k >= 3` inference control), inspect `/courses` rosters, open `/grades` (explain the Unpublished Grade Policy banner, enter a value > 100 to show validation, open the confirmation modal to show the overwrite warning, then click `Cancel` to preserve demo data), and open `/attendance`. Sign out.
6. **Admin (`srms_admin` — Level 4):** Show `/admin` overview charts and pending count, open `/admin/users` (test search & role filter, notice `Own Account` is disabled on `srms_admin`, click `Add User` to show the mandatory `DbaProvisioningNotice` then `Cancel`, click `Change Role` on `srms_guest` to show the `GuestRole` limitation warning and restricted `Student`/`TA`/`Instructor` targets then `Cancel`), and open `/admin/requests` (click `Details`, open `Approve` or `Deny` modal to show confirmation dialog then `Cancel`). Sign out.

---

## Implementation Status Summary

### Fully Implemented
- Per-user SQL Server authentication (`pyodbc.pooling = False`, brace-escaped ODBC connection strings, `sec.usp_Authenticate`, live `rpt.vw_CurrentUserSecurity` refresh on `/api/auth/me`).
- Single-worker in-memory session management (idle/absolute TTL, rotation, `HttpOnly`/`SameSite=Lax` cookie, pre-auth `Origin` validation, authenticated CSRF + `Origin`/`Referer` guards, automatic frontend `401` session-expiration reset).
- Cross-role Public Course Catalog (`rpt.vw_CoursePublic`).
- Student Overview (combined with Published Grades & Attendance), read-only decrypted Student Profile, and Student/TA Role Upgrade Requests.
- Instructor Overview (with `k >= 3` stats & 30-day attendance trend), TA Overview (grade-free, `tbl.TA_COURSE`-scoped), Courses & Rosters, Gradebook (unpublished saves + overwrite confirmation), and daily Attendance Management.
- Admin Overview, searchable/filterable User Directory, Direct Role Changes (with `Admin`/`Guest`/self blocks and `GuestRole` warning), Pending Role Requests queue, and unified Approve/Deny review (`sec.usp_ReviewRoleRequest`).

### Partially Implemented
- **Admin Add User (`sec.usp_CreateUser`):** Fully wired in frontend/backend with `DbaProvisioningNotice`, but creates only the `tbl.USERS` row; manual DBA provisioning of the SQL Server login, database user, and SQL role is required before login works.
- **Promoting a `Guest` account (`sec.usp_UpdateUserRole`):** Allowed with pre- and post-change warnings, but SQL Server leaves stale `GuestRole` membership requiring manual DBA verification.
- **Standalone Student/Stats API endpoints:** `GET /api/student/grades`, `GET /api/student/attendance`, `GET /api/courses/stats/grades`, and `GET /api/courses/stats/attendance` exist and work in FastAPI (with client wrappers in `src/api/`), while the React dashboards consume the batched `/overview` endpoints.

### Intentionally Unavailable (Database / Scope Constraints)
- Grade Publishing / Unpublishing UI and API (`sec.usp_GetCourseGrades` omits `GradeID`/`IsPublished`).
- Password Change UI and API (`sec.usp_ChangePassword` does not sync SQL Server login passwords).
- User Deletion / Deactivation, Course CRUD, Explicit Enrollment Management, and All-Users Historical Role-Request Archive (no SQL procedures exist).
- Multi-worker production session store and true browser-side copy/export prevention.

### Still Needs Manual Verification
- **Visual browser inspection** across desktop and narrow viewports for all 11 implemented pages (**Not verified** automatically due to unavailable Chrome `DevToolsActivePort`).
- **Live SQL Server write mutations** (Add User, Direct Role Change, Approve/Deny Role Request, Submit Role Request, Save Grades, Save Attendance) — verified via mocked unit tests only to avoid altering seeded demo data.
- **SQL Server `10_Attendance_Daily_Migration.sql` verification** under a `dbo` login in SSMS (table/index metadata for `tbl.ATTENDANCE` is hidden from `srms_admin`).
