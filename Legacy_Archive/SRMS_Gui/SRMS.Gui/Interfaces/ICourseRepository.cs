
using SRMS.Gui.Models;

namespace SRMS.Gui.Interfaces;

public interface ICourseRepository
{
    // Instructor or TA. Returns only the courses assigned to this user.
    // The database must verify the caller's role and assignments.
    IReadOnlyList<Course> GetAssignedCourses(string username);

    // Instructor or TA. Returns only students of a course assigned to this user.
    // The database must enforce the assignment and the MLS/clearance rules.
    IReadOnlyList<StudentRecord> GetStudentsInCourse(string username, int courseId);
}