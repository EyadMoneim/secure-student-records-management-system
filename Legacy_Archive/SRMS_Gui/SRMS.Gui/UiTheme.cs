using System.Runtime.CompilerServices;

namespace SRMS.Gui;

// ============================================================================
// MODERN LOOK & FEEL - one place that styles every screen (light + dark).
//
// * UiTheme.C is the palette of the theme that is currently active
//   (Light by default).  UiTheme.IsDark says which one it is.
// * UiTheme.Apply(control) walks a window and restyles every control by its
//   type: surfaces, inputs, buttons, grids and the owner-drawn tab headers.
//   It only changes colours / flat styles - NEVER layout - so the pixel
//   positions and the UI smoke test stay valid.
// * Controls that must keep their own colours are protected with
//   MarkProtected (the dark header), or classified as MakeSecondary /
//   MakeDanger so they get the right palette colour on every theme.
// * UiTheme.ToggleAndApply() flips the theme and restyles every open window;
//   it is what the "Dark Mode / Light Mode" button calls.
// ============================================================================

/// <summary>The colour set of a single theme.</summary>
public sealed class UiPalette
{
    public Color Background { get; init; }      // forms + content areas
    public Color Surface { get; init; }         // cards, tool bars, tab pages
    public Color SurfaceAlt { get; init; }      // alternating grid rows
    public Color Border { get; init; }          // grid lines / control borders
    public Color Text { get; init; }
    public Color Muted { get; init; }
    public Color Accent { get; init; }          // primary buttons / selection
    public Color AccentHover { get; init; }
    public Color Secondary { get; init; }       // secondary button fill
    public Color SecondaryHover { get; init; }
    public Color Input { get; init; }           // text boxes / combo boxes
    public Color InputText { get; init; }
    public Color TableHeader { get; init; }
    public Color Danger { get; init; }          // error text
    public Color DangerFill { get; init; }      // danger buttons (Deny)
    public Color Success { get; init; }         // ok text
}

public static class UiTheme
{
    // ---- fixed colours for the dark header (right in BOTH themes) ----
    public static readonly Color HeaderBg = Color.FromArgb(0x14, 0x1E, 0x33);
    public static readonly Color HeaderText = Color.White;
    public static readonly Color HeaderMuted = Color.Gainsboro;
    public static readonly Color HeaderAccent = Color.FromArgb(0x3B, 0x82, 0xF6);

    private static readonly UiPalette Light = new()
    {
        Background = Color.FromArgb(244, 246, 250),
        Surface = Color.FromArgb(255, 255, 255),
        SurfaceAlt = Color.FromArgb(247, 249, 252),
        Border = Color.FromArgb(227, 232, 240),
        Text = Color.FromArgb(31, 41, 55),
        Muted = Color.FromArgb(107, 114, 128),
        Accent = Color.FromArgb(37, 99, 235),
        AccentHover = Color.FromArgb(29, 78, 216),
        Secondary = Color.FromArgb(238, 242, 247),
        SecondaryHover = Color.FromArgb(226, 232, 240),
        Input = Color.FromArgb(255, 255, 255),
        InputText = Color.FromArgb(31, 41, 55),
        TableHeader = Color.FromArgb(237, 241, 247),
        Danger = Color.FromArgb(198, 40, 40),
        DangerFill = Color.FromArgb(198, 40, 40),
        Success = Color.FromArgb(27, 127, 59)
    };

    private static readonly UiPalette Dark = new()
    {
        Background = Color.FromArgb(15, 23, 42),
        Surface = Color.FromArgb(27, 37, 54),
        SurfaceAlt = Color.FromArgb(33, 46, 66),
        Border = Color.FromArgb(51, 65, 92),
        Text = Color.FromArgb(229, 234, 242),
        Muted = Color.FromArgb(148, 163, 184),
        Accent = Color.FromArgb(59, 130, 246),
        AccentHover = Color.FromArgb(37, 99, 235),
        Secondary = Color.FromArgb(42, 54, 72),
        SecondaryHover = Color.FromArgb(53, 67, 90),
        Input = Color.FromArgb(11, 18, 32),
        InputText = Color.FromArgb(229, 234, 242),
        TableHeader = Color.FromArgb(36, 50, 74),
        Danger = Color.FromArgb(248, 113, 113),
        DangerFill = Color.FromArgb(220, 38, 38),
        Success = Color.FromArgb(74, 222, 128)
    };

    /// <summary>True while the dark palette is active.</summary>
    public static bool IsDark { get; private set; }

    /// <summary>The palette of the active theme - read it whenever you paint.</summary>
    public static UiPalette C { get; private set; } = Light;

    private enum Kind { Auto, Primary, Secondary, Danger, Protected }

    // Weak tables: styling decisions and wired events live as long as the
    // control does, and never keep a disposed form alive.
    private static readonly ConditionalWeakTable<Control, object> Kinds = new();
    private static readonly ConditionalWeakTable<Control, object> Wired = new();

    private static Font? _gridHeaderFont;

    // ------------------------------------------------------------------
    // Classification helpers (call while building a control).
    // ------------------------------------------------------------------

    /// <summary>The control (and its children) always keeps its own colours.</summary>
    public static void MarkProtected(Control control) =>
        Kinds.AddOrUpdate(control, Kind.Protected);

    /// <summary>Grey "Cancel / Refresh" style button instead of an accent one.</summary>
    public static void MakeSecondary(Button button) =>
        Kinds.AddOrUpdate(button, Kind.Secondary);

    /// <summary>Red "Deny / destructive" button.</summary>
    public static void MakeDanger(Button button) =>
        Kinds.AddOrUpdate(button, Kind.Danger);

    // ------------------------------------------------------------------
    // Applying.
    // ------------------------------------------------------------------

    /// <summary>Restyles the control and all of its children for the active theme.</summary>
    public static void Apply(Control? root)
    {
        if (root is null || KindOf(root) == Kind.Protected)
            return;

        Style(root);

        foreach (Control child in root.Controls)
            Apply(child);

        root.Invalidate();
    }

    /// <summary>Flips light/dark and restyles every window that is open.</summary>
    public static void ToggleAndApply()
    {
        IsDark = !IsDark;
        C = IsDark ? Dark : Light;

        foreach (Form form in Application.OpenForms.Cast<Form>().ToArray())
            Apply(form);
    }

    // ------------------------------------------------------------------
    // Per-control styling.
    // ------------------------------------------------------------------

    private static Kind KindOf(Control c) =>
        Kinds.TryGetValue(c, out object? box) ? (Kind)box : Kind.Auto;

    private static void Style(Control c)
    {
        switch (c)
        {
            case Form f:
                f.BackColor = C.Background;
                f.ForeColor = C.Text;
                break;

            case TabPage page:                       // TabPage derives from Panel!
                page.BackColor = C.Surface;
                page.ForeColor = C.Text;
                break;

            case Panel panel:
                // Fill = content background, everything else = a surface bar/card.
                panel.BackColor = panel.Dock == DockStyle.Fill ? C.Background : C.Surface;
                panel.ForeColor = C.Text;
                break;

            case UserControl user:
                user.BackColor = C.Background;
                user.ForeColor = C.Text;
                break;

            case LinkLabel link:                 // LinkLabel derives from Label!
                link.ForeColor = C.Accent;
                break;

            case Label label:
                label.ForeColor = MapText(label.ForeColor);
                break;

            case Button button:
                StyleButton(button);
                break;

            case TextBoxBase text:
                text.BackColor = C.Input;
                text.ForeColor = C.InputText;
                break;

            case DateTimePicker picker:
                picker.BackColor = C.Input;
                picker.ForeColor = C.InputText;
                break;

            case ComboBox combo:
                combo.BackColor = C.Input;
                combo.ForeColor = C.InputText;
                break;

            case CheckBox check:
                check.BackColor = Color.Transparent;
                check.ForeColor = C.Text;
                break;

            case DataGridView grid:
                StyleGrid(grid);
                break;

            case TabControl tabs:
                StyleTabs(tabs);
                break;
        }
    }

    /// <summary>
    /// Keeps the meaning of a label's colour when the theme changes:
    /// error text stays error-coloured, secondary text stays secondary.
    /// </summary>
    private static Color MapText(Color current)
    {
        if (IsOneOf(current, Light.Danger, Dark.Danger, Color.Firebrick))
            return C.Danger;
        if (IsOneOf(current, Light.Success, Dark.Success, Color.DarkGreen))
            return C.Success;
        if (IsOneOf(current, Light.Muted, Dark.Muted,
                    Color.Gray, Color.DimGray, Color.Gainsboro,
                    Color.Silver, Color.DarkGray))
            return C.Muted;
        return C.Text;
    }

    private static bool IsOneOf(Color color, params Color[] options)
    {
        int argb = color.ToArgb();
        foreach (var option in options)
            if (option.ToArgb() == argb)
                return true;
        return false;
    }

    private static void StyleButton(Button b)
    {
        var kind = KindOf(b);
        if (kind == Kind.Auto)
        {
            // Every button is an accent button unless the code classified it
            // with MakeSecondary / MakeDanger.  (Sniffing BackColor does not
            // work: a child button reports its PARENT's colour when its own
            // was never set, so "is it the default grey?" is unknowable.)
            kind = Kind.Primary;
            Kinds.AddOrUpdate(b, kind);
        }

        b.FlatStyle = FlatStyle.Flat;
        b.Cursor = Cursors.Hand;

        switch (kind)
        {
            case Kind.Primary:
                b.FlatAppearance.BorderSize = 0;
                b.BackColor = C.Accent;
                b.ForeColor = Color.White;
                break;

            case Kind.Secondary:
                b.FlatAppearance.BorderColor = C.Border;
                b.FlatAppearance.BorderSize = 1;
                b.BackColor = C.Secondary;
                b.ForeColor = C.Text;
                break;

            case Kind.Danger:
                b.FlatAppearance.BorderSize = 0;
                b.BackColor = C.DangerFill;
                b.ForeColor = Color.White;
                break;
        }

        if (Wired.TryGetValue(b, out _))
            return;

        Wired.Add(b, true);
        b.MouseEnter += (s, e) =>
        {
            var btn = (Button)s!;
            if (btn.Enabled) btn.BackColor = HoverOf(KindOf(btn));
        };
        b.MouseLeave += (s, e) =>
        {
            var btn = (Button)s!;
            btn.BackColor = BaseOf(KindOf(btn));
        };
    }

    private static Color BaseOf(Kind kind) => kind switch
    {
        Kind.Primary => C.Accent,
        Kind.Danger => C.DangerFill,
        _ => C.Secondary
    };

    private static Color HoverOf(Kind kind) => kind switch
    {
        Kind.Primary => C.AccentHover,
        Kind.Danger => ControlPaint.Dark(C.DangerFill),
        _ => C.SecondaryHover
    };

    private static void StyleGrid(DataGridView g)
    {
        g.EnableHeadersVisualStyles = false;
        g.BorderStyle = BorderStyle.None;
        g.BackgroundColor = C.Surface;
        g.GridColor = C.Border;

        var cell = g.DefaultCellStyle;
        cell.BackColor = C.Surface;
        cell.ForeColor = C.Text;
        cell.SelectionBackColor = C.Accent;
        cell.SelectionForeColor = Color.White;

        g.AlternatingRowsDefaultCellStyle.BackColor = C.SurfaceAlt;
        g.AlternatingRowsDefaultCellStyle.ForeColor = C.Text;

        var header = g.ColumnHeadersDefaultCellStyle;
        header.BackColor = C.TableHeader;
        header.ForeColor = C.Text;
        header.SelectionBackColor = C.TableHeader;
        header.SelectionForeColor = C.Text;
        header.Alignment = DataGridViewContentAlignment.MiddleCenter;
        _gridHeaderFont ??= new Font("Segoe UI", 9F, FontStyle.Bold);
        header.Font = _gridHeaderFont;

        g.ColumnHeadersHeightSizeMode = DataGridViewColumnHeadersHeightSizeMode.DisableResizing;
        g.ColumnHeadersHeight = 32;
    }

    private static void StyleTabs(TabControl t)
    {
        if (Wired.TryGetValue(t, out _))
            return;

        Wired.Add(t, true);

        // TabControl IGNORES BackColor (it stays SystemColors.Control) and
        // Windows paints the strip with the system theme colour - #F0F0F0 in
        // BOTH themes.  A disabled overlay therefore paints the strip with our
        // palette instead.  Two subtleties:
        //   * the overlay is a child of the TabControl's PARENT - TabControl
        //     layout fights with children that are not TabPages;
        //   * "Disabled" is deliberate: a disabled child window is skipped by
        //     mouse hit-testing, so clicks still fall through to the real tabs
        //     underneath and UI Automation keeps working.
        var host = t.Parent;
        if (host is null)
            return;

        var cover = new Panel { Enabled = false };

        cover.Paint += (s, e) =>
        {
            if (t.TabPages.Count == 0)
                return;

            using var background = new SolidBrush(C.Background);
            e.Graphics.FillRectangle(background, cover.ClientRectangle);

            for (int i = 0; i < t.TabPages.Count; i++)
            {
                var rect = t.GetTabRect(i);
                bool selected = i == t.SelectedIndex;

                using var fill = new SolidBrush(selected ? C.Accent : C.Background);
                e.Graphics.FillRectangle(fill, rect);

                TextRenderer.DrawText(
                    e.Graphics, t.TabPages[i].Text, t.Font, rect,
                    selected ? Color.White : C.Muted,
                    TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
            }
        };

        void Relayout()
        {
            if (t.TabPages.Count == 0 || !ReferenceEquals(t.Parent, host))
            {
                cover.Visible = false;
                return;
            }

            cover.Visible = true;
            cover.Bounds = new Rectangle(t.Left, t.Top, t.Width,
                Math.Max(t.GetTabRect(0).Height, 1));
            cover.BringToFront();
            cover.Invalidate();
        }

        t.Resize += (s, e) => Relayout();
        t.LocationChanged += (s, e) => Relayout();
        t.SelectedIndexChanged += (s, e) => Relayout();
        if (host is Control parent) parent.Resize += (s, e) => Relayout();

        host.Controls.Add(cover);
        Relayout();
    }
}
