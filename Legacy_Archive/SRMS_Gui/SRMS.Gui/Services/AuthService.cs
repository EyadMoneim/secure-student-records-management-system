using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Services;

public sealed class AuthService
{
    private readonly IAuthRepository _repository;

    public AuthService(IAuthRepository repository)
    {
        _repository = repository;
    }

    public User? Login(string username, string password, out string error)
    {
        error = "";

        if (string.IsNullOrWhiteSpace(username))
        {
            error = "Username is required.";
            return null;
        }

        if (string.IsNullOrEmpty(password))
        {
            error = "Password is required.";
            return null;
        }

        var user = _repository.Authenticate(username.Trim(), password);
        if (user is null)
        {
            error = "Invalid username or password.";
        }

        return user;
    }
}