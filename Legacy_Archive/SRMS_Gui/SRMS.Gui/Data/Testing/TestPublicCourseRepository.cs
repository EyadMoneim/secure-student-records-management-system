
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Testing;

// ============================================================
// TEMPORARY TESTING IMPLEMENTATION - NOT THE REAL DATABASE.
// Replaced by SqlPublicCourseRepository in Phase 9.
// ============================================================
public sealed class TestPublicCourseRepository : IPublicCourseRepository
{
    private static readonly List<PublicCourseInfo> Courses = new()
    {
        new(1, "Database Security",
            "Covers access control, multilevel security, inference control and encryption."),
        new(2, "Operating Systems",
            "Processes, memory management and file systems."),
        new(3, "Data Structures",
            "Lists, trees and graphs.")
    };

    public IReadOnlyList<PublicCourseInfo> GetPublicCourses(string username)
    {
        if (string.IsNullOrWhiteSpace(username))
            throw new UnauthorizedAccessException("Sign in is required.");

        return Courses.ToList();
    }
}