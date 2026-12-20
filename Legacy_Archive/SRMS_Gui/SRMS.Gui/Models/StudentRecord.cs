
namespace SRMS.Gui.Models;

// Only the fields an instructor/TA view needs. Which columns each role may
// actually see must be decided by Mahmoud's database views.
public sealed record StudentRecord(int StudentId, string FullName, string Email, string Department);
