using System.Text;
using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Sql;

// ============================================================================
// REAL SQL SERVER IMPLEMENTATION - attendance sheet.
//
// Read : sec.usp_GetAttendanceRoster  (role + course assignment + clearance 3)
// Write: sec.usp_SaveAttendanceRoster, which takes the whole day as one JSON
//        payload and saves it in a single transaction - all rows or none, so
//        the "one transaction, all or nothing" contract of
//        IAttendanceRepository.SaveAttendance is honoured by the database and
//        not merely by the client.
// ============================================================================
public sealed class SqlAttendanceRepository : IAttendanceRepository
{
    public IReadOnlyList<AttendanceEntry> GetAttendance(
        string username, int courseId, DateTime date)
        => Db.Query(
            "sec.usp_GetAttendanceRoster",
            r => new AttendanceEntry(
                r.GetInt32(0),
                Db.Str(r, 1),
                r.IsDBNull(2) ? null : r.GetBoolean(2)),
            ("@CourseID", courseId),
            ("@Date", date.Date));

    public void SaveAttendance(
        string username, int courseId, DateTime date,
        IReadOnlyDictionary<int, bool> presentByStudent)
    {
        if (presentByStudent is null || presentByStudent.Count == 0)
            throw new InvalidOperationException("No attendance rows to save.");

        var payload = new StringBuilder(presentByStudent.Count * 32);
        payload.Append('[');

        bool first = true;
        foreach (var row in presentByStudent.OrderBy(p => p.Key))
        {
            if (!first)
                payload.Append(',');
            first = false;

            payload.Append("{\"id\":").Append(row.Key)
                   .Append(",\"p\":").Append(row.Value ? "true" : "false")
                   .Append('}');
        }

        payload.Append(']');

        Db.Exec(
            "sec.usp_SaveAttendanceRoster",
            ("@CourseID", courseId),
            ("@Date", date.Date),
            ("@Rows", payload.ToString()));
    }
}
