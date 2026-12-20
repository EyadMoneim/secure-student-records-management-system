
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Forms;

// Part B (Admin): pending role requests with Approve / Deny.
public class PendingRequestsPanel : UserControl
{
    private readonly User _admin;
    private readonly IRoleRequestRepository _requests;

    private readonly DataGridView _grid = new();
    private readonly Label _lblComments = new();
    private readonly Label _lblStatus = new();
    private readonly Button _btnApprove = new();
    private readonly Button _btnDeny = new();
    private readonly List<RoleRequest> _current = new();

    // Raised after an approval, so the Users tab can refresh the changed role.
    public event EventHandler? RoleChanged;

    public PendingRequestsPanel(User admin, IRoleRequestRepository requests)
    {
        _admin = admin;
        _requests = requests;
        BuildUi();
        LoadRequests();
    }

    private void BuildUi()
    {
        var topBar = new FlowLayoutPanel
        {
            Dock = DockStyle.Top,
            Height = 44,
            WrapContents = false
        };

        var lblTitle = new Label
        {
            Text = "Pending Role Requests",
            Font = new Font("Segoe UI", 13F, FontStyle.Bold),
            AutoSize = true,
            Margin = new Padding(0, 6, 16, 0)
        };

        var btnRefresh = new Button { Text = "Refresh", AutoSize = true, Margin = new Padding(0, 6, 8, 0) };
        UiTheme.MakeSecondary(btnRefresh);
        btnRefresh.Click += (s, e) => LoadRequests();

        _btnApprove.Text = "Approve";
        _btnApprove.AutoSize = true;
        _btnApprove.Margin = new Padding(0, 6, 8, 0);
        _btnApprove.Click += (s, e) => Process(approve: true);

        _btnDeny.Text = "Deny";
        _btnDeny.AutoSize = true;
        _btnDeny.Margin = new Padding(0, 6, 8, 0);
        UiTheme.MakeDanger(_btnDeny); // red next to the accent Approve
        _btnDeny.Click += (s, e) => Process(approve: false);

        topBar.Controls.AddRange(new Control[] { lblTitle, btnRefresh, _btnApprove, _btnDeny });

        _grid.Dock = DockStyle.Fill;
        _grid.ReadOnly = true;
        _grid.AllowUserToAddRows = false;
        _grid.AllowUserToDeleteRows = false;
        _grid.MultiSelect = false;
        _grid.SelectionMode = DataGridViewSelectionMode.FullRowSelect;
        _grid.RowHeadersVisible = false;
        _grid.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;
        _grid.AutoSizeRowsMode = DataGridViewAutoSizeRowsMode.AllCells;

        _grid.Columns.Add("Username", "Username");
        _grid.Columns.Add("CurrentRole", "Current Role");
        _grid.Columns.Add("RequestedRole", "Requested Role");
        _grid.Columns.Add("Reason", "Reason");
        _grid.Columns.Add("Date", "Date Submitted");
        _grid.Columns.Add("Status", "Status");
        _grid.Columns[3].FillWeight = 160;
        _grid.Columns[3].DefaultCellStyle.WrapMode = DataGridViewTriState.True;

        _grid.SelectionChanged += (s, e) => ShowComments();

        var bottom = new Panel { Dock = DockStyle.Bottom, Height = 64 };
        _lblComments.Dock = DockStyle.Top;
        _lblComments.Height = 32;
        _lblComments.AutoEllipsis = true;
        _lblComments.TextAlign = ContentAlignment.MiddleLeft;
        _lblStatus.Dock = DockStyle.Fill;
        _lblStatus.TextAlign = ContentAlignment.MiddleLeft;
        bottom.Controls.Add(_lblStatus);
        bottom.Controls.Add(_lblComments);

        // Fill first, then Bottom, then Top, so docking lays out correctly.
        Controls.Add(_grid);
        Controls.Add(bottom);
        Controls.Add(topBar);
    }

    public void LoadRequests()
    {
        _grid.Rows.Clear();
        _current.Clear();
        _lblComments.Text = "";

        try
        {
            var list = _requests.GetPendingRequests(_admin.Username);
            _current.AddRange(list);

            foreach (var r in list)
            {
                int index = _grid.Rows.Add(
                    r.Username,
                    r.CurrentRole.ToString(),
                    r.RequestedRole.ToString(),
                    r.Reason,
                    r.SubmittedAt.ToString("yyyy-MM-dd HH:mm"),
                    r.Status.ToString());
                _grid.Rows[index].Tag = r.RequestId;
            }

            SetStatus($"{list.Count} pending request(s).", true);
        }
        catch (UnauthorizedAccessException)
        {
            SetStatus("You are not authorized to view role requests.", false);
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            SetStatus("Unable to load role requests right now.", false);
        }

        ShowComments();
    }

    private void ShowComments()
    {
        if (_grid.SelectedRows.Count == 0 || _grid.SelectedRows[0].Tag is not int id)
        {
            _lblComments.Text = "";
            return;
        }

        var request = _current.FirstOrDefault(r => r.RequestId == id);
        _lblComments.Text = string.IsNullOrWhiteSpace(request?.Comments)
            ? "Comments: (none)"
            : "Comments: " + request!.Comments;
    }

    private void Process(bool approve)
    {
        if (_grid.SelectedRows.Count == 0 || _grid.SelectedRows[0].Tag is not int requestId)
        {
            SetStatus("Select a request first.", false);
            return;
        }

        string user = _grid.SelectedRows[0].Cells[0].Value?.ToString() ?? "";
        string requested = _grid.SelectedRows[0].Cells[2].Value?.ToString() ?? "";

        string question = approve
            ? $"Approve: change the role of '{user}' to {requested}?"
            : $"Deny the request of '{user}' for the {requested} role?";

        var answer = MessageBox.Show(
            question,
            approve ? "Confirm approval" : "Confirm denial",
            MessageBoxButtons.YesNo,
            MessageBoxIcon.Question);

        if (answer != DialogResult.Yes)
            return;

        _btnApprove.Enabled = false;
        _btnDeny.Enabled = false;

        try
        {
            if (approve)
                _requests.ApproveRequest(requestId, _admin.Username);
            else
                _requests.DenyRequest(requestId, _admin.Username);

            LoadRequests();

            SetStatus(approve
                ? $"Approved. The role of '{user}' is now {requested}."
                : $"Denied. The role of '{user}' was not changed.", true);

            if (approve)
                RoleChanged?.Invoke(this, EventArgs.Empty);
        }
        catch (UnauthorizedAccessException)
        {
            SetStatus("You are not authorized to process role requests.", false);
        }
        catch (InvalidOperationException ex)
        {
            LoadRequests(); // the list may be out of date (e.g. already processed)
            SetStatus(ex.Message, false); // business-rule message (safe to show)
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            SetStatus("Unable to process the request right now.", false);
        }
        finally
        {
            _btnApprove.Enabled = true;
            _btnDeny.Enabled = true;
        }
    }

    private void SetStatus(string text, bool success)
    {
        _lblStatus.ForeColor = success ? Color.DarkGreen : Color.Firebrick;
        _lblStatus.Text = text;
    }
}
