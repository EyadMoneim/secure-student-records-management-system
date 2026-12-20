using SRMS.Gui.Interfaces;
using SRMS.Gui.Models;

namespace SRMS.Gui.Data.Sql;

// ============================================================================
// REAL SQL SERVER IMPLEMENTATION - public catalogue (Guest).
// The procedure reads rpt.vw_CoursePublic, a restricted view that only
// returns Unclassified (ClearanceLevel = 1) courses, so a Guest can never be
// pointed at a confidential course through this path.
// ============================================================================
public sealed class SqlPublicCourseRepository : IPublicCourseRepository
{
    public IReadOnlyList<PublicCourseInfo> GetPublicCourses(string username)
        => Db.Query(
            "sec.usp_GetPublicCourses",
            r => new PublicCourseInfo(r.GetInt32(0), Db.Str(r, 1), Db.Str(r, 2)));
}
