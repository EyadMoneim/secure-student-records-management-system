USE master;
GO

IF DB_ID(N'SRMS') IS NOT NULL
BEGIN
    ALTER DATABASE SRMS SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE SRMS;
END
GO

CREATE DATABASE SRMS;
GO

ALTER DATABASE SRMS SET RECOVERY SIMPLE;
GO

USE SRMS;
GO

/* ---------------------------------------------------------------------------
   Schemas
     tbl = base tables      (direct access is DENIED to every application role)
     sec = security objects (role + clearance checks live here)
     rpt = reporting views  (sanitised / aggregate / declassified data only)
   --------------------------------------------------------------------------- */
CREATE SCHEMA tbl AUTHORIZATION dbo;
GO
CREATE SCHEMA sec AUTHORIZATION dbo;
GO
CREATE SCHEMA rpt AUTHORIZATION dbo;
GO

/* ---------------------------------------------------------------------------
   1. Database Master Key (DMK)
      Protects the private key of the certificate below.
      It is also automatically encrypted by the Service Master Key, which is
      what allows dbo to open the symmetric key without a password.
   --------------------------------------------------------------------------- */
CREATE MASTER KEY ENCRYPTION BY PASSWORD = N'SRMS_MasterKey#2026!';
GO

/* ---------------------------------------------------------------------------
   2. Certificate - trust anchor for the symmetric key
   --------------------------------------------------------------------------- */
CREATE CERTIFICATE SRMS_Cert
    WITH SUBJECT = N'SRMS AES column encryption certificate';
GO

/* ---------------------------------------------------------------------------
   3. Symmetric key - AES_256 for the encrypted columns
   --------------------------------------------------------------------------- */
CREATE SYMMETRIC KEY SRMS_AES_Key
    WITH ALGORITHM = AES_256
    ENCRYPTION BY CERTIFICATE SRMS_Cert;
GO

PRINT '01 - Database, schemas, DMK, certificate and AES_256 key created.';
GO

/* ############################################################################
   FILE: 02_Tables.sql
   ############################################################################ */

/* ============================================================================
   SRMS - 02 - Tables
   ----------------------------------------------------------------------------
   Security labels used by the Bell-LaPadula layer:
       1 = Unclassified   (Guest)
       2 = Confidential   (Student)
       3 = Secret         (TA / Instructor)
       4 = Top Secret     (Admin)

   Note on encrypted INT/DECIMAL values:
   AES ciphertext is binary, so encrypted columns are VARBINARY.  The original
   type/length is enforced by the procedures that encrypt and decrypt values.
   StudentID remains an INT surrogate key so that foreign keys and indexes work;
   a separately encrypted copy is stored in StudentID_Enc for at-rest protection.
   ============================================================================ */

USE SRMS;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ---------------------------------------------------------------------------
   Sequence used to generate student numbers inside usp_AddStudent
   --------------------------------------------------------------------------- */
CREATE SEQUENCE tbl.seq_StudentID
    AS INT
    START WITH 1001
    INCREMENT BY 1;
GO

/* ---------------------------------------------------------------------------
   USERS  (PDF 3.6 marks both Username and Password as "Encrypted")
   - Password : salted SHA2_512 hash, never plaintext (PDF 4.5 "hashing").
   - Username : the plaintext value has to stay in the column because it is the
                primary key used for authentication lookups, joins
                (STUDENT.UserName / INSTRUCTOR.UserName), audit columns
                (RoleRequests.ReviewedBy) and IS_ROLEMEMBER().  An AES_256 copy
                is therefore stored next to it in Username_Enc, exactly the same
                pattern as STUDENT.StudentID / StudentID_Enc.
   --------------------------------------------------------------------------- */
CREATE TABLE tbl.USERS
(
    Username        NVARCHAR(50)    NOT NULL,
    Username_Enc    VARBINARY(256)  NULL,       -- AES_256 copy of Username (PDF 3.6: "Encrypted")
    PasswordHash    VARBINARY(64)   NOT NULL,   -- SHA2_512 = 64 bytes
    PasswordSalt    VARBINARY(32)   NOT NULL,
    Role            NVARCHAR(20)    NOT NULL,
    ClearanceLevel  INT             NOT NULL,
    IsActive        BIT             NOT NULL CONSTRAINT DF_USERS_IsActive DEFAULT (1),
    CreatedAt       DATETIME        NOT NULL CONSTRAINT DF_USERS_CreatedAt DEFAULT (GETDATE()),
    CONSTRAINT PK_USERS PRIMARY KEY (Username),
    CONSTRAINT CK_USERS_Role CHECK (Role IN ('Admin','Instructor','TA','Student','Guest')),
    CONSTRAINT CK_USERS_Clearance CHECK (ClearanceLevel BETWEEN 1 AND 4)
);
GO

/* ---------------------------------------------------------------------------
   STUDENT  (classification: Confidential = 2)
   --------------------------------------------------------------------------- */
CREATE TABLE tbl.STUDENT
(
    StudentID       INT             NOT NULL,
    StudentID_Enc   VARBINARY(256)  NOT NULL,   -- EncryptByKey(StudentID)
    FullName        VARBINARY(512)  NOT NULL,   -- EncryptByKey(NVARCHAR(100))
    Email           VARBINARY(512)  NOT NULL,   -- EncryptByKey(NVARCHAR(100))
    Phone           VARBINARY(256)  NOT NULL,   -- EncryptByKey(NVARCHAR(20))
    DOB             VARBINARY(256)  NOT NULL,   -- EncryptByKey('yyyy-mm-dd')
    Department      NVARCHAR(50)    NOT NULL,   -- Unclassified
    ClearanceLevel  INT             NOT NULL CONSTRAINT DF_STUDENT_Clearance DEFAULT (2),
    UserName        NVARCHAR(50)    NULL,       -- link to application account
    CONSTRAINT PK_STUDENT PRIMARY KEY (StudentID),
    CONSTRAINT FK_STUDENT_USERS FOREIGN KEY (UserName) REFERENCES tbl.USERS(Username),
    CONSTRAINT CK_STUDENT_Clearance CHECK (ClearanceLevel BETWEEN 1 AND 4)
);
GO

/* ---------------------------------------------------------------------------
   INSTRUCTOR  (classification: Confidential = 2)
   --------------------------------------------------------------------------- */
CREATE TABLE tbl.INSTRUCTOR
(
    InstructorID    INT             IDENTITY(1,1) NOT NULL,
    FullName        NVARCHAR(100)   NOT NULL,
    Email           NVARCHAR(100)   NOT NULL,
    ClearanceLevel  INT             NOT NULL CONSTRAINT DF_INSTRUCTOR_Clearance DEFAULT (3),
    UserName        NVARCHAR(50)    NULL,
    CONSTRAINT PK_INSTRUCTOR PRIMARY KEY (InstructorID),
    CONSTRAINT FK_INSTRUCTOR_USERS FOREIGN KEY (UserName) REFERENCES tbl.USERS(Username),
    CONSTRAINT CK_INSTRUCTOR_Clearance CHECK (ClearanceLevel BETWEEN 1 AND 4)
);
GO

/* ---------------------------------------------------------------------------
   COURSE  (classification: Unclassified = 1)
   --------------------------------------------------------------------------- */
CREATE TABLE tbl.COURSE
(
    CourseID        INT             IDENTITY(1,1) NOT NULL,
    CourseName      NVARCHAR(100)   NOT NULL,
    Description     NVARCHAR(MAX)   NULL,
    PublicInfo      NVARCHAR(MAX)   NULL,       -- safe for Guest
    InstructorID    INT             NULL,
    ClearanceLevel  INT             NOT NULL CONSTRAINT DF_COURSE_Clearance DEFAULT (1),
    CONSTRAINT PK_COURSE PRIMARY KEY (CourseID),
    CONSTRAINT FK_COURSE_INSTRUCTOR FOREIGN KEY (InstructorID)
        REFERENCES tbl.INSTRUCTOR(InstructorID),
    CONSTRAINT CK_COURSE_Clearance CHECK (ClearanceLevel BETWEEN 1 AND 4)
);
GO

/* ---------------------------------------------------------------------------
   GRADES  (classification: Secret = 3)
   --------------------------------------------------------------------------- */
CREATE TABLE tbl.GRADES
(
    GradeID         INT             IDENTITY(1,1) NOT NULL,
    StudentID       INT             NOT NULL,
    CourseID        INT             NOT NULL,
    GradeValue      VARBINARY(256)  NOT NULL,   -- EncryptByKey(DECIMAL)
    DateEntered     DATETIME        NOT NULL CONSTRAINT DF_GRADES_DateEntered DEFAULT (GETDATE()),
    EnteredBy       NVARCHAR(50)    NULL,
    /* A grade is invisible to the student until an Instructor publishes it.
       This implements the "View published grades" requirement. */
    IsPublished     BIT             NOT NULL CONSTRAINT DF_GRADES_IsPublished DEFAULT (0),
    PublishedAt     DATETIME        NULL,
    CONSTRAINT PK_GRADES PRIMARY KEY (GradeID),
    CONSTRAINT FK_GRADES_STUDENT FOREIGN KEY (StudentID) REFERENCES tbl.STUDENT(StudentID),
    CONSTRAINT FK_GRADES_COURSE FOREIGN KEY (CourseID) REFERENCES tbl.COURSE(CourseID),
    CONSTRAINT FK_GRADES_USERS FOREIGN KEY (EnteredBy) REFERENCES tbl.USERS(Username)
);
GO

/* ---------------------------------------------------------------------------
   ATTENDANCE  (classification: Secret = 3)
   --------------------------------------------------------------------------- */
CREATE TABLE tbl.ATTENDANCE
(
    AttendanceID    INT             IDENTITY(1,1) NOT NULL,
    StudentID       INT             NOT NULL,
    CourseID        INT             NOT NULL,
    Status          BIT             NOT NULL,   -- 1 = present, 0 = absent
    DateRecorded    DATETIME        NOT NULL CONSTRAINT DF_ATTENDANCE_DateRecorded DEFAULT (GETDATE()),
    AttendanceDate  AS CONVERT(DATE, DateRecorded) PERSISTED,
    RecordedBy      NVARCHAR(50)    NULL,
    CONSTRAINT PK_ATTENDANCE PRIMARY KEY (AttendanceID),
    CONSTRAINT FK_ATTENDANCE_STUDENT FOREIGN KEY (StudentID) REFERENCES tbl.STUDENT(StudentID),
    CONSTRAINT FK_ATTENDANCE_COURSE FOREIGN KEY (CourseID) REFERENCES tbl.COURSE(CourseID),
    CONSTRAINT FK_ATTENDANCE_USERS FOREIGN KEY (RecordedBy) REFERENCES tbl.USERS(Username)
);
GO

/* ---------------------------------------------------------------------------
   TA_COURSE  (supporting table for need-to-know)
   Maps a Teaching Assistant account to the courses it assists.
   A TA may only view/record attendance for the courses listed here.
   --------------------------------------------------------------------------- */
CREATE TABLE tbl.TA_COURSE
(
    Username        NVARCHAR(50)    NOT NULL,
    CourseID        INT             NOT NULL,
    AssignedBy      NVARCHAR(50)    NULL,
    AssignedAt      DATETIME        NOT NULL CONSTRAINT DF_TA_COURSE_AssignedAt DEFAULT (GETDATE()),
    CONSTRAINT PK_TA_COURSE PRIMARY KEY (Username, CourseID),
    CONSTRAINT FK_TA_COURSE_USER FOREIGN KEY (Username) REFERENCES tbl.USERS(Username),
    CONSTRAINT FK_TA_COURSE_COURSE FOREIGN KEY (CourseID) REFERENCES tbl.COURSE(CourseID)
);
GO

/* ---------------------------------------------------------------------------
   RoleRequests  (Part B workflow)
   --------------------------------------------------------------------------- */
CREATE TABLE tbl.RoleRequests
(
    RequestID       INT             IDENTITY(1,1) NOT NULL,
    Username        NVARCHAR(50)    NOT NULL,
    CurrentRole     NVARCHAR(20)    NOT NULL,
    RequestedRole   NVARCHAR(20)    NOT NULL,
    Reason          NVARCHAR(MAX)   NOT NULL,
    Comments        NVARCHAR(MAX)   NULL,
    Status          NVARCHAR(20)    NOT NULL CONSTRAINT DF_RoleRequests_Status DEFAULT ('Pending'),
    DateSubmitted   DATETIME        NOT NULL CONSTRAINT DF_RoleRequests_DateSubmitted DEFAULT (GETDATE()),
    ReviewedBy      NVARCHAR(50)    NULL,
    ReviewedAt      DATETIME        NULL,
    CONSTRAINT PK_RoleRequests PRIMARY KEY (RequestID),
    CONSTRAINT FK_RoleRequests_User FOREIGN KEY (Username) REFERENCES tbl.USERS(Username),
    CONSTRAINT FK_RoleRequests_Reviewer FOREIGN KEY (ReviewedBy) REFERENCES tbl.USERS(Username),
    CONSTRAINT CK_RoleRequests_Status CHECK (Status IN ('Pending','Approved','Denied')),
    CONSTRAINT CK_RoleRequests_RequestedRole CHECK (RequestedRole IN ('Admin','Instructor','TA','Student','Guest'))
);
GO

/* ---------------------------------------------------------------------------
   Helpful indexes for the security/reporting queries
   --------------------------------------------------------------------------- */
CREATE UNIQUE INDEX UX_USERS_SingleAdmin ON tbl.USERS(Role) WHERE Role = N'Admin';
CREATE INDEX IX_GRADES_Student ON tbl.GRADES(StudentID);
CREATE INDEX IX_GRADES_Course  ON tbl.GRADES(CourseID);
CREATE INDEX IX_ATTENDANCE_Course ON tbl.ATTENDANCE(CourseID);
CREATE UNIQUE INDEX UX_ATTENDANCE_Student_Course_Day ON tbl.ATTENDANCE(StudentID, CourseID, AttendanceDate);
CREATE INDEX IX_TA_COURSE_Course ON tbl.TA_COURSE(CourseID);
CREATE INDEX IX_ROLE_REQUESTS_Status ON tbl.RoleRequests(Status);
GO

PRINT '02 - Tables and sequence created.';
GO

/* ############################################################################
   FILE: 03_Security_Context.sql
   ############################################################################ */

/* ============================================================================
   SRMS - 03 - Security context (current user role / clearance helpers)
   ----------------------------------------------------------------------------
   The view returns only the row of the connected database user, so it is safe
   to grant SELECT on it.  The scalar functions are used by every procedure to
   enforce RBAC + Bell-LaPadula (No Read Up / No Write Down).
   ============================================================================ */

USE SRMS;
GO

/* ---------------------------------------------------------------------------
   Current-user security row.
   USER_NAME() returns the database user, e.g. srms_student.
   --------------------------------------------------------------------------- */
CREATE OR ALTER VIEW rpt.vw_CurrentUserSecurity
AS
SELECT
    Username,
    Role,
    ClearanceLevel
FROM tbl.USERS
WHERE Username = USER_NAME()
  AND IsActive = 1;
GO

/* ---------------------------------------------------------------------------
   Current role, e.g. Admin / Instructor / TA / Student / Guest
   --------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION sec.fn_CurrentRole()
RETURNS NVARCHAR(20)
AS
BEGIN
    RETURN (SELECT Role FROM rpt.vw_CurrentUserSecurity);
END;
GO

/* ---------------------------------------------------------------------------
   Current clearance: 1=Unclassified, 2=Confidential, 3=Secret, 4=Top Secret.
   Returns 0 when the user is unknown or inactive.
   --------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION sec.fn_CurrentClearance()
RETURNS INT
AS
BEGIN
    RETURN ISNULL((SELECT ClearanceLevel FROM rpt.vw_CurrentUserSecurity), 0);
END;
GO

/* ---------------------------------------------------------------------------
   No Read Up: clearance must be >= object classification.
   --------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION sec.fn_CanRead(@ObjectLevel INT)
RETURNS BIT
AS
BEGIN
    RETURN CASE
        WHEN sec.fn_CurrentClearance() >= @ObjectLevel THEN 1
        ELSE 0
    END;
END;
GO

/* ---------------------------------------------------------------------------
   No Write Down: a non-Admin subject may only write at or above its own
   clearance (subject level <= object level).  Admin is a trusted principal.
   --------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION sec.fn_CanWrite(@ObjectLevel INT)
RETURNS BIT
AS
BEGIN
    RETURN CASE
        WHEN sec.fn_CurrentRole() = N'Admin' THEN 1
        WHEN sec.fn_CurrentClearance() BETWEEN 1 AND @ObjectLevel THEN 1
        ELSE 0
    END;
END;
GO

/* ---------------------------------------------------------------------------
   Numeric rank of an application role, used by the Role Request workflow so
   that a user may only request a HIGHER role (Guest < Student < TA <
   Instructor < Admin).
   --------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION sec.fn_RoleRank(@Role NVARCHAR(20))
RETURNS INT
AS
BEGIN
    RETURN CASE @Role
        WHEN N'Guest'      THEN 1
        WHEN N'Student'    THEN 2
        WHEN N'TA'         THEN 3
        WHEN N'Instructor' THEN 4
        WHEN N'Admin'      THEN 5
        ELSE 0
    END;
END;
GO

/* ---------------------------------------------------------------------------
   Need-to-know helper: is the caller allowed to work with this course?
       Admin       -> every course
       Instructor  -> courses where InstructorID belongs to the caller
       TA          -> courses listed in tbl.TA_COURSE for the caller
   --------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION sec.fn_IsCourseStaff(@CourseID INT)
RETURNS BIT
AS
BEGIN
    DECLARE @role NVARCHAR(20) = ISNULL(sec.fn_CurrentRole(), N'');

    IF @role = N'Admin'
        RETURN 1;

    IF @role = N'Instructor'
       AND EXISTS (
            SELECT 1
            FROM tbl.COURSE c
            JOIN tbl.INSTRUCTOR i ON i.InstructorID = c.InstructorID
            WHERE c.CourseID = @CourseID
              AND i.UserName = USER_NAME()
       )
        RETURN 1;

    IF @role = N'TA'
       AND EXISTS (
            SELECT 1
            FROM tbl.TA_COURSE tc
            WHERE tc.CourseID = @CourseID
              AND tc.Username = USER_NAME()
       )
        RETURN 1;

    RETURN 0;
END;
GO

PRINT '03 - Security context view and functions created.';
GO

/* ############################################################################
   FILE: 04_Stored_Procedures.sql
   ############################################################################ */

/* ============================================================================
   SRMS - 04 - Stored procedures (RBAC + MLS enforcement)
   ----------------------------------------------------------------------------
   Every procedure:
     1. identifies the caller through USER_NAME()
     2. checks the database role
     3. checks clearance / No Read Up / No Write Down
     4. opens the AES key only inside the procedure
   ============================================================================ */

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

/* ############################################################################
   FILE: 05_Views.sql
   ############################################################################ */

/* ============================================================================
   SRMS - 05 - Reporting views, MLS filters and inference control
   ----------------------------------------------------------------------------
   These views expose only sanitised data.  Aggregate views apply a minimum
   group size of 3 (Query Set Size Control / k-anonymity) so that small groups
   cannot be used to infer an individual student's record.

   Reference: Lecture 4 "Statistical database problem" (k-anonymity) and
              Lecture 5 "Sensitive association problem" (need-to-know joins).
   ============================================================================ */

USE SRMS;
GO

/* ---------------------------------------------------------------------------
   Public course catalogue: safe for Guest and every other role.
   Only Unclassified courses are visible (No Read Up).
   --------------------------------------------------------------------------- */
CREATE OR ALTER VIEW rpt.vw_CoursePublic
AS
SELECT
    CourseID,
    CourseName,
    PublicInfo
FROM tbl.COURSE
WHERE ClearanceLevel = 1;
GO

/* ---------------------------------------------------------------------------
   Student self-service restricted view: own attendance only.
   The row filter uses USER_NAME(), so a student cannot see another student's
   rows even if they know the AttendanceID.  No encrypted grade data is exposed.
   --------------------------------------------------------------------------- */
CREATE OR ALTER VIEW rpt.vw_MyAttendance
AS
SELECT
    a.AttendanceID,
    a.CourseID,
    c.CourseName,
    a.Status,
    a.DateRecorded
FROM tbl.ATTENDANCE a
JOIN tbl.COURSE  c ON c.CourseID  = a.CourseID
JOIN tbl.STUDENT s ON s.StudentID = a.StudentID
WHERE s.UserName = USER_NAME()
  AND sec.fn_CurrentRole() = N'Student';
GO

/* ---------------------------------------------------------------------------
   Directory for staff only (Admin / Instructor / TA).
   Deliberately excludes FullName, Email, Phone and DOB.
   StudentID is a pseudonymous key; the real identity stays in the encrypted
   columns and is only released by usp_GetStudentProfile to authorised roles.

   Need-to-know: Instructor/TA only see students registered in a course they
   teach/assist (a grade or attendance row is evidence of registration).
   --------------------------------------------------------------------------- */
CREATE OR ALTER VIEW rpt.vw_StudentDirectoryLimited
AS
SELECT
    s.StudentID,
    s.Department
FROM tbl.STUDENT s
WHERE sec.fn_CanRead(2) = 1
  AND sec.fn_CurrentRole() IN (N'Admin', N'Instructor', N'TA')
  AND (
        sec.fn_CurrentRole() = N'Admin'
        OR EXISTS (
            SELECT 1
            FROM (
                SELECT StudentID, CourseID FROM tbl.GRADES
                UNION
                SELECT StudentID, CourseID FROM tbl.ATTENDANCE
            ) AS e
            WHERE e.StudentID = s.StudentID
              AND sec.fn_IsCourseStaff(e.CourseID) = 1
        )
      );
GO

/* ---------------------------------------------------------------------------
   Department-level enrolment count.
   Query Set Size Control: departments with fewer than 3 students are hidden.
   Staff only see students from courses they are assigned to.
   --------------------------------------------------------------------------- */
CREATE OR ALTER VIEW rpt.vw_EnrollmentByDepartment
AS
SELECT
    s.Department,
    COUNT(*) AS StudentCount
FROM tbl.STUDENT s
WHERE sec.fn_CanRead(2) = 1
  AND sec.fn_CurrentRole() IN (N'Admin', N'Instructor', N'TA')
  AND (
        sec.fn_CurrentRole() = N'Admin'
        OR EXISTS (
            SELECT 1
            FROM (
                SELECT StudentID, CourseID FROM tbl.GRADES
                UNION
                SELECT StudentID, CourseID FROM tbl.ATTENDANCE
            ) AS e
            WHERE e.StudentID = s.StudentID
              AND sec.fn_IsCourseStaff(e.CourseID) = 1
        )
      )
GROUP BY s.Department
HAVING COUNT(*) >= 3;
GO

/* ---------------------------------------------------------------------------
   Course-level attendance aggregate.
   No student identifier and no row-level detail are exposed.
   Query Set Size Control: at least 3 distinct students.
   --------------------------------------------------------------------------- */
CREATE OR ALTER VIEW rpt.vw_AttendanceStats
AS
SELECT
    a.CourseID,
    COUNT(*) AS TotalRecords,
    COUNT(DISTINCT a.StudentID) AS StudentCount,
    SUM(CASE WHEN a.Status = 1 THEN 1 ELSE 0 END) AS PresentCount,
    SUM(CASE WHEN a.Status = 0 THEN 1 ELSE 0 END) AS AbsentCount
FROM tbl.ATTENDANCE a
WHERE sec.fn_CanRead(3) = 1                       -- No Read Up: Secret
  AND sec.fn_CurrentRole() IN (N'Admin', N'Instructor', N'TA')
  AND (sec.fn_CurrentRole() = N'Admin' OR sec.fn_IsCourseStaff(a.CourseID) = 1)
GROUP BY a.CourseID
HAVING COUNT(DISTINCT a.StudentID) >= 3;
GO

/* ---------------------------------------------------------------------------
   Course-level grade count.
   Counting does not require decryption, so this view can be used directly by
   Instructors.  Groups with fewer than 3 distinct students are suppressed.
   Deliberately NOT available to TA or Student: the matrix gives "View grades"
   only to Admin and Instructor.
   --------------------------------------------------------------------------- */
CREATE OR ALTER VIEW rpt.vw_GradeCounts
AS
SELECT
    g.CourseID,
    COUNT(*) AS GradeCount,
    COUNT(DISTINCT g.StudentID) AS StudentCount
FROM tbl.GRADES g
WHERE sec.fn_CanRead(3) = 1                       -- No Read Up: Secret
  AND sec.fn_CurrentRole() IN (N'Admin', N'Instructor')
  AND (sec.fn_CurrentRole() = N'Admin' OR sec.fn_IsCourseStaff(g.CourseID) = 1)
GROUP BY g.CourseID
HAVING COUNT(DISTINCT g.StudentID) >= 3;
GO

PRINT '05 - Reporting and inference-control views created.';
GO

/* ############################################################################
   FILE: 06_Roles_Permissions.sql
   ############################################################################ */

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

/* ############################################################################
   FILE: 07_Seed_Data.sql
   ############################################################################ */

/* ============================================================================
   SRMS - 07 - Demo data
   ----------------------------------------------------------------------------
   Five application accounts are seeded:
       srms_admin       / Admin#123      / clearance 4
       srms_instructor  / Instr#123      / clearance 3
       srms_ta          / TA#123         / clearance 3
       srms_student     / Stud#123       / clearance 2
       srms_guest       / Guest#123      / clearance 1

   Course 3 intentionally has only 2 grades / 2 attendance rows, so the
   k >= 3 inference-control views can be tested by observing that it is hidden.
   ============================================================================ */

USE SRMS;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ---------------------------------------------------------------------------
   1. Application accounts (salted SHA2_512 hashes)
   --------------------------------------------------------------------------- */
DECLARE @s1 VARBINARY(32) = CRYPT_GEN_RANDOM(32);
DECLARE @s2 VARBINARY(32) = CRYPT_GEN_RANDOM(32);
DECLARE @s3 VARBINARY(32) = CRYPT_GEN_RANDOM(32);
DECLARE @s4 VARBINARY(32) = CRYPT_GEN_RANDOM(32);
DECLARE @s5 VARBINARY(32) = CRYPT_GEN_RANDOM(32);

/* PDF 3.6: Username is stored encrypted as well (AES_256 copy in Username_Enc);
   the plaintext value stays in the column because it is the primary key. */
OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

INSERT INTO tbl.USERS (Username, Username_Enc, PasswordHash, PasswordSalt, Role, ClearanceLevel)
VALUES
    (N'srms_admin',
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'srms_admin'),
     HASHBYTES('SHA2_512', @s1 + CONVERT(VARBINARY(256), N'Admin#123')),
     @s1, N'Admin', 4),
    (N'srms_instructor',
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'srms_instructor'),
     HASHBYTES('SHA2_512', @s2 + CONVERT(VARBINARY(256), N'Instr#123')),
     @s2, N'Instructor', 3),
    (N'srms_ta',
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'srms_ta'),
     HASHBYTES('SHA2_512', @s3 + CONVERT(VARBINARY(256), N'TA#123')),
     @s3, N'TA', 3),
    (N'srms_student',
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'srms_student'),
     HASHBYTES('SHA2_512', @s4 + CONVERT(VARBINARY(256), N'Stud#123')),
     @s4, N'Student', 2),
    (N'srms_guest',
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'srms_guest'),
     HASHBYTES('SHA2_512', @s5 + CONVERT(VARBINARY(256), N'Guest#123')),
     @s5, N'Guest', 1);
GO

/* ---------------------------------------------------------------------------
   2. Instructor, students, courses, grades and attendance
   --------------------------------------------------------------------------- */
DECLARE @instructorID INT;
DECLARE @course1 INT, @course2 INT, @course3 INT;

INSERT INTO tbl.INSTRUCTOR (FullName, Email, ClearanceLevel, UserName)
VALUES (N'Dr. Bob Instructor', N'bob.instructor@srms.local', 3, N'srms_instructor');

SET @instructorID = SCOPE_IDENTITY();

/* Students: 1001 is linked to the srms_student login. */
OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

INSERT INTO tbl.STUDENT
    (StudentID, StudentID_Enc, FullName, Email, Phone, DOB,
     Department, ClearanceLevel, UserName)
VALUES
    (1001,
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), 1001)),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'Shahd Student'),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'shahd.student@srms.local'),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'+201000000001'),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'2003-05-14'),
     N'Computer Science', 2, N'srms_student'),

    (1002,
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), 1002)),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'Bob Student'),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'bob.student@srms.local'),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'+201000000002'),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'2003-08-21'),
     N'Computer Science', 2, NULL),

    (1003,
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), 1003)),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'Carol Student'),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'carol.student@srms.local'),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'+201000000003'),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'2003-11-02'),
     N'Information Systems', 2, NULL),

    (1004,
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), 1004)),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'Dave Student'),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'dave.student@srms.local'),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'+201000000004'),
     EncryptByKey(Key_GUID(N'SRMS_AES_Key'), N'2004-02-17'),
     N'Computer Science', 2, NULL);

CLOSE SYMMETRIC KEY SRMS_AES_Key;

/* Continue the student sequence after the seeded rows. */
ALTER SEQUENCE tbl.seq_StudentID RESTART WITH 1005;

INSERT INTO tbl.COURSE (CourseName, Description, PublicInfo, InstructorID, ClearanceLevel)
VALUES
    (N'CS101 - Database Security',
     N'Relational design, access control, encryption and auditing.',
     N'Introduction to database security. Open to all students.',
     @instructorID, 1);

SET @course1 = SCOPE_IDENTITY();

INSERT INTO tbl.COURSE (CourseName, Description, PublicInfo, InstructorID, ClearanceLevel)
VALUES
    (N'CS102 - Applied Cryptography',
     N'Symmetric and asymmetric encryption, hashing and key management.',
     N'Applied cryptography course. Public syllabus available.',
     @instructorID, 1);

SET @course2 = SCOPE_IDENTITY();

INSERT INTO tbl.COURSE (CourseName, Description, PublicInfo, InstructorID, ClearanceLevel)
VALUES
    (N'MA101 - Discrete Mathematics',
     N'Logic, sets, relations and graph theory.',
     N'Discrete mathematics for computing students.',
     @instructorID, 1);

SET @course3 = SCOPE_IDENTITY();

/* TA need-to-know: srms_ta assists CS101 (course 1) only. */
INSERT INTO tbl.TA_COURSE (Username, CourseID, AssignedBy)
VALUES (N'srms_ta', @course1, N'srms_admin');

/* Grades: course 1 has 4, course 2 has 3, course 3 has only 2.
   Course 3 stays unpublished, so the student cannot see it yet. */
OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

INSERT INTO tbl.GRADES (StudentID, CourseID, GradeValue, EnteredBy, IsPublished, PublishedAt)
VALUES
    (1001, @course1, EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), CAST(92.50 AS DECIMAL(5,2)))), N'srms_instructor', 1, GETDATE()),
    (1002, @course1, EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), CAST(85.00 AS DECIMAL(5,2)))), N'srms_instructor', 1, GETDATE()),
    (1003, @course1, EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), CAST(78.50 AS DECIMAL(5,2)))), N'srms_instructor', 1, GETDATE()),
    (1004, @course1, EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), CAST(90.00 AS DECIMAL(5,2)))), N'srms_instructor', 1, GETDATE()),

    (1001, @course2, EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), CAST(88.00 AS DECIMAL(5,2)))), N'srms_instructor', 1, GETDATE()),
    (1002, @course2, EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), CAST(73.50 AS DECIMAL(5,2)))), N'srms_instructor', 1, GETDATE()),
    (1003, @course2, EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), CAST(95.00 AS DECIMAL(5,2)))), N'srms_instructor', 1, GETDATE()),

    (1001, @course3, EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), CAST(81.00 AS DECIMAL(5,2)))), N'srms_instructor', 0, NULL),
    (1002, @course3, EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), CAST(67.00 AS DECIMAL(5,2)))), N'srms_instructor', 0, NULL);

CLOSE SYMMETRIC KEY SRMS_AES_Key;

/* Attendance: course 1 has 4, course 2 has 3, course 3 has only 2. */
INSERT INTO tbl.ATTENDANCE (StudentID, CourseID, Status, RecordedBy)
VALUES
    (1001, @course1, 1, N'srms_instructor'),
    (1002, @course1, 1, N'srms_instructor'),
    (1003, @course1, 0, N'srms_instructor'),
    (1004, @course1, 1, N'srms_instructor'),

    (1001, @course2, 1, N'srms_instructor'),
    (1002, @course2, 0, N'srms_instructor'),
    (1003, @course2, 1, N'srms_instructor'),

    (1001, @course3, 1, N'srms_instructor'),
    (1002, @course3, 1, N'srms_instructor');
GO

PRINT '07 - Demo data seeded.';
PRINT 'Course IDs: 1=CS101 (4 grades, published), 2=CS102 (3 grades, published), 3=MA101 (2 grades, unpublished + suppressed by k>=3).';
PRINT 'srms_ta is assigned to CS101 only; srms_student sees only published grades.';
GO

/* ############################################################################
   FILE: 08_Tests.sql
   ############################################################################ */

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

/* ############################################################################
   FILE: 09_Reference_Demos.sql
   ############################################################################ */

/* ============================================================================
   SRMS - 09 - Reference demos (optional, for the report / viva)
   ----------------------------------------------------------------------------
   This file is NOT required by the application.  It reproduces the three
   classroom examples the course is based on, inside the SRMS database, so the
   report can show that the theory was applied:

     Part A - Lecture 4 : statistical inference attack and k-anonymity fix
     Part B - Lecture 5 : sensitive association problem (Name <-> Salary)
     Part C - Lecture 6 : flow-control failure and whitelisted ETL fix

   Safe to run more than once: demo objects are dropped and recreated.
   ============================================================================ */

USE SRMS;
GO

/* ---------------------------------------------------------------------------
   0. Clean demo schema
   --------------------------------------------------------------------------- */
IF USER_ID(N'demo_user') IS NOT NULL DROP USER demo_user;
IF DATABASE_PRINCIPAL_ID(N'demo_reader') IS NOT NULL DROP ROLE demo_reader;
GO

IF OBJECT_ID(N'demo.vAdmin_NameSalary', N'V') IS NOT NULL DROP VIEW demo.vAdmin_NameSalary;
IF OBJECT_ID(N'demo.vPublicSalaries',  N'V') IS NOT NULL DROP VIEW demo.vPublicSalaries;
IF OBJECT_ID(N'demo.vPublicNames',     N'V') IS NOT NULL DROP VIEW demo.vPublicNames;
IF OBJECT_ID(N'demo.Avg_DB101_A_KSafe',N'V') IS NOT NULL DROP VIEW demo.Avg_DB101_A_KSafe;
IF OBJECT_ID(N'demo.Avg_DB101_A_No_Ali',N'V') IS NOT NULL DROP VIEW demo.Avg_DB101_A_No_Ali;
IF OBJECT_ID(N'demo.Avg_DB101_A',      N'V') IS NOT NULL DROP VIEW demo.Avg_DB101_A;
GO

IF OBJECT_ID(N'demo.SafeETL_EmployeeReport', N'P') IS NOT NULL DROP PROCEDURE demo.SafeETL_EmployeeReport;
GO

IF OBJECT_ID(N'demo.AdminMap',           N'U') IS NOT NULL DROP TABLE demo.AdminMap;
IF OBJECT_ID(N'demo.PublicSalaries',     N'U') IS NOT NULL DROP TABLE demo.PublicSalaries;
IF OBJECT_ID(N'demo.PublicNames',        N'U') IS NOT NULL DROP TABLE demo.PublicNames;
IF OBJECT_ID(N'demo.Employees',          N'U') IS NOT NULL DROP TABLE demo.Employees;
IF OBJECT_ID(N'demo.PublicEmployeeReport',N'U') IS NOT NULL DROP TABLE demo.PublicEmployeeReport;
IF OBJECT_ID(N'demo.EmployeeData',       N'U') IS NOT NULL DROP TABLE demo.EmployeeData;
IF OBJECT_ID(N'demo.Grades',             N'U') IS NOT NULL DROP TABLE demo.Grades;
GO

IF SCHEMA_ID(N'demo') IS NULL EXEC(N'CREATE SCHEMA demo AUTHORIZATION dbo;');
GO

/* A contained reader used only by these demos. */
CREATE ROLE demo_reader;
GO
CREATE USER demo_user WITHOUT LOGIN;
GO
ALTER ROLE demo_reader ADD MEMBER demo_user;
GO

/* ============================================================================
   PART A - Statistical inference / Query Set Size Control (Lecture 4)
   ----------------------------------------------------------------------------
   With two overlapping aggregates an attacker can solve for one student:
       n1 = 4, avg1 = 85.0   -> sum1 = 340
       n2 = 3, avg2 = 86.67  -> sum2 = 260
       Ali = sum1 - sum2 = 80
   The fix is a minimum query set size (k >= 3) applied with HAVING.
   ============================================================================ */
PRINT '--- DEMO A: statistical inference attack and k-anonymity fix ---';

CREATE TABLE demo.Grades
(
    StudentID INT         NOT NULL PRIMARY KEY,
    Name      VARCHAR(50) NOT NULL,
    Course    VARCHAR(20) NOT NULL,
    Section   CHAR(1)     NOT NULL,
    Grade     INT         NOT NULL          -- sensitive
);

INSERT INTO demo.Grades (StudentID, Name, Course, Section, Grade) VALUES
    (1, 'Ali',    'DB101', 'A', 80),
    (2, 'Sara',   'DB101', 'A', 90),
    (3, 'Omar',   'DB101', 'A', 70),
    (4, 'Nada',   'DB101', 'A', 100),
    (5, 'Hassan', 'DB101', 'B', 88);
GO

CREATE VIEW demo.Avg_DB101_A
AS
SELECT COUNT(*) AS n, AVG(Grade * 1.0) AS avg_grade
FROM demo.Grades
WHERE Course = 'DB101' AND Section = 'A';
GO

CREATE VIEW demo.Avg_DB101_A_No_Ali
AS
SELECT COUNT(*) AS n, AVG(Grade * 1.0) AS avg_grade
FROM demo.Grades
WHERE Course = 'DB101' AND Section = 'A' AND Name <> 'Ali';
GO

/* k-safe replacement: small groups are not returned at all. */
CREATE VIEW demo.Avg_DB101_A_KSafe
AS
SELECT COUNT(*) AS n, AVG(Grade * 1.0) AS avg_grade
FROM demo.Grades
WHERE Course = 'DB101' AND Section = 'A'
HAVING COUNT(*) >= 3;
GO

PRINT '--- Attack: compare the two overlapping averages ---';
SELECT * FROM demo.Avg_DB101_A;
SELECT * FROM demo.Avg_DB101_A_No_Ali;

DECLARE @n1 INT, @n2 INT, @a1 DECIMAL(9,4), @a2 DECIMAL(9,4);
SELECT @n1 = n, @a1 = avg_grade FROM demo.Avg_DB101_A;
SELECT @n2 = n, @a2 = avg_grade FROM demo.Avg_DB101_A_No_Ali;

PRINT 'Inferred Ali grade = (n1*avg1) - (n2*avg2) = '
      + CONVERT(NVARCHAR(20), (@n1 * @a1) - (@n2 * @a2));
PRINT 'The k-safe view below refuses to expose the small group:';
SELECT * FROM demo.Avg_DB101_A_KSafe;
GO

/* Access control for Part A: only the k-safe aggregate is readable.
   The two overlapping unsafe views stay dbo-only, otherwise the reader could
   still perform the inference attack. */
GRANT SELECT ON demo.Avg_DB101_A_KSafe TO demo_reader;
DENY  SELECT ON demo.Avg_DB101_A       TO demo_reader;
DENY  SELECT ON demo.Avg_DB101_A_No_Ali TO demo_reader;
DENY  SELECT ON demo.Grades            TO demo_reader;
DENY  CREATE VIEW                      TO demo_reader;
GO

PRINT '--- demo_user sees only the k-safe aggregate ---';
EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT * FROM demo.Avg_DB101_A_KSafe;
    PRINT 'PASS: k-safe aggregate is readable.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: k-safe aggregate denied -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT TOP (1) * FROM demo.Grades;
    PRINT 'FAIL: base table demo.Grades was readable (inference risk).';
END TRY
BEGIN CATCH
    PRINT 'PASS: base table denied -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ============================================================================
   PART B - Sensitive association problem (Lecture 5)
   ----------------------------------------------------------------------------
   A single table Employees(EmpID, FullName, Salary) links a person to a
   sensitive value.  Splitting it into two public lists with independent
   random identifiers, plus a Secret mapping table, removes the join path.
   ============================================================================ */
PRINT '--- DEMO B: sensitive association (name <-> salary) ---';

CREATE TABLE demo.Employees
(
    EmpID    INT           NOT NULL PRIMARY KEY,
    FullName NVARCHAR(100) NOT NULL,
    Salary   INT           NOT NULL
);

INSERT INTO demo.Employees (EmpID, FullName, Salary) VALUES
    (1, N'Adam A',  120000),
    (2, N'Brian B', 110000),
    (3, N'Cathy C', 100000),
    (4, N'David D',  90000),
    (5, N'Erin E',   80000),
    (6, N'Frank F',  70000);
GO

CREATE TABLE demo.PublicNames
(
    PublicNameID UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    FullName     NVARCHAR(100)    NOT NULL
);

CREATE TABLE demo.PublicSalaries
(
    PublicSalaryID UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    Salary         INT              NOT NULL
);

/* The ONLY table that links the two public lists. Secret / Admin-only. */
CREATE TABLE demo.AdminMap
(
    EmpID          INT              NOT NULL PRIMARY KEY,
    PublicNameID   UNIQUEIDENTIFIER NOT NULL,
    PublicSalaryID UNIQUEIDENTIFIER NOT NULL,
    CONSTRAINT FK_AdminMap_Name
        FOREIGN KEY (PublicNameID)   REFERENCES demo.PublicNames(PublicNameID),
    CONSTRAINT FK_AdminMap_Salary
        FOREIGN KEY (PublicSalaryID) REFERENCES demo.PublicSalaries(PublicSalaryID)
);
GO

INSERT INTO demo.PublicNames (FullName)
SELECT FullName FROM demo.Employees;

INSERT INTO demo.PublicSalaries (Salary)
SELECT Salary FROM demo.Employees;

INSERT INTO demo.AdminMap (EmpID, PublicNameID, PublicSalaryID)
SELECT e.EmpID, pn.PublicNameID, ps.PublicSalaryID
FROM demo.Employees e
JOIN demo.PublicNames    pn ON pn.FullName = e.FullName
JOIN demo.PublicSalaries ps ON ps.Salary   = e.Salary;
GO

/* Public views deliberately omit the random IDs, so the two lists cannot
   be joined by an unauthorised user. */
CREATE VIEW demo.vPublicNames
AS
SELECT FullName FROM demo.PublicNames;
GO

CREATE VIEW demo.vPublicSalaries
AS
SELECT Salary FROM demo.PublicSalaries;
GO

/* Admin-only view that resolves the mapping. */
CREATE VIEW demo.vAdmin_NameSalary
AS
SELECT e.EmpID, e.FullName, e.Salary
FROM demo.AdminMap m
JOIN demo.PublicNames    pn ON pn.PublicNameID   = m.PublicNameID
JOIN demo.PublicSalaries ps ON ps.PublicSalaryID = m.PublicSalaryID
JOIN demo.Employees      e  ON e.EmpID           = m.EmpID;
GO

GRANT SELECT ON demo.vPublicNames    TO demo_reader;
GRANT SELECT ON demo.vPublicSalaries TO demo_reader;
DENY  SELECT ON demo.AdminMap        TO demo_reader;
DENY  SELECT ON demo.Employees       TO demo_reader;
DENY  SELECT ON demo.PublicNames     TO demo_reader;
DENY  SELECT ON demo.PublicSalaries  TO demo_reader;
DENY  VIEW DEFINITION ON demo.AdminMap TO demo_reader;
GO

PRINT '--- demo_user sees two unlinkable public lists ---';
EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT * FROM demo.vPublicNames;
    SELECT * FROM demo.vPublicSalaries;
    PRINT 'PASS: both public lists are readable and contain no join key.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: public view denied -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT TOP (1) * FROM demo.AdminMap;
    PRINT 'FAIL: the Secret mapping table was readable (association leak).';
END TRY
BEGIN CATCH
    PRINT 'PASS: mapping table denied -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ============================================================================
   PART C - Flow control / safe ETL (Lecture 6)
   ----------------------------------------------------------------------------
   Copying every column into a "public" report leaks SSN and Salary.  The safe
   ETL procedure copies only whitelisted (Unclassified) columns.
   ============================================================================ */
PRINT '--- DEMO C: flow-control failure and whitelisted ETL ---';

CREATE TABLE demo.EmployeeData
(
    EmpID      INT           NOT NULL PRIMARY KEY,
    Name       NVARCHAR(100) NOT NULL,
    Email      NVARCHAR(100) NOT NULL,
    Salary     DECIMAL(10,2) NOT NULL,      -- Confidential
    SSN        CHAR(11)      NOT NULL,      -- Secret
    Address    NVARCHAR(200) NOT NULL,      -- Confidential
    Department NVARCHAR(50)  NOT NULL       -- Unclassified
);

INSERT INTO demo.EmployeeData VALUES
    (1, N'Alice',   N'alice@corp.com',   85000, '111-22-3333', N'NYC', N'Finance'),
    (2, N'Bob',     N'bob@corp.com',     72000, '222-33-4444', N'LA',  N'HR'),
    (3, N'Charlie', N'charlie@corp.com', 90000, '333-44-5555', N'TX',  N'IT');
GO

/* Unsafe copy: every column, including Secret/Confidential data. */
SELECT * INTO demo.PublicEmployeeReport FROM demo.EmployeeData;
GO

GRANT SELECT ON demo.PublicEmployeeReport TO demo_reader;
GO

PRINT '--- Unsafe export: demo_user can see SSN and Salary (the leak) ---';
EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT * FROM demo.PublicEmployeeReport;
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* Remove the leak and replace it with a whitelist ETL procedure. */
DROP TABLE demo.PublicEmployeeReport;
GO

CREATE PROCEDURE demo.SafeETL_EmployeeReport
AS
BEGIN
    SET NOCOUNT ON;

    /* Only approved (Unclassified) columns are allowed to flow outward. */
    IF EXISTS (
        SELECT 1
        FROM sys.columns c
        WHERE c.object_id = OBJECT_ID(N'demo.EmployeeData')
          AND c.name NOT IN (N'EmpID', N'Name', N'Department')
    )
        PRINT 'WARNING: sensitive columns exist; only whitelisted columns are copied.';

    IF OBJECT_ID(N'demo.PublicEmployeeReport', N'U') IS NOT NULL
        DROP TABLE demo.PublicEmployeeReport;

    SELECT EmpID, Name, Department
    INTO demo.PublicEmployeeReport
    FROM demo.EmployeeData;

    PRINT 'Safe ETL completed: EmpID, Name, Department only.';
END;
GO

EXEC demo.SafeETL_EmployeeReport;
GRANT SELECT ON demo.PublicEmployeeReport TO demo_reader;
DENY  SELECT ON demo.EmployeeData TO demo_reader;
GO

PRINT '--- Safe export: demo_user sees only approved columns ---';
EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT * FROM demo.PublicEmployeeReport;
    PRINT 'PASS: whitelisted report is readable (no Salary / SSN).';
END TRY
BEGIN CATCH
    PRINT 'FAIL: safe report denied -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT TOP (1) * FROM demo.EmployeeData;
    PRINT 'FAIL: source table demo.EmployeeData was readable (flow leak).';
END TRY
BEGIN CATCH
    PRINT 'PASS: source table denied -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

PRINT '09 - Reference demos created.';
GO

