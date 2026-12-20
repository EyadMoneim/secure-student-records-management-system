using Microsoft.Data.SqlClient;
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Sql;

// ============================================================================
// REAL SQL SERVER IMPLEMENTATION - Part B role requests.
//
// Submitting only INSERTs a Pending row (sec.usp_SubmitRoleRequest); it never
// touches USERS.Role.  Only an approval through sec.usp_ReviewRoleRequest
// changes the role, raises the clearance and synchronises SQL role
// membership - all inside one transaction in the database.
// ============================================================================
public sealed class SqlRoleRequestRepository : IRoleRequestRepository
{
    public void SubmitRequest(string username, Role requestedRole, string reason, string? comments)
    {
        var args = new List<(string Name, object? Value)>
        {
            ("@RequestedRole", requestedRole.ToString()),
            ("@Reason", reason)
        };

        if (!string.IsNullOrWhiteSpace(comments))
            args.Add(("@Comments", comments));

        Db.Exec("sec.usp_SubmitRoleRequest", args.ToArray());
    }

    public IReadOnlyList<RoleRequest> GetMyRequests(string username)
        => Db.Query(
            "sec.usp_GetMyRoleRequests",
            r => Build(r, username, hasUsernameColumn: false));

    public IReadOnlyList<RoleRequest> GetPendingRequests(string adminUsername)
        => Db.Query(
            "sec.usp_ListPendingRoleRequests",
            r => Build(r, username: Db.Str(r, 1), hasUsernameColumn: true));

    public void ApproveRequest(int requestId, string adminUsername)
        => Db.Exec(
            "sec.usp_ReviewRoleRequest",
            ("@RequestID", requestId),
            ("@Decision", "Approved"));

    public void DenyRequest(int requestId, string adminUsername)
        => Db.Exec(
            "sec.usp_ReviewRoleRequest",
            ("@RequestID", requestId),
            ("@Decision", "Denied"));

    // ------------------------------------------------------------------
    // Both procedures return the same first seven columns:
    //   0 RequestID, 1 CurrentRole, 2 RequestedRole, 3 Reason, 4 Comments,
    //   5 Status, 6 DateSubmitted
    // usp_ListPendingRoleRequests additionally returns Username at index 1,
    // which shifts the remaining columns by one - hence hasUsernameColumn.
    // ------------------------------------------------------------------
    private static RoleRequest Build(SqlDataReader reader, string username, bool hasUsernameColumn)
    {
        int shift = hasUsernameColumn ? 1 : 0;

        string currentRoleText = Db.Str(reader, 1 + shift);
        string requestedRoleText = Db.Str(reader, 2 + shift);
        string statusText = Db.Str(reader, 5 + shift);

        return new RoleRequest
        {
            RequestId = reader.GetInt32(0),
            Username = username,
            CurrentRole = ParseRole(currentRoleText),
            RequestedRole = ParseRole(requestedRoleText),
            Reason = Db.Str(reader, 3 + shift),
            Comments = reader.IsDBNull(4 + shift) ? null : Db.Str(reader, 4 + shift),
            SubmittedAt = reader.GetDateTime(6 + shift),
            Status = ParseStatus(statusText)
        };
    }

    private static Role ParseRole(string text) =>
        RoleHelper.TryParseRole(text, out var role)
            ? role
            : throw new InvalidOperationException("Unknown role returned by the database.");

    private static RequestStatus ParseStatus(string text) =>
        Enum.TryParse(text, ignoreCase: true, out RequestStatus status)
            ? status
            : throw new InvalidOperationException("Unknown request status returned by the database.");
}
