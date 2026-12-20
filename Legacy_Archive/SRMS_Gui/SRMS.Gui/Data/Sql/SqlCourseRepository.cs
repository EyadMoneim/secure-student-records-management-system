using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Sql;

// ============================================================================
// REAL SQL SERVER IMPLEMENTATION - course list and course roster.
// The database decides which courses and which students this account may see
// (own assignment only: Instructor / TA, everything for Admin).
// ============================================================================
public sealed class SqlCourseRepository : ICourseRepository
{
    public IReadOnlyList<Course> GetAssignedCourses(string username)
        => Db.Query(
            "sec.usp_GetAssignedCourses",
            r => new Course(r.GetInt32(0), r.GetString(1), r.GetString(2)));

    public IReadOnlyList<StudentRecord> GetStudentsInCourse(string username, int courseId)
        => Db.Query(
            "sec.usp_GetStudentsInCourse",
            r => new StudentRecord(
                r.GetInt32(0),
                Db.Str(r, 1),
                Db.Str(r, 2),
                Db.Str(r, 3)),
            ("@CourseID", courseId));
}
