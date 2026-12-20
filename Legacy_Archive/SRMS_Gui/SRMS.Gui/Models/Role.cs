namespace SRMS.Gui.Models;

public enum Role
{
    Guest = 0,
    Student = 1,
    TA = 2,
    Instructor = 3,
    Admin = 4
}

public static class RoleHelper
{
    // The database stores Role as text: Admin/Instructor/TA/Student/Guest.
    public static bool TryParseRole(string? text, out Role role)
    {
        return Enum.TryParse(text?.Trim(), ignoreCase: true, out role)
               && Enum.IsDefined(role);
    }
}