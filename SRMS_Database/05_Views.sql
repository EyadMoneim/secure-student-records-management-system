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
