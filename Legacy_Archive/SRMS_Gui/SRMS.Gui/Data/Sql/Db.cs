using System.Data;
using Microsoft.Data.SqlClient;

namespace SRMS.Gui.Data.Sql;

// ============================================================================
// The single place that knows HOW the application talks to SQL Server.
//
// Two rules from the project PDF are implemented here and nowhere else:
//
//   1. Every operation goes through a stored procedure (sec.usp_*).  The
//      client never reads or writes a table, so every call is checked by the
//      database's own role / clearance / need-to-know logic.
//
//   2. The connection is opened with the LOGGED-IN user's own SQL login.
//      That is what makes SQL RBAC real: if the GUI connected as a superuser
//      (or with Integrated Security) every GRANT / DENY would be bypassed and
//      the whole security model of section 4.1 would be decorative.
//
// Server / database can be overridden without recompiling by setting the
// environment variables SRMS_SERVER and SRMS_DATABASE.
// ============================================================================
internal static class Db
{
    private static string? _userId;
    private static string? _password;

    private static string Server =>
        Environment.GetEnvironmentVariable("SRMS_SERVER") is { Length: > 0 } s
            ? s
            : @".\SQLEXPRESS";

    private static string Database =>
        Environment.GetEnvironmentVariable("SRMS_DATABASE") is { Length: > 0 } s
            ? s
            : "SRMS";

    /// <summary>True once a login has succeeded (the app has no session otherwise).</summary>
    public static bool IsSignedIn => _userId is not null;

    public static void SignIn(string userId, string password)
    {
        _userId = userId;
        _password = password;
    }

    public static void SignOut()
    {
        _userId = null;
        _password = null;
    }

    /// <summary>
    /// Connection string for an explicit pair of credentials.  Used by the login
    /// form: opening the connection IS the first authentication step.
    /// </summary>
    public static string ConnectionStringFor(string userId, string password) =>
        new SqlConnectionStringBuilder
        {
            DataSource = Server,
            InitialCatalog = Database,
            UserID = userId,
            Password = password,
            TrustServerCertificate = true,   // lab instance, self-signed certificate
            ConnectTimeout = 10,
            ApplicationName = "SRMS.Gui"
        }.ConnectionString;

    /// <summary>Opens a connection as the currently signed-in user.</summary>
    public static SqlConnection Open()
    {
        if (_userId is null || _password is null)
            throw new UnauthorizedAccessException("Sign in is required.");

        var connection = new SqlConnection(ConnectionStringFor(_userId, _password));
        connection.Open();
        return connection;
    }

    // ------------------------------------------------------------------
    // Stored-procedure helpers
    // ------------------------------------------------------------------

    public static List<T> Query<T>(
        string procedure,
        Func<SqlDataReader, T> map,
        params (string Name, object? Value)[] args)
    {
        try
        {
            using var connection = Open();
            using var command = Command(connection, procedure, args);
            using var reader = command.ExecuteReader();

            var rows = new List<T>();
            while (reader.Read())
                rows.Add(map(reader));

            return rows;
        }
        catch (SqlException ex)
        {
            throw Translate(ex);
        }
    }

    /// <summary>Runs a procedure that returns no result set (or ignores it).</summary>
    public static void Exec(string procedure, params (string Name, object? Value)[] args)
    {
        try
        {
            using var connection = Open();
            using var command = Command(connection, procedure, args);
            command.ExecuteNonQuery();
        }
        catch (SqlException ex)
        {
            throw Translate(ex);
        }
    }

    private static SqlCommand Command(
        SqlConnection connection,
        string procedure,
        (string Name, object? Value)[] args)
    {
        var command = connection.CreateCommand();
        command.CommandText = procedure;
        command.CommandType = CommandType.StoredProcedure;
        command.CommandTimeout = 30;

        foreach (var (name, value) in args)
            command.Parameters.AddWithValue(name, value ?? DBNull.Value);

        return command;
    }

    // ------------------------------------------------------------------
    // Error translation
    // ------------------------------------------------------------------

    /// <summary>
    /// Turns a SqlException into the exception the forms already handle:
    ///   * "Access denied: ..."  -> UnauthorizedAccessException  (shown as such)
    ///   * any other THROW from a procedure -> InvalidOperationException, whose
    ///     Message is a business rule and is safe to show to the user
    ///   * everything else (network, permissions, missing objects) -> a generic
    ///     message, so server details never reach the UI.
    /// </summary>
    public static Exception Translate(SqlException exception)
    {
        foreach (SqlError error in exception.Errors)
        {
            // 229/230 = "The ... permission was denied": the GRANT/DENY matrix
            // rejected the object, which is an authorization problem, not a
            // connectivity one.
            if (error.Number is 229 or 230)
                return new UnauthorizedAccessException(error.Message);

            if (error.Number < 50000)
                continue;                       // not one of our THROW statements

            string message = error.Message;

            if (message.StartsWith("Access denied", StringComparison.OrdinalIgnoreCase))
                return new UnauthorizedAccessException(message);

            return new InvalidOperationException(message);
        }

        return new InvalidOperationException(
            "The database is unavailable. Please try again.");
    }

    /// <summary>
    /// Null-safe string read: a NULL column becomes "" instead of throwing,
    /// so an optional value can never crash a dashboard.
    /// </summary>
    public static string Str(SqlDataReader reader, int ordinal) =>
        reader.IsDBNull(ordinal) ? "" : reader.GetString(ordinal);

    /// <summary>
    /// True when the server refused the credentials.
    /// </summary>
    /// <remarks>
    /// A rejected SQL login normally arrives as error 18456.  On a local
    /// (Shared Memory) connection the server tears the handshake down while
    /// the error is still in flight, so the client can equally receive error
    /// 233 ("A connection was successfully established ... but then an error
    /// occurred during the login process").  Both mean the same thing to the
    /// person at the login form: these credentials are wrong.  Any other
    /// failure (server down, database missing, timeout) is a real problem and
    /// must still surface as a generic error instead of "invalid password".
    /// </remarks>
    public static bool IsLoginFailure(SqlException exception) =>
        exception.Errors.Cast<SqlError>().Any(e => e.Number is 18456 or 233);
}
