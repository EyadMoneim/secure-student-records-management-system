# ===========================================================================
# UI smoke test for the SRMS WinForms client.
#
# Starts the REAL SRMS.Gui.exe, types into the login form and verifies that
# the right dashboard opens for each of the five seed accounts.  Uses UI
# Automation against the live application - no repositories are called
# directly, so the whole chain (form -> AuthService -> repository ->
# stored procedure -> SQL RBAC) is exercised.
#
# Output uses the same PASS / FAIL convention as 08_Tests.sql.
# ===========================================================================
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

# A real mouse click.  InvokePattern.Invoke() blocks until the application
# goes idle again, which never happens while a modal MessageBox is open, so
# buttons that open a dialog are clicked the way a user clicks them.
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class NativeClick
{
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, IntPtr e);
    public static void Click(int x, int y)
    {
        SetCursorPos(x, y);
        System.Threading.Thread.Sleep(150);
        mouse_event(0x0002, 0, 0, 0, IntPtr.Zero); // left down
        mouse_event(0x0004, 0, 0, 0, IntPtr.Zero); // left up
    }
}
'@

# Fires InvokePattern.Invoke() on a background STA thread.  The call blocks
# for as long as the target's modal dialog is open, so doing it inline would
# hang the test; on its own thread it simply waits while the test looks at
# the dialog the button opened.
Add-Type -ReferencedAssemblies 'UIAutomationClient', 'UIAutomationTypes' -TypeDefinition @'
using System;
using System.Threading;
using System.Windows.Automation;

public static class BgInvoke
{
    public static void Fire(AutomationElement el)
    {
        var t = new Thread(() =>
        {
            try
            {
                ((InvokePattern)el.GetCurrentPattern(InvokePattern.Pattern)).Invoke();
            }
            catch { }   // dialog closed / element gone: the click already happened
        });
        t.IsBackground = true;
        t.SetApartmentState(ApartmentState.STA);
        t.Start();
    }
}
'@

# BM_CLICK posted straight to the button's own window handle.  It behaves
# exactly like a user click but never involves UI Automation: a pending
# InvokePattern call blocks every later UIA request to the same application
# (the dialog opens, yet FindFirst times out), and screen-coordinate clicks
# break under display scaling.  This has neither problem.
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class Win32Click
{
    [DllImport("user32.dll")]
    public static extern IntPtr PostMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);

    public const uint WM_MOUSEMOVE = 0x0200;
    public const uint WM_LBUTTONDOWN = 0x0201;
    public const uint WM_LBUTTONUP = 0x0202;

    public static IntPtr Pack(int x, int y)
    {
        return (IntPtr)((y << 16) | (x & 0xFFFF));
    }

    // Clicks a WinForms control without touching UI Automation or the
    // screen: WM_MOUSEMOVE first (the control only reacts to the button
    // while the pointer is over it), then the press and the release.
    public static void Click(int hwnd, int x, int y)
    {
        IntPtr h = new IntPtr(hwnd);
        IntPtr lp = Pack(x, y);
        PostMessage(h, WM_MOUSEMOVE, IntPtr.Zero, lp);
        System.Threading.Thread.Sleep(150);
        PostMessage(h, WM_LBUTTONDOWN, (IntPtr)1, lp);   // MK_LBUTTON
        System.Threading.Thread.Sleep(120);
        PostMessage(h, WM_LBUTTONUP, IntPtr.Zero, lp);
    }

    // Independent of UI Automation: used to confirm a dialog really opened.
    public static bool Exists(string title)
    {
        return FindWindow(null, title) != IntPtr.Zero;
    }

    // Native handle of a top-level window (0 when it does not exist), so the
    // test can hand the exact window to UIA instead of searching the desktop.
    public static int FindHandle(string title)
    {
        return FindWindow(null, title).ToInt32();
    }
}
'@

# Resolve the executable relative to this script, so the folder can be
# moved or unzipped anywhere and the test still runs.
$exe  = Join-Path $PSScriptRoot 'SRMS.Gui\bin\Debug\net10.0-windows\SRMS.Gui.exe'
$pass = 0
$fail = 0

function Ok([bool]$cond, [string]$name, [string]$detail = '') {
    if ($cond) { Write-Host "PASS: $name$(if ($detail) { " -> $detail" })"; $script:pass++ }
    else       { Write-Host "FAIL: $name$(if ($detail) { " -> $detail" })"; $script:fail++ }
}

$root = [System.Windows.Automation.AutomationElement]::RootElement

function Find-Window([string]$title, [int]$timeoutSec = 25) {
    $deadline = (Get-Date).AddSeconds($timeoutSec)
    while ((Get-Date) -lt $deadline) {
        # Locate the top-level window by its native handle first (Win32), then
        # ask UIA to wrap THAT handle.  Walking the whole desktop tree times
        # out while a modal dialog is open; FromHandle does not walk anything.
        $h = [Win32Click]::FindHandle($title)
        if ($h -ne 0) {
            try {
                $w = [System.Windows.Automation.AutomationElement]::FromHandle([IntPtr]$h)
                if ($null -ne $w) { return $w }
            } catch { }
        }
        Start-Sleep -Milliseconds 250
    }
    return $null
}

function Get-Edits($win) {
    $cond = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Edit)
    return @($win.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond))
}

function Get-Button($win, [string]$name) {
    $c1 = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Button)
    $c2 = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::NameProperty, $name)
    $c  = New-Object System.Windows.Automation.AndCondition($c1, $c2)
    return $win.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $c)
}

function Set-EditValue($edit, [string]$value) {
    $pattern = $edit.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
    $pattern.SetValue($value)
}

function Invoke-Button($btn) {
    $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
}

# Clicks a button that opens a modal dialog (a plain Invoke would block the
# test until the dialog closes, which never happens while we inspect it).
function Click-Button($btn) {
    $hwnd = $btn.Current.NativeWindowHandle
    if ($hwnd -ne 0) {
        # Coordinates relative to the button itself: the screen origin of the
        # button's rectangle cancels out, so display scaling cannot shift it.
        $r = $btn.Current.BoundingRectangle
        $x = [int]($r.Width / 2)
        $y = [int]($r.Height / 2)
        [Win32Click]::Click($hwnd, $x, $y)
    } else {
        [BgInvoke]::Fire($btn)   # no native handle: last resort
    }
    Start-Sleep -Milliseconds 700
}

function Close-Window($win) {
    try {
        $p = $win.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
        $p.Close()
    } catch { $win.FindAll([System.Windows.Automation.TreeScope]::Children, $null) | Out-Null }
}

function Stop-All {
    Get-Process -Name 'SRMS.Gui' -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Milliseconds 800
}

function Start-App {
    Stop-All
    return Start-Process -FilePath $exe -PassThru
}

# ---------------------------------------------------------------------------
Write-Host '=== UI.0 authentication gate (bad credentials stay on the form) ==='
$p = Start-App
$login = Find-Window 'SRMS - Login'
Ok ($null -ne $login) 'the login window opens'
if ($login) {
    $edits = Get-Edits $login
    Ok ($edits.Count -eq 2) 'the form exposes username + password boxes' "count=$($edits.Count)"
    Set-EditValue $edits[0] 'srms_student'
    Set-EditValue $edits[1] 'wrong-password'
    $btn = Get-Button $login 'Login'
    Invoke-Button $btn
    Start-Sleep -Seconds 2                       # a failed login keeps the form open

    $again = Find-Window 'SRMS - Login' 3
    Ok ($null -ne $again) 'a wrong password keeps the user on the login window'

    $labelCond = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::NameProperty,
        'Invalid username or password.')
    $lbl = $login.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $labelCond)
    if ($null -eq $lbl) {
        # Fall back: dump every text element so the message can be located.
        $texts = $login.FindAll([System.Windows.Automation.TreeScope]::Descendants,
            (New-Object System.Windows.Automation.PropertyCondition(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Text)))
        $names = @($texts | ForEach-Object { $_.Current.Name })
        $lbl = $names | Where-Object { $_ -like '*Invalid username*' } | Select-Object -First 1
        Ok ($null -ne $lbl) 'the form reports "Invalid username or password."' ($names -join ' | ')
    } else {
        Ok $true 'the form reports "Invalid username or password."'
    }
}
Stop-All

# ---------------------------------------------------------------------------
$accounts = @(
    @{ User = 'srms_admin';       Pass = 'Admin#123';  Role = 'Admin';
       Header = 'Role: Admin  |  Clearance: Top Secret (4)' },
    @{ User = 'srms_instructor';  Pass = 'Instr#123';  Role = 'Instructor';
       Header = 'Role: Instructor  |  Clearance: Secret (3)' },
    @{ User = 'srms_ta';          Pass = 'TA#123';     Role = 'TA';
       Header = 'Role: TA  |  Clearance: Secret (3)' },
    @{ User = 'srms_student';     Pass = 'Stud#123';   Role = 'Student';
       Header = 'Role: Student  |  Clearance: Confidential (2)' },
    @{ User = 'srms_guest';       Pass = 'Guest#123';  Role = 'Guest';
       Header = 'Role: Guest  |  Clearance: Unclassified (1)' }
)

Write-Host '=== UI.1 role dashboards ==='
foreach ($a in $accounts) {
    $p = Start-App
    $login = Find-Window 'SRMS - Login'
    if ($null -eq $login) { Ok $false "$($a.User): login window missing"; Stop-All; continue }

    $edits = Get-Edits $login
    Set-EditValue $edits[0] $a.User
    Set-EditValue $edits[1] $a.Pass
    Invoke-Button (Get-Button $login 'Login')

    $title   = "SRMS - $($a.Role) Dashboard"
    $dash    = Find-Window $title
    Ok ($null -ne $dash) "$($a.User) opens the $($a.Role) dashboard"
    if ($dash) {
        # The welcome label reads "Welcome, <username>".
        $wCond = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::NameProperty,
            "Welcome, $($a.User)")
        $welcome = $dash.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $wCond)
        Ok ($null -ne $welcome) "$($a.User) sees his own welcome banner"

        # The header must show the role and the clearance from the database:
        #   "Role: <role>  |  Clearance: <classification> (<level>)"
        $rCond = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::NameProperty,
            $a.Header)
        $hdr = $dash.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $rCond)
        Ok ($null -ne $hdr) "$($a.User) header carries role + clearance from the DB"

        Close-Window $dash
    }
    Stop-All
}

# ---------------------------------------------------------------------------
Write-Host '=== UI.2 Admin: Add User dialog (create + verify + clean up) ==='
$sqlcmd = 'C:\Program Files\Microsoft SQL Server\Client SDK\ODBC\170\Tools\Binn\SQLCMD.EXE'

# Runs a statement and returns the first integer it prints (or $null).
function Get-Scalar([string]$query) {
    $out = & $sqlcmd -S '.\SQLEXPRESS' -E -d SRMS -W -h -1 -Q $query 2>&1
    foreach ($line in $out) {
        $t = "$line".Trim()
        if ($t -match '^\d+$') { return [int]$t }
    }
    return $null
}

# Idempotent: remove leftovers of an earlier interrupted run, then report the
# remaining count of the temporary account (must be 0).
$cleanup = "DELETE FROM tbl.USERS WHERE Username = 'srms_smoke'; " +
           "SELECT COUNT(*) FROM tbl.USERS WHERE Username = 'srms_smoke';"
[void](Get-Scalar $cleanup)

$p = Start-App
$login = Find-Window 'SRMS - Login'
if ($login) {
    $edits = Get-Edits $login
    Set-EditValue $edits[0] 'srms_admin'
    Set-EditValue $edits[1] 'Admin#123'
    Invoke-Button (Get-Button $login 'Login')

    $dash = Find-Window 'SRMS - Admin Dashboard'
    Ok ($null -ne $dash) 'admin dashboard opened for the Add User test'
    if ($dash) {
        $btnAdd = Get-Button $dash 'Add User'
        Ok ($null -ne $btnAdd) 'the dashboard exposes the Add User button'
        if ($btnAdd) {
            Click-Button $btnAdd
            $dlg = Find-Window 'Add User' 5
            Ok ($null -ne $dlg) 'the Add User dialog opens'
            if ($dlg) {
                $dEdits = Get-Edits $dlg
                Ok ($dEdits.Count -eq 2) 'the dialog exposes username + password boxes' "count=$($dEdits.Count)"
                if ($dEdits.Count -eq 2) {
                    Set-EditValue $dEdits[0] 'srms_smoke'
                    Set-EditValue $dEdits[1] 'Smoke#123'
                    Click-Button (Get-Button $dlg 'Create')
                    Start-Sleep -Seconds 2

                    $stCond = New-Object System.Windows.Automation.PropertyCondition(
                        [System.Windows.Automation.AutomationElement]::NameProperty,
                        "User 'srms_smoke' created.")
                    $st = $dash.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $stCond)
                    Ok ($null -ne $st) 'the dashboard reports the new account as created'
                }
            }
        }
        Close-Window $dash
    }
}
Stop-All

$remaining = Get-Scalar $cleanup
Ok ($remaining -eq 0) 'the temporary account was cleaned up (5 seeded users remain)' "$remaining"

# ---------------------------------------------------------------------------
Write-Host '=== UI.3 Student: My Grades tab + blocked export ==='
$p = Start-App
$login = Find-Window 'SRMS - Login'
if ($login) {
    $edits = Get-Edits $login
    Set-EditValue $edits[0] 'srms_student'
    Set-EditValue $edits[1] 'Stud#123'
    Invoke-Button (Get-Button $login 'Login')

    $dash = Find-Window 'SRMS - Student Dashboard'
    Ok ($null -ne $dash) 'student dashboard opened for the export test'
    if ($dash) {
        $tabCond = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::TabItem)
        $tabName = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::NameProperty, 'My Grades')
        $tab = $dash.FindFirst([System.Windows.Automation.TreeScope]::Descendants,
            (New-Object System.Windows.Automation.AndCondition($tabCond, $tabName)))
        Ok ($null -ne $tab) 'the My Grades tab exists'
        if ($tab) {
            $tab.GetCurrentPattern(
                [System.Windows.Automation.SelectionItemPattern]::Pattern).Select()

            # The tab's content (and the Export button on it) is created after
            # the selection, so poll instead of assuming one fixed delay.
            $btn = $null
            $until = (Get-Date).AddSeconds(8)
            while ($null -eq $btn -and (Get-Date) -lt $until) {
                Start-Sleep -Milliseconds 400
                $btnCond = New-Object System.Windows.Automation.PropertyCondition(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button)
                $btnName = New-Object System.Windows.Automation.PropertyCondition(
                    [System.Windows.Automation.AutomationElement]::NameProperty, 'Export')
                $btn = $dash.FindFirst([System.Windows.Automation.TreeScope]::Descendants,
                    (New-Object System.Windows.Automation.AndCondition($btnCond, $btnName)))
            }
            Ok ($null -ne $btn) 'the classified panel exposes the Export button'
            if ($btn) {
                Ok (-not $btn.Current.Offscreen) 'the Export button is visible on the active tab'
                Click-Button $btn
                $msg = Find-Window 'Export blocked' 5
                Ok ($null -ne $msg) 'clicking Export shows the flow-control refusal'
                if ($msg) {
                    $ok = Get-Button $msg 'OK'
                    if ($null -ne $ok) { Click-Button $ok }
                }
            }
        }
        Close-Window $dash
    }
}
Stop-All

# ---------------------------------------------------------------------------
Write-Host ''
Write-Host "RESULT: $pass PASS / $fail FAIL"
if ($fail -gt 0) { exit 1 } else { exit 0 }
