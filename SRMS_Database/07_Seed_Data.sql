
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
