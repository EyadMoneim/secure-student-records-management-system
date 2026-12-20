# SRMS - Midnight and Champagne (live)

The design preview of the Secure Student Records Management System,
**wired to the real SRMS database**.  Every number, name, grade and
attendance row on screen comes from SQL Server through `sec.usp_*`
procedures - there is no sample data left.

## Requirements

* Windows, Python 3.12+
* ODBC Driver 17 for SQL Server (installed with SSMS / SQL Server)
* `pip install PySide6 pyodbc`
* The SRMS database restored from `SRMS.bak` (or built with
  `SRMS_Database_Full.sql`)

## Run

```bat
cd design_preview_v4
python preview.py            % click through, sign in
python preview.py --shots    % render screenshots/ + FINAL_DESIGN_OVERVIEW.png
python test_db.py            % 39 checks: every role, happy and denied
```

## Sign in (seeded demo accounts)

| Username          | Password    | Role       |
|-------------------|-------------|------------|
| `srms_admin`      | `Admin#123` | Admin      |
| `srms_instructor` | `Instr#123` | Instructor |
| `srms_ta`         | `TA#123`    | TA         |
| `srms_student`    | `Stud#123`  | Student    |
| `srms_guest`      | `Guest#123` | Guest      |

## Database connection

`db.py` builds the connection string exactly like the WinForms client:

```python
DRIVER   = "ODBC Driver 17 for SQL Server"
SERVER   = os.environ.get("SRMS_SERVER")   or r".\SQLEXPRESS"
DATABASE = os.environ.get("SRMS_DATABASE") or "SRMS"
```

* **There is no stored username/password.**  The credentials typed at the
  login screen ARE the SQL login, so the database enforces RBAC per call.
* Another machine / instance:
  * `setx SRMS_SERVER "YOURSERVER\SQLEXPRESS"` (restart the shell), or
  * change the default in `db.py`.

## The three rules (mirrors `SRMS.Gui\Db.cs`)

1. Every operation goes through a stored procedure (`sec.usp_*`); the
   client never reads or writes a table.
2. The connection opens with the logged-in user's own SQL login, so
   GRANT / DENY and clearance checks apply to every call.
3. Errors are translated before they reach the UI: refused login ->
   "Invalid username or password", `Access denied` / 229 -> shown as a
   refusal, THROW >= 50000 -> the procedure's own message (safe to show),
   server down -> a generic sentence.

## Files

| File               | Purpose                                            |
|--------------------|----------------------------------------------------|
| `preview.py`       | The application (PySide6), design + live data      |
| `db.py`            | Connection, session and procedure helpers          |
| `test_db.py`       | 39 database checks for all five roles              |
| `chevron.svg`      | Combo-box arrow                                    |
| `fonts/`           | Inter + Lora                                       |
| `screenshots/`     | Rendered by `--shots` (live data)                  |

## What each role sees (live)

* **Admin** - accounts, enrollment, pending requests, users-by-role
  donut, add user, change role, approve / deny requests.
* **Instructor** - assigned courses, grade distribution, class average,
  attendance by session, editable gradebook (`usp_AddGrade`).
* **TA** - assigned course only, attendance rosters and trends.
  The database refuses every grades call for this role.
* **Student** - own published grades, own attendance, decrypted profile
  (`usp_GetStudentProfile`), role-upgrade requests.
* **Guest** - the public catalogue and nothing else.
