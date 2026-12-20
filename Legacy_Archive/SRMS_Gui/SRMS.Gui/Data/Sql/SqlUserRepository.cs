using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Sql;

// ============================================================================
// REAL SQL SERVER IMPLEMENTATION - Admin user management.
// Both operations are Admin-only and are checked by the database
// (sec.usp_ListUsers / sec.usp_UpdateUserRole); the adminUsername argument is
// intentionally NOT trusted by the client - USER_NAME() of the connection is.
// ============================================================================
public sealed class SqlUserRepository : IUserRepository
{
    public IReadOnlyList<User> GetAllUsers(string adminUsername)
        => Db.Query(
            "sec.usp_ListUsers",
            r => new User(
                r.GetString(0),
                ParseRole(r.GetString(1)),
                new Clearance(r.GetInt32(2))));

    public void UpdateUserRole(string adminUsername, string targetUsername, Role newRole)
        => Db.Exec(
            "sec.usp_UpdateUserRole",
            ("@TargetUsername", targetUsername),
            ("@NewRole", newRole.ToString()));

    // sec.usp_CreateUser hashes the password (salted SHA2_512) and stores an
    // AES copy of the username inside the database; nothing sensitive is
    // handled by the client beyond passing the values to the procedure.
    public void CreateUser(string adminUsername, string username, string password,
                           Role role, int clearanceLevel)
        => Db.Exec(
            "sec.usp_CreateUser",
            ("@Username", username),
            ("@Password", password),
            ("@Role", role.ToString()),
            ("@ClearanceLevel", clearanceLevel));

    private static Role ParseRole(string text) =>
        RoleHelper.TryParseRole(text, out var role)
            ? role
            : throw new InvalidOperationException("Unknown role returned by the database.");
}
