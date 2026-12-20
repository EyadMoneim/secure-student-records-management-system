
using SRMS.Gui.Models;

namespace SRMS.Gui.Interfaces;

public interface IPublicCourseRepository
{
    // Must expose ONLY public columns (course name + public info).
    IReadOnlyList<PublicCourseInfo> GetPublicCourses(string username);
}
