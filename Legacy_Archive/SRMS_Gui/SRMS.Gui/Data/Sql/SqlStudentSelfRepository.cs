using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Sql;

// ============================================================================
// REAL SQL SERVER IMPLEMENTATION - a student's OWN records only.
//
// By design no method takes a studentId: the identity is taken from the SQL
// login of the connection (USER_NAME() inside the database), so even a
// modified client cannot ask for somebody else's profile, attendance or
// grades.  Grades additionally come back filtered by IsPublished = 1.
// ============================================================================
public sealed class SqlStudentSelfRepository : IStudentSelfRepository
{
    public StudentProfile GetOwnProfile(string username)
    {
        var rows = Db.Query(
            "sec.usp_GetStudentProfile",
            r => new StudentProfile(
                r.GetInt32(0),                  // StudentID
                Db.Str(r, 2),                   // FullName
                Db.Str(r, 3),                   // Email
                Db.Str(r, 4),                   // Phone
                r.IsDBNull(5) ? default(DateTime) : r.GetDateTime(5),   // DOB
                Db.Str(r, 6)));                 // Department

        if (rows.Count == 0)
            throw new UnauthorizedAccessException("This account has no student record.");

        return rows[0];
    }

    public IReadOnlyList<StudentAttendanceItem> GetOwnAttendance(string username)
        => Db.Query(
                "sec.usp_GetOwnAttendance",
                r => new StudentAttendanceItem(
                    Db.Str(r, 2),               // CourseName
                    r.GetDateTime(4),           // DateRecorded
                    r.GetBoolean(3)))           // Status: 1 = present
            .OrderByDescending(a => a.Date)
            .ToList();

    public IReadOnlyList<StudentGradeItem> GetOwnPublishedGrades(string username)
        => Db.Query(
                "sec.usp_GetStudentGrades",
                r => (Published: !r.IsDBNull(5) && r.GetBoolean(5),
                      Item: new StudentGradeItem(
                          Db.Str(r, 2),          // CourseName
                          r.GetDecimal(3),       // GradeValue (decrypted by the proc)
                          r.GetDateTime(4))))    // DateEntered
            // Defence in depth: the procedure already filters on IsPublished = 1
            // for Student accounts; the client repeats the rule so that a
            // non-published mark can never be rendered even if that changed.
            .Where(row => row.Published)
            .Select(row => row.Item)
            .ToList();
}
