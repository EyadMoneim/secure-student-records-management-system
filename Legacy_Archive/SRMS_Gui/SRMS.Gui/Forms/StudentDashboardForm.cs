
using System.Globalization;
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Forms;

public class StudentDashboardForm : DashboardForm
{
    private readonly IStudentSelfRepository _self;
    private readonly IRoleRequestRepository _requests;

    private readonly Label _vId = new();
    private readonly Label _vName = new();
    private readonly Label _vEmail = new();
    private readonly Label _vPhone = new();
    private readonly Label _vDob = new();
    private readonly Label _vDept = new();
    private readonly DataGridView _gridAttendance = new();
    private readonly DataGridView _gridGrades = new();
    private readonly Label _lblStatus = new();

    public StudentDashboardForm(User user, IStudentSelfRepository self, IRoleRequestRepository requests)
        : base(user)
    {
        _self = self;
        _requests = requests;
        BuildContent();
        LoadAll();
    }

    private void BuildContent()
    {
        ContentPanel.Controls.Clear();

        var tabs = new TabControl { Dock = DockStyle.Fill };

        // --- Profile ---
        var tabProfile = new TabPage("My Profile");
        var table = new TableLayoutPanel
        {
            Dock = DockStyle.Top,
            AutoSize = true,
            ColumnCount = 2,
            Padding = new Padding(12)
        };
        AddRow(table, "Student ID", _vId);
        AddRow(table, "Full Name", _vName);
        AddRow(table, "Email", _vEmail);
        AddRow(table, "Phone", _vPhone);
        AddRow(table, "Date of Birth", _vDob);
        AddRow(table, "Department", _vDept);
        tabProfile.Controls.Add(table);

        // --- Attendance ---
        var tabAttendance = new TabPage("My Attendance");
        ConfigureGrid(_gridAttendance);
        _gridAttendance.Columns.Add("Course", "Course");
        _gridAttendance.Columns.Add("Date", "Date");
        _gridAttendance.Columns.Add("Status", "Status");
        tabAttendance.Controls.Add(_gridAttendance);

        // --- Grades (SECRET panel: copy disabled + explicit export refusal) ---
        var tabGrades = new TabPage("My Grades");
        ConfigureGrid(_gridGrades);
        _gridGrades.Columns.Add("Course", "Course");
        _gridGrades.Columns.Add("Grade", "Grade");
        _gridGrades.Columns.Add("Date", "Date Entered");

        var barSecret = new Panel { Dock = DockStyle.Top, Height = 28 };
        var lblSecret = new Label
        {
            Text = "SECRET - your grades are confidential. Copying and export are disabled.",
            ForeColor = Color.Firebrick,
            Font = new Font("Segoe UI", 9F, FontStyle.Bold),
            Dock = DockStyle.Fill,
            TextAlign = ContentAlignment.MiddleLeft,
            Padding = new Padding(4, 0, 0, 0)
        };
        var btnExport = ExportGuard.CreateButton();
        btnExport.Dock = DockStyle.Right;
        barSecret.Controls.Add(lblSecret);   // fill first, right edge last
        barSecret.Controls.Add(btnExport);

        tabGrades.Controls.Add(_gridGrades);
        tabGrades.Controls.Add(barSecret);

        tabs.TabPages.AddRange(new[] { tabProfile, tabAttendance, tabGrades });

        // --- Top bar: role upgrade request ---
        var topBar = new Panel { Dock = DockStyle.Top, Height = 44 };
        var btnRequest = new Button { Text = "Request Role Upgrade", AutoSize = true, Left = 0, Top = 6 };
        btnRequest.Click += (s, e) =>
        {
            using var form = new RoleRequestForm(CurrentUser, _requests);
            form.ShowDialog(this);
        };
        topBar.Controls.Add(btnRequest);

        _lblStatus.Dock = DockStyle.Bottom;
        _lblStatus.Height = 28;
        _lblStatus.TextAlign = ContentAlignment.MiddleLeft;

        // Fill first, then Bottom, then Top, so docking lays out correctly.
        ContentPanel.Controls.Add(tabs);
        ContentPanel.Controls.Add(_lblStatus);
        ContentPanel.Controls.Add(topBar);
    }

    private static void AddRow(TableLayoutPanel table, string caption, Label value)
    {
        table.Controls.Add(new Label
        {
            Text = caption,
            AutoSize = true,
            Font = new Font("Segoe UI", 9.5F, FontStyle.Bold),
            Margin = new Padding(0, 6, 24, 6)
        });
        value.AutoSize = true;
        value.Margin = new Padding(0, 6, 0, 6);
        table.Controls.Add(value);
    }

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
        // Flow-control deterrent (GUI only): no copying cells to the clipboard.
        grid.ClipboardCopyMode = DataGridViewClipboardCopyMode.Disable;
    }

    private void LoadAll()
    {
        _lblStatus.ForeColor = Color.Firebrick;

        try
        {
            var profile = _self.GetOwnProfile(CurrentUser.Username);
            _vId.Text = profile.StudentId.ToString();
            _vName.Text = profile.FullName;
            _vEmail.Text = profile.Email;
            _vPhone.Text = profile.Phone;
            _vDob.Text = profile.Dob.ToString("yyyy-MM-dd");
            _vDept.Text = profile.Department;

            var attendance = _self.GetOwnAttendance(CurrentUser.Username);
            foreach (var a in attendance)
                _gridAttendance.Rows.Add(a.CourseName, a.Date.ToString("yyyy-MM-dd"),
                                         a.Present ? "Present" : "Absent");

            var grades = _self.GetOwnPublishedGrades(CurrentUser.Username);
            foreach (var g in grades)
                _gridGrades.Rows.Add(g.CourseName,
                                     g.Value.ToString("0.##", CultureInfo.InvariantCulture),
                                     g.DateEntered.ToString("yyyy-MM-dd HH:mm"));

            _lblStatus.ForeColor = Color.DarkGreen;
            _lblStatus.Text = $"{attendance.Count} attendance record(s), {grades.Count} published grade(s).";
        }
        catch (UnauthorizedAccessException)
        {
            _lblStatus.Text = "You are not authorized to view this information.";
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            _lblStatus.Text = "Unable to load your information right now.";
        }
    }
}