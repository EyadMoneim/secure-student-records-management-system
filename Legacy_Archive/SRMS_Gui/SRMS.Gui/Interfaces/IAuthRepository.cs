using SRMS.Gui.Models;

namespace SRMS.Gui.Interfaces;

public interface IAuthRepository
{
    // Returns the user (with role and clearance) if the credentials are valid,
    // or null if they are not. Password verification must happen against the
    // database's hashing scheme, never in plain text.
    User? Authenticate(string username, string password);
}