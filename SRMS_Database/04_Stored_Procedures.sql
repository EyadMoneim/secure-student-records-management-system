USE SRMS;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ---------------------------------------------------------------------------
   Key-opening helper.
   EXECUTE AS OWNER is the only safe place that opens the AES key: the caller
   never receives CONTROL on the certificate or any key permission.  An open
   symmetric key is session-scoped, so it remains open when this procedure
   returns and the calling procedure can use EncryptByKey / DecryptByKey.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_OpenKey
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;
END;
GO

/* ============================================================================
   STUDENT procedures
   ============================================================================ */

/* ---------------------------------------------------------------------------
   Add a student (Admin only, trusted principal).
   StudentID is generated once and the encrypted copy is stored beside it.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_AddStudent
    @FullName       NVARCHAR(100),
    @Email          NVARCHAR(100),
    @Phone          NVARCHAR(20),
    @DOB            DATE,
    @Department     NVARCHAR(50),
    @ClearanceLevel INT = 2,
    @UserName       NVARCHAR(50) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(sec.fn_CurrentRole(), N'') <> N'Admin'
        THROW 50001, 'Access denied: only Admin can create student records.', 1;

    IF @FullName IS NULL OR @Email IS NULL OR @Phone IS NULL
       OR @DOB IS NULL OR @Department IS NULL
        THROW 50004, 'FullName, Email, Phone, DOB and Department are required.', 1;

    IF @ClearanceLevel IS NULL OR @ClearanceLevel < 2 OR @ClearanceLevel > 4
        THROW 50002, 'Invalid student clearance level (allowed: 2..4).', 1;

    IF @UserName IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM tbl.USERS WHERE Username = @UserName)
        THROW 50003, 'The linked USERS account does not exist.', 1;

    DECLARE @sid INT;
    SELECT @sid = NEXT VALUE FOR tbl.seq_StudentID;

    EXEC sec.usp_OpenKey;

    INSERT INTO tbl.STUDENT
        (StudentID, StudentID_Enc, FullName, Email, Phone, DOB,
         Department, ClearanceLevel, UserName)
    VALUES
        (@sid,
         EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), @sid)),
         EncryptByKey(Key_GUID(N'SRMS_AES_Key'), @FullName),
         EncryptByKey(Key_GUID(N'SRMS_AES_Key'), @Email),
         EncryptByKey(Key_GUID(N'SRMS_AES_Key'), @Phone),
         EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(10), @DOB, 120)),
         @Department,
         @ClearanceLevel,
         @UserName);

    CLOSE SYMMETRIC KEY SRMS_AES_Key;

    SELECT @sid AS NewStudentID;
END;
GO

/* ---------------------------------------------------------------------------
   Read a student profile.
   Allowed: the student themself, any Instructor, or Admin.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_GetStudentProfile
    @StudentID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @StudentID IS NULL
    BEGIN
        SELECT @StudentID = StudentID
        FROM tbl.STUDENT
        WHERE UserName = USER_NAME();
    END

    IF @StudentID IS NULL
        THROW 50010, 'Student record not found for the current user.', 1;

    IF NOT (
        EXISTS (SELECT 1 FROM tbl.STUDENT
                WHERE StudentID = @StudentID AND UserName = USER_NAME())
        OR (@role = N'Instructor' AND @clr >= 2)
        OR (@role = N'TA' AND @clr >= 2 AND EXISTS (
                /* Need-to-know: the student must be registered in a course
                   (grade or attendance row) that this TA assists. */
                SELECT 1
                FROM (
                    SELECT CourseID FROM tbl.GRADES     WHERE StudentID = @StudentID
                    UNION
                    SELECT CourseID FROM tbl.ATTENDANCE WHERE StudentID = @StudentID
                ) AS e
                WHERE sec.fn_IsCourseStaff(e.CourseID) = 1
            ))
        OR (@role = N'Admin' AND @clr >= 4)
    )
        THROW 50011, 'Access denied: No Read Up / need-to-know violation.', 1;

    EXEC sec.usp_OpenKey;

    SELECT
        StudentID,
        CONVERT(NVARCHAR(20),  DecryptByKey(StudentID_Enc)) AS StudentNumber,
        CONVERT(NVARCHAR(100), DecryptByKey(FullName))      AS FullName,
        CONVERT(NVARCHAR(100), DecryptByKey(Email))         AS Email,
        CONVERT(NVARCHAR(20),  DecryptByKey(Phone))         AS Phone,
        CONVERT(DATE, CONVERT(NVARCHAR(10), DecryptByKey(DOB))) AS DOB,
        Department,
        ClearanceLevel
    FROM tbl.STUDENT
    WHERE StudentID = @StudentID;

    CLOSE SYMMETRIC KEY SRMS_AES_Key;
END;
GO

/* ---------------------------------------------------------------------------
   Update a student's contact data.
   Admin manages student records.  Instructor/TA are granted EXECUTE only so
   that the MLS No Write Down rule can reject their attempt (classification 2
   is lower than their clearance 3).  Students may NOT edit profile data
   (Security Matrix: Edit own profile = Student is not allowed).
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_UpdateStudentContact
    @StudentID INT,
    @Email     NVARCHAR(100) = NULL,
    @Phone     NVARCHAR(20)  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @isSelf BIT = CASE WHEN EXISTS (
        SELECT 1 FROM tbl.STUDENT
        WHERE StudentID = @StudentID AND UserName = USER_NAME()
    ) THEN 1 ELSE 0 END;

    IF @role NOT IN (N'Admin', N'Instructor', N'TA')
        THROW 50020, 'Access denied: students cannot edit profile data; contact the Admin.', 1;

    IF @role <> N'Admin' AND ISNULL(sec.fn_CanWrite(2), 0) = 0
        THROW 50021, 'Access denied: No Write Down violation (Confidential record).', 1;

    IF @role <> N'Admin' AND @isSelf = 0
        THROW 50024, 'Access denied: only the record owner or an Admin can update this profile.', 1;

    IF @Email IS NULL AND @Phone IS NULL
        THROW 50022, 'Nothing to update.', 1;

    IF NOT EXISTS (SELECT 1 FROM tbl.STUDENT WHERE StudentID = @StudentID)
        THROW 50023, 'Student does not exist.', 1;

    EXEC sec.usp_OpenKey;

    UPDATE tbl.STUDENT
       SET Email = CASE WHEN @Email IS NULL THEN Email
                        ELSE EncryptByKey(Key_GUID(N'SRMS_AES_Key'), @Email) END,
           Phone = CASE WHEN @Phone IS NULL THEN Phone
                        ELSE EncryptByKey(Key_GUID(N'SRMS_AES_Key'), @Phone) END
     WHERE StudentID = @StudentID;

    CLOSE SYMMETRIC KEY SRMS_AES_Key;
END;
GO

/* ---------------------------------------------------------------------------
   Read a student's grades.
   Student: own PUBLISHED grades only (trusted declassification).
   Instructor: only students enrolled in a course the instructor teaches.
   Admin: all.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_GetStudentGrades
    @StudentID INT = NULL,
    @CourseID  INT = NULL          -- optional filter used by the GUI grade grid
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @StudentID IS NULL
        SELECT @StudentID = StudentID
        FROM tbl.STUDENT
        WHERE UserName = USER_NAME();

    IF @StudentID IS NULL
        THROW 50040, 'Student record not found for the current user.', 1;

    IF NOT (
        EXISTS (SELECT 1 FROM tbl.STUDENT
                WHERE StudentID = @StudentID AND UserName = USER_NAME())
        OR (@role = N'Admin' AND @clr >= 4)
        OR (@role = N'Instructor' AND @clr >= 3 AND EXISTS (
                SELECT 1
                FROM tbl.GRADES g
                JOIN tbl.COURSE c ON c.CourseID = g.CourseID
                JOIN tbl.INSTRUCTOR i ON i.InstructorID = c.InstructorID
                WHERE g.StudentID = @StudentID
                  AND i.UserName = USER_NAME()
            ))
    )
        THROW 50041, 'Access denied: No Read Up / need-to-know violation.', 1;

    EXEC sec.usp_OpenKey;

    SELECT
        g.GradeID,
        g.CourseID,
        c.CourseName,
        CONVERT(DECIMAL(5,2),
                CONVERT(NVARCHAR(20), DecryptByKey(g.GradeValue))) AS GradeValue,
        g.DateEntered,
        g.IsPublished,
        g.PublishedAt
    FROM tbl.GRADES g
    JOIN tbl.COURSE c ON c.CourseID = g.CourseID
    WHERE g.StudentID = @StudentID
      AND (@CourseID IS NULL OR g.CourseID = @CourseID)
      AND (@role <> N'Instructor' OR EXISTS (
            SELECT 1
            FROM tbl.COURSE c2
            JOIN tbl.INSTRUCTOR i2 ON i2.InstructorID = c2.InstructorID
            WHERE c2.CourseID = g.CourseID
              AND i2.UserName = USER_NAME()
          ))
      /* A student sees only grades that an Instructor has published. */
      AND (@role <> N'Student' OR g.IsPublished = 1)
    ORDER BY g.DateEntered DESC;

    CLOSE SYMMETRIC KEY SRMS_AES_Key;
END;
GO

/* ============================================================================
   INSTRUCTOR / TA procedures
   ============================================================================ */

/* ---------------------------------------------------------------------------
   Enter a grade (Instructor for own courses, or Admin as trusted principal).
   Secret level = 3.  A new grade is unpublished until usp_PublishGrade runs.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_AddGrade
    @StudentID  INT,
    @CourseID   INT,
    @GradeValue DECIMAL(5,2)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @role NOT IN (N'Admin', N'Instructor')
       OR (@role = N'Instructor' AND @clr < 3)
        THROW 50030, 'Access denied: only an Instructor (clearance >= 3) or Admin can enter grades.', 1;

    IF ISNULL(sec.fn_CanWrite(3), 0) = 0
        THROW 50031, 'Access denied: No Write Down violation (Secret grade record).', 1;

    IF NOT EXISTS (SELECT 1 FROM tbl.COURSE WHERE CourseID = @CourseID)
        THROW 50036, 'Course does not exist.', 1;

    IF @role = N'Instructor' AND NOT EXISTS (
        SELECT 1
        FROM tbl.COURSE c
        JOIN tbl.INSTRUCTOR i ON i.InstructorID = c.InstructorID
        WHERE c.CourseID = @CourseID
          AND i.UserName = USER_NAME()
    )
        THROW 50032, 'Access denied: the instructor is not assigned to this course.', 1;

    IF @GradeValue IS NULL
        THROW 50035, 'GradeValue is required.', 1;

    IF @GradeValue < 0 OR @GradeValue > 100
        THROW 50033, 'GradeValue must be between 0 and 100.', 1;

    IF NOT EXISTS (SELECT 1 FROM tbl.STUDENT WHERE StudentID = @StudentID)
        THROW 50034, 'Student does not exist.', 1;

    EXEC sec.usp_OpenKey;

    DECLARE @cipher VARBINARY(256) =
        EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), @GradeValue));

    /* Upsert: the GUI "Save grade" may create OR correct a mark.
       Correcting a mark WITHDRAWS it from the student until an Instructor
       publishes the new value, so a stale grade is never left visible. */
    IF EXISTS (SELECT 1 FROM tbl.GRADES
               WHERE StudentID = @StudentID AND CourseID = @CourseID)
        UPDATE tbl.GRADES
           SET GradeValue  = @cipher,
               DateEntered = GETDATE(),
               EnteredBy   = USER_NAME(),
               IsPublished = 0,
               PublishedAt = NULL
         WHERE StudentID = @StudentID AND CourseID = @CourseID;
    ELSE
        INSERT INTO tbl.GRADES (StudentID, CourseID, GradeValue, EnteredBy, IsPublished)
        VALUES
            (@StudentID,
             @CourseID,
             @cipher,
             USER_NAME(),
             0);   -- unpublished until usp_PublishGrade is called

    CLOSE SYMMETRIC KEY SRMS_AES_Key;
END;
GO

/* ---------------------------------------------------------------------------
   Publish a grade so the student can see it.
   Admin (trusted) or the Instructor who teaches the course.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_PublishGrade
    @GradeID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);
    DECLARE @courseID INT;

    IF @role NOT IN (N'Admin', N'Instructor')
       OR (@role = N'Instructor' AND @clr < 3)
        THROW 50037, 'Access denied: only an Instructor (clearance >= 3) or Admin can publish grades.', 1;

    SELECT @courseID = CourseID
    FROM tbl.GRADES
    WHERE GradeID = @GradeID;

    IF @courseID IS NULL
        THROW 50038, 'Grade does not exist.', 1;

    IF @role = N'Instructor' AND sec.fn_IsCourseStaff(@courseID) = 0
        THROW 50039, 'Access denied: the instructor is not assigned to this course.', 1;

    UPDATE tbl.GRADES
       SET IsPublished = 1,
           PublishedAt = GETDATE()
     WHERE GradeID = @GradeID;
END;
GO

/* ---------------------------------------------------------------------------
   Record attendance (Admin, Instructor or TA, clearance >= 3).
   Admin: trusted principal, every course.
   Instructor: only own courses.  TA: only courses in tbl.TA_COURSE.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_RecordAttendance
    @StudentID INT,
    @CourseID  INT,
    @Status    BIT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @role NOT IN (N'Admin', N'Instructor', N'TA') OR @clr < 3
        THROW 50050, 'Access denied: only Admin/Instructor/TA with clearance >= 3 can record attendance.', 1;

    IF @Status IS NULL
        THROW 50054, 'Status is required (1 = present, 0 = absent).', 1;

    IF ISNULL(sec.fn_CanWrite(3), 0) = 0
        THROW 50051, 'Access denied: No Write Down violation (Secret attendance record).', 1;

    IF @role = N'Instructor' AND NOT EXISTS (
        SELECT 1
        FROM tbl.COURSE c
        JOIN tbl.INSTRUCTOR i ON i.InstructorID = c.InstructorID
        WHERE c.CourseID = @CourseID
          AND i.UserName = USER_NAME()
    )
        THROW 50052, 'Access denied: the instructor is not assigned to this course.', 1;

    IF @role = N'TA' AND NOT EXISTS (
        SELECT 1
        FROM tbl.TA_COURSE tc
        WHERE tc.CourseID = @CourseID
          AND tc.Username = USER_NAME()
    )
        THROW 50055, 'Access denied: the TA is not assigned to this course.', 1;

    IF NOT EXISTS (SELECT 1 FROM tbl.COURSE WHERE CourseID = @CourseID)
        THROW 50056, 'Course does not exist.', 1;

    IF NOT EXISTS (SELECT 1 FROM tbl.STUDENT WHERE StudentID = @StudentID)
        THROW 50053, 'Student does not exist.', 1;

    DECLARE @today DATE = CONVERT(DATE, GETDATE());

    BEGIN TRY
        BEGIN TRANSACTION;

        IF EXISTS (
            SELECT 1
            FROM tbl.ATTENDANCE WITH (UPDLOCK, HOLDLOCK)
            WHERE StudentID = @StudentID
              AND CourseID  = @CourseID
              AND AttendanceDate = @today
        )
            UPDATE tbl.ATTENDANCE
               SET Status     = @Status,
                   RecordedBy = USER_NAME()
             WHERE StudentID = @StudentID
               AND CourseID  = @CourseID
               AND AttendanceDate = @today;
        ELSE
            INSERT INTO tbl.ATTENDANCE (StudentID, CourseID, Status, RecordedBy)
            VALUES (@StudentID, @CourseID, @Status, USER_NAME());

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    DECLARE @qDelUser NVARCHAR(128) = QUOTENAME(@canonicalUsername);
    DECLARE @dropSql  NVARCHAR(MAX);

    IF DATABASE_PRINCIPAL_ID(@canonicalUsername) IS NOT NULL
       AND HAS_PERMS_BY_NAME(NULL, 'DATABASE', 'ALTER ANY USER') = 1
    BEGIN
        SET @dropSql = N'DROP USER ' + @qDelUser + N';';
        EXEC sp_executesql @dropSql;
    END

    IF SUSER_ID(@canonicalUsername) IS NOT NULL
       AND @@TRANCOUNT = 0
       AND HAS_PERMS_BY_NAME(NULL, NULL, 'ALTER ANY LOGIN') = 1
    BEGIN
        BEGIN TRY
            SET @dropSql = N'DROP LOGIN ' + @qDelUser + N';';
            EXEC sp_executesql @dropSql;
        END TRY
        BEGIN CATCH
            /* Ignore if the login currently holds an active external connection. */
        END CATCH
    END
END;
GO

/* ---------------------------------------------------------------------------
   Attendance aggregate.
   Query Set Size Control: only groups with at least 3 distinct students are
   returned.  Instructors are restricted to their own courses.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_GetAttendanceSummary
    @CourseID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @role NOT IN (N'Admin', N'Instructor', N'TA') OR @clr < 3
        THROW 50060, 'Access denied: aggregate attendance requires staff role and clearance >= 3.', 1;

    SELECT
        a.CourseID,
        COUNT(*) AS TotalRecords,
        COUNT(DISTINCT a.StudentID) AS StudentCount,
        SUM(CASE WHEN a.Status = 1 THEN 1 ELSE 0 END) AS PresentCount,
        SUM(CASE WHEN a.Status = 0 THEN 1 ELSE 0 END) AS AbsentCount
    FROM tbl.ATTENDANCE a
    WHERE (@CourseID IS NULL OR a.CourseID = @CourseID)
      AND (@role <> N'Instructor' OR EXISTS (
            SELECT 1
            FROM tbl.COURSE c
            JOIN tbl.INSTRUCTOR i ON i.InstructorID = c.InstructorID
            WHERE c.CourseID = a.CourseID
              AND i.UserName = USER_NAME()
          ))
      AND (@role <> N'TA' OR EXISTS (
            SELECT 1
            FROM tbl.TA_COURSE tc
            WHERE tc.CourseID = a.CourseID
              AND tc.Username = USER_NAME()
          ))
    GROUP BY a.CourseID
    HAVING COUNT(DISTINCT a.StudentID) >= 3;   -- k-anonymity: at least 3 students
END;
GO

/* ---------------------------------------------------------------------------
   Grade aggregate.
   Decryption happens inside the procedure because the key must be opened.
   Query Set Size Control: groups with fewer than 3 grades are suppressed.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_GetGradeStats
    @CourseID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @role NOT IN (N'Admin', N'Instructor') OR @clr < 3
        THROW 50070, 'Access denied: aggregate grades require an Instructor/Admin role with clearance >= 3.', 1;

    EXEC sec.usp_OpenKey;

    ;WITH GradeData AS
    (
        SELECT
            g.CourseID,
            g.StudentID,
            CONVERT(DECIMAL(5,2),
                    CONVERT(NVARCHAR(20), DecryptByKey(g.GradeValue))) AS GradeValue
        FROM tbl.GRADES g
        WHERE (@CourseID IS NULL OR g.CourseID = @CourseID)
          AND (@role <> N'Instructor' OR EXISTS (
                SELECT 1
                FROM tbl.COURSE c
                JOIN tbl.INSTRUCTOR i ON i.InstructorID = c.InstructorID
                WHERE c.CourseID = g.CourseID
                  AND i.UserName = USER_NAME()
              ))
    )
    SELECT
        CourseID,
        COUNT(*)                    AS GradeCount,
        COUNT(DISTINCT StudentID)   AS StudentCount,
        AVG(GradeValue)             AS AvgGrade,
        MIN(GradeValue)             AS MinGrade,
        MAX(GradeValue)             AS MaxGrade
    FROM GradeData
    GROUP BY CourseID
    HAVING COUNT(DISTINCT StudentID) >= 3;   -- k-anonymity: at least 3 students

    CLOSE SYMMETRIC KEY SRMS_AES_Key;
END;
GO

/* ---------------------------------------------------------------------------
   Student self-service: view own attendance.
   Attendance is classified Secret (3), but the student is allowed to see
   their own rows (trusted declassification / owner exception).
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_GetOwnAttendance
    @CourseID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(sec.fn_CurrentRole(), N'') <> N'Student'
        THROW 50057, 'Access denied: this procedure is for Student accounts only.', 1;

    DECLARE @studentID INT;

    SELECT @studentID = StudentID
    FROM tbl.STUDENT
    WHERE UserName = USER_NAME();

    IF @studentID IS NULL
        THROW 50058, 'Student record not found for the current user.', 1;

    SELECT
        a.AttendanceID,
        a.CourseID,
        c.CourseName,
        a.Status,
        a.DateRecorded
    FROM tbl.ATTENDANCE a
    JOIN tbl.COURSE c ON c.CourseID = a.CourseID
    WHERE a.StudentID = @studentID
      AND (@CourseID IS NULL OR a.CourseID = @CourseID)
    ORDER BY a.DateRecorded DESC;
END;
GO

/* ---------------------------------------------------------------------------
   Admin: assign / remove a TA from a course (need-to-know).
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_AssignTAToCourse
    @Username NVARCHAR(50),
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(sec.fn_CurrentRole(), N'') <> N'Admin'
        THROW 50061, 'Access denied: only Admin can assign TAs to courses.', 1;

    IF NOT EXISTS (SELECT 1 FROM tbl.USERS WHERE Username = @Username AND Role = N'TA')
        THROW 50062, 'The target account is not an active TA.', 1;

    IF NOT EXISTS (SELECT 1 FROM tbl.COURSE WHERE CourseID = @CourseID)
        THROW 50063, 'Course does not exist.', 1;

    IF NOT EXISTS (SELECT 1 FROM tbl.TA_COURSE WHERE Username = @Username AND CourseID = @CourseID)
        INSERT INTO tbl.TA_COURSE (Username, CourseID, AssignedBy)
        VALUES (@Username, @CourseID, USER_NAME());
END;
GO

CREATE OR ALTER PROCEDURE sec.usp_RemoveTAFromCourse
    @Username NVARCHAR(50),
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(sec.fn_CurrentRole(), N'') <> N'Admin'
        THROW 50064, 'Access denied: only Admin can change TA course assignments.', 1;

    DELETE FROM tbl.TA_COURSE
    WHERE Username = @Username
      AND CourseID = @CourseID;
END;
GO

/* ============================================================================
   USER / AUTHENTICATION procedures
   ============================================================================ */

/* ---------------------------------------------------------------------------
   Create an application account and provision its SQL Server login,
   database user, and SQL role membership when the caller holds server-level
   login-management privileges (so newly created accounts can sign in right away).
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_CreateUser
    @Username       NVARCHAR(50),
    @Password       NVARCHAR(128),
    @Role           NVARCHAR(20),
    @ClearanceLevel INT
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(sec.fn_CurrentRole(), N'') <> N'Admin'
        THROW 50080, 'Access denied: only Admin can create application users.', 1;

    DECLARE @cleanUsername NVARCHAR(50) = LTRIM(RTRIM(ISNULL(@Username, N'')));

    IF @cleanUsername = N'' OR @Password IS NULL OR LEN(LTRIM(RTRIM(@Password))) = 0
        THROW 50084, 'Username and Password are required.', 1;

    IF @Role IS NULL OR @Role NOT IN (N'Admin', N'Instructor', N'TA', N'Student', N'Guest')
        THROW 50081, 'Invalid role.', 1;

    IF @Role = N'Admin'
        THROW 50085, 'Only one Admin account is permitted. Creating a new Admin user is refused.', 1;

    IF @ClearanceLevel IS NULL OR @ClearanceLevel NOT BETWEEN 1 AND 4
        THROW 50082, 'ClearanceLevel must be between 1 and 4.', 1;

    IF EXISTS (SELECT 1 FROM tbl.USERS WHERE Username = @cleanUsername)
        THROW 50083, 'Username already exists.', 1;

    DECLARE @salt VARBINARY(32) = CRYPT_GEN_RANDOM(32);
    DECLARE @hash VARBINARY(64) =
        HASHBYTES('SHA2_512', @salt + CONVERT(VARBINARY(256), @Password));

    /* PDF 3.6 requires Username to be encrypted: keep the plaintext primary key
       (needed for lookups) and store an AES_256 copy beside it. */
    EXEC sec.usp_OpenKey;

    INSERT INTO tbl.USERS (Username, Username_Enc, PasswordHash, PasswordSalt, Role, ClearanceLevel)
    VALUES (@cleanUsername,
            EncryptByKey(Key_GUID(N'SRMS_AES_Key'), @cleanUsername),
            @hash, @salt, @Role, @ClearanceLevel);

    CLOSE SYMMETRIC KEY SRMS_AES_Key;

    IF @@TRANCOUNT = 0
       AND HAS_PERMS_BY_NAME(NULL, NULL, 'ALTER ANY LOGIN') = 1
       AND HAS_PERMS_BY_NAME(NULL, 'DATABASE', 'ALTER ANY USER') = 1
    BEGIN
        BEGIN TRY
            DECLARE @sqlRole NVARCHAR(20) =
                CASE WHEN @Role = N'Guest' THEN N'GuestRole' ELSE @Role END;
            DECLARE @qUser NVARCHAR(128) = QUOTENAME(@cleanUsername);
            DECLARE @qPass NVARCHAR(300) = QUOTENAME(@Password, '''');
            DECLARE @qRole NVARCHAR(128) = QUOTENAME(@sqlRole);
            DECLARE @ddl   NVARCHAR(MAX);

            IF SUSER_ID(@cleanUsername) IS NULL
                SET @ddl = N'CREATE LOGIN ' + @qUser + N' WITH PASSWORD = ' + @qPass
                         + N', DEFAULT_DATABASE = [SRMS], CHECK_POLICY = OFF, CHECK_EXPIRATION = OFF;';
            ELSE
                SET @ddl = N'ALTER LOGIN ' + @qUser + N' WITH PASSWORD = ' + @qPass
                         + N', DEFAULT_DATABASE = [SRMS], CHECK_POLICY = OFF, CHECK_EXPIRATION = OFF;';
            EXEC sp_executesql @ddl;

            IF DATABASE_PRINCIPAL_ID(@cleanUsername) IS NULL
                SET @ddl = N'CREATE USER ' + @qUser + N' FOR LOGIN ' + @qUser + N';';
            ELSE
                SET @ddl = N'ALTER USER ' + @qUser + N' WITH LOGIN = ' + @qUser + N';';
            EXEC sp_executesql @ddl;

            IF ISNULL(IS_ROLEMEMBER(N'Admin', @cleanUsername), 0) = 1 AND @sqlRole <> N'Admin'
                BEGIN SET @ddl = N'ALTER ROLE [Admin] DROP MEMBER ' + @qUser + N';'; EXEC sp_executesql @ddl; END
            IF ISNULL(IS_ROLEMEMBER(N'Instructor', @cleanUsername), 0) = 1 AND @sqlRole <> N'Instructor'
                BEGIN SET @ddl = N'ALTER ROLE [Instructor] DROP MEMBER ' + @qUser + N';'; EXEC sp_executesql @ddl; END
            IF ISNULL(IS_ROLEMEMBER(N'TA', @cleanUsername), 0) = 1 AND @sqlRole <> N'TA'
                BEGIN SET @ddl = N'ALTER ROLE [TA] DROP MEMBER ' + @qUser + N';'; EXEC sp_executesql @ddl; END
            IF ISNULL(IS_ROLEMEMBER(N'Student', @cleanUsername), 0) = 1 AND @sqlRole <> N'Student'
                BEGIN SET @ddl = N'ALTER ROLE [Student] DROP MEMBER ' + @qUser + N';'; EXEC sp_executesql @ddl; END
            IF ISNULL(IS_ROLEMEMBER(N'GuestRole', @cleanUsername), 0) = 1 AND @sqlRole <> N'GuestRole'
                BEGIN SET @ddl = N'ALTER ROLE [GuestRole] DROP MEMBER ' + @qUser + N';'; EXEC sp_executesql @ddl; END

            IF ISNULL(IS_ROLEMEMBER(@sqlRole, @cleanUsername), 0) = 0
            BEGIN
                SET @ddl = N'ALTER ROLE ' + @qRole + N' ADD MEMBER ' + @qUser + N';';
                EXEC sp_executesql @ddl;
            END
        END TRY
        BEGIN CATCH
            IF DATABASE_PRINCIPAL_ID(@cleanUsername) IS NOT NULL
            BEGIN
                BEGIN TRY
                    SET @ddl = N'DROP USER ' + QUOTENAME(@cleanUsername) + N';';
                    EXEC sp_executesql @ddl;
                END TRY
                BEGIN CATCH
                END CATCH
            END
            IF SUSER_ID(@cleanUsername) IS NOT NULL AND @@TRANCOUNT = 0
            BEGIN
                BEGIN TRY
                    SET @ddl = N'DROP LOGIN ' + QUOTENAME(@cleanUsername) + N';';
                    EXEC sp_executesql @ddl;
                END TRY
                BEGIN CATCH
                END CATCH
            END
            DELETE FROM tbl.USERS WHERE Username = @cleanUsername;
            THROW;
        END CATCH
    END
END;
GO

/* ---------------------------------------------------------------------------
   Authenticate an application account (salted SHA2_512 comparison).
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_Authenticate
    @Username NVARCHAR(50),
    @Password NVARCHAR(128)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT Username, Role, ClearanceLevel
    FROM tbl.USERS
    WHERE Username = @Username
      AND IsActive = 1
      AND PasswordHash = HASHBYTES('SHA2_512',
              PasswordSalt + CONVERT(VARBINARY(256), @Password));
END;
GO

/* ---------------------------------------------------------------------------
   Change own password.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_ChangePassword
    @OldPassword NVARCHAR(128),
    @NewPassword NVARCHAR(128)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @username NVARCHAR(50) = USER_NAME();

    IF NOT EXISTS (
        SELECT 1
        FROM tbl.USERS
        WHERE Username = @username
          AND IsActive = 1
          AND PasswordHash = HASHBYTES('SHA2_512',
                  PasswordSalt + CONVERT(VARBINARY(256), @OldPassword))
    )
        THROW 50140, 'Old password is incorrect.', 1;

    DECLARE @salt VARBINARY(32) = CRYPT_GEN_RANDOM(32);
    DECLARE @hash VARBINARY(64) =
        HASHBYTES('SHA2_512', @salt + CONVERT(VARBINARY(256), @NewPassword));

    UPDATE tbl.USERS
       SET PasswordHash = @hash,
           PasswordSalt = @salt
     WHERE Username = @username;
END;
GO

/* ============================================================================
   ROLE REQUEST workflow (Part B)
   ============================================================================ */

/* ---------------------------------------------------------------------------
   Submit a role request.  Only one Pending request per user is allowed.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_SubmitRoleRequest
    @RequestedRole NVARCHAR(20),
    @Reason        NVARCHAR(MAX),
    @Comments      NVARCHAR(MAX) = NULL   -- optional, shown to the reviewing Admin
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @username    NVARCHAR(50) = USER_NAME();
    DECLARE @currentRole NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');

    IF @currentRole = N''
        THROW 50090, 'Unknown or inactive application user.', 1;

    IF @RequestedRole IS NULL
        THROW 50091, 'Invalid requested role.', 1;

    IF @RequestedRole NOT IN (N'Admin', N'Instructor', N'TA', N'Student', N'Guest')
        THROW 50091, 'Invalid requested role.', 1;

    /* Admin is the highest privilege level; it must be provisioned by the
       DBA, never obtained through a self-service request. */
    IF @RequestedRole = N'Admin'
        THROW 50096, 'Admin accounts are provisioned by the DBA and cannot be requested.', 1;

    IF @Reason IS NULL OR LEN(LTRIM(RTRIM(@Reason))) = 0
        THROW 50094, 'A reason is required for the role request.', 1;

    IF @RequestedRole = @currentRole
        THROW 50092, 'You already have this role.', 1;

    IF sec.fn_RoleRank(@RequestedRole) <= sec.fn_RoleRank(@currentRole)
        THROW 50095, 'You may only request a higher role (Guest < Student < TA < Instructor < Admin).', 1;

    IF EXISTS (SELECT 1 FROM tbl.RoleRequests
               WHERE Username = @username AND Status = N'Pending')
        THROW 50093, 'You already have a pending role request.', 1;

    INSERT INTO tbl.RoleRequests
        (Username, CurrentRole, RequestedRole, Reason, Comments)
    VALUES
        (@username, @currentRole, @RequestedRole, @Reason, @Comments);
END;
GO

/* ---------------------------------------------------------------------------
   Read own role requests.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_GetMyRoleRequests
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(sec.fn_CurrentRole(), N'') = N''
        THROW 50100, 'Unknown or inactive application user.', 1;

    SELECT
        RequestID, CurrentRole, RequestedRole, Reason, Comments,
        Status, DateSubmitted, ReviewedBy, ReviewedAt
    FROM tbl.RoleRequests
    WHERE Username = USER_NAME()
    ORDER BY DateSubmitted DESC;
END;
GO

/* ---------------------------------------------------------------------------
   Admin: list pending requests.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_ListPendingRoleRequests
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(sec.fn_CurrentRole(), N'') <> N'Admin'
        THROW 50110, 'Access denied: only Admin can list pending role requests.', 1;

    SELECT
        RequestID, Username, CurrentRole, RequestedRole, Reason, Comments,
        Status, DateSubmitted, ReviewedBy, ReviewedAt
    FROM tbl.RoleRequests
    WHERE Status = N'Pending'
    ORDER BY DateSubmitted;
END;
GO

/* ---------------------------------------------------------------------------
   Admin: approve or deny a request.
   On approval: USERS.Role is updated and SQL database role membership is
   synchronised when a matching database principal exists.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_ReviewRoleRequest
    @RequestID INT,
    @Decision  NVARCHAR(10),          -- 'Approved' or 'Denied'
    @Comments  NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(sec.fn_CurrentRole(), N'') <> N'Admin'
       OR ISNULL(sec.fn_CurrentClearance(), 0) < 4
        THROW 50120, 'Access denied: only Admin with clearance 4 can review role requests.', 1;

    IF @Decision IS NULL OR @Decision NOT IN (N'Approved', N'Denied')
        THROW 50121, 'Decision must be Approved or Denied.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @username      NVARCHAR(50),
                @currentRole   NVARCHAR(20),
                @requestedRole NVARCHAR(20),
                @status        NVARCHAR(20),
                @minClearance  INT;

        SELECT
            @username      = Username,
            @currentRole   = CurrentRole,
            @requestedRole = RequestedRole,
            @status        = Status
        FROM tbl.RoleRequests WITH (UPDLOCK, HOLDLOCK)
        WHERE RequestID = @RequestID;

        IF @username IS NULL
            THROW 50122, 'Role request not found.', 1;

        IF @status <> N'Pending'
            THROW 50123, 'This role request has already been reviewed.', 1;

        UPDATE tbl.RoleRequests
           SET Status     = @Decision,
               Comments   = ISNULL(@Comments, Comments),
               ReviewedBy = USER_NAME(),
               ReviewedAt = GETDATE()
         WHERE RequestID = @RequestID;

        IF @Decision = N'Approved'
        BEGIN
            /* The requested role implies a minimum MLS clearance; raise the
               account to that level so the new role is actually usable. */
            SET @minClearance = CASE @requestedRole
                WHEN N'Admin'      THEN 4
                WHEN N'Instructor' THEN 3
                WHEN N'TA'         THEN 3
                WHEN N'Student'    THEN 2
                ELSE 1
            END;

            UPDATE tbl.USERS
               SET Role = @requestedRole,
                   ClearanceLevel = CASE
                       WHEN ClearanceLevel < @minClearance THEN @minClearance
                       ELSE ClearanceLevel
                   END
             WHERE Username = @username;

            /* Synchronise database role membership.  This is what makes the
               new GRANT/DENY permissions take effect for that account.

               IMPORTANT - do NOT test existence with a query against
               sys.database_principals here.  This procedure normally runs
               while the caller is impersonating a user (EXECUTE AS USER), and
               under impersonation metadata visibility hides every principal the
               impersonated user holds no permission over.  The EXISTS() would
               then evaluate to 0 and the whole membership sync would be skipped
               silently: tbl.USERS.Role would say 'TA' while the account still
               belonged to the SQL role Student, i.e. the GRANTs of the new role
               would never take effect.  DATABASE_PRINCIPAL_ID() is a scalar
               lookup and is not visibility-filtered, so it stays correct under
               impersonation. */
            IF DATABASE_PRINCIPAL_ID(@username) IS NOT NULL
            BEGIN
                DECLARE @sql NVARCHAR(MAX);

                IF ISNULL(IS_ROLEMEMBER(@currentRole, @username), 0) = 1
                BEGIN
                    SET @sql = N'ALTER ROLE ' + QUOTENAME(@currentRole)
                             + N' DROP MEMBER ' + QUOTENAME(@username) + N';';
                    EXEC sp_executesql @sql;
                END

                IF ISNULL(IS_ROLEMEMBER(@requestedRole, @username), 0) = 0
                BEGIN
                    SET @sql = N'ALTER ROLE ' + QUOTENAME(@requestedRole)
                             + N' ADD MEMBER ' + QUOTENAME(@username) + N';';
                    EXEC sp_executesql @sql;
                END
            END
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    DECLARE @qDelUser NVARCHAR(128) = QUOTENAME(@canonicalUsername);
    DECLARE @dropSql  NVARCHAR(MAX);

    IF DATABASE_PRINCIPAL_ID(@canonicalUsername) IS NOT NULL
       AND HAS_PERMS_BY_NAME(NULL, 'DATABASE', 'ALTER ANY USER') = 1
    BEGIN
        SET @dropSql = N'DROP USER ' + @qDelUser + N';';
        EXEC sp_executesql @dropSql;
    END

    IF SUSER_ID(@canonicalUsername) IS NOT NULL
       AND @@TRANCOUNT = 0
       AND HAS_PERMS_BY_NAME(NULL, NULL, 'ALTER ANY LOGIN') = 1
    BEGIN
        BEGIN TRY
            SET @dropSql = N'DROP LOGIN ' + @qDelUser + N';';
            EXEC sp_executesql @dropSql;
        END TRY
        BEGIN CATCH
            /* Ignore if the login currently holds an active external connection. */
        END CATCH
    END
END;
GO

/* ---------------------------------------------------------------------------
   Admin: list application accounts (no password material is returned).
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_ListUsers
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(sec.fn_CurrentRole(), N'') <> N'Admin'
        THROW 50130, 'Access denied: only Admin can list users.', 1;

    SELECT Username, Role, ClearanceLevel, IsActive, CreatedAt
    FROM tbl.USERS
    ORDER BY Username;
END;
GO

/* ============================================================================
   GUI INTEGRATION PROCEDURES  (Phase 9 - wiring the WinForms client)
   ----------------------------------------------------------------------------
   Every procedure below keeps the same contract as the rest of the layer:
     * the caller's identity comes from USER_NAME(), because the GUI opens one
       connection per logged-in SQL login (that is what makes SQL RBAC apply);
     * role / clearance / need-to-know are verified here, never in the client;
     * encrypted columns are decrypted only after the access check.
   ============================================================================ */

/* ---------------------------------------------------------------------------
   Admin: change an application account's role (Security Matrix: Manage users).
   Mirrors the GUI's IUserRepository.UpdateUserRole.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_UpdateUserRole
    @TargetUsername NVARCHAR(50),
    @NewRole        NVARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(sec.fn_CurrentRole(), N'') <> N'Admin'
       OR ISNULL(sec.fn_CurrentClearance(), 0) < 4
        THROW 50150, 'Access denied: only an Admin with clearance 4 can change roles.', 1;

    IF @TargetUsername IS NULL
        THROW 50151, 'Target username is required.', 1;

    IF @NewRole IS NULL OR @NewRole NOT IN (N'Admin', N'Instructor', N'TA', N'Student', N'Guest')
        THROW 50152, 'Invalid role.', 1;

    /* Admin is provisioned by the DBA only, so it can never be granted here. */
    IF @NewRole = N'Admin'
        THROW 50153, 'Admin accounts are provisioned by the DBA and cannot be assigned here.', 1;

    /* Nobody may demote or promote their own account. */
    IF LOWER(@TargetUsername) = LOWER(USER_NAME())
        THROW 50154, 'You cannot change your own role.', 1;

    IF NOT EXISTS (SELECT 1 FROM tbl.USERS WHERE Username = @TargetUsername AND IsActive = 1)
        THROW 50155, 'Active application user not found.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @oldRole NVARCHAR(20) =
            (SELECT Role FROM tbl.USERS WITH (UPDLOCK, HOLDLOCK)
              WHERE Username = @TargetUsername);

        IF @oldRole = @NewRole
        BEGIN
            COMMIT TRANSACTION;
            RETURN;                       -- already in that role: nothing to do
        END

        UPDATE tbl.USERS
           SET Role = @NewRole,
               ClearanceLevel = CASE
                   WHEN @NewRole = N'Instructor' AND ClearanceLevel < 3 THEN 3
                   WHEN @NewRole = N'TA'         AND ClearanceLevel < 3 THEN 3
                   WHEN @NewRole = N'Student'    AND ClearanceLevel < 2 THEN 2
                   WHEN @NewRole = N'Guest'      AND ClearanceLevel > 1 THEN 1
                   ELSE ClearanceLevel
               END
         WHERE Username = @TargetUsername;

        /* Keep the SQL database roles in step with tbl.USERS.Role, otherwise
           the GRANTs of the new role would never take effect.  DDL is allowed
           here because the caller is an Admin, which holds ALTER ANY ROLE. */
        IF DATABASE_PRINCIPAL_ID(@TargetUsername) IS NOT NULL
        BEGIN
            DECLARE @sql NVARCHAR(MAX);

            IF ISNULL(IS_ROLEMEMBER(@oldRole, @TargetUsername), 0) = 1
            BEGIN
                SET @sql = N'ALTER ROLE ' + QUOTENAME(@oldRole)
                         + N' DROP MEMBER ' + QUOTENAME(@TargetUsername) + N';';
                EXEC sp_executesql @sql;
            END

            IF ISNULL(IS_ROLEMEMBER(@NewRole, @TargetUsername), 0) = 0
            BEGIN
                SET @sql = N'ALTER ROLE ' + QUOTENAME(@NewRole)
                         + N' ADD MEMBER ' + QUOTENAME(@TargetUsername) + N';';
                EXEC sp_executesql @sql;
            END
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    DECLARE @qDelUser NVARCHAR(128) = QUOTENAME(@canonicalUsername);
    DECLARE @dropSql  NVARCHAR(MAX);

    IF DATABASE_PRINCIPAL_ID(@canonicalUsername) IS NOT NULL
       AND HAS_PERMS_BY_NAME(NULL, 'DATABASE', 'ALTER ANY USER') = 1
    BEGIN
        SET @dropSql = N'DROP USER ' + @qDelUser + N';';
        EXEC sp_executesql @dropSql;
    END

    IF SUSER_ID(@canonicalUsername) IS NOT NULL
       AND @@TRANCOUNT = 0
       AND HAS_PERMS_BY_NAME(NULL, NULL, 'ALTER ANY LOGIN') = 1
    BEGIN
        BEGIN TRY
            SET @dropSql = N'DROP LOGIN ' + @qDelUser + N';';
            EXEC sp_executesql @dropSql;
        END TRY
        BEGIN CATCH
            /* Ignore if the login currently holds an active external connection. */
        END CATCH
    END
END;
GO

/* ---------------------------------------------------------------------------
   Instructor / TA / Admin: the courses this account may work with.
   Mirrors the GUI's ICourseRepository.GetAssignedCourses.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_GetAssignedCourses
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @role NOT IN (N'Instructor', N'TA', N'Admin') OR @clr < 3
        THROW 50160, 'Access denied: only Instructor, TA or Admin can list courses.', 1;

    SELECT
        c.CourseID,
        c.CourseName,
        ISNULL(c.Description, N'') AS Description
    FROM tbl.COURSE c
    WHERE
        /* Admin sees everything; the others only their own assignment. */
        (@role = N'Admin'
         OR (@role = N'Instructor' AND EXISTS (
                SELECT 1 FROM tbl.INSTRUCTOR i
                WHERE i.InstructorID = c.InstructorID AND i.UserName = USER_NAME()))
         OR (@role = N'TA' AND EXISTS (
                SELECT 1 FROM tbl.TA_COURSE tc
                WHERE tc.CourseID = c.CourseID AND tc.Username = USER_NAME())))
    ORDER BY c.CourseName;
END;
GO

/* ---------------------------------------------------------------------------
   Course roster (Instructor / TA / Admin, own course only).
   Mirrors the GUI's ICourseRepository.GetStudentsInCourse -> StudentRecord.

   tbl has no separate enrolment table: a student "belongs to" a course when
   that course holds a grade or an attendance row for them, which is exactly
   the need-to-know rule used elsewhere in this layer.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_GetStudentsInCourse
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @role NOT IN (N'Instructor', N'TA', N'Admin') OR @clr < 3
        THROW 50161, 'Access denied: clearance >= 3 required to read a course roster.', 1;

    IF @CourseID IS NULL
        THROW 50162, 'CourseID is required.', 1;

    IF @role = N'Instructor' AND sec.fn_IsCourseStaff(@CourseID) = 0
        THROW 50163, 'Access denied: the instructor is not assigned to this course.', 1;

    IF @role = N'TA' AND NOT EXISTS (
            SELECT 1 FROM tbl.TA_COURSE
            WHERE CourseID = @CourseID AND Username = USER_NAME())
        THROW 50164, 'Access denied: the TA is not assigned to this course.', 1;

    EXEC sec.usp_OpenKey;

    SELECT DISTINCT
        s.StudentID,
        CONVERT(NVARCHAR(100), DecryptByKey(s.FullName)) AS FullName,
        CONVERT(NVARCHAR(100), DecryptByKey(s.Email))    AS Email,
        s.Department
    FROM tbl.STUDENT s
    WHERE s.StudentID IN (
            SELECT StudentID FROM tbl.GRADES     WHERE CourseID = @CourseID
            UNION
            SELECT StudentID FROM tbl.ATTENDANCE WHERE CourseID = @CourseID)
    ORDER BY FullName;

    CLOSE SYMMETRIC KEY SRMS_AES_Key;
END;
GO

/* ---------------------------------------------------------------------------
   Grade sheet for one course: every student of the roster with their mark
   (NULL when no mark has been entered yet).
   Mirrors the GUI's IGradeRepository.GetGrades -> GradeEntry.
   TA can never reach this procedure (the role check below rejects it).
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_GetCourseGrades
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @role NOT IN (N'Instructor', N'Admin')
       OR (@role = N'Instructor' AND @clr < 3)
        THROW 50165, 'Access denied: grades require an Instructor/Admin role with clearance >= 3.', 1;

    IF @CourseID IS NULL
        THROW 50166, 'CourseID is required.', 1;

    IF @role = N'Instructor' AND sec.fn_IsCourseStaff(@CourseID) = 0
        THROW 50167, 'Access denied: the instructor is not assigned to this course.', 1;

    EXEC sec.usp_OpenKey;

    ;WITH roster AS
    (
        SELECT StudentID FROM tbl.GRADES     WHERE CourseID = @CourseID
        UNION
        SELECT StudentID FROM tbl.ATTENDANCE WHERE CourseID = @CourseID
    )
    SELECT
        r.StudentID,
        CONVERT(NVARCHAR(100), DecryptByKey(s.FullName)) AS StudentName,
        CONVERT(DECIMAL(5,2), CONVERT(NVARCHAR(20), DecryptByKey(g.GradeValue))) AS Value,
        g.DateEntered
    FROM roster r
    JOIN tbl.STUDENT s ON s.StudentID = r.StudentID
    LEFT JOIN tbl.GRADES g
           ON g.StudentID = r.StudentID AND g.CourseID = @CourseID
    ORDER BY StudentName;

    CLOSE SYMMETRIC KEY SRMS_AES_Key;
END;
GO

/* ---------------------------------------------------------------------------
   Attendance sheet for one course on one date.
   Present = NULL means nothing has been recorded for that date yet.
   Mirrors the GUI's IAttendanceRepository.GetAttendance -> AttendanceEntry.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_GetAttendanceRoster
    @CourseID INT,
    @Date     DATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @role NOT IN (N'Instructor', N'TA', N'Admin') OR @clr < 3
        THROW 50168, 'Access denied: attendance requires clearance >= 3.', 1;

    IF @CourseID IS NULL
        THROW 50169, 'CourseID is required.', 1;

    IF @role = N'Instructor' AND sec.fn_IsCourseStaff(@CourseID) = 0
        THROW 50170, 'Access denied: the instructor is not assigned to this course.', 1;

    IF @role = N'TA' AND NOT EXISTS (
            SELECT 1 FROM tbl.TA_COURSE
            WHERE CourseID = @CourseID AND Username = USER_NAME())
        THROW 50171, 'Access denied: the TA is not assigned to this course.', 1;

    DECLARE @from DATETIME = CONVERT(DATETIME, @Date),
            @to   DATETIME = DATEADD(DAY, 1, CONVERT(DATETIME, @Date));

    EXEC sec.usp_OpenKey;

    ;WITH roster AS
    (
        SELECT StudentID FROM tbl.GRADES     WHERE CourseID = @CourseID
        UNION
        SELECT StudentID FROM tbl.ATTENDANCE WHERE CourseID = @CourseID
    )
    SELECT
        r.StudentID,
        CONVERT(NVARCHAR(100), DecryptByKey(s.FullName)) AS StudentName,
        CAST(a.Status AS BIT) AS Present
    FROM roster r
    JOIN tbl.STUDENT s ON s.StudentID = r.StudentID
    OUTER APPLY
    (
        SELECT TOP (1) a2.Status
        FROM tbl.ATTENDANCE a2
        WHERE a2.StudentID = r.StudentID
          AND a2.CourseID  = @CourseID
          AND a2.DateRecorded >= @from
          AND a2.DateRecorded <  @to
        ORDER BY a2.AttendanceID DESC
    ) a
    ORDER BY StudentName;

    CLOSE SYMMETRIC KEY SRMS_AES_Key;
END;
GO

/* ---------------------------------------------------------------------------
   Save a whole attendance sheet for one date in a single transaction
   (all rows or none).  The payload is a JSON array so no table type is
   needed:
       [{"id":1001,"p":true},{"id":1002,"p":false}]
   Mirrors the GUI's IAttendanceRepository.SaveAttendance.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_SaveAttendanceRoster
    @CourseID INT,
    @Date     DATE,
    @Rows     NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @role NOT IN (N'Instructor', N'TA', N'Admin') OR @clr < 3
        THROW 50172, 'Access denied: only Admin/Instructor/TA with clearance >= 3 can record attendance.', 1;

    IF @CourseID IS NULL OR @Date IS NULL
        THROW 50173, 'CourseID and Date are required.', 1;

    IF ISNULL(sec.fn_CanWrite(3), 0) = 0
        THROW 50174, 'Access denied: No Write Down violation (Secret attendance record).', 1;

    IF @role = N'Instructor' AND sec.fn_IsCourseStaff(@CourseID) = 0
        THROW 50175, 'Access denied: the instructor is not assigned to this course.', 1;

    IF @role = N'TA' AND NOT EXISTS (
            SELECT 1 FROM tbl.TA_COURSE
            WHERE CourseID = @CourseID AND Username = USER_NAME())
        THROW 50176, 'Access denied: the TA is not assigned to this course.', 1;

    IF @Rows IS NULL OR LTRIM(RTRIM(@Rows)) IN (N'', N'[]')
        THROW 50177, 'No attendance rows were supplied.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @from DATETIME = CONVERT(DATETIME, @Date);

        DECLARE @tbl TABLE (StudentID INT NOT NULL PRIMARY KEY, Present BIT NOT NULL);

        INSERT INTO @tbl (StudentID, Present)
        SELECT CONVERT(INT, j.id),
               CASE WHEN LOWER(LTRIM(RTRIM(j.[p]))) IN ('1','true') THEN 1 ELSE 0 END
        FROM OPENJSON(@Rows)
             WITH (id INT '$.id', p NVARCHAR(10) '$.p') AS j;

        IF NOT EXISTS (SELECT 1 FROM @tbl)
            THROW 50178, 'No valid attendance rows were supplied.', 1;

        /* Every row must belong to a real student of this course. */
        IF EXISTS (
            SELECT 1
            FROM @tbl t
            WHERE NOT EXISTS (SELECT 1 FROM tbl.STUDENT WHERE StudentID = t.StudentID)
               OR NOT EXISTS (
                    SELECT 1 FROM tbl.GRADES     WHERE StudentID = t.StudentID AND CourseID = @CourseID
                    UNION
                    SELECT 1 FROM tbl.ATTENDANCE WHERE StudentID = t.StudentID AND CourseID = @CourseID))
            THROW 50179, 'One or more students do not belong to this course.', 1;

        /* One row per student per date: update the existing mark, insert otherwise. */
        UPDATE a
           SET a.Status = t.Present,
               a.RecordedBy = USER_NAME()
        FROM tbl.ATTENDANCE AS a WITH (UPDLOCK, HOLDLOCK)
        JOIN @tbl AS t ON t.StudentID = a.StudentID
        WHERE a.CourseID = @CourseID
          AND a.AttendanceDate = @Date;

        INSERT INTO tbl.ATTENDANCE (StudentID, CourseID, Status, DateRecorded, RecordedBy)
        SELECT t.StudentID, @CourseID, t.Present,
               DATEADD(SECOND, ROW_NUMBER() OVER (ORDER BY t.StudentID) - 1, @from),
               USER_NAME()
        FROM @tbl AS t
        WHERE NOT EXISTS (
                SELECT 1 FROM tbl.ATTENDANCE AS a WITH (UPDLOCK, HOLDLOCK)
                WHERE a.StudentID = t.StudentID
                  AND a.CourseID  = @CourseID
                  AND a.AttendanceDate = @Date);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    DECLARE @qDelUser NVARCHAR(128) = QUOTENAME(@canonicalUsername);
    DECLARE @dropSql  NVARCHAR(MAX);

    IF DATABASE_PRINCIPAL_ID(@canonicalUsername) IS NOT NULL
       AND HAS_PERMS_BY_NAME(NULL, 'DATABASE', 'ALTER ANY USER') = 1
    BEGIN
        SET @dropSql = N'DROP USER ' + @qDelUser + N';';
        EXEC sp_executesql @dropSql;
    END

    IF SUSER_ID(@canonicalUsername) IS NOT NULL
       AND @@TRANCOUNT = 0
       AND HAS_PERMS_BY_NAME(NULL, NULL, 'ALTER ANY LOGIN') = 1
    BEGIN
        BEGIN TRY
            SET @dropSql = N'DROP LOGIN ' + @qDelUser + N';';
            EXEC sp_executesql @dropSql;
        END TRY
        BEGIN CATCH
            /* Ignore if the login currently holds an active external connection. */
        END CATCH
    END
END;
GO

/* ---------------------------------------------------------------------------
   Guest (and every other role): the public course catalogue.
   This is the only Guest-facing read, so the Security Matrix row
   "Guest -> public course information" is enforced by a procedure like every
   other operation, not by a bare table/view read from the client.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_GetPublicCourses
AS
BEGIN
    SET NOCOUNT ON;

    /* Clearance 1 = Unclassified: an active SRMS account is required, but no
       level above Unclassified is ever returned by rpt.vw_CoursePublic. */
    IF ISNULL(sec.fn_CurrentClearance(), 0) < 1
        THROW 50180, 'Access denied: an active application account is required.', 1;

    SELECT CourseID, CourseName, PublicInfo
    FROM rpt.vw_CoursePublic
    ORDER BY CourseName;
END;
GO

/* ---------------------------------------------------------------------------
   Admin: remove an application account from tbl.USERS.
   Unlinks nullable references (student, instructor, grades, attendance,
   reviewer/assigner) and deletes dependent user-owned rows (TA_COURSE,
   RoleRequests) so FK constraints never block removal while preserving
   academic records.  Blocks removing the caller's own active account.
   NOTE: a DBA must drop any corresponding SQL Server login / database user
   separately if one was provisioned.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE sec.usp_DeleteUser
    @TargetUsername NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(sec.fn_CurrentRole(), N'') <> N'Admin'
       OR ISNULL(sec.fn_CurrentClearance(), 0) < 4
        THROW 50185, 'Access denied: only an Admin with clearance 4 can remove users.', 1;

    IF @TargetUsername IS NULL OR LEN(LTRIM(RTRIM(@TargetUsername))) = 0
        THROW 50186, 'Target username is required.', 1;

    IF LOWER(LTRIM(RTRIM(@TargetUsername))) = LOWER(USER_NAME())
        THROW 50187, 'You cannot remove your own account.', 1;

    IF NOT EXISTS (SELECT 1 FROM tbl.USERS WHERE Username = @TargetUsername)
        THROW 50188, 'Application user not found.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @canonicalUsername NVARCHAR(50);
        SELECT @canonicalUsername = Username
        FROM tbl.USERS WITH (UPDLOCK, HOLDLOCK)
        WHERE Username = @TargetUsername;

        IF @canonicalUsername IS NULL
            THROW 50188, 'Application user not found.', 1;

        UPDATE tbl.STUDENT
           SET UserName = NULL
         WHERE UserName = @canonicalUsername;

        UPDATE tbl.INSTRUCTOR
           SET UserName = NULL
         WHERE UserName = @canonicalUsername;

        UPDATE tbl.GRADES
           SET EnteredBy = NULL
         WHERE EnteredBy = @canonicalUsername;

        UPDATE tbl.ATTENDANCE
           SET RecordedBy = NULL
         WHERE RecordedBy = @canonicalUsername;

        UPDATE tbl.TA_COURSE
           SET AssignedBy = NULL
         WHERE AssignedBy = @canonicalUsername;

        DELETE FROM tbl.TA_COURSE
         WHERE Username = @canonicalUsername;

        UPDATE tbl.RoleRequests
           SET ReviewedBy = NULL
         WHERE ReviewedBy = @canonicalUsername;

        DELETE FROM tbl.RoleRequests
         WHERE Username = @canonicalUsername;

        DELETE FROM tbl.USERS
         WHERE Username = @canonicalUsername;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    DECLARE @qDelUser NVARCHAR(128) = QUOTENAME(@canonicalUsername);
    DECLARE @dropSql  NVARCHAR(MAX);

    IF DATABASE_PRINCIPAL_ID(@canonicalUsername) IS NOT NULL
       AND HAS_PERMS_BY_NAME(NULL, 'DATABASE', 'ALTER ANY USER') = 1
    BEGIN
        SET @dropSql = N'DROP USER ' + @qDelUser + N';';
        EXEC sp_executesql @dropSql;
    END

    IF SUSER_ID(@canonicalUsername) IS NOT NULL
       AND @@TRANCOUNT = 0
       AND HAS_PERMS_BY_NAME(NULL, NULL, 'ALTER ANY LOGIN') = 1
    BEGIN
        BEGIN TRY
            SET @dropSql = N'DROP LOGIN ' + @qDelUser + N';';
            EXEC sp_executesql @dropSql;
        END TRY
        BEGIN CATCH
            /* Ignore if the login currently holds an active external connection. */
        END CATCH
    END
END;
GO

PRINT '04 - Stored procedures created.';
GO
