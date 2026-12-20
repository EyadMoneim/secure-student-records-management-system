
namespace SRMS.Gui.Models;

// Present == null means no attendance was recorded yet for that date.
public sealed record AttendanceEntry(int StudentId, string StudentName, bool? Present);
