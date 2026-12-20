
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Testing;

// ============================================================
// TEMPORARY TESTING IMPLEMENTATION - NOT THE REAL DATABASE.
// Data lives in memory only (resets when the app closes).
// Replaced by SqlUserRepository in Phase 9.
// The Admin checks below only SIMULATE what the database must enforce.
// ============================================================
public sealed class TestUserRepository : IUserRepository
{
    private static readonly List<User> Users = new()
    {
        new("admin1", Role.Admin, new Clearance(4)),
        new("instructor1", Role.Instructor, new Clearance(3)),
        new("ta1", Role.TA, new Clearance(3)),
        new("student1", Role.Student, new Clearance(2)),
        new("student2", Role.Student, new Clearance(2)),
        new("guest1", Role.Guest, new Clearance(1))
    };

    // TEST ONLY helpers, used by the other Test... repositories.
    internal static Role? FindRole(string username)
    {
        var user = Users.FirstOrDefault(u =>
            string.Equals(u.Username, username, StringComparison.OrdinalIgnoreCase));
        return user?.Role;
    }

    internal static void SetRole(string username, Role newRole)
    {
        int index = Users.FindIndex(u =>
            string.Equals(u.Username, username, StringComparison.OrdinalIgnoreCase));

        if (index < 0)
            throw new InvalidOperationException("User not found.");

        var old = Users[index];
        Users[index] = new User(old.Username, newRole, old.Clearance);
    }

    public IReadOnlyList<User> GetAllUsers(string adminUsername)
    {
        RequireAdmin(adminUsername);
        return Users.ToList();
    }

    public void UpdateUserRole(string adminUsername, string targetUsername, Role newRole)
    {
        RequireAdmin(adminUsername);

        if (string.Equals(adminUsername, targetUsername, StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException("Administrators cannot change their own role.");

        SetRole(targetUsername, newRole);
    }

    public void CreateUser(string adminUsername, string username, string password,
                           Role role, int clearanceLevel)
    {
        RequireAdmin(adminUsername);

        if (string.IsNullOrWhiteSpace(username) || string.IsNullOrEmpty(password))
            throw new InvalidOperationException("Username and Password are required.");

        if (Users.Any(u => string.Equals(u.Username, username, StringComparison.OrdinalIgnoreCase)))
            throw new InvalidOperationException("Username already exists.");

        if (clearanceLevel < 1 || clearanceLevel > 4)
            throw new InvalidOperationException("ClearanceLevel must be between 1 and 4.");

        Users.Add(new User(username, role, new Clearance(clearanceLevel)));
    }

    private static void RequireAdmin(string username)
    {
        if (FindRole(username) != Role.Admin)
            throw new UnauthorizedAccessException("Only administrators can manage users.");
    }
}

