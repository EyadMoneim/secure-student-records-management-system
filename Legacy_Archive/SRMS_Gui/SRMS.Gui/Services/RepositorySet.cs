
using SRMS.Gui.Interfaces;

namespace SRMS.Gui.Services;

// Groups every repository the dashboards need.
// Phase 9 swaps Test... for Sql... in Program.cs only.
public sealed class RepositorySet
{
    public required IUserRepository Users { get; init; }
    public required ICourseRepository Courses { get; init; }
    public required IGradeRepository Grades { get; init; }
    public required IAttendanceRepository Attendance { get; init; }
    public required IStudentSelfRepository StudentSelf { get; init; }
    public required IPublicCourseRepository PublicCourses { get; init; }
    public required IRoleRequestRepository RoleRequests { get; init; }
}
