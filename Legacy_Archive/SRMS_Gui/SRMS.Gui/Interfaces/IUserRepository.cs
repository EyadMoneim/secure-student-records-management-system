
using SRMS.Gui.Models;

namespace SRMS.Gui.Interfaces;

public interface IUserRepository
{
    // Admin only. The database must verify that adminUsername really is an Admin.
    IReadOnlyList<User> GetAllUsers(string adminUsername);

    // Admin only. Changes Users.Role for targetUsername.
    // The database must verify the caller is an Admin.
    void UpdateUserRole(string adminUsername, string targetUsername, Role newRole);

    // Admin only. Creates a new application account (username, password,
    // role, clearance). The database must verify the caller is an Admin;
    // the adminUsername argument is never trusted by the client.
    void CreateUser(string adminUsername, string username, string password,
                    Role role, int clearanceLevel);
}
