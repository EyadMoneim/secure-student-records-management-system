
using SRMS.Gui.Forms;
using SRMS.Gui.Models;

namespace SRMS.Gui.Services;

// Chooses which dashboard to open for a role.
// Navigation convenience only: real permissions are enforced by the database.
public sealed class DashboardFactory
{
    private readonly RepositorySet _repos;

    public DashboardFactory(RepositorySet repos)
    {
        _repos = repos;
    }

    public DashboardForm Create(User user)
    {
        return user.Role switch
        {
            Role.Admin => new AdminDashboardForm(user, _repos.Users, _repos.RoleRequests),
            Role.Instructor => new InstructorDashboardForm(
                user, _repos.Courses, _repos.Grades, _repos.Attendance),
            Role.TA => new TADashboardForm(user, _repos.Courses, _repos.Attendance),
            Role.Student => new StudentDashboardForm(user, _repos.StudentSelf, _repos.RoleRequests),
            Role.Guest => new GuestDashboardForm(user, _repos.PublicCourses),
            _ => throw new InvalidOperationException("Unknown role.")
        };
    }
}
