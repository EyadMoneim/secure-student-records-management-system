/* ============================================================================
   SRMS - 06 - Roles, logins, database users and permission matrix
   ----------------------------------------------------------------------------
   Defence in depth:
     * application roles receive only EXECUTE on the procedures and SELECT on
       the sanitised views;
     * direct SELECT/INSERT/UPDATE/DELETE on schema tbl is DENIED;
     * ownership chaining lets the dbo-owned procedures/views read the tables;
     * the procedures themselves check role + clearance before every action.
   ============================================================================ */

USE SRMS;
GO

/* ---------------------------------------------------------------------------
   1. SQL Server database roles
       NOTE on the Guest role name: SQL Server ships with a built-in database
       principal literally named "guest" (a user, case-insensitively unique in
       sys.database_principals), and it can neither be renamed nor dropped.
       CREATE ROLE Guest therefore fails with error 15023.  The Guest
       application role is created as "GuestRole" instead.  Only the SQL role
       name changes - the application-level role value stored in
       tbl.USERS.Role stays 'Guest', exactly as the project matrix requires.
       Every statement is guarded so the whole file can be re-run.
   --------------------------------------------------------------------------- */
IF DATABASE_PRINCIPAL_ID(N'Admin') IS NULL CREATE ROLE Admin;
GO
IF DATABASE_PRINCIPAL_ID(N'Instructor') IS NULL CREATE ROLE Instructor;
GO
IF DATABASE_PRINCIPAL_ID(N'TA') IS NULL CREATE ROLE TA;
GO
IF DATABASE_PRINCIPAL_ID(N'Student') IS NULL CREATE ROLE Student;
GO
IF DATABASE_PRINCIPAL_ID(N'GuestRole') IS NULL CREATE ROLE GuestRole;
GO

/* ---------------------------------------------------------------------------
   2. Server logins (demo accounts)
      Change the passwords before using this outside a lab.
   --------------------------------------------------------------------------- */
USE master;
GO
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'srms_admin')
    CREATE LOGIN srms_admin
        WITH PASSWORD = N'Admin#123', CHECK_POLICY = OFF, CHECK_EXPIRATION = OFF;
GO
GRANT ALTER ANY LOGIN TO srms_admin WITH GRANT OPTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'srms_instructor')
    CREATE LOGIN srms_instructor
        WITH PASSWORD = N'Instr#123', CHECK_POLICY = OFF, CHECK_EXPIRATION = OFF;
GO
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'srms_ta')
    CREATE LOGIN srms_ta
        WITH PASSWORD = N'TA#123', CHECK_POLICY = OFF, CHECK_EXPIRATION = OFF;
GO
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'srms_student')
    CREATE LOGIN srms_student
        WITH PASSWORD = N'Stud#123', CHECK_POLICY = OFF, CHECK_EXPIRATION = OFF;
GO
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'srms_guest')
    CREATE LOGIN srms_guest
        WITH PASSWORD = N'Guest#123', CHECK_POLICY = OFF, CHECK_EXPIRATION = OFF;
GO

/* ---------------------------------------------------------------------------
   3. Database users mapped to the logins
   --------------------------------------------------------------------------- */
USE SRMS;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'srms_admin')
    CREATE USER srms_admin FOR LOGIN srms_admin;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'srms_instructor')
    CREATE USER srms_instructor FOR LOGIN srms_instructor;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'srms_ta')
    CREATE USER srms_ta FOR LOGIN srms_ta;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'srms_student')
    CREATE USER srms_student FOR LOGIN srms_student;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'srms_guest')
    CREATE USER srms_guest FOR LOGIN srms_guest;
GO

/* ---------------------------------------------------------------------------
   4. Role membership
   --------------------------------------------------------------------------- */
IF ISNULL(IS_ROLEMEMBER(N'Admin', N'srms_admin'), 0) = 0
    ALTER ROLE Admin ADD MEMBER srms_admin;
GO
IF ISNULL(IS_ROLEMEMBER(N'Instructor', N'srms_instructor'), 0) = 0
    ALTER ROLE Instructor ADD MEMBER srms_instructor;
GO
IF ISNULL(IS_ROLEMEMBER(N'TA', N'srms_ta'), 0) = 0
    ALTER ROLE TA ADD MEMBER srms_ta;
GO
IF ISNULL(IS_ROLEMEMBER(N'Student', N'srms_student'), 0) = 0
    ALTER ROLE Student ADD MEMBER srms_student;
GO
IF ISNULL(IS_ROLEMEMBER(N'GuestRole', N'srms_guest'), 0) = 0
    ALTER ROLE GuestRole ADD MEMBER srms_guest;
GO

/* ---------------------------------------------------------------------------
   5. AES key access
      Users do NOT receive CONTROL on the certificate.  They may only:
        * execute sec.usp_OpenKey, which opens the key under EXECUTE AS OWNER;
        * see the key definition (required by the encryption functions).
      The open key is session-scoped and is used by the calling procedure.
   --------------------------------------------------------------------------- */
GRANT EXECUTE ON sec.usp_OpenKey TO Admin, Instructor, TA, Student;
GRANT VIEW DEFINITION ON SYMMETRIC KEY::SRMS_AES_Key
    TO Admin, Instructor, TA, Student;
GO

/* ---------------------------------------------------------------------------
   6. Current-user security view and helper functions
   --------------------------------------------------------------------------- */
GRANT SELECT ON rpt.vw_CurrentUserSecurity
    TO Admin, Instructor, TA, Student, GuestRole;
GO
GRANT EXECUTE ON sec.fn_CurrentRole
    TO Admin, Instructor, TA, Student, GuestRole;
GO
GRANT EXECUTE ON sec.fn_CurrentClearance
    TO Admin, Instructor, TA, Student, GuestRole;
GO
GRANT EXECUTE ON sec.fn_CanRead
    TO Admin, Instructor, TA, Student, GuestRole;
GO
GRANT EXECUTE ON sec.fn_CanWrite
    TO Admin, Instructor, TA, Student, GuestRole;
GO
GRANT EXECUTE ON sec.fn_RoleRank
    TO Admin, Instructor, TA, Student, GuestRole;
GO
GRANT EXECUTE ON sec.fn_IsCourseStaff
    TO Admin, Instructor, TA, Student, GuestRole;
GO

/* ---------------------------------------------------------------------------
   7. Reporting view grants
   --------------------------------------------------------------------------- */
GRANT SELECT ON rpt.vw_CoursePublic
    TO Admin, Instructor, TA, Student, GuestRole;
GO

/* Student-restricted view: own attendance rows only. */
GRANT SELECT ON rpt.vw_MyAttendance
    TO Student;
GO

GRANT SELECT ON rpt.vw_StudentDirectoryLimited
    TO Admin, Instructor, TA;
GO

GRANT SELECT ON rpt.vw_EnrollmentByDepartment
    TO Admin, Instructor, TA;
GO

GRANT SELECT ON rpt.vw_AttendanceStats
    TO Admin, Instructor, TA;
GO

GRANT SELECT ON rpt.vw_GradeCounts
    TO Admin, Instructor;
GO

/* ---------------------------------------------------------------------------
   8. Procedure grants (least privilege)
   --------------------------------------------------------------------------- */

/* Admin: all security procedures and all reporting views. */
GRANT EXECUTE ON SCHEMA::sec TO Admin;
GRANT SELECT  ON SCHEMA::rpt TO Admin;

/* Needed by usp_ReviewRoleRequest to move a user between the five SRMS roles.
   Per-role GRANT ALTER ON ROLE::... works for the four lower roles, but SQL
   Server silently ignores a self-grant (GRANT ALTER ON ROLE::Admin TO Admin),
   so a promotion to Admin could not be applied.  Admin is already the trusted
   administrative principal of this database, therefore it receives the
   database-wide ALTER ANY ROLE.  In a production system the membership change
   would instead be performed by a dedicated provisioning account. */
GRANT ALTER ANY ROLE TO Admin;
GRANT ALTER ANY USER TO Admin;
GO

/* Instructor */
GRANT EXECUTE ON sec.usp_Authenticate          TO Instructor;
GRANT EXECUTE ON sec.usp_ChangePassword        TO Instructor;
GRANT EXECUTE ON sec.usp_GetStudentProfile     TO Instructor;
GRANT EXECUTE ON sec.usp_UpdateStudentContact  TO Instructor; -- blocked by No Write Down
GRANT EXECUTE ON sec.usp_GetStudentGrades      TO Instructor;
GRANT EXECUTE ON sec.usp_AddGrade              TO Instructor;
GRANT EXECUTE ON sec.usp_PublishGrade          TO Instructor;
GRANT EXECUTE ON sec.usp_RecordAttendance      TO Instructor;
GRANT EXECUTE ON sec.usp_GetAttendanceSummary  TO Instructor;
GRANT EXECUTE ON sec.usp_GetGradeStats         TO Instructor;
GRANT EXECUTE ON sec.usp_SubmitRoleRequest     TO Instructor;
GRANT EXECUTE ON sec.usp_GetMyRoleRequests     TO Instructor;
/* GUI integration (Phase 9) */
GRANT EXECUTE ON sec.usp_GetAssignedCourses    TO Instructor;
GRANT EXECUTE ON sec.usp_GetStudentsInCourse   TO Instructor;
GRANT EXECUTE ON sec.usp_GetCourseGrades       TO Instructor;
GRANT EXECUTE ON sec.usp_GetAttendanceRoster   TO Instructor;
GRANT EXECUTE ON sec.usp_SaveAttendanceRoster  TO Instructor;
GO

/* TA: attendance only, and only for assigned courses (checked inside). */
GRANT EXECUTE ON sec.usp_Authenticate          TO TA;
GRANT EXECUTE ON sec.usp_ChangePassword        TO TA;
GRANT EXECUTE ON sec.usp_GetStudentProfile     TO TA;
GRANT EXECUTE ON sec.usp_RecordAttendance      TO TA;
GRANT EXECUTE ON sec.usp_GetAttendanceSummary  TO TA;
GRANT EXECUTE ON sec.usp_SubmitRoleRequest     TO TA;
GRANT EXECUTE ON sec.usp_GetMyRoleRequests     TO TA;
/* GUI integration (Phase 9).  NOTE: no usp_GetCourseGrades for the TA -
   the Security Matrix gives the TA no access to grades at all. */
GRANT EXECUTE ON sec.usp_GetAssignedCourses    TO TA;
GRANT EXECUTE ON sec.usp_GetStudentsInCourse   TO TA;
GRANT EXECUTE ON sec.usp_GetAttendanceRoster   TO TA;
GRANT EXECUTE ON sec.usp_SaveAttendanceRoster  TO TA;
GO

/* Student */
GRANT EXECUTE ON sec.usp_Authenticate          TO Student;
GRANT EXECUTE ON sec.usp_ChangePassword        TO Student;
GRANT EXECUTE ON sec.usp_GetStudentProfile     TO Student;
/* No usp_UpdateStudentContact for Student: Security Matrix says
   "Edit own profile" is NOT allowed for the Student role. */
GRANT EXECUTE ON sec.usp_GetStudentGrades      TO Student;
GRANT EXECUTE ON sec.usp_GetOwnAttendance      TO Student;
GRANT EXECUTE ON sec.usp_SubmitRoleRequest     TO Student;
GRANT EXECUTE ON sec.usp_GetMyRoleRequests     TO Student;
GO

/* Guest: public catalogue + authentication only. */
GRANT EXECUTE ON sec.usp_Authenticate   TO GuestRole;
GRANT EXECUTE ON sec.usp_GetPublicCourses TO GuestRole;
GO

/* ---------------------------------------------------------------------------
   8b. Explicit REVOKE
       PUBLIC has no permission on these objects by default (they are owned by
       dbo).  These statements make that explicit and remove any accidental
       PUBLIC grant, completing the GRANT / REVOKE / DENY matrix.
   --------------------------------------------------------------------------- */
REVOKE SELECT  ON SCHEMA::tbl FROM PUBLIC;
REVOKE SELECT  ON rpt.vw_StudentDirectoryLimited FROM PUBLIC;
REVOKE SELECT  ON rpt.vw_AttendanceStats        FROM PUBLIC;
REVOKE EXECUTE ON sec.usp_GetStudentProfile     FROM PUBLIC;
REVOKE EXECUTE ON sec.usp_GetGradeStats         FROM PUBLIC;
GO

/* ---------------------------------------------------------------------------
   9. Deny direct table access.
      Because the procedures and views are owned by dbo (the same owner as the
      tables), ownership chaining still works, but ad-hoc table access is not.
   --------------------------------------------------------------------------- */
DENY SELECT, INSERT, UPDATE, DELETE ON SCHEMA::tbl TO Admin;
GO
DENY SELECT, INSERT, UPDATE, DELETE ON SCHEMA::tbl TO Instructor;
GO
DENY SELECT, INSERT, UPDATE, DELETE ON SCHEMA::tbl TO TA;
GO
DENY SELECT, INSERT, UPDATE, DELETE ON SCHEMA::tbl TO Student;
GO
DENY SELECT, INSERT, UPDATE, DELETE ON SCHEMA::tbl TO GuestRole;
GO

PRINT '06 - Roles, logins, users and permission matrix created.';
GO
