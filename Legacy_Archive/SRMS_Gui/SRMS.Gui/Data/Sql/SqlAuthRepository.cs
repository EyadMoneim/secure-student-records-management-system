using Microsoft.Data.SqlClient;
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Sql;

// ============================================================================
// REAL SQL SERVER IMPLEMENTATION.
//
// Authentication is deliberately split in two halves:
//
//   1. Opening the connection with the typed credentials.  The GUI's SQL
//      login IS the application account (srms_admin / srms_instructor / ...),
//      so a wrong password is rejected by SQL Server itself before any data
//      is touched.  This is the "secure login" requirement of section 5.1.
//
//   2. sec.usp_Authenticate, which compares SHA2_512(PasswordSalt + password)
//      inside the database.  The password never leaves the procedure call and
//      is never stored, hashed or logged by the client - exactly what
//      IAuthRepository documents.
// ============================================================================
public sealed class SqlAuthRepository : IAuthRepository
{
    public User? Authenticate(string username, string password)
    {
        username = username.Trim();

        // A new attempt always starts from a clean session.
        Db.SignOut();

        var connection = new SqlConnection(Db.ConnectionStringFor(username, password));

        try
        {
            connection.Open();
        }
        catch (SqlException ex) when (Db.IsLoginFailure(ex))
        {
            // No matching SQL login (or a disabled one): invalid credentials.
            connection.Dispose();
            return null;
        }
        catch (SqlException ex)
        {
            connection.Dispose();
            throw Db.Translate(ex);
        }

        try
        {
            using (connection)
            {
                using var command = connection.CreateCommand();
                command.CommandText = "sec.usp_Authenticate";
                command.CommandType = System.Data.CommandType.StoredProcedure;
                command.Parameters.AddWithValue("@Username", username);
                command.Parameters.AddWithValue("@Password", password);

                using var reader = command.ExecuteReader();

                if (!reader.Read())
                    return null;                 // unknown user / wrong password / inactive

                string name = reader.GetString(0);
                string roleText = reader.GetString(1);
                int clearance = reader.GetInt32(2);

                if (!RoleHelper.TryParseRole(roleText, out var role))
                    return null;                 // unexpected role text: refuse, never guess

                // From here on the session belongs to this user: every later
                // call opens its own connection with these credentials, so the
                // database keeps enforcing RBAC / clearance per operation.
                Db.SignIn(username, password);

                return new User(name, role, new Clearance(clearance));
            }
        }
        catch (SqlException ex)
        {
            Db.SignOut();
            throw Db.Translate(ex);
        }
    }
}
