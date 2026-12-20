
using SRMS.Gui.Data.Sql;
using SRMS.Gui.Forms;
using SRMS.Gui.Services;

namespace SRMS.Gui;

static class Program
{
    [STAThread]
    static void Main()
    {
        ApplicationConfiguration.Initialize();

        // ============================================================
        // REAL DATABASE (SQL Server / SRMS).
        // Every repository below is a thin client over a stored procedure;
        // the database decides what each logged-in role may do.
        // The Test* classes in Data\Testing are kept in the project so the
        // GUI can still be built and demoed without a database - swap any
        // Sql... twin back to its Test... counterpart to do that.
        // ============================================================
        var courses = new SqlCourseRepository();

        var authService = new AuthService(new SqlAuthRepository());

        var repos = new RepositorySet
        {
            Users = new SqlUserRepository(),
            Courses = courses,
            Grades = new SqlGradeRepository(),
            Attendance = new SqlAttendanceRepository(),
            StudentSelf = new SqlStudentSelfRepository(),
            PublicCourses = new SqlPublicCourseRepository(),
            RoleRequests = new SqlRoleRequestRepository()
        };

        var dashboards = new DashboardFactory(repos);

        while (true)
        {
            using var login = new LoginForm(authService);
            if (login.ShowDialog() != DialogResult.OK)
                break; // user closed the login window -> exit

            var user = AppSession.CurrentUser;
            if (user is null)
                break;

            using var dashboard = dashboards.Create(user);
            dashboard.ShowDialog();

            AppSession.SignOut();
            Data.Sql.Db.SignOut();   // drop the SQL credentials of this session

            if (!dashboard.LoggedOut)
                break; // closed with X (not Logout) -> exit
        }
    }
}
