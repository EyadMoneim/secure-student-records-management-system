using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Forms;

// ============================================================================
// "Add User" dialog behind the Admin dashboard (PDF 5.2 - Manage users).
//
// This form only collects input and displays the SAFE messages the database
// returns; sec.usp_CreateUser is the authority: it verifies the caller is an
// Admin, hashes the password (salted SHA2_512), stores an AES copy of the
// username and validates the role / clearance.
// ============================================================================
public class AddUserForm : Form
{
    private readonly IUserRepository _users;
    private readonly string _adminUsername;

    private readonly TextBox _txtUsername = new();
    private readonly TextBox _txtPassword = new();
    private readonly ComboBox _cmbRole = new();
    private readonly Label _vClearance = new();
    private readonly Label _lblMessage = new();

    /// <summary>The account that was created (valid after DialogResult.OK).</summary>
    public string CreatedUsername { get; private set; } = "";

    public AddUserForm(IUserRepository users, string adminUsername)
    {
        _users = users;
        _adminUsername = adminUsername;
        BuildUi();
        UiTheme.Apply(this);
    }

    private void BuildUi()
    {
        Text = "Add User";
        ClientSize = new Size(380, 310);
        StartPosition = FormStartPosition.CenterParent;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        MinimizeBox = false;

        var lblTitle = new Label
        {
            Text = "Create an application account",
            Font = new Font("Segoe UI", 11F, FontStyle.Bold),
            AutoSize = true,
            Left = 24,
            Top = 18
        };

        var lblUsername = new Label { Text = "Username", AutoSize = true, Left = 24, Top = 56 };
        _txtUsername.SetBounds(24, 78, 332, 27);
        _txtUsername.MaxLength = 50;

        var lblPassword = new Label { Text = "Password", AutoSize = true, Left = 24, Top = 112 };
        _txtPassword.SetBounds(24, 134, 332, 27);
        _txtPassword.MaxLength = 128;
        _txtPassword.UseSystemPasswordChar = true;

        var lblRole = new Label { Text = "Role", AutoSize = true, Left = 24, Top = 170 };
        _cmbRole.DropDownStyle = ComboBoxStyle.DropDownList;
        _cmbRole.DataSource = Enum.GetValues<Role>();
        _cmbRole.SetBounds(24, 192, 150, 27);
        _cmbRole.SelectedIndexChanged += (s, e) => UpdateClearance();

        _vClearance.AutoSize = true;
        _vClearance.Left = 190;
        _vClearance.Top = 196;
        _vClearance.ForeColor = Color.DimGray;
        UpdateClearance();

        var btnOk = new Button { Text = "Create", Width = 160, Height = 34, Left = 24, Top = 234 };
        btnOk.Click += BtnOk_Click;

        var btnCancel = new Button
        {
            Text = "Cancel",
            Width = 160,
            Height = 34,
            Left = 196,
            Top = 234,
            DialogResult = DialogResult.Cancel
        };
        UiTheme.MakeSecondary(btnCancel); // grey next to the accent "Create"

        _lblMessage.SetBounds(24, 274, 332, 32);
        _lblMessage.ForeColor = Color.Firebrick;
        _lblMessage.AutoSize = false;

        AcceptButton = btnOk;
        CancelButton = btnCancel;

        Controls.AddRange(new Control[]
        {
            lblTitle, lblUsername, _txtUsername,
            lblPassword, _txtPassword,
            lblRole, _cmbRole, _vClearance,
            btnOk, btnCancel, _lblMessage
        });

        // The ComboBox binds its DataSource only once it belongs to a parent
        // (the form), so refresh the clearance readout after AddRange too.
        UpdateClearance();
    }

    // The clearance stored by the database for the selected role.
    private void UpdateClearance()
    {
        // Before the binding activates SelectedItem is still null; the
        // SelectedIndexChanged handler refreshes the text at that point.
        if (_cmbRole.SelectedItem is not Role role)
            return;

        var clearance = Clearance.ForRole(role);
        _vClearance.Text = $"Clearance: {clearance.DisplayName} ({clearance.Level})";
    }

    private void BtnOk_Click(object? sender, EventArgs e)
    {
        _lblMessage.ForeColor = Color.Firebrick;
        _lblMessage.Text = "";

        string username = _txtUsername.Text.Trim();
        string password = _txtPassword.Text;

        if (username.Length == 0)
        {
            _lblMessage.Text = "Username is required.";
            return;
        }

        if (password.Length == 0)
        {
            _lblMessage.Text = "Password is required.";
            return;
        }

        var role = (Role)_cmbRole.SelectedItem!;
        int clearance = Clearance.ForRole(role).Level;

        try
        {
            _users.CreateUser(_adminUsername, username, password, role, clearance);
            CreatedUsername = username;
            DialogResult = DialogResult.OK; // closes the dialog
        }
        catch (UnauthorizedAccessException)
        {
            _lblMessage.Text = "You are not authorized to create users.";
        }
        catch (InvalidOperationException ex)
        {
            _lblMessage.Text = ex.Message; // business-rule message (safe to show)
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            _lblMessage.Text = "Unable to create the user right now.";
        }
    }
}
