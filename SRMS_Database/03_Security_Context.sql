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
