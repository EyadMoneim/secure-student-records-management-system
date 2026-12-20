# SRMS Submission 2 — Merged Project (With Attendance Update)

This package merges the original `SRMS_Submission 2.zip` baseline with the attendance update from `SRMS_Submission_2_With_Attendance_Update.zip`, preserves all existing features and the **Midnight and Champagne** design, and includes focused fixes discovered during verification.

## What Was Merged & Fixed

1. **Attendance UI (`SRMS_Design_Client/preview.py`)**
   - Applied the updated course selector, calendar date picker (defaulting to today, blocking future dates), past-date review/editing, live Present / Absent / Not recorded counters, and save flow via `sec.usp_SaveAttendanceRoster`.
   - **Fix:** Enabled cell editing on the attendance table (`setEditTriggers`) and locked Student ID, Full Name, and Classification columns as read-only so only the Attendance Status dropdown (`—`, `Present`, `Absent`) is editable. (Previously `table()` set `NoEditTriggers` and `attendance` never overrode it.)
   - **Fix:** Styled `QDateEdit` and popup `QCalendarWidget` in `QSS` to match the Midnight and Champagne palette (`#17294D`, `#D8B982`, `#FFFDF9`, `#E4ECF6`).
   - **Fix:** Reset `_attendance_course`, `_attendance_date`, and `_grades_course` on `Win.login()` to prevent stale state across user sessions.
   - **Fix:** Bound course picker selection by `CourseID` (`itemData`/`currentData`) instead of course name text, and skipped redundant reloads when date values do not change.
   - Security preserved: `SecretTable` still blocks Copy/Cut/Paste, Export stays blocked, no direct table access was added, and TA has no Grades screen.

2. **Database Migration (`SRMS_Database/10_Attendance_Daily_Migration.sql`)**
   - Added next to `01`..`09` in `SRMS_Database/`.
   - **Fix:** Added explicit `SET ANSI_NULLS ON`, `SET QUOTED_IDENTIFIER ON`, and companion indexed-computed-column `SET` options so the script succeeds in both SSMS and `sqlcmd` (which defaults `QUOTED_IDENTIFIER` to `OFF`).
   - **Fix:** Wrapped duplicate checking, column creation, unique index creation, and procedure updates inside one guarded batch so that if duplicate `(StudentID, CourseID, day)` rows exist, the script prints a diagnostic list of duplicates, raises `THROW 50200`, deletes nothing, and makes **no** schema or procedure changes even when run in SSMS without `sqlcmd -b`.
   - Aligned `sec.usp_SaveAttendanceRoster` to upsert safely (`WITH (UPDLOCK, HOLDLOCK)` + `PRIMARY KEY` on `@tbl`), match on `a.AttendanceDate = @Date`, and set `RecordedBy = USER_NAME()`.
   - Updated `sec.usp_RecordAttendance` to perform a safe daily upsert (preserving all role, clearance, No Write Down, and course-assignment checks, and setting `RecordedBy = USER_NAME()`). This prevents `08_Tests.sql` TEST 9c/10a from failing with Error 2601 on same-day runs after seeding.

3. **Fresh-Install Scripts Synced**
   - Updated `SRMS_Database/02_Tables.sql`, `SRMS_Database/04_Stored_Procedures.sql`, `SRMS_Database/07_Seed_Data.sql`, and `SRMS_Database/SRMS_Database_Full.sql` with `SET ANSI_NULLS ON; SET QUOTED_IDENTIFIER ON;`, `AttendanceDate AS CONVERT(DATE, DateRecorded) PERSISTED`, `UX_ATTENDANCE_Student_Course_Day`, and the updated attendance procedures so fresh installs and migrated databases match.
   - `SRMS_Database/SRMS.bak` is unchanged (original pre-migration backup).

4. **Cleanup**
   - Excluded duplicate `.venv/` folders, `__pycache__/`, `.vs/`, `.idea/`, `bin/`, `obj/`, `.DS_Store`, `__MACOSX/`, nested duplicate ZIPs (`SRMS_Database.zip`, `SRMS_Design_Client.zip`, `SRMS_Gui.zip`), and the 328 MB demo screen recording.

## Database Migration Steps (Existing `SRMS` Database or Restored `SRMS.bak`)

1. **Back up** the existing `SRMS` database.
2. Run `SRMS_Database/10_Attendance_Daily_Migration.sql` once against `SRMS` as `dbo` or `sysadmin`.
3. If Error `50200` is raised, duplicate `(StudentID, CourseID, day)` rows were detected and displayed. **Nothing was deleted or altered.** Review and resolve those duplicates manually while preserving accurate history, then rerun `10_Attendance_Daily_Migration.sql`.
4. Launch the client (`python preview.py` from `SRMS_Design_Client`, or `run_srms_gui.bat`).

> For a **fresh** database built from `SRMS_Database/SRMS_Database_Full.sql` (or `01`..`07`), daily uniqueness and the updated procedures are already included. Running `10_Attendance_Daily_Migration.sql` afterward is safe and idempotent.

## Known Minor Notes

- `SRMS_Design_Client/db.py` defaults to `ODBC Driver 18 for SQL Server` and `127.0.0.1,1433` (unchanged from both archives), while `run_srms_gui.bat` overrides them to `ODBC Driver 17 for SQL Server` and `.\SQLEXPRESS`, and `SRMS_Design_Client/README.md` documents Driver 17 / `.\SQLEXPRESS`.
- `SRMS_Gui` builds with `0 Error(s)` and 4 NuGet advisory warnings (`NU1903`) for transitive package `Microsoft.Bcl.Cryptography` `10.0.15`.
- `SRMS_Database/SRMS.bak` is the original pre-migration backup and requires running `10_Attendance_Daily_Migration.sql` after restore.
