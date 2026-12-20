
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Forms;

// TA: assigned courses, students and attendance. NO grades (no button, no repository).
public class TADashboardForm : CourseDashboardForm
{
    private readonly IAttendanceRepository _attendance;

    public TADashboardForm(User user, ICourseRepository courses, IAttendanceRepository attendance)
        : base(user, courses)
    {
        _attendance = attendance;
        InitializeCourseView();
    }

    protected override IEnumerable<Button> CreateActionButtons()
    {
        yield return MakeButton("Manage Attendance", (s, e) => OpenAttendance());
    }

    private void OpenAttendance()
    {
        if (!TryGetSelectedCourse(out int courseId, out string courseName))
            return;

        using var form = new AttendanceForm(CurrentUser, courseId, courseName, _attendance);
        form.ShowDialog(this);
    }
}
