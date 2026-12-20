using SRMS.Gui.Models;

namespace SRMS.Gui.Forms;

// Shared shell for all role dashboards (header + Logout + content area).
// The header keeps its dark colours in BOTH themes (it is marked protected
// in UiTheme); everything inside ContentPanel is restyled by UiTheme.Apply,
// which runs in OnShown - after the derived dashboard built its content.
public class DashboardForm : Form
{
    protected User CurrentUser { get; }
    protected Panel ContentPanel { get; } = new();

    // True only when the user clicked Logout (so the app returns to Login).
    public bool LoggedOut { get; private set; }

    public DashboardForm(User user)
    {
        CurrentUser = user;
        BuildShell();
    }

    private void BuildShell()
    {
        Text = $"SRMS - {CurrentUser.Role} Dashboard";
        ClientSize = new Size(900, 600);
        MinimumSize = new Size(700, 450);
        StartPosition = FormStartPosition.CenterScreen;

        // ---------- dark header (fixed colours, both themes) ----------
        var header = new Panel
        {
            Dock = DockStyle.Top,
            Height = 64,
            BackColor = UiTheme.HeaderBg
        };
        UiTheme.MarkProtected(header);

        var lblWelcome = new Label
        {
            Text = $"Welcome, {CurrentUser.Username}",
            ForeColor = UiTheme.HeaderText,
            Font = new Font("Segoe UI", 12F, FontStyle.Bold),
            AutoSize = true,
            Left = 16,
            Top = 8
        };

        var lblInfo = new Label
        {
            Text = $"Role: {CurrentUser.Role}  |  Clearance: " +
                   $"{CurrentUser.Clearance.DisplayName} ({CurrentUser.Clearance.Level})",
            ForeColor = UiTheme.HeaderMuted,
            AutoSize = true,
            Left = 16,
            Top = 38
        };

        // ---------- actions: theme switch + Logout (right aligned) ----------
        var actions = new FlowLayoutPanel
        {
            Dock = DockStyle.Right,
            AutoSize = true,
            FlowDirection = FlowDirection.LeftToRight,
            WrapContents = false,
            Padding = new Padding(0, 15, 16, 0),
            BackColor = Color.Transparent
        };

        var btnTheme = new Button
        {
            Text = UiTheme.IsDark ? "Light Mode" : "Dark Mode",
            Width = 104,
            Height = 32,
            Margin = new Padding(0, 0, 8, 0),
            FlatStyle = FlatStyle.Flat,
            BackColor = UiTheme.HeaderBg,
            ForeColor = UiTheme.HeaderText
        };
        btnTheme.FlatAppearance.BorderColor = UiTheme.HeaderMuted;
        btnTheme.FlatAppearance.BorderSize = 1;
        btnTheme.Click += (s, e) =>
        {
            UiTheme.ToggleAndApply();
            btnTheme.Text = UiTheme.IsDark ? "Light Mode" : "Dark Mode";
        };

        var btnLogout = new Button
        {
            Text = "Logout",
            Width = 90,
            Height = 32,
            Margin = new Padding(0, 0, 0, 0),
            FlatStyle = FlatStyle.Flat,
            BackColor = Color.White,
            ForeColor = UiTheme.HeaderBg
        };
        btnLogout.FlatAppearance.BorderSize = 0;
        btnLogout.Click += (s, e) =>
        {
            LoggedOut = true;
            Close();
        };

        actions.Controls.Add(btnTheme);
        actions.Controls.Add(btnLogout);

        // Accent line at the very bottom of the header (added last = docked
        // first, so it spans the full width under the buttons).
        var accentLine = new Panel
        {
            Dock = DockStyle.Bottom,
            Height = 3,
            BackColor = UiTheme.HeaderAccent
        };

        header.Controls.Add(lblWelcome);
        header.Controls.Add(lblInfo);
        header.Controls.Add(actions);
        header.Controls.Add(accentLine);

        ContentPanel.Dock = DockStyle.Fill;
        ContentPanel.Padding = new Padding(16);

        // Fill first, then Top, so docking lays out correctly.
        Controls.Add(ContentPanel);
        Controls.Add(header);
    }

    // Runs AFTER the derived dashboard built its content in its constructor.
    protected override void OnShown(EventArgs e)
    {
        base.OnShown(e);
        UiTheme.Apply(this);
    }
}
