using SRMS.Gui.Models;

namespace SRMS.Gui.Interfaces;

public interface IGradeRepository
{
    // Instructor only (never TA). Returns every student of a course assigned to
    // this user, with the grade if one exists. The database must enforce role,
    // assignment and clearance (No Read Up).
    IReadOnlyList<GradeEntry> GetGrades(string username, int courseId);

    // Instructor only. Inserts or updates one grade. The database must enforce
    // role, assignment, clearance (No Write Down) and encrypt the value at rest.
    void SaveGrade(string username, int courseId, int studentId, decimal value);
}