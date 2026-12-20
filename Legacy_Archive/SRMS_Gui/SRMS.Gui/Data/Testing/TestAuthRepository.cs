using System.Security.Cryptography;
using System.Text;
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Testing;

// ============================================================
// TEMPORARY TESTING IMPLEMENTATION - NOT THE REAL DATABASE.
// Used only to test the GUI independently. It will be replaced
// by SqlAuthRepository in Phase 9 (integration with Mahmoud).
// Passwords are NOT stored: only salt + PBKDF2 hash.
// Clearance numbers below match tbl.USERS (1 Unclassified ... 4 Top Secret).
// ============================================================
public sealed class TestAuthRepository : IAuthRepository
{
    private const int Iterations = 100_000;

    private sealed record TestUser(
        string Username, Role Role, int Clearance, string SaltBase64, string HashBase64);

    // TEST ONLY: login credentials.  The clearance numbers now match the
    // database (1 Unclassified ... 4 Top Secret) so test mode and real mode
    // display exactly the same classification.
    private static readonly TestUser[] Users =
    {
        new("admin1", Role.Admin, 4,
            "fEzcGsT+jq+Aof/T8wmSOQ==", "PmuSd8BzkMwB1PfJ+BA1jbE2p80/ZMEk/21K9iJGT3s="),
        new("instructor1", Role.Instructor, 3,
            "g9JaJfgEIJG45wHrzuMtAw==", "5xN3X9cFyNjsNiQnyVBPxt7JYh2eVB2hE/XL5pMMOGo="),
        new("ta1", Role.TA, 3,
            "cnYpX1wLYXsDSEX+qA9OVg==", "czoQCM685IJ2Zu3sQ/msKwRcyHOgu7JREJOnUnu6ms8="),
        new("student1", Role.Student, 2,
            "rPWXo9gSGfI2zQGqhgXnkA==", "M+gHRc1cWZ4Yn2LydKiQVLCryqb9zG9hwwgAK/EbGm8="),
        new("student2", Role.Student, 2,
            "LTdy2TR1ZI7zzKErH5bm3Q==", "8CeKv3hdQRrd63j/w2VsHYdSIQzoKie3OM8bFtZD3w4="),
        new("guest1", Role.Guest, 1,
            "dAAlFwTPa774unNUZA3Bnw==", "4mtfX5PvhSAp/cikczmUinGsoupctocElclapYP/qrk=")
    };

    public User? Authenticate(string username, string password)
    {
        var record = Users.FirstOrDefault(u =>
            string.Equals(u.Username, username, StringComparison.OrdinalIgnoreCase));

        if (record is null)
            return null;

        byte[] salt = Convert.FromBase64String(record.SaltBase64);
        byte[] expected = Convert.FromBase64String(record.HashBase64);
        byte[] actual = Rfc2898DeriveBytes.Pbkdf2(
            Encoding.UTF8.GetBytes(password), salt, Iterations,
            HashAlgorithmName.SHA256, expected.Length);

        // Constant-time comparison (avoids timing attacks).
        if (!CryptographicOperations.FixedTimeEquals(actual, expected))
            return null;


        // TEST ONLY: use the current role so an approved request shows up at the next login.
        return new User(
            record.Username,
            TestUserRepository.FindRole(record.Username) ?? record.Role,
            new Clearance(record.Clearance));

    }
}