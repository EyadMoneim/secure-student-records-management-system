using System.Globalization;
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Forms;

public class GradesForm : Form
{
    private readonly User _user;
    private readonly int _courseId;
    private readonly IGradeRepository _grades;

    private readonly DataGridView _grid = new();
    private readonly Label _lblStatus = new();
    private readonly HashSet<int> _changed = new();
    private bool _loading;

    public GradesForm(User user, int courseId, string courseName, IGradeRepository grades)
    {
        _user = user;
        _courseId = courseId;
        _grades = grades;

        Text = $"Grades - {courseName}";
        ClientSize = new Size(700, 460);
        StartPosition = FormStartPosition.CenterParent;
        MinimumSize = new Size(560, 360);

        BuildUi();
        LoadGrades();
        UiTheme.Apply(this);
    }

    private void BuildUi()
    {
        // Flow control (PDF 4.3): the classification banner carries the
        // explicit "export is refused" button for this SECRET panel.
        var topBar = new Panel { Dock = DockStyle.Top, Height = 30 };

        var lblClass = new Label
        {
            Text = "SECRET - grades are confidential. Copying and export are disabled.",
            ForeColor = Color.Firebrick,
            Font = new Font("Segoe UI", 9F, FontStyle.Bold),
            Dock = DockStyle.Fill,
            TextAlign = ContentAlignment.MiddleLeft,
            Padding = new Padding(12, 0, 0, 0)
        };

        var btnExport = ExportGuard.CreateButton();
        btnExport.Dock = DockStyle.Right;

        topBar.Controls.Add(lblClass);   // fill first, right edge last
        topBar.Controls.Add(btnExport);

        _grid.Dock = DockStyle.Fill;
        _grid.AllowUserToAddRows = false;
        _grid.AllowUserToDeleteRows = false;
        _grid.MultiSelect = false;
        _grid.RowHeadersVisible = false;
        _grid.SelectionMode = DataGridViewSelectionMode.CellSelect;
        _grid.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;
        // Flow-control deterrent (GUI only): users cannot copy cells to the clipboard.
        _grid.ClipboardCopyMode = DataGridViewClipboardCopyMode.Disable;

        _grid.Columns.Add("StudentId", "Student ID");
        _grid.Columns.Add("Name", "Full Name");
        _grid.Columns.Add("Grade", "Grade (0-100)");
        _grid.Columns.Add("Date", "Date Entered");
        _grid.Columns[0].ReadOnly = true;
        _grid.Columns[1].ReadOnly = true;
        _grid.Columns[3].ReadOnly = true;

        _grid.CellValueChanged += (s, e) =>
        {
            if (_loading || e.RowIndex < 0 || e.ColumnIndex != 2) return;
            if (_grid.Rows[e.RowIndex].Tag is int id)
                _changed.Add(id);
        };

        var bottom = new Panel { Dock = DockStyle.Bottom, Height = 48 };

        var btnSave = new Button { Text = "Save", Width = 90, Height = 30, Left = 12, Top = 9 };
        btnSave.Click += BtnSave_Click;

        _lblStatus.AutoSize = false;
        _lblStatus.Left = 116;
        _lblStatus.Top = 9;
        _lblStatus.Width = 560;
        _lblStatus.Height = 30;
        _lblStatus.TextAlign = ContentAlignment.MiddleLeft;
        _lblStatus.Anchor = AnchorStyles.Left | AnchorStyles.Right | AnchorStyles.Top;

        bottom.Controls.AddRange(new Control[] { btnSave, _lblStatus });

        // Fill first, then Bottom, then Top, so docking lays out correctly.
        Controls.Add(_grid);
        Controls.Add(bottom);
        Controls.Add(topBar);
    }

    private void LoadGrades()
    {
        _loading = true;
        _grid.Rows.Clear();
        _changed.Clear();
        _lblStatus.ForeColor = Color.Firebrick;

        try
        {
            var entries = _grades.GetGrades(_user.Username, _courseId);

            foreach (var g in entries)
            {
                int index = _grid.Rows.Add(
                    g.StudentId,
                    g.StudentName,
                    g.Value?.ToString("0.##", CultureInfo.InvariantCulture) ?? "",
                    g.DateEntered?.ToString("yyyy-MM-dd HH:mm") ?? "");
                _grid.Rows[index].Tag = g.StudentId;
            }

            _lblStatus.ForeColor = Color.DarkGreen;
            _lblStatus.Text = $"{entries.Count} student(s) loaded.";
        }
        catch (UnauthorizedAccessException)
        {
            _lblStatus.Text = "You are not authorized to view these grades.";
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            _lblStatus.Text = "Unable to load grades right now.";
        }
        finally
        {
            _loading = false;
        }
    }

    private void BtnSave_Click(object? sender, EventArgs e)
    {
        _grid.EndEdit();
        _lblStatus.ForeColor = Color.Firebrick;

        if (_changed.Count == 0)
        {
            _lblStatus.Text = "Nothing to save.";
            return;
        }

        // 1) Validate everything first, so we never save half of the changes.
        var toSave = new List<(int StudentId, decimal Value)>();

        foreach (DataGridViewRow row in _grid.Rows)
        {
            if (row.Tag is not int studentId || !_changed.Contains(studentId))
                continue;

            string text = row.Cells[2].Value?.ToString()?.Trim() ?? "";
            string name = row.Cells[1].Value?.ToString() ?? studentId.ToString();

            if (!decimal.TryParse(text, NumberStyles.Number, CultureInfo.InvariantCulture, out decimal value))
            {
                _lblStatus.Text = $"Invalid grade for {name}. Enter a number.";
                return;
            }

            if (value < 0 || value > 100)
            {
                _lblStatus.Text = $"Grade for {name} must be between 0 and 100.";
                return;
            }

            toSave.Add((studentId, value));
        }

        // 2) Save.
        try
        {
            foreach (var item in toSave)
                _grades.SaveGrade(_user.Username, _courseId, item.StudentId, item.Value);

            LoadGrades();
            _lblStatus.ForeColor = Color.DarkGreen;
            _lblStatus.Text = $"{toSave.Count} grade(s) saved.";
        }
        catch (UnauthorizedAccessException)
        {
            _lblStatus.Text = "You are not authorized to save grades.";
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            _lblStatus.Text = "Unable to save grades right now.";
        }
    }
}