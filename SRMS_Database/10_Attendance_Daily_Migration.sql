/*
   SRMS attendance-by-date migration.
   Run once against the existing SRMS database as dbo/sysadmin.
   Existing duplicate student/course/day rows are reported and left untouched
   so no attendance history is silently discarded.
   SET options are enabled explicitly so this script works in both SSMS and sqlcmd.
*/
USE SRMS;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO

/* Single guarded batch: if duplicates exist, report them and abort immediately
   so neither SSMS nor sqlcmd executes any schema or procedure changes. */
IF EXISTS
(
    SELECT 1
    FROM tbl.ATTENDANCE
    GROUP BY StudentID, CourseID, CONVERT(DATE, DateRecorded)
    HAVING COUNT(*) > 1
)
BEGIN
    SELECT
        StudentID,
        CourseID,
        CONVERT(DATE, DateRecorded) AS AttendanceDate,
        COUNT(*) AS DuplicateCount
    FROM tbl.ATTENDANCE
    GROUP BY StudentID, CourseID, CONVERT(DATE, DateRecorded)
    HAVING COUNT(*) > 1
    ORDER BY AttendanceDate, CourseID, StudentID;

    THROW 50200, 'Attendance migration stopped: duplicate student/course/day rows exist. Resolve them before rerunning this script.', 1;
END;

IF COL_LENGTH(N'tbl.ATTENDANCE', N'AttendanceDate') IS NULL
    EXEC sp_executesql N'
        ALTER TABLE tbl.ATTENDANCE
            ADD AttendanceDate AS CONVERT(DATE, DateRecorded) PERSISTED;';

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'tbl.ATTENDANCE')
      AND name = N'UX_ATTENDANCE_Student_Course_Day'
)
    EXEC sp_executesql N'
        CREATE UNIQUE INDEX UX_ATTENDANCE_Student_Course_Day
            ON tbl.ATTENDANCE (StudentID, CourseID, AttendanceDate);';

EXEC sp_executesql N'
CREATE OR ALTER PROCEDURE sec.usp_RecordAttendance
    @StudentID INT,
    @CourseID  INT,
    @Status    BIT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'''');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @role NOT IN (N''Admin'', N''Instructor'', N''TA'') OR @clr < 3
        THROW 50050, ''Access denied: only Admin/Instructor/TA with clearance >= 3 can record attendance.'', 1;

    IF @Status IS NULL
        THROW 50054, ''Status is required (1 = present, 0 = absent).'', 1;

    IF ISNULL(sec.fn_CanWrite(3), 0) = 0
        THROW 50051, ''Access denied: No Write Down violation (Secret attendance record).'', 1;

    IF @role = N''Instructor'' AND NOT EXISTS (
        SELECT 1
        FROM tbl.COURSE c
        JOIN tbl.INSTRUCTOR i ON i.InstructorID = c.InstructorID
        WHERE c.CourseID = @CourseID
          AND i.UserName = USER_NAME()
    )
        THROW 50052, ''Access denied: the instructor is not assigned to this course.'', 1;

    IF @role = N''TA'' AND NOT EXISTS (
        SELECT 1
        FROM tbl.TA_COURSE tc
        WHERE tc.CourseID = @CourseID
          AND tc.Username = USER_NAME()
    )
        THROW 50055, ''Access denied: the TA is not assigned to this course.'', 1;

    IF NOT EXISTS (SELECT 1 FROM tbl.COURSE WHERE CourseID = @CourseID)
        THROW 50056, ''Course does not exist.'', 1;

    IF NOT EXISTS (SELECT 1 FROM tbl.STUDENT WHERE StudentID = @StudentID)
        THROW 50053, ''Student does not exist.'', 1;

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
END;';

EXEC sp_executesql N'
CREATE OR ALTER PROCEDURE sec.usp_SaveAttendanceRoster
    @CourseID INT,
    @Date     DATE,
    @Rows     NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'''');
    DECLARE @clr  INT          = ISNULL(sec.fn_CurrentClearance(), 0);

    IF @role NOT IN (N''Instructor'', N''TA'', N''Admin'') OR @clr < 3
        THROW 50172, ''Access denied: only Admin/Instructor/TA with clearance >= 3 can record attendance.'', 1;

    IF @CourseID IS NULL OR @Date IS NULL
        THROW 50173, ''CourseID and Date are required.'', 1;

    IF ISNULL(sec.fn_CanWrite(3), 0) = 0
        THROW 50174, ''Access denied: No Write Down violation (Secret attendance record).'', 1;

    IF @role = N''Instructor'' AND sec.fn_IsCourseStaff(@CourseID) = 0
        THROW 50175, ''Access denied: the instructor is not assigned to this course.'', 1;

    IF @role = N''TA'' AND NOT EXISTS
    (
        SELECT 1 FROM tbl.TA_COURSE
        WHERE CourseID = @CourseID AND Username = USER_NAME()
    )
        THROW 50176, ''Access denied: the TA is not assigned to this course.'', 1;

    IF @Rows IS NULL OR LTRIM(RTRIM(@Rows)) IN (N'''', N''[]'')
        THROW 50177, ''No attendance rows were supplied.'', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @from DATETIME = CONVERT(DATETIME, @Date);

        DECLARE @tbl TABLE (StudentID INT NOT NULL PRIMARY KEY, Present BIT NOT NULL);

        INSERT INTO @tbl (StudentID, Present)
        SELECT CONVERT(INT, j.id),
               CASE WHEN LOWER(LTRIM(RTRIM(j.[p]))) IN (''1'',''true'') THEN 1 ELSE 0 END
        FROM OPENJSON(@Rows)
             WITH (id INT ''$.id'', p NVARCHAR(10) ''$.p'') AS j;

        IF NOT EXISTS (SELECT 1 FROM @tbl)
            THROW 50178, ''No valid attendance rows were supplied.'', 1;

        IF EXISTS
        (
            SELECT 1
            FROM @tbl AS t
            WHERE NOT EXISTS (SELECT 1 FROM tbl.STUDENT WHERE StudentID = t.StudentID)
               OR NOT EXISTS
               (
                    SELECT 1 FROM tbl.GRADES WHERE StudentID = t.StudentID AND CourseID = @CourseID
                    UNION
                    SELECT 1 FROM tbl.ATTENDANCE WHERE StudentID = t.StudentID AND CourseID = @CourseID
               )
        )
            THROW 50179, ''One or more students do not belong to this course.'', 1;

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
        WHERE NOT EXISTS
        (
            SELECT 1
            FROM tbl.ATTENDANCE AS a WITH (UPDLOCK, HOLDLOCK)
            WHERE a.StudentID = t.StudentID
              AND a.CourseID = @CourseID
              AND a.AttendanceDate = @Date
        );

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;';

PRINT 'Daily attendance uniqueness and secure save procedure are ready.';
GO
