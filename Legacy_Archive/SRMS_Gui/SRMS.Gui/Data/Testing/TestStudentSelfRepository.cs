
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Testing;

// ============================================================
// TEMPORARY TESTING IMPLEMENTATION - NOT THE REAL DATABASE.
// Fixed fake data. It is NOT linked to the grades/attendance entered by
// the instructor in test mode. Replaced by SqlStudentSelfRepository in Phase 9.
// ============================================================
public sealed class TestStudentSelfRepository : IStudentSelfRepository
{
    // TEST ONLY: login username -> student id.
    private static readonly Dictionary<string, int> StudentIds =
        new(StringComparer.OrdinalIgnoreCase) { ["student1"] = 1001, ["student2"] = 1002 };

    private static readonly Dictionary<int, StudentProfile> Profiles = new()
    {
        [1001] = new(1001, "Student One", "student1@example.edu", "0100 000 0001",
                     new DateTime(2004, 5, 14), "Computer Science"),
        [1002] = new(1002, "Student Two", "student2@example.edu", "0100 000 0002",
                     new DateTime(2003, 11, 2), "Computer Science")
    };

    private static readonly Dictionary<int, List<StudentAttendanceItem>> Attendance = new()
    {
        [1001] = new()
        {
            new("Database Security", new DateTime(2026, 11, 24), true),
            new("Database Security", new DateTime(2026, 12, 1), false),
            new("Operating Systems", new DateTime(2026, 11, 25), true)
        },
        [1002] = new()
        {
            new("Database Security", new DateTime(2026, 11, 24), true)
        }
    };

    // Only PUBLISHED grades are returned (student1 only, to test the empty case for student2).
    private static readonly Dictionary<int, List<StudentGradeItem>> Grades = new()
    {
        [1001] = new()
        {
            new("Database Security", 85m, new DateTime(2026, 11, 30, 10, 0, 0)),
            new("Operating Systems", 78.5m, new DateTime(2026, 11, 30, 11, 30, 0))
        }
    };

    public StudentProfile GetOwnProfile(string username)
        => Profiles[ResolveId(username)];

    public IReadOnlyList<StudentAttendanceItem> GetOwnAttendance(string username)
    {
        int id = ResolveId(username);
        return Attendance.TryGetValue(id, out var list)
            ? list.OrderByDescending(a => a.Date).ToList()
            : new List<StudentAttendanceItem>();
    }

    public IReadOnlyList<StudentGradeItem> GetOwnPublishedGrades(string username)
    {
        int id = ResolveId(username);
        return Grades.TryGetValue(id, out var list)
            ? list.ToList()
            : new List<StudentGradeItem>();
    }

    private static int ResolveId(string username)
        => StudentIds.TryGetValue(username, out int id)
            ? id
            : throw new UnauthorizedAccessException("This account has no student record.");
}
