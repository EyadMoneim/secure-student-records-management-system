using SRMS.Gui.Services;

namespace SRMS.Gui.Forms;

public class LoginForm : Form
{
    private readonly AuthService _authService;

    private readonly TextBox _txtUsername = new();
    private readonly TextBox _txtPassword = new();
    private readonly CheckBox _chkShowPassword = new();
    private readonly Button _btnLogin = new();
    private readonly Label _lblMessage = new();

    public LoginForm(AuthService authService)
    {
        _authService = authService;
        BuildUi();
    }

    private void BuildUi()
    {
        Text = "SRMS - Login";
        ClientSize = new Size(420, 430);
        StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        MinimizeBox = false;

        // ---------- light / dark switch (top-right) ----------
        var btnTheme = new Button
        {
            Text = UiTheme.IsDark ? "Light Mode" : "Dark Mode",
            Size = new Size(104, 26),
            Left = 292,
            Top = 18,
            FlatStyle = FlatStyle.Flat
        };
        btnTheme.FlatAppearance.BorderSize = 0;
        btnTheme.Click += (s, e) =>
        {
            UiTheme.ToggleAndApply();
            btnTheme.Text = UiTheme.IsDark ? "Light Mode" : "Dark Mode";
        };

        // ---------- white card that holds the form ----------
        var card = new Panel
        {
            Bounds = new Rectangle(24, 56, 372, 350)
        };
        // subtle 1px border around the card (repainted on every theme change)
        card.Paint += (s, e) =>
        {
            using var pen = new Pen(UiTheme.C.Border);
            e.Graphics.DrawRectangle(pen, 0, 0, card.Width - 1, card.Height - 1);
        };

        var lblTitle = new Label
        {
            Text = "Secure Student Records",
            Font = new Font("Segoe UI", 15F, FontStyle.Bold),
            AutoSize = true,
            Left = 28,
            Top = 24
        };

        var lblSubtitle = new Label
        {
            Text = "Please sign in to continue",
            ForeColor = Color.Gray,
            AutoSize = true,
            Left = 30,
            Top = 62
        };

        var lblUsername = new Label { Text = "Username", AutoSize = true, Left = 30, Top = 100 };
        _txtUsername.SetBounds(30, 122, 312, 28);
        _txtUsername.MaxLength = 50;

        var lblPassword = new Label { Text = "Password", AutoSize = true, Left = 30, Top = 162 };
        _txtPassword.SetBounds(30, 184, 312, 28);
        _txtPassword.MaxLength = 128;
        _txtPassword.UseSystemPasswordChar = true;

        _chkShowPassword.Text = "Show password";
        _chkShowPassword.AutoSize = true;
        _chkShowPassword.Left = 30;
        _chkShowPassword.Top = 222;
        _chkShowPassword.CheckedChanged += (s, e) =>
            _txtPassword.UseSystemPasswordChar = !_chkShowPassword.Checked;

        _btnLogin.Text = "Login";
        _btnLogin.SetBounds(30, 256, 312, 38);
        _btnLogin.Click += BtnLogin_Click;

        _lblMessage.SetBounds(30, 302, 312, 34);
        _lblMessage.ForeColor = Color.Firebrick;

        AcceptButton = _btnLogin; // pressing Enter clicks Login

        card.Controls.AddRange(new Control[]
        {
            lblTitle, lblSubtitle, lblUsername, _txtUsername,
            lblPassword, _txtPassword, _chkShowPassword, _btnLogin, _lblMessage
        });

        Controls.AddRange(new Control[] { card, btnTheme });

        UiTheme.Apply(this); // colours only - layout above stays pixel exact
    }

    private void BtnLogin_Click(object? sender, EventArgs e)
    {
        _lblMessage.ForeColor = Color.Firebrick;
        _lblMessage.Text = "";

        try
        {
            var user = _authService.Login(
                _txtUsername.Text, _txtPassword.Text, out string error);

            if (user is null)
            {
                _lblMessage.Text = error;
                _txtPassword.Clear();
                _txtPassword.Focus();
                return;
            }

            AppSession.SignIn(user);
            DialogResult = DialogResult.OK; // closes the login form
        }
        catch (Exception)
        {
            // Never show technical details to the user.
            _lblMessage.Text = "Unable to sign in right now. Please try again.";
        }
    }
}
