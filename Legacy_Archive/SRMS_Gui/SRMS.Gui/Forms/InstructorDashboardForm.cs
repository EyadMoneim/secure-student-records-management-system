
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Forms;

public class InstructorDashboardForm : CourseDashboardForm
{
    private readonly IGradeRepository _grades;
    private readonly IAttendanceRepository _attendance;

    public InstructorDashboardForm(
        User user, ICourseRepository courses,
        IGradeRepository grades, IAttendanceRepository attendance)
        : base(user, courses)
    {
        _grades = grades;
        _attendance = attendance;
        InitializeCourseView();
    }

    protected override IEnumerable<Button> CreateActionButtons()
    {
        yield return MakeButton("Manage Grades", (s, e) => OpenGrades());
        yield return MakeButton("Manage Attendance", (s, e) => OpenAttendance());
    }

    private void OpenGrades()
    {
        if (!TryGetSelectedCourse(out int courseId, out string courseName))
            return;

        using var form = new GradesForm(CurrentUser, courseId, courseName, _grades);
        form.ShowDialog(this);
    }

    private void OpenAttendance()
    {
        if (!TryGetSelectedCourse(out int courseId, out string courseName))
            return;

        using var form = new AttendanceForm(CurrentUser, courseId, courseName, _attendance);
        form.ShowDialog(this);
    }
}
