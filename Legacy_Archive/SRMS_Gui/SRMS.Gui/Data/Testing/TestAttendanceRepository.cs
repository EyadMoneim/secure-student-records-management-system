
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Testing;

// ============================================================
// TEMPORARY TESTING IMPLEMENTATION - NOT THE REAL DATABASE.
// In-memory only. The checks below only SIMULATE what the database must enforce.
// Replaced by SqlAttendanceRepository in Phase 9.
// ============================================================
public sealed class TestAttendanceRepository : IAttendanceRepository
{
    // TEST ONLY: who may manage attendance.
    private static readonly HashSet<string> AllowedUsers =
        new(StringComparer.OrdinalIgnoreCase) { "instructor1", "ta1" };

    private static readonly Dictionary<(int CourseId, int StudentId, DateTime Date), bool> Records = new();

    private readonly ICourseRepository _courses;

    public TestAttendanceRepository(ICourseRepository courses)
    {
        _courses = courses;
    }

    public IReadOnlyList<AttendanceEntry> GetAttendance(string username, int courseId, DateTime date)
    {
        RequireAllowed(username);
        var day = date.Date;

        // Throws UnauthorizedAccessException if the course is not assigned to this user.
        var students = _courses.GetStudentsInCourse(username, courseId);

        return students.Select(s => new AttendanceEntry(
            s.StudentId,
            s.FullName,
            Records.TryGetValue((courseId, s.StudentId, day), out bool present) ? (bool?)present : null
        )).ToList();
    }

    public void SaveAttendance(string username, int courseId, DateTime date,
                               IReadOnlyDictionary<int, bool> presentByStudent)
    {
        RequireAllowed(username);
        var day = date.Date;

        var enrolled = _courses.GetStudentsInCourse(username, courseId)
                               .Select(s => s.StudentId).ToHashSet();

        // Validate everything first so we never save half of the rows.
        if (presentByStudent.Keys.Any(id => !enrolled.Contains(id)))
            throw new InvalidOperationException("A student is not enrolled in this course.");

        foreach (var pair in presentByStudent)
            Records[(courseId, pair.Key, day)] = pair.Value;
    }

    private static void RequireAllowed(string username)
    {
        if (!AllowedUsers.Contains(username))
            throw new UnauthorizedAccessException("You are not authorized to manage attendance.");
    }
}