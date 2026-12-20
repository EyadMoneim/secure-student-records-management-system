
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Forms;

public class AttendanceForm : Form
{
    private readonly User _user;
    private readonly int _courseId;
    private readonly IAttendanceRepository _attendance;

    private readonly DateTimePicker _date = new();
    private readonly DataGridView _grid = new();
    private readonly Label _lblStatus = new();

    public AttendanceForm(User user, int courseId, string courseName, IAttendanceRepository attendance)
    {
        _user = user;
        _courseId = courseId;
        _attendance = attendance;

        Text = $"Attendance - {courseName}";
        ClientSize = new Size(680, 460);
        StartPosition = FormStartPosition.CenterParent;
        MinimumSize = new Size(540, 360);

        BuildUi();
        LoadAttendance();
        UiTheme.Apply(this);
    }

    private void BuildUi()
    {
        var topBar = new Panel { Dock = DockStyle.Top, Height = 44 };

        var lblDate = new Label { Text = "Date:", AutoSize = true, Left = 12, Top = 14 };

        _date.Format = DateTimePickerFormat.Short;
        _date.MaxDate = DateTime.Today;
        _date.Value = DateTime.Today;
        _date.SetBounds(55, 10, 130, 27);
        _date.ValueChanged += (s, e) => LoadAttendance(); // attached after setting the value

        var lblClass = new Label
        {
            Text = "SECRET - copying and export are disabled.",
            ForeColor = Color.Firebrick,
            Font = new Font("Segoe UI", 9F, FontStyle.Bold),
            AutoSize = true,
            Left = 210,
            Top = 14
        };

        // Flow control (PDF 4.3): explicit refusal on this SECRET panel.
        var btnExport = ExportGuard.CreateButton();
        btnExport.Top = 8;
        topBar.Resize += (s, e) => btnExport.Left = topBar.Width - btnExport.Width - 12;
        btnExport.Left = topBar.Width - btnExport.Width - 12;

        topBar.Controls.AddRange(new Control[] { lblDate, _date, lblClass, btnExport });

        _grid.Dock = DockStyle.Fill;
        _grid.AllowUserToAddRows = false;
        _grid.AllowUserToDeleteRows = false;
        _grid.MultiSelect = false;
        _grid.RowHeadersVisible = false;
        _grid.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;
        // Flow-control deterrent (GUI only): no copying cells to the clipboard.
        _grid.ClipboardCopyMode = DataGridViewClipboardCopyMode.Disable;

        _grid.Columns.Add("StudentId", "Student ID");
        _grid.Columns.Add("Name", "Full Name");
        _grid.Columns.Add(new DataGridViewCheckBoxColumn { Name = "Present", HeaderText = "Present" });
        _grid.Columns.Add("Recorded", "Status");
        _grid.Columns[0].ReadOnly = true;
        _grid.Columns[1].ReadOnly = true;
        _grid.Columns[3].ReadOnly = true;

        var bottom = new Panel { Dock = DockStyle.Bottom, Height = 48 };

        var btnSave = new Button { Text = "Save", Width = 90, Height = 30, Left = 12, Top = 9 };
        btnSave.Click += BtnSave_Click;

        _lblStatus.AutoSize = false;
        _lblStatus.SetBounds(116, 9, 540, 30);
        _lblStatus.TextAlign = ContentAlignment.MiddleLeft;
        _lblStatus.Anchor = AnchorStyles.Left | AnchorStyles.Right | AnchorStyles.Top;

        bottom.Controls.AddRange(new Control[] { btnSave, _lblStatus });

        // Fill first, then Bottom, then Top, so docking lays out correctly.
        Controls.Add(_grid);
        Controls.Add(bottom);
        Controls.Add(topBar);
    }

    private void LoadAttendance()
    {
        _grid.Rows.Clear();
        _lblStatus.ForeColor = Color.Firebrick;

        try
        {
            var entries = _attendance.GetAttendance(_user.Username, _courseId, _date.Value.Date);

            foreach (var entry in entries)
            {
                int index = _grid.Rows.Add(
                    entry.StudentId,
                    entry.StudentName,
                    entry.Present ?? false,
                    entry.Present is null ? "Not recorded" : "Recorded");
                _grid.Rows[index].Tag = entry.StudentId;
            }

            _lblStatus.ForeColor = Color.DarkGreen;
            _lblStatus.Text = $"{entries.Count} student(s) loaded.";
        }
        catch (UnauthorizedAccessException)
        {
            _lblStatus.Text = "You are not authorized to manage attendance for this course.";
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            _lblStatus.Text = "Unable to load attendance right now.";
        }
    }

    private void BtnSave_Click(object? sender, EventArgs e)
    {
        _grid.EndEdit();
        _lblStatus.ForeColor = Color.Firebrick;

        if (_grid.Rows.Count == 0)
        {
            _lblStatus.Text = "No students to save.";
            return;
        }

        var present = new Dictionary<int, bool>();
        foreach (DataGridViewRow row in _grid.Rows)
        {
            if (row.Tag is int studentId)
                present[studentId] = row.Cells[2].Value is true;
        }

        try
        {
            _attendance.SaveAttendance(_user.Username, _courseId, _date.Value.Date, present);
            LoadAttendance();
            _lblStatus.ForeColor = Color.DarkGreen;
            _lblStatus.Text = $"Attendance saved for {_date.Value:yyyy-MM-dd}.";
        }
        catch (UnauthorizedAccessException)
        {
            _lblStatus.Text = "You are not authorized to save attendance.";
        }
        catch (InvalidOperationException ex)
        {
            _lblStatus.Text = ex.Message; // business-rule message (safe to show)
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            _lblStatus.Text = "Unable to save attendance right now.";
        }
    }
}
