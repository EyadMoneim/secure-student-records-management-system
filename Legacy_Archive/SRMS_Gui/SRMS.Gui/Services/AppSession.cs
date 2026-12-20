using SRMS.Gui.Models;

namespace SRMS.Gui.Services;

// Holds the currently logged-in user while the app is running.
public static class AppSession
{
    public static User? CurrentUser { get; private set; }

    public static void SignIn(User user) => CurrentUser = user;

    public static void SignOut() => CurrentUser = null;
}