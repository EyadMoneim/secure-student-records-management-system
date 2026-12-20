
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Forms;

// Shared base for Instructor and TA: "My Courses" + "Students in Selected Course".
// Each role adds its own action buttons.
public abstract class CourseDashboardForm : DashboardForm
{
    private readonly ICourseRepository _courses;
    private readonly DataGridView _gridCourses = new();
    private readonly DataGridView _gridStudents = new();
    private readonly Label _lblStatus = new();
    private bool _loadingCourses;

    protected CourseDashboardForm(User user, ICourseRepository courses) : base(user)
    {
        _courses = courses;
    }

    // Buttons shown next to the "My Courses" title.
    protected abstract IEnumerable<Button> CreateActionButtons();

    // Derived classes call this at the END of their constructor.
    protected void InitializeCourseView()
    {
        BuildContent();
        LoadCourses();
    }

    protected static Button MakeButton(string text, EventHandler onClick)
    {
        var button = new Button { Text = text, AutoSize = true, Margin = new Padding(16, 2, 0, 0) };
        button.Click += onClick;
        return button;
    }

    protected void ShowStatus(string text, bool success)
    {
        _lblStatus.ForeColor = success ? Color.DarkGreen : Color.Firebrick;
        _lblStatus.Text = text;
    }

    protected bool TryGetSelectedCourse(out int courseId, out string courseName)
    {
        courseId = 0;
        courseName = "";

        if (_gridCourses.SelectedRows.Count == 0 ||
            _gridCourses.SelectedRows[0].Tag is not int id)
        {
            ShowStatus("Select a course first.", false);
            return false;
        }

        courseId = id;
        courseName = _gridCourses.SelectedRows[0].Cells[1].Value?.ToString() ?? "";
        return true;
    }

    private void BuildContent()
    {
        ContentPanel.Controls.Clear();

        ConfigureGrid(_gridCourses);
        _gridCourses.Columns.Add("Id", "ID");
        _gridCourses.Columns.Add("Course", "Course");
        _gridCourses.Columns.Add("Description", "Description");
        _gridCourses.SelectionChanged += (s, e) => LoadStudents();

        ConfigureGrid(_gridStudents);
        _gridStudents.Columns.Add("StudentId", "Student ID");
        _gridStudents.Columns.Add("FullName", "Full Name");
        _gridStudents.Columns.Add("Email", "Email");
        _gridStudents.Columns.Add("Department", "Department");

        _lblStatus.Dock = DockStyle.Fill;
        _lblStatus.AutoSize = true;

        var header = new FlowLayoutPanel
        {
            AutoSize = true,
            Dock = DockStyle.Fill,
            WrapContents = false
        };
        header.Controls.Add(MakeTitle("My Courses"));
        foreach (var button in CreateActionButtons())
            header.Controls.Add(button);

        var layout = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            ColumnCount = 1,
            RowCount = 5
        };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 40));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 60));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));

        layout.Controls.Add(header, 0, 0);
        layout.Controls.Add(_gridCourses, 0, 1);
        layout.Controls.Add(MakeTitle("Students in Selected Course"), 0, 2);
        layout.Controls.Add(_gridStudents, 0, 3);
        layout.Controls.Add(_lblStatus, 0, 4);

        ContentPanel.Controls.Add(layout);
    }

    private static Label MakeTitle(string text) => new()
    {
        Text = text,
        Font = new Font("Segoe UI", 11F, FontStyle.Bold),
        AutoSize = true,
        Margin = new Padding(0, 6, 0, 4)
    };

    private static void ConfigureGrid(DataGridView grid)
    {
        grid.Dock = DockStyle.Fill;
        grid.ReadOnly = true;
        grid.AllowUserToAddRows = false;
        grid.AllowUserToDeleteRows = false;
        grid.MultiSelect = false;
        grid.SelectionMode = DataGridViewSelectionMode.FullRowSelect;
        grid.RowHeadersVisible = false;
        grid.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;
    }

    private void LoadCourses()
    {
        _loadingCourses = true;
        _gridCourses.Rows.Clear();
        _gridStudents.Rows.Clear();

        try
        {
            var courses = _courses.GetAssignedCourses(CurrentUser.Username);

            foreach (var c in courses)
            {
                int index = _gridCourses.Rows.Add(c.CourseId, c.Name, c.Description);
                _gridCourses.Rows[index].Tag = c.CourseId;
            }

            ShowStatus($"{courses.Count} course(s) assigned to you.", true);
        }
        catch (UnauthorizedAccessException)
        {
            ShowStatus("You are not authorized to view courses.", false);
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            ShowStatus("Unable to load courses right now.", false);
        }
        finally
        {
            _loadingCourses = false;
        }

        LoadStudents();
    }

    private void LoadStudents()
    {
        if (_loadingCourses)
            return;

        _gridStudents.Rows.Clear();

        if (_gridCourses.SelectedRows.Count == 0 ||
            _gridCourses.SelectedRows[0].Tag is not int courseId)
            return;

        try
        {
            var students = _courses.GetStudentsInCourse(CurrentUser.Username, courseId);

            foreach (var s in students)
                _gridStudents.Rows.Add(s.StudentId, s.FullName, s.Email, s.Department);

            ShowStatus($"{students.Count} student(s) in the selected course.", true);
        }
        catch (UnauthorizedAccessException)
        {
            ShowStatus("You are not authorized to view this course's students.", false);
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            ShowStatus("Unable to load students right now.", false);
        }
    }
}

