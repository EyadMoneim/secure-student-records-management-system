
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Forms;

// Guest: public course information ONLY.
public class GuestDashboardForm : DashboardForm
{
    private readonly IPublicCourseRepository _courses;
    private readonly DataGridView _grid = new();
    private readonly Label _lblStatus = new();

    public GuestDashboardForm(User user, IPublicCourseRepository courses) : base(user)
    {
        _courses = courses;
        BuildContent();
        LoadCourses();
    }

    private void BuildContent()
    {
        ContentPanel.Controls.Clear();

        _grid.Dock = DockStyle.Fill;
        _grid.ReadOnly = true;
        _grid.AllowUserToAddRows = false;
        _grid.AllowUserToDeleteRows = false;
        _grid.MultiSelect = false;
        _grid.SelectionMode = DataGridViewSelectionMode.FullRowSelect;
        _grid.RowHeadersVisible = false;
        _grid.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;
        _grid.AutoSizeRowsMode = DataGridViewAutoSizeRowsMode.AllCells;

        _grid.Columns.Add("Course", "Course");
        _grid.Columns.Add("Info", "Public Information");
        _grid.Columns[0].FillWeight = 30;
        _grid.Columns[1].FillWeight = 70;
        _grid.Columns[1].DefaultCellStyle.WrapMode = DataGridViewTriState.True;

        _lblStatus.Dock = DockStyle.Bottom;
        _lblStatus.Height = 28;
        _lblStatus.TextAlign = ContentAlignment.MiddleLeft;

        var title = new Label
        {
            Text = "Public Course Information",
            Font = new Font("Segoe UI", 13F, FontStyle.Bold),
            Dock = DockStyle.Top,
            Height = 40
        };

        ContentPanel.Controls.Add(_grid);
        ContentPanel.Controls.Add(_lblStatus);
        ContentPanel.Controls.Add(title);
    }

    private void LoadCourses()
    {
        _lblStatus.ForeColor = Color.Firebrick;

        try
        {
            var courses = _courses.GetPublicCourses(CurrentUser.Username);

            foreach (var c in courses)
                _grid.Rows.Add(c.Name, c.PublicInfo);

            _lblStatus.ForeColor = Color.DarkGreen;
            _lblStatus.Text = $"{courses.Count} course(s).";
        }
        catch (UnauthorizedAccessException)
        {
            _lblStatus.Text = "You are not authorized to view courses.";
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            _lblStatus.Text = "Unable to load courses right now.";
        }
    }
}

