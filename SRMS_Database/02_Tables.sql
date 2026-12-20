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
