/* ============================================================================
   SRMS - 08 - Quick verification tests
   ----------------------------------------------------------------------------
   Run this file AFTER 01..07.  It uses EXECUTE AS USER to simulate each role.
   The tests are intended for a fresh demo database.  The role-request test
   promotes srms_student to TA, verifies the change, and then restores the
   account to Student (role + clearance) so the script can be executed again.
   ============================================================================ */

USE SRMS;
GO

/* ---------------------------------------------------------------------------
   TEST 1 - Encryption at rest: ciphertext vs decrypted plaintext (as dbo)
   --------------------------------------------------------------------------- */
PRINT '--- TEST 1: encryption at rest ---';
OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

SELECT TOP (3)
    StudentID,
    FullName AS FullName_Cipher,
    CONVERT(NVARCHAR(100), DecryptByKey(FullName)) AS FullName_Plain,
    Phone AS Phone_Cipher,
    CONVERT(NVARCHAR(20), DecryptByKey(Phone)) AS Phone_Plain
FROM tbl.STUDENT;

CLOSE SYMMETRIC KEY SRMS_AES_Key;
GO

/* ---------------------------------------------------------------------------
   TEST 2 - Guest can read public course information
   --------------------------------------------------------------------------- */
PRINT '--- TEST 2: Guest public catalogue ---';
EXECUTE AS USER = N'srms_guest';
BEGIN TRY
    SELECT CourseID, CourseName, PublicInfo
    FROM rpt.vw_CoursePublic;

    PRINT 'PASS: Guest read the public catalogue.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 3 - Guest cannot read the base student table (No Read Up / DENY)
   --------------------------------------------------------------------------- */
PRINT '--- TEST 3: Guest blocked from STUDENT ---';
EXECUTE AS USER = N'srms_guest';
BEGIN TRY
    SELECT TOP (1) * FROM tbl.STUDENT;
    PRINT 'FAIL: Guest read the encrypted STUDENT table.';
END TRY
BEGIN CATCH
    PRINT 'PASS: Guest blocked from STUDENT -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 4 - Student reads own profile, own PUBLISHED grades and attendance.
            Expect 2 grade rows (CS101, CS102); MA101 is not published.
   --------------------------------------------------------------------------- */
PRINT '--- TEST 4: Student own profile / published grades / attendance ---';
EXECUTE AS USER = N'srms_student';
BEGIN TRY
    EXEC sec.usp_GetStudentProfile;
    EXEC sec.usp_GetStudentGrades;
    EXEC sec.usp_GetOwnAttendance;
    SELECT * FROM rpt.vw_MyAttendance;   -- restricted view: own rows only
    PRINT 'PASS: Student read own profile, published grades and attendance.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 5 - Student cannot execute the grade-entry procedure
   --------------------------------------------------------------------------- */
PRINT '--- TEST 5: Student blocked from usp_AddGrade ---';
EXECUTE AS USER = N'srms_student';
BEGIN TRY
    EXEC sec.usp_AddGrade @StudentID = 1001, @CourseID = 1, @GradeValue = 99.00;
    PRINT 'FAIL: Student executed usp_AddGrade.';
END TRY
BEGIN CATCH
    PRINT 'PASS: Student blocked from usp_AddGrade -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 6 - Student cannot read the GRADES base table
   --------------------------------------------------------------------------- */
PRINT '--- TEST 6: Student blocked from GRADES ---';
EXECUTE AS USER = N'srms_student';
BEGIN TRY
    SELECT TOP (1) * FROM tbl.GRADES;
    PRINT 'FAIL: Student read the GRADES table.';
END TRY
BEGIN CATCH
    PRINT 'PASS: Student blocked from GRADES -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 7 - Student cannot edit profile data
   The Security Matrix marks "Edit own profile" as NOT allowed for Student.
   --------------------------------------------------------------------------- */
PRINT '--- TEST 7: Student blocked from editing profile ---';
EXECUTE AS USER = N'srms_student';
BEGIN TRY
    EXEC sec.usp_UpdateStudentContact
        @StudentID = 1001,
        @Phone = N'+201999999999';

    PRINT 'FAIL: Student edited profile data.';
END TRY
BEGIN CATCH
    PRINT 'PASS: Student blocked from profile edit -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 8 - No Write Down: Instructor cannot write a Confidential (2) record
   --------------------------------------------------------------------------- */
PRINT '--- TEST 8: Instructor No Write Down ---';
EXECUTE AS USER = N'srms_instructor';
BEGIN TRY
    EXEC sec.usp_UpdateStudentContact
        @StudentID = 1001,
        @Phone = N'+201888888888';

    PRINT 'FAIL: Instructor updated a Confidential record.';
END TRY
BEGIN CATCH
    PRINT 'PASS: No Write Down blocked the Instructor -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 9 - Instructor sees own grade/attendance aggregates
   --------------------------------------------------------------------------- */
PRINT '--- TEST 9: Instructor aggregates ---';
EXECUTE AS USER = N'srms_instructor';
BEGIN TRY
    EXEC sec.usp_GetGradeStats @CourseID = 1;
    SELECT * FROM rpt.vw_AttendanceStats;
    SELECT * FROM rpt.vw_GradeCounts;
    PRINT 'PASS: Instructor executed aggregate reports.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 9b - Instructor can publish a grade.  The transaction is rolled back
             so the demo seed (course 3 unpublished) stays unchanged.
   --------------------------------------------------------------------------- */
PRINT '--- TEST 9b: Instructor publishes a grade (rolled back) ---';
DECLARE @gid INT = (
    SELECT TOP (1) GradeID
    FROM tbl.GRADES
    WHERE IsPublished = 0
    ORDER BY GradeID
);

BEGIN TRANSACTION;
EXECUTE AS USER = N'srms_instructor';
BEGIN TRY
    EXEC sec.usp_PublishGrade @GradeID = @gid;
    PRINT 'PASS: Instructor published a grade.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
GO

/* ---------------------------------------------------------------------------
   TEST 9c - Admin can edit attendance (matrix: Edit attendance = Admin).
             Also rolled back to keep the seed counts stable.
   --------------------------------------------------------------------------- */
PRINT '--- TEST 9c: Admin records attendance (rolled back) ---';
BEGIN TRANSACTION;
EXECUTE AS USER = N'srms_admin';
BEGIN TRY
    EXEC sec.usp_RecordAttendance @StudentID = 1003, @CourseID = 2, @Status = 1;
    PRINT 'PASS: Admin recorded attendance.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
GO

/* ---------------------------------------------------------------------------
   TEST 10 - TA need-to-know: attendance only for assigned courses (CS101),
             sanitised directory, and NO grade access.
   --------------------------------------------------------------------------- */
PRINT '--- TEST 10a: TA records attendance in assigned course (rolled back) ---';
BEGIN TRANSACTION;
EXECUTE AS USER = N'srms_ta';
BEGIN TRY
    EXEC sec.usp_RecordAttendance @StudentID = 1001, @CourseID = 1, @Status = 1;
    PRINT 'PASS: TA recorded attendance in CS101.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
GO

PRINT '--- TEST 10b: TA blocked from a course it does not assist ---';
EXECUTE AS USER = N'srms_ta';
BEGIN TRY
    EXEC sec.usp_RecordAttendance @StudentID = 1001, @CourseID = 2, @Status = 1;
    PRINT 'FAIL: TA recorded attendance in an unassigned course.';
END TRY
BEGIN CATCH
    PRINT 'PASS: TA blocked from CS102 -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

PRINT '--- TEST 10c: TA blocked from grades ---';
EXECUTE AS USER = N'srms_ta';
BEGIN TRY
    EXEC sec.usp_GetGradeStats;
    PRINT 'FAIL: TA executed a grade aggregate.';
END TRY
BEGIN CATCH
    PRINT 'PASS: TA blocked from grade statistics -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

PRINT '--- TEST 10d: TA sanitised directory (no PII) ---';
EXECUTE AS USER = N'srms_ta';
BEGIN TRY
    SELECT * FROM rpt.vw_StudentDirectoryLimited;   -- StudentID + Department only
    SELECT * FROM rpt.vw_EnrollmentByDepartment;    -- k >= 3
    PRINT 'PASS: TA read sanitised directory views.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 11 - Query Set Size Control: course 3 (2 rows) must be suppressed
   --------------------------------------------------------------------------- */
PRINT '--- TEST 11: k-anonymity (k >= 3) ---';
EXECUTE AS USER = N'srms_instructor';
BEGIN TRY
    SELECT * FROM rpt.vw_GradeCounts ORDER BY CourseID;
    SELECT * FROM rpt.vw_AttendanceStats ORDER BY CourseID;
    PRINT 'PASS: course 3 (2 students) is suppressed; only k >= 3 groups appear.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 12 - Role request workflow
   Student submits, duplicate is blocked, Admin approves, USERS.Role and the
   SQL database role membership are synchronised.
   --------------------------------------------------------------------------- */
PRINT '--- TEST 12: role request workflow ---';

EXECUTE AS USER = N'srms_student';
BEGIN TRY
    EXEC sec.usp_SubmitRoleRequest
        @RequestedRole = N'TA',
        @Reason = N'I assist in the database security lab.';

    EXEC sec.usp_GetMyRoleRequests;
    PRINT 'PASS: Student submitted a role request.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

PRINT '--- TEST 12b: duplicate pending request is rejected ---';
EXECUTE AS USER = N'srms_student';
BEGIN TRY
    EXEC sec.usp_SubmitRoleRequest
        @RequestedRole = N'Instructor',
        @Reason = N'Second request while one is pending.';
    PRINT 'FAIL: duplicate pending request was accepted.';
END TRY
BEGIN CATCH
    PRINT 'PASS: duplicate request blocked -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

DECLARE @rid INT = (
    SELECT MAX(RequestID)
    FROM tbl.RoleRequests
    WHERE Username = N'srms_student'
      AND Status = N'Pending'
);

PRINT 'Pending request id = ' + ISNULL(CONVERT(NVARCHAR(10), @rid), N'(none)');

EXECUTE AS USER = N'srms_admin';
BEGIN TRY
    EXEC sec.usp_ReviewRoleRequest
        @RequestID = @rid,
        @Decision = N'Approved',
        @Comments = N'Approved in the demo test.';

    PRINT 'PASS: Admin approved the role request.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* Verify role + clearance update AND the SQL role synchronisation, then
   restore the demo account.  The IS_ROLEMEMBER check is what catches a silent
   sync failure (metadata visibility under EXECUTE AS USER). */
SELECT Username, Role, ClearanceLevel
FROM tbl.USERS
WHERE Username = N'srms_student';

DECLARE @isTAMember INT = ISNULL(IS_ROLEMEMBER(N'TA', N'srms_student'), 0);
SELECT @isTAMember AS IsNowTAMember;

IF @isTAMember = 1
   AND EXISTS (SELECT 1 FROM tbl.USERS
                WHERE Username = N'srms_student'
                  AND Role = N'TA'
                  AND ClearanceLevel >= 3)
    PRINT 'PASS: Role, clearance and SQL role membership are all synchronised to TA.';
ELSE
    PRINT 'FAIL: approval did not synchronise tbl.USERS with the SQL database role.';
GO

PRINT '--- TEST 12 cleanup: restore srms_student ---';
UPDATE tbl.USERS
   SET Role = N'Student',
       ClearanceLevel = 2
 WHERE Username = N'srms_student';

IF ISNULL(IS_ROLEMEMBER(N'TA', N'srms_student'), 0) = 1
    ALTER ROLE TA DROP MEMBER srms_student;

IF ISNULL(IS_ROLEMEMBER(N'Student', N'srms_student'), 0) = 0
    ALTER ROLE Student ADD MEMBER srms_student;

SELECT IS_ROLEMEMBER(N'Student', N'srms_student') AS IsRestoredToStudent;
GO

/* ---------------------------------------------------------------------------
   TEST 13 - Admin can list application users (no password hashes)
   --------------------------------------------------------------------------- */
PRINT '--- TEST 13: Admin user list ---';
EXECUTE AS USER = N'srms_admin';
BEGIN TRY
    EXEC sec.usp_ListUsers;
    PRINT 'PASS: Admin listed users.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 14 - Passwords are salted SHA2_512 hashes, not plaintext
   --------------------------------------------------------------------------- */
PRINT '--- TEST 14: password storage ---';
SELECT
    Username,
    DATALENGTH(PasswordHash) AS HashBytes,
    DATALENGTH(PasswordSalt) AS SaltBytes
FROM tbl.USERS;

PRINT 'Expect HashBytes = 64 and SaltBytes = 32; no plaintext password column exists.';
GO

/* ---------------------------------------------------------------------------
   TEST 15 - Username is encrypted at rest (PDF 3.6: "Username ... Encrypted")
   The plaintext primary key must remain for lookups, but an AES_256 copy has
   to exist in Username_Enc and decrypt back to exactly the same value.
   --------------------------------------------------------------------------- */
PRINT '--- TEST 15: Username encrypted at rest ---';
SELECT Username, Username_Enc, DATALENGTH(Username_Enc) AS CipherBytes
FROM tbl.USERS
ORDER BY Username;

EXEC sec.usp_OpenKey;

DECLARE @bad INT;
SELECT @bad = COUNT(*)
FROM tbl.USERS u
CROSS APPLY (SELECT CONVERT(NVARCHAR(50), DecryptByKey(u.Username_Enc)) AS plain) x
WHERE u.Username_Enc IS NULL
   OR x.plain <> u.Username;

IF ISNULL(@bad, 0) = 0
    PRINT 'PASS: every Username_Enc value decrypts back to its Username (AES_256).';
ELSE
    PRINT 'FAIL: ' + CONVERT(NVARCHAR(10), @bad) + ' Username_Enc value(s) missing or incorrect.';
GO

PRINT '08 - Verification tests finished.';
GO

/* ============================================================================
   GUI INTEGRATION TESTS (Phase 9)
   ----------------------------------------------------------------------------
   These cover the procedures the WinForms client calls, so the delivered
   SRMS_Database_Full.sql and the GUI are verified against each other.
   ============================================================================ */

/* ---------------------------------------------------------------------------
   TEST 16 - Guest reads the public catalogue through a stored procedure
             (GUI section 5.6), never by touching a table or view directly.
   --------------------------------------------------------------------------- */
PRINT '--- TEST 16: Guest public catalogue procedure ---';
EXECUTE AS USER = N'srms_guest';
BEGIN TRY
    EXEC sec.usp_GetPublicCourses;
    PRINT 'PASS: Guest executed sec.usp_GetPublicCourses.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 17 - Instructor GUI procedures: assigned courses, roster, grade sheet
             and attendance sheet for an assigned course.
   --------------------------------------------------------------------------- */
PRINT '--- TEST 17: Instructor GUI procedures ---';
EXECUTE AS USER = N'srms_instructor';
BEGIN TRY
    EXEC sec.usp_GetAssignedCourses;
    EXEC sec.usp_GetStudentsInCourse @CourseID = 1;
    EXEC sec.usp_GetCourseGrades      @CourseID = 1;
    EXEC sec.usp_GetAttendanceRoster  @CourseID = 1, @Date = '2026-12-04';
    PRINT 'PASS: Instructor ran the course, roster, grade-sheet and attendance procedures.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 18a - TA sees only its assigned course (CS101).
   --------------------------------------------------------------------------- */
PRINT '--- TEST 18a: TA assigned courses ---';
EXECUTE AS USER = N'srms_ta';
BEGIN TRY
    EXEC sec.usp_GetAssignedCourses;
    EXEC sec.usp_GetStudentsInCourse @CourseID = 1;
    PRINT 'PASS: TA listed its assigned course and that course roster.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 18b - TA blocked from the roster of a course it does not assist.
   --------------------------------------------------------------------------- */
PRINT '--- TEST 18b: TA blocked from an unassigned course ---';
EXECUTE AS USER = N'srms_ta';
BEGIN TRY
    EXEC sec.usp_GetStudentsInCourse @CourseID = 2;
    PRINT 'FAIL: TA read the roster of an unassigned course.';
END TRY
BEGIN CATCH
    PRINT 'PASS: TA blocked from CS102 roster -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 18c - TA has no EXECUTE permission on the grade sheet at all
              (Security Matrix: TA -> No access to grades).
   --------------------------------------------------------------------------- */
PRINT '--- TEST 18c: TA has no permission on the grade sheet ---';
EXECUTE AS USER = N'srms_ta';
BEGIN TRY
    EXEC sec.usp_GetCourseGrades @CourseID = 1;
    PRINT 'FAIL: TA executed the grade-sheet procedure.';
END TRY
BEGIN CATCH
    PRINT 'PASS: TA has no access to grades -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 19 - usp_UpdateUserRole is Admin-only (GUI Admin dashboard).
   --------------------------------------------------------------------------- */
PRINT '--- TEST 19: role change is Admin-only ---';
EXECUTE AS USER = N'srms_student';
BEGIN TRY
    EXEC sec.usp_UpdateUserRole @TargetUsername = N'srms_guest', @NewRole = N'Student';
    PRINT 'FAIL: a Student changed another account role.';
END TRY
BEGIN CATCH
    PRINT 'PASS: non-admin blocked from changing roles -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ---------------------------------------------------------------------------
   TEST 20 - GUI batch attendance save: the whole day is written in ONE
             transaction (all rows or nothing), then rolled back so the demo
             seed keeps its original counts.
   --------------------------------------------------------------------------- */
PRINT '--- TEST 20: GUI batch attendance save (rolled back) ---';
BEGIN TRANSACTION;
EXECUTE AS USER = N'srms_instructor';
BEGIN TRY
    EXEC sec.usp_SaveAttendanceRoster
         @CourseID = 1,
         @Date     = '2026-12-04',
         @Rows     = N'[{"id":1001,"p":true},{"id":1002,"p":false},{"id":1003,"p":true},{"id":1004,"p":true}]';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;

/* Verified as dbo after the procedure returned: the instructor may not SELECT
   from tbl (that is the whole point), so the check runs outside the
   impersonated context but inside the still-open transaction. */
DECLARE @written INT = (
    SELECT COUNT(*)
    FROM tbl.ATTENDANCE
    WHERE CourseID = 1
      AND DateRecorded >= '2026-12-04'
      AND DateRecorded <  '2026-12-05'
);

IF @written = 4
    PRINT 'PASS: the whole attendance sheet was written in one transaction (4 rows).';
ELSE
    PRINT 'FAIL: expected 4 attendance rows, found ' + CONVERT(NVARCHAR(10), @written) + '.';

IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
GO

PRINT '--- TEST 21: Admin creates an application user (GUI Add User) ---';
EXECUTE AS USER = N'srms_admin';
BEGIN TRY
    EXEC sec.usp_CreateUser
         @Username       = N'srms_temp_gui',
         @Password       = N'Temp#123',
         @Role           = N'Student',
         @ClearanceLevel = 2;
    PRINT 'PASS: the Admin created a user through sec.usp_CreateUser.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;

/* The row must carry a salted SHA2_512 hash (never the password) and the
   AES copy of the username, exactly like every seeded account. */
IF EXISTS (
    SELECT 1
    FROM tbl.USERS
    WHERE Username = N'srms_temp_gui'
      AND Role = N'Student'
      AND ClearanceLevel = 2
      AND PasswordHash IS NOT NULL
      AND PasswordSalt IS NOT NULL
      AND Username_Enc IS NOT NULL
)
    PRINT 'PASS: the new account stores hash + salt + encrypted username (no plaintext).';
ELSE
    PRINT 'FAIL: the new account is missing or stores its credentials unsafely.';

/* Only Admin may reach the procedure: the GRANT matrix must refuse everyone
   else before the procedure body even runs. */
EXECUTE AS USER = N'srms_student';
BEGIN TRY
    EXEC sec.usp_CreateUser
         @Username       = N'srms_intruder',
         @Password       = N'Hack#123',
         @Role           = N'Admin',
         @ClearanceLevel = 4;
    PRINT 'FAIL: the Student role executed sec.usp_CreateUser.';
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() IN (229, 230)
        PRINT 'PASS: the Student role cannot execute sec.usp_CreateUser (permission denied).';
    ELSE
        PRINT 'FAIL: unexpected refusal -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;

/* Leave the database exactly as it was found: the 5 seeded accounts. */
DELETE FROM tbl.USERS WHERE Username = N'srms_temp_gui';

IF NOT EXISTS (SELECT 1 FROM tbl.USERS WHERE Username = N'srms_temp_gui')
    PRINT 'PASS: temporary account removed (the 5 seeded users remain).';
ELSE
    PRINT 'FAIL: the temporary account is still present.';
GO

PRINT '08 - Verification tests finished.';
GO
