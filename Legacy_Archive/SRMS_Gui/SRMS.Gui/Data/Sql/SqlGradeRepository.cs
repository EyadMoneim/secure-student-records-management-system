using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Sql;

// ============================================================================
// REAL SQL SERVER IMPLEMENTATION - grade sheet.
// TA is deliberately absent: the Security Matrix gives the TA no access to
// grades at all, and sec.usp_GetCourseGrades / sec.usp_AddGrade reject any
// role other than Instructor or Admin even if the client were modified.
// ============================================================================
public sealed class SqlGradeRepository : IGradeRepository
{
    public IReadOnlyList<GradeEntry> GetGrades(string username, int courseId)
        => Db.Query(
            "sec.usp_GetCourseGrades",
            r => new GradeEntry(
                r.GetInt32(0),
                Db.Str(r, 1),
                r.IsDBNull(2) ? null : r.GetDecimal(2),
                r.IsDBNull(3) ? null : r.GetDateTime(3)),
            ("@CourseID", courseId));

    public void SaveGrade(string username, int courseId, int studentId, decimal value)
        => Db.Exec(
            "sec.usp_AddGrade",
            ("@StudentID", studentId),
            ("@CourseID", courseId),
            ("@GradeValue", value));
}
