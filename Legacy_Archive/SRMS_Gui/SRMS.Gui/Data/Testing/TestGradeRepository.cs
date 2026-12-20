using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Testing;

// ============================================================
// TEMPORARY TESTING IMPLEMENTATION - NOT THE REAL DATABASE.
// Grades live in memory only (reset when the app closes).
// The role check below only SIMULATES what the database must enforce.
// The 0-100 range is an ASSUMPTION (the project PDF gives no range).
// Replaced by SqlGradeRepository in Phase 9.
// ============================================================
public sealed class TestGradeRepository : IGradeRepository
{
    // TEST ONLY: who may see/edit grades (TA is deliberately not here).
    private static readonly HashSet<string> AllowedUsers =
        new(StringComparer.OrdinalIgnoreCase) { "instructor1" };

    private static readonly Dictionary<(int CourseId, int StudentId), (decimal Value, DateTime Date)> Grades = new();

    private readonly ICourseRepository _courses;

    public TestGradeRepository(ICourseRepository courses)
    {
        _courses = courses;
    }

    public IReadOnlyList<GradeEntry> GetGrades(string username, int courseId)
    {
        RequireAllowed(username);

        // Throws UnauthorizedAccessException if the course is not assigned to this user.
        var students = _courses.GetStudentsInCourse(username, courseId);

        return students.Select(s =>
        {
            return Grades.TryGetValue((courseId, s.StudentId), out var g)
                ? new GradeEntry(s.StudentId, s.FullName, g.Value, g.Date)
                : new GradeEntry(s.StudentId, s.FullName, null, null);
        }).ToList();
    }

    public void SaveGrade(string username, int courseId, int studentId, decimal value)
    {
        RequireAllowed(username);

        if (value < 0 || value > 100)
            throw new InvalidOperationException("Grade must be between 0 and 100.");

        var students = _courses.GetStudentsInCourse(username, courseId);
        if (!students.Any(s => s.StudentId == studentId))
            throw new InvalidOperationException("Student is not enrolled in this course.");

        Grades[(courseId, studentId)] = (value, DateTime.Now);
    }

    private static void RequireAllowed(string username)
    {
        if (!AllowedUsers.Contains(username))
            throw new UnauthorizedAccessException("You are not authorized to access grades.");
    }
}