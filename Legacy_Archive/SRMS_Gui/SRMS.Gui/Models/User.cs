namespace SRMS.Gui.Models;

// No password property on purpose: the app never keeps passwords.
public sealed class User
{
    public string Username { get; }
    public Role Role { get; }
    public Clearance Clearance { get; }

    public User(string username, Role role, Clearance clearance)
    {
        Username = username;
        Role = role;
        Clearance = clearance;
    }
}