
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Forms;

public class AdminDashboardForm : DashboardForm
{
    private readonly IUserRepository _userRepository;
    private readonly IRoleRequestRepository _requests;
    private readonly DataGridView _grid = new();
    private readonly Label _lblStatus = new();
    private readonly ComboBox _cmbRole = new();
    private PendingRequestsPanel? _pending;

    public AdminDashboardForm(User user, IUserRepository userRepository, IRoleRequestRepository requests)
        : base(user)
    {
        _userRepository = userRepository;
        _requests = requests;
        BuildContent();
        LoadUsers();
    }

    private void BuildContent()
    {
        ContentPanel.Controls.Clear();

        var tabs = new TabControl { Dock = DockStyle.Fill };
        var tabUsers = new TabPage("Users");
        var tabPending = new TabPage("Pending Role Requests");

        // ---------- Users tab ----------
        _grid.Dock = DockStyle.Fill;
        _grid.ReadOnly = true;
        _grid.AllowUserToAddRows = false;
        _grid.AllowUserToDeleteRows = false;
        _grid.MultiSelect = false;
        _grid.SelectionMode = DataGridViewSelectionMode.FullRowSelect;
        _grid.RowHeadersVisible = false;
        _grid.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;
        _grid.Columns.Add("Username", "Username");
        _grid.Columns.Add("Role", "Role");
        _grid.Columns.Add("Clearance", "Clearance");

        _lblStatus.Dock = DockStyle.Bottom;
        _lblStatus.Height = 28;
        _lblStatus.TextAlign = ContentAlignment.MiddleLeft;

        var topBar = new Panel { Dock = DockStyle.Top, Height = 48 };

        var lblTitle = new Label
        {
            Text = "Users",
            Font = new Font("Segoe UI", 13F, FontStyle.Bold),
            AutoSize = true,
            Left = 0,
            Top = 10
        };

        var btnRefresh = new Button { Text = "Refresh", Width = 90, Height = 30, Top = 8, Left = 90 };
        UiTheme.MakeSecondary(btnRefresh); // grey next to the accent action buttons
        btnRefresh.Click += (s, e) => LoadUsers();

        var lblSetRole = new Label { Text = "Set role to:", AutoSize = true, Left = 210, Top = 14 };

        _cmbRole.DropDownStyle = ComboBoxStyle.DropDownList;
        _cmbRole.DataSource = Enum.GetValues<Role>();
        _cmbRole.SetBounds(290, 10, 130, 28);

        var btnChange = new Button { Text = "Change Role", Width = 110, Height = 30, Top = 8, Left = 430 };
        btnChange.Click += BtnChange_Click;

        var btnAdd = new Button { Text = "Add User", Width = 100, Height = 30, Top = 8, Left = 550 };
        btnAdd.Click += BtnAddUser_Click;

        topBar.Controls.AddRange(new Control[] { lblTitle, btnRefresh, lblSetRole, _cmbRole, btnChange, btnAdd });

        // Fill first, then Bottom, then Top, so docking lays out correctly.
        tabUsers.Controls.Add(_grid);
        tabUsers.Controls.Add(_lblStatus);
        tabUsers.Controls.Add(topBar);

        // ---------- Pending requests tab (Part B) ----------
        _pending = new PendingRequestsPanel(CurrentUser, _requests) { Dock = DockStyle.Fill };
        _pending.RoleChanged += (s, e) => LoadUsers(); // an approval changed a role
        tabPending.Controls.Add(_pending);

        tabs.TabPages.Add(tabUsers);
        tabs.TabPages.Add(tabPending);
        tabs.SelectedIndexChanged += (s, e) =>
        {
            if (tabs.SelectedTab == tabPending)
                _pending?.LoadRequests();
        };

        ContentPanel.Controls.Add(tabs);
    }

    private void LoadUsers()
    {
        _lblStatus.ForeColor = Color.Firebrick;
        _grid.Rows.Clear();

        try
        {
            var users = _userRepository.GetAllUsers(CurrentUser.Username);

            foreach (var u in users)
            {
                _grid.Rows.Add(
                    u.Username,
                    u.Role.ToString(),
                    $"{u.Clearance.DisplayName} ({u.Clearance.Level})");
            }

            _lblStatus.ForeColor = Color.DarkGreen;
            _lblStatus.Text = $"{users.Count} user(s) loaded.";
        }
        catch (UnauthorizedAccessException)
        {
            _lblStatus.Text = "You are not authorized to view users.";
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            _lblStatus.Text = "Unable to load users right now.";
        }
    }

    private void BtnAddUser_Click(object? sender, EventArgs e)
    {
        _lblStatus.ForeColor = Color.Firebrick;

        using var form = new AddUserForm(_userRepository, CurrentUser.Username);
        if (form.ShowDialog(this) != DialogResult.OK)
            return;

        LoadUsers();
        _lblStatus.ForeColor = Color.DarkGreen;
        _lblStatus.Text = $"User '{form.CreatedUsername}' created.";
    }

    private void BtnChange_Click(object? sender, EventArgs e)
    {
        _lblStatus.ForeColor = Color.Firebrick;

        if (_grid.SelectedRows.Count == 0)
        {
            _lblStatus.Text = "Select a user first.";
            return;
        }

        string target = _grid.SelectedRows[0].Cells[0].Value?.ToString() ?? "";
        var newRole = (Role)_cmbRole.SelectedItem!;

        if (string.Equals(target, CurrentUser.Username, StringComparison.OrdinalIgnoreCase))
        {
            _lblStatus.Text = "You cannot change your own role.";
            return;
        }

        var answer = MessageBox.Show(
            $"Change the role of '{target}' to {newRole}?",
            "Confirm role change",
            MessageBoxButtons.YesNo,
            MessageBoxIcon.Question);

        if (answer != DialogResult.Yes)
            return;

        try
        {
            _userRepository.UpdateUserRole(CurrentUser.Username, target, newRole);
            LoadUsers();
            _lblStatus.ForeColor = Color.DarkGreen;
            _lblStatus.Text = $"Role of '{target}' changed to {newRole}.";
        }
        catch (UnauthorizedAccessException)
        {
            _lblStatus.Text = "You are not authorized to change roles.";
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            _lblStatus.Text = "Unable to change the role right now.";
        }
    }
}
