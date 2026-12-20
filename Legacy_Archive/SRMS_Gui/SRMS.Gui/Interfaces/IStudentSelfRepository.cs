
using SRMS.Gui.Models;

namespace SRMS.Gui.Interfaces;

// By design NO method takes a studentId: a student can only ask for his OWN data.
// The database must derive the student from the authenticated user.
public interface IStudentSelfRepository
{
    StudentProfile GetOwnProfile(string username);
    IReadOnlyList<StudentAttendanceItem> GetOwnAttendance(string username);
    IReadOnlyList<StudentGradeItem> GetOwnPublishedGrades(string username);
}
