# SRMS Web Application — University Demonstration Guide

Concise runbook for demonstrating the SRMS Web Application locally against the unchanged `SRMS` SQL Server Express database.

---

## 1. Starting the Application Locally

1. Confirm SQL Server Express (`MSSQL$SQLEXPRESS`) is running (do **not** modify database settings or run migration scripts).
2. **Terminal 1 — Start FastAPI Backend (single worker):**
   ```powershell
   cd "D:\UNI\Fifth Semester\DBS\project\SRMS_Submission_2_Merged\SRMS_Web\backend"
   .\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --workers 1
   ```
3. **Terminal 2 — Start React + Vite Frontend:**
   ```powershell
   cd "D:\UNI\Fifth Semester\DBS\project\SRMS_Submission_2_Merged\SRMS_Web\frontend"
   npm run dev
   ```
4. Open **`http://127.0.0.1:5173`** in your browser. Verify the login hero shows **Backend Connected (GET /api/health)**.

---

## 2. Local Demonstration-Only Credentials

> **Notice:** These credentials are **local demonstration-only accounts** pre-provisioned in `SRMS_Database/06_Roles_Permissions.sql` and `07_Seed_Data.sql`. Never deploy these passwords outside a local academic lab.

| Role | Username | Password | Clearance |
|---|---|---|---|
| **Guest** | `srms_guest` | `Guest#123` | `1` — Unclassified |
| **Student** | `srms_student` | `Stud#123` | `2` — Confidential |
| **TA** | `srms_ta` | `TA#123` | `3` — Secret |
| **Instructor** | `srms_instructor` | `Instr#123` | `3` — Secret |
| **Admin** | `srms_admin` | `Admin#123` | `4` — Top Secret |

---

## 3. Recommended Demonstration Sequence

### Step 1 — Authentication Gate
- Attempt a bad password for `srms_admin` → confirm generic error (`Invalid username or password.`).
- Point out the Show/Hide password toggle and that credentials authenticate directly against SQL Server (`USER_NAME()`) with an `HttpOnly` session cookie (never stored in `localStorage`).

### Step 2 — Guest (`srms_guest`)
- **Demonstrate:** Public Course Catalog (`/public/courses`) loads the 3 Unclassified courses (`CS101`, `CS102`, `MA101`) from `rpt.vw_CoursePublic`.
- **Expected restrictions:** No Student, TA, Instructor, Admin, or Role Upgrade links; manually visiting `/student`, `/grades`, or `/admin` redirects to `/forbidden`, and direct API calls receive `403` from SQL Server.
- Click **Sign Out**.

### Step 3 — Student (`srms_student`)
- **Demonstrate:**
  - **Overview (`/student`):** Welcome banner for `Shahd Student`, Attendance by Course bar chart, Sessions donut, **My Published Grades** showing only `CS101` and `CS102` (unpublished `MA101` is hidden by SQL Server), and the `SECRET` UI deterrent banner (`Export` button displays the "Export blocked" dialog).
  - **My Profile (`/student/profile`):** Decrypted read-only personal details (`1001`, email, phone, DOB, Computer Science) with no edit capability.
  - **Role Upgrade (`/role-upgrade`):** View request history and note only higher non-Admin roles (`TA`, `Instructor`) are listed.
  - **Public Catalog (`/public/courses`):** Accessible to Student as well.
- Click **Sign Out**.

### Step 4 — Teaching Assistant (`srms_ta`)
- **Demonstrate:**
  - **Overview (`/ta`):** Shows **CS101 only** (enforced by `tbl.TA_COURSE`), 30-day attendance trend, Present/Absent breakdown, and roster preview.
  - **Courses & Rosters (`/courses`):** Only `CS101` appears (4 students); no **Open Gradebook** button.
  - **Attendance (`/attendance`):** Course selector, date picker (future dates blocked), live Present/Absent/Not Recorded counters, and `SECRET` deterrent banner.
  - **Role Upgrade (`/role-upgrade`):** Only `Instructor` is eligible (`Admin` cannot be requested).
- **Expected restrictions:** TA has zero access to grades or `CS102`; SQL Server returns `403` on all grade endpoints and `CS102`.
- Click **Sign Out**.

### Step 5 — Instructor (`srms_instructor`)
- **Demonstrate:**
  - **Overview (`/instructor`):** Shows all 3 assigned courses (`CS101`, `CS102`, `MA101`), 30-day attendance trend, and **k-anonymity (`k >= 3`)**: `Grade Statistics` and `Attendance Statistics` show `CS101` (4 students) and `CS102` (3 students) while **`MA101` (2 students) is suppressed by SQL Server**.
  - **Gradebook (`/grades`):** Inspect student marks, demonstrate `0–100` client/server validation, highlight the **Unpublished Grade Policy** notice (no Publish/Unpublish button), and note the confirmation warning about overwriting existing published marks.
  - **Attendance (`/attendance`):** Switch across all 3 assigned courses and dates.
- **Expected restrictions:** Instructor cannot access `/admin/*` (SQL Server returns `403`).
- Click **Sign Out**.

### Step 6 — Administrator (`srms_admin`)
- **Demonstrate:**
  - **Overview (`/admin`):** Total users, enrolled students, public courses, pending requests, Users by Role donut, Enrollment by Course bars, weekly pending requests, and recent activity.
  - **Users (`/admin/users`):** Search by username (`stud`) and filter by role (`TA`). Open **Add User** modal to show the **Manual DBA Provisioning Required** notice (do not submit during a clean demo unless restoring). Open **Change Role** on `srms_student` to show allowed targets (`Student`, `TA`, `Instructor` — `Admin` and `Guest` excluded; Admin's own row disabled).
  - **Role Requests (`/admin/requests`):** Inspect pending requests, view Details, and preview Approve/Deny confirmation modals.
- Click **Sign Out**.

---

## 4. Actions to Avoid During Evaluation (Preserve Demo Data)

To keep the existing seeded demo database intact across repeated presentations, **avoid confirming live writes** on these actions unless you intend to restore the records afterward:

- Do **not** submit **Add User** (`POST /api/admin/users`) — creates a persistent row in `tbl.USERS` that cannot log in without DBA SQL login provisioning and has no delete procedure.
- Do **not** confirm **Change Role** (`PATCH /api/admin/users/{username}/role`) or **Approve** a pending role request — changes live demo account roles (`srms_student`, `srms_ta`, etc.) and SQL role memberships (promoting `srms_guest` also leaves stale `GuestRole` membership).
- Do **not** save overwrites in **Gradebook** (`PUT /api/courses/{id}/grades`) — `sec.usp_AddGrade` resets `IsPublished = 0`, which will immediately hide that course's grade from `srms_student` until republished in SQL Server.
- Do **not** submit new live **Role Upgrade** requests (`POST /api/role-requests`) or **Attendance** saves (`PUT /api/courses/{id}/attendance`) unless testing deliberately.
