USE SRMS;
GO

-- 1) ENCRYPTION: بيانات مشفرة في tbl.STUDENT و tbl.USERS + فك تشفير
OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;
SELECT TOP (2)
    StudentID,
    FullName AS FullName_Cipher,
    CONVERT(NVARCHAR(100), DecryptByKey(FullName)) AS FullName_Plain,
    Phone AS Phone_Cipher,
    CONVERT(NVARCHAR(20), DecryptByKey(Phone)) AS Phone_Plain
FROM tbl.STUDENT;
CLOSE SYMMETRIC KEY SRMS_AES_Key;

SELECT TOP (3) Username, Username_Enc, DATALENGTH(PasswordHash) AS HashBytes, Role, ClearanceLevel
FROM tbl.USERS;
GO

-- 2) RBAC + DENY: منع الطالب من قراءة GRADES وتعديل بياناته
EXECUTE AS USER = N'srms_student';
BEGIN TRY
    SELECT TOP (1) * FROM tbl.GRADES;
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS ErrNum, ERROR_MESSAGE() AS Blocked_Grades;
END CATCH;

BEGIN TRY
    EXEC sec.usp_UpdateStudentContact @StudentID = 1001, @Phone = N'+201999999999';
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS ErrNum, ERROR_MESSAGE() AS Blocked_Edit;
END CATCH;
REVERT;
GO

-- 3) MLS (Bell-LaPadula - No Read Up) & Need-to-Know: TA ممنوع من كورس 2 ودرجاته
EXECUTE AS USER = N'srms_ta';
BEGIN TRY
    EXEC sec.usp_GetStudentsInCourse @CourseID = 2;
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS ErrNum, ERROR_MESSAGE() AS Blocked_TA_Course2;
END CATCH;

BEGIN TRY
    EXEC sec.usp_GetCourseGrades @CourseID = 1;
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS ErrNum, ERROR_MESSAGE() AS Blocked_TA_Grades;
END CATCH;
REVERT;
GO

-- 4) FLOW CONTROL (No Write Down): Instructor ممنوع يكتب في Confidential (2)
EXECUTE AS USER = N'srms_instructor';
BEGIN TRY
    EXEC sec.usp_UpdateStudentContact @StudentID = 1001, @Phone = N'+201888888888';
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS ErrNum, ERROR_MESSAGE() AS Blocked_NoWriteDown;
END CATCH;
REVERT;
GO

-- 5) INFERENCE CONTROL (k >= 3): الكورس 3 (صفان) مختفي من الـ Views
EXECUTE AS USER = N'srms_instructor';
SELECT * FROM rpt.vw_GradeCounts ORDER BY CourseID;
SELECT * FROM rpt.vw_AttendanceStats ORDER BY CourseID;
REVERT;
GO