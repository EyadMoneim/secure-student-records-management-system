using System;
namespace SRMS.Gui.Models;

public sealed class RoleRequest
{
    public int RequestId { get; set; }
    public string Username { get; set; } = "";
    public Role CurrentRole { get; set; }
    public Role RequestedRole { get; set; }
    public string Reason { get; set; } = "";
    public string? Comments { get; set; }
    public DateTime SubmittedAt { get; set; }
    public RequestStatus Status { get; set; }
}