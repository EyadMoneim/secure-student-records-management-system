using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Testing;

// ============================================================
// TEMPORARY TESTING IMPLEMENTATION - NOT THE REAL DATABASE.
// In-memory fake data. The assignment and enrollment tables below
// are INVENTED for testing only: the real structure must come from Mahmoud.
// The authorization checks only SIMULATE what the database must enforce.
// Replaced by SqlCourseRepository in Phase 9.
// ============================================================
public sealed class TestCourseRepository : ICourseRepository
{
    private static readonly List<Course> Courses = new()
    {
        new(1, "Database Security", "Access control, MLS, encryption."),
        new(2, "Operating Systems", "Processes, memory, file systems."),
        new(3, "Data Structures", "Lists, trees, graphs.")
    };

    private static readonly List<StudentRecord> Students = new()
    {
        new(1001, "Student One", "student1@example.edu", "Computer Science"),
        new(1002, "Student Two", "student2@example.edu", "Computer Science"),
        new(1003, "Student Three", "student3@example.edu", "Information Systems")
    };

    // username -> assigned course ids (TEST ONLY)
    private static readonly Dictionary<string, int[]> Assignments =
        new(StringComparer.OrdinalIgnoreCase)
        {
            ["instructor1"] = new[] { 1, 2 },
            ["ta1"] = new[] { 1 }
        };

    // course id -> enrolled student ids (TEST ONLY)
    private static readonly Dictionary<int, int[]> Enrollment = new()
    {
        [1] = new[] { 1001, 1002, 1003 },
        [2] = new[] { 1001, 1003 },
        [3] = new[] { 1002 }
    };

    public IReadOnlyList<Course> GetAssignedCourses(string username)
    {
        if (!Assignments.TryGetValue(username, out var ids))
            throw new UnauthorizedAccessException("No courses are assigned to this user.");

        return Courses.Where(c => ids.Contains(c.CourseId)).ToList();
    }

    public IReadOnlyList<StudentRecord> GetStudentsInCourse(string username, int courseId)
    {
        if (!Assignments.TryGetValue(username, out var ids) || !ids.Contains(courseId))
            throw new UnauthorizedAccessException("This course is not assigned to this user.");

        var studentIds = Enrollment.GetValueOrDefault(courseId, Array.Empty<int>());
        return Students.Where(s => studentIds.Contains(s.StudentId)).ToList();
    }
}
