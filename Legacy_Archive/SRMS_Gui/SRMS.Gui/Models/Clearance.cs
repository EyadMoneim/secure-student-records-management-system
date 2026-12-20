namespace SRMS.Gui.Models;

public sealed class Clearance
{
    public int Level { get; }

    public Clearance(int level)
    {
        Level = level;
    }

    // CONFIRMED with the database (02_Tables.sql / tbl.USERS):
    //   1 = Unclassified   (Guest)
    //   2 = Confidential   (Student)
    //   3 = Secret         (TA / Instructor)
    //   4 = Top Secret     (Admin)
    // The numbers come from the database, so this mapping must never drift
    // from it: every value shown here is read back from ClearanceLevel.
    public string DisplayName => Level switch
    {
        1 => "Unclassified",
        2 => "Confidential",
        3 => "Secret",
        4 => "Top Secret",
        _ => $"Unknown ({Level})"
    };

    // Clearance the database assigns to each application role
    // (tbl.USERS / 07_Seed_Data.sql).  The Admin "Add User" dialog shows the
    // level that sec.usp_CreateUser will store for the selected role, so the
    // two sides must agree.
    public static Clearance ForRole(Role role) => new(role switch
    {
        Role.Admin => 4,
        Role.Instructor => 3,
        Role.TA => 3,
        Role.Student => 2,
        Role.Guest => 1,
        _ => 1
    });
}
