
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Forms;

// Part B: "Request Role Upgrade". Submitting NEVER changes the user's role.
public class RoleRequestForm : Form
{
    private const int MaxTextLength = 500;

    private readonly User _user;
    private readonly IRoleRequestRepository _requests;

    private readonly ComboBox _cmbRole = new();
    private readonly TextBox _txtReason = new();
    private readonly TextBox _txtComments = new();
    private readonly Button _btnSubmit = new();
    private readonly Label _lblStatus = new();
    private readonly DataGridView _grid = new();

    public RoleRequestForm(User user, IRoleRequestRepository requests)
    {
        _user = user;
        _requests = requests;

        Text = "Request Role Upgrade";
        ClientSize = new Size(510, 610);
        StartPosition = FormStartPosition.CenterParent;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        MinimizeBox = false;

        BuildUi();
        LoadMyRequests();
        UiTheme.Apply(this);
    }

    private void BuildUi()
    {
        var lblCurrent = new Label
        {
            Text = $"Your current role: {_user.Role}",
            Font = new Font("Segoe UI", 10F, FontStyle.Bold),
            AutoSize = true,
            Left = 20,
            Top = 15
        };

        var lblRole = new Label { Text = "Requested role", AutoSize = true, Left = 20, Top = 50 };
        _cmbRole.DropDownStyle = ComboBoxStyle.DropDownList;
        _cmbRole.SetBounds(20, 72, 470, 27);
        var options = Enum.GetValues<Role>().Where(r => r > _user.Role && r != Role.Admin).ToList();
        _cmbRole.DataSource = options;

        var lblReason = new Label { Text = "Reason (required)", AutoSize = true, Left = 20, Top = 110 };
        _txtReason.Multiline = true;
        _txtReason.ScrollBars = ScrollBars.Vertical;
        _txtReason.MaxLength = MaxTextLength;
        _txtReason.SetBounds(20, 132, 470, 80);

        var lblComments = new Label { Text = "Comments (optional)", AutoSize = true, Left = 20, Top = 222 };
        _txtComments.Multiline = true;
        _txtComments.ScrollBars = ScrollBars.Vertical;
        _txtComments.MaxLength = MaxTextLength;
        _txtComments.SetBounds(20, 244, 470, 70);

        _btnSubmit.Text = "Submit Request";
        _btnSubmit.SetBounds(20, 326, 470, 34);
        _btnSubmit.Click += BtnSubmit_Click;

        _lblStatus.SetBounds(20, 366, 470, 40);
        _lblStatus.ForeColor = Color.Firebrick;

        var lblMine = new Label
        {
            Text = "My requests",
            Font = new Font("Segoe UI", 10F, FontStyle.Bold),
            AutoSize = true,
            Left = 20,
            Top = 412
        };

        _grid.SetBounds(20, 436, 470, 160);
        _grid.ReadOnly = true;
        _grid.AllowUserToAddRows = false;
        _grid.AllowUserToDeleteRows = false;
        _grid.MultiSelect = false;
        _grid.RowHeadersVisible = false;
        _grid.SelectionMode = DataGridViewSelectionMode.FullRowSelect;
        _grid.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;
        _grid.Columns.Add("Role", "Requested Role");
        _grid.Columns.Add("Date", "Submitted");
        _grid.Columns.Add("Status", "Status");
        _grid.Columns.Add("Reason", "Reason");

        if (options.Count == 0)
        {
            _btnSubmit.Enabled = false;
            _lblStatus.Text = "No higher role is available to request.";
        }

        AcceptButton = null; // Enter must not submit while typing in multiline boxes

        Controls.AddRange(new Control[]
        {
            lblCurrent, lblRole, _cmbRole, lblReason, _txtReason,
            lblComments, _txtComments, _btnSubmit, _lblStatus, lblMine, _grid
        });
    }

    private void BtnSubmit_Click(object? sender, EventArgs e)
    {
        _lblStatus.ForeColor = Color.Firebrick;

        if (_cmbRole.SelectedItem is not Role requested)
        {
            _lblStatus.Text = "Select the role you want.";
            return;
        }

        string reason = _txtReason.Text.Trim();
        if (reason.Length == 0)
        {
            _lblStatus.Text = "A reason is required.";
            _txtReason.Focus();
            return;
        }

        try
        {
            _requests.SubmitRequest(_user.Username, requested, reason, _txtComments.Text);

            _txtReason.Clear();
            _txtComments.Clear();
            LoadMyRequests();

            _lblStatus.ForeColor = Color.DarkGreen;
            _lblStatus.Text = "Request submitted (Pending). Your current role was not changed.";
        }
        catch (UnauthorizedAccessException)
        {
            _lblStatus.Text = "You are not authorized to submit this request.";
        }
        catch (InvalidOperationException ex)
        {
            _lblStatus.Text = ex.Message; // business-rule message (safe to show)
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            _lblStatus.Text = "Unable to submit the request right now.";
        }
    }

    private void LoadMyRequests()
    {
        _grid.Rows.Clear();

        try
        {
            foreach (var r in _requests.GetMyRequests(_user.Username))
                _grid.Rows.Add(r.RequestedRole.ToString(),
                               r.SubmittedAt.ToString("yyyy-MM-dd HH:mm"),
                               r.Status.ToString(),
                               r.Reason);
        }
        catch (Exception)
        {
            // Keep the form usable; the status label reports problems on submit.
        }
    }
}

