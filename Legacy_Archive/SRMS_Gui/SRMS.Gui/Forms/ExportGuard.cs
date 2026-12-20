namespace SRMS.Gui.Forms;

// ============================================================================
// FLOW CONTROL in the GUI (PDF section 4.3 - Bonus).
//
// Classified data (SECRET / TOP SECRET) must never leave the system through
// download, export, save, print or copy.  The application deliberately has NO
// export / save-file / print path at all, and every classified grid has
// ClipboardCopyMode = Disable; these buttons make the refusal explicit and
// visible, so the control can be demonstrated instead of merely absent.
// ============================================================================
internal static class ExportGuard
{
    /// <summary>The refusal shown when someone tries to export classified data.</summary>
    public static readonly string Notice =
        "Export blocked.\n\n" +
        "This information is classified SECRET and cannot be downloaded, " +
        "exported, saved, printed or copied out of the system.";

    /// <summary>Creates the refusal button used on every classified panel.</summary>
    public static Button CreateButton(string text = "Export")
    {
        var button = new Button
        {
            Text = text,
            Width = 96,
            Height = 28,
            BackColor = Color.WhiteSmoke
        };
        UiTheme.MakeSecondary(button); // neutral fill in both themes
        button.Click += (s, e) => ShowBlocked();
        return button;
    }

    public static void ShowBlocked() =>
        MessageBox.Show(Notice, "Export blocked",
                        MessageBoxButtons.OK, MessageBoxIcon.Warning);
}
