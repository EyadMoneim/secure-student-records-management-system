
using SRMS.Gui.Models;

namespace SRMS.Gui.Interfaces;

public interface IRoleRequestRepository
{
    // Creates a Pending request (user id, timestamp, requested role, reason).
    // Must NEVER change the user's current role.
    void SubmitRequest(string username, Role requestedRole, string reason, string? comments);

    // The caller's own requests, newest first.
    IReadOnlyList<RoleRequest> GetMyRequests(string username);

    // Admin only (enforced by the database).
    IReadOnlyList<RoleRequest> GetPendingRequests(string adminUsername);

    // Admin only: updates Users.Role and marks the request Approved, atomically.
    // Must refuse a request that is no longer Pending.
    void ApproveRequest(int requestId, string adminUsername);

    // Admin only: marks the request Denied; the user's role is unchanged.
    // Must refuse a request that is no longer Pending.
    void DenyRequest(int requestId, string adminUsername);
}
