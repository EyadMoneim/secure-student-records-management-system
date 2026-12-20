
namespace SRMS.Gui.Models;

public sealed record StudentProfile(
    int StudentId, string FullName, string Email, string Phone, DateTime Dob, string Department);

public sealed record StudentAttendanceItem(string CourseName, DateTime Date, bool Present);

public sealed record StudentGradeItem(string CourseName, decimal Value, DateTime DateEntered);

