namespace SRMS.Gui.Models;

// One student's grade row for a course. Value/DateEntered are null if no grade yet.
public sealed record GradeEntry(int StudentId, string StudentName, decimal? Value, DateTime? DateEntered);