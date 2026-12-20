
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Testing;

// ============================================================
// TEMPORARY TESTING IMPLEMENTATION - NOT THE REAL DATABASE.
// In-memory only (resets when the app closes).
// The rules below only SIMULATE what the database must enforce.
// Replaced by SqlRoleRequestRepository in Phase 9.
// ASSUMPTIONS to confirm with Mahmoud: max text length 500, Admin cannot be
// requested, requested role must be higher, one Pending request per user.
// ============================================================
public sealed class TestRoleRequestRepository : IRoleRequestRepository
{
    private const int MaxTextLength = 500;

    private static readonly List<RoleRequest> Requests = new();
    private static int _nextId = 1;

    public void SubmitRequest(string username, Role requestedRole, string reason, string? comments)
    {
        var current = TestUserRepository.FindRole(username)
            ?? throw new UnauthorizedAccessException("Unknown user.");

        if (string.IsNullOrWhiteSpace(reason))
            throw new InvalidOperationException("A reason is required.");

        if (reason.Length > MaxTextLength || (comments?.Length ?? 0) > MaxTextLength)
            throw new InvalidOperationException($"Text is too long (max {MaxTextLength} characters).");

        if (requestedRole == Role.Admin)
            throw new InvalidOperationException("The Admin role cannot be requested.");

        if (requestedRole <= current)
            throw new InvalidOperationException("The requested role must be higher than your current role.");

        bool hasPending = Requests.Any(r =>
            r.Status == RequestStatus.Pending &&
            string.Equals(r.Username, username, StringComparison.OrdinalIgnoreCase));

        if (hasPending)
            throw new InvalidOperationException("You already have a pending request.");

        // NOTE: the user's role is NOT changed here, only a Pending request is stored.
        Requests.Add(new RoleRequest
        {
            RequestId = _nextId++,
            Username = username,
            CurrentRole = current,
            RequestedRole = requestedRole,
            Reason = reason.Trim(),
            Comments = string.IsNullOrWhiteSpace(comments) ? null : comments.Trim(),
            SubmittedAt = DateTime.Now,
            Status = RequestStatus.Pending
        });
    }

    public IReadOnlyList<RoleRequest> GetMyRequests(string username)
        => Requests
            .Where(r => string.Equals(r.Username, username, StringComparison.OrdinalIgnoreCase))
            .OrderByDescending(r => r.SubmittedAt)
            .ToList();

    public IReadOnlyList<RoleRequest> GetPendingRequests(string adminUsername)
    {
        RequireAdmin(adminUsername);

        return Requests
            .Where(r => r.Status == RequestStatus.Pending)
            .OrderBy(r => r.SubmittedAt)
            .Select(r => new RoleRequest
            {
                RequestId = r.RequestId,
                Username = r.Username,
                // Live value from the Users data (the real DB joins Users.Role).
                CurrentRole = TestUserRepository.FindRole(r.Username) ?? r.CurrentRole,
                RequestedRole = r.RequestedRole,
                Reason = r.Reason,
                Comments = r.Comments,
                SubmittedAt = r.SubmittedAt,
                Status = r.Status
            })
            .ToList();
    }

    public void ApproveRequest(int requestId, string adminUsername)
    {
        RequireAdmin(adminUsername);
        var request = FindPending(requestId);

        var currentRole = TestUserRepository.FindRole(request.Username)
            ?? throw new InvalidOperationException("User not found.");

        if (request.RequestedRole <= currentRole)
            throw new InvalidOperationException("The user already has this role or a higher one.");

        // Both changes belong together (the real database must use ONE transaction).
        TestUserRepository.SetRole(request.Username, request.RequestedRole);
        request.Status = RequestStatus.Approved;
    }

    public void DenyRequest(int requestId, string adminUsername)
    {
        RequireAdmin(adminUsername);
        var request = FindPending(requestId);

        // Only the status changes. The user's role stays as it is.
        request.Status = RequestStatus.Denied;
    }

    private static RoleRequest FindPending(int requestId)
    {
        var request = Requests.FirstOrDefault(r => r.RequestId == requestId)
            ?? throw new InvalidOperationException("Request not found.");

        if (request.Status != RequestStatus.Pending)
            throw new InvalidOperationException("This request was already processed.");

        return request;
    }

    private static void RequireAdmin(string username)
    {
        if (TestUserRepository.FindRole(username) != Role.Admin)
            throw new UnauthorizedAccessException("Only administrators can manage role requests.");
    }
}
