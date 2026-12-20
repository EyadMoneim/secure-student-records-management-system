
using SRMS.Gui.Models;

namespace SRMS.Gui.Interfaces;

public interface IAttendanceRepository
{
    // Instructor or TA, only for a course assigned to this user.
    // The database must enforce role, assignment and clearance.
    IReadOnlyList<AttendanceEntry> GetAttendance(string username, int courseId, DateTime date);

    // Saves all rows for one date in ONE transaction (all or nothing).
    void SaveAttendance(string username, int courseId, DateTime date,
                        IReadOnlyDictionary<int, bool> presentByStudent);
}

