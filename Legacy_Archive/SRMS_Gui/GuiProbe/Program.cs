// ============================================================================
// Headless probe for the SRMS WinForms client.
//
// It compiles the REAL Data\Sql repositories of SRMS.Gui and drives them
// against the live SRMS database, so the wiring between the GUI and
// SRMS_Database_Full.sql is verified end to end without clicking through
// the forms.  Output uses the same PASS / FAIL convention as 08_Tests.sql.
// ============================================================================
using SRMS.Gui.Data.Sql;
using SRMS.Gui.Models;

int pass = 0;
int fail = 0;

void Ok(bool condition, string name, string? detail = null)
{
    if (condition)
    {
        Console.WriteLine($"PASS: {name}");
        pass++;
    }
    else
    {
        Console.WriteLine($"FAIL: {name}" + (detail is null ? "" : $" -> {detail}"));
        fail++;
    }
}

// Expects the database to refuse with an authorization error.
void Denied(Action action, string name)
{
    try
    {
        action();
        Console.WriteLine($"FAIL: {name} (no exception)");
        fail++;
    }
    catch (UnauthorizedAccessException ex)
    {
        Console.WriteLine($"PASS: {name} -> {ex.Message}");
        pass++;
    }
    catch (Exception ex)
    {
        Console.WriteLine($"FAIL: {name} -> wrong exception {ex.GetType().Name}: {ex.Message}");
        fail++;
    }
}

// Expects a business-rule refusal (safe message shown to the user).
void Rejected(Action action, string name)
{
    try
    {
        action();
        Console.WriteLine($"FAIL: {name} (no exception)");
        fail++;
    }
    catch (InvalidOperationException ex)
    {
        Console.WriteLine($"PASS: {name} -> {ex.Message}");
        pass++;
    }
    catch (Exception ex)
    {
        Console.WriteLine($"FAIL: {name} -> wrong exception {ex.GetType().Name}: {ex.Message}");
        fail++;
    }
}

var auth = new SqlAuthRepository();
var users = new SqlUserRepository();
var courses = new SqlCourseRepository();
var grades = new SqlGradeRepository();
var attendance = new SqlAttendanceRepository();
var self = new SqlStudentSelfRepository();
var publicCourses = new SqlPublicCourseRepository();
var requests = new SqlRoleRequestRepository();

var today = new DateTime(2026, 12, 4);

User Login(string username, string password)
{
    var user = auth.Authenticate(username, password);
    if (user is null)
        throw new InvalidOperationException($"login failed for {username}");
    return user;
}

// ---------------------------------------------------------------------------
Console.WriteLine("=== 0. authentication gate ===");
Ok(auth.Authenticate("srms_student", "Stud#123") is not null, "correct password accepted");
Ok(auth.Authenticate("srms_student", "wrong-password") is null, "wrong password rejected");
Ok(auth.Authenticate("no-such-user", "whatever") is null, "unknown account rejected");

// ---------------------------------------------------------------------------
Console.WriteLine("=== 1. Admin ===");
var admin = Login("srms_admin", "Admin#123");
Ok(admin.Role == Role.Admin, "role is Admin", admin.Role.ToString());
Ok(admin.Clearance.Level == 4, "clearance is 4", admin.Clearance.Level.ToString());
Ok(admin.Clearance.DisplayName == "Top Secret", "classification name", admin.Clearance.DisplayName);

var allUsers = users.GetAllUsers(admin.Username);
Ok(allUsers.Count == 5, "admin lists the 5 application accounts", allUsers.Count.ToString());
Ok(allUsers.All(u => u.Clearance.Level is >= 1 and <= 4), "every clearance is inside 1..4");

Ok(courses.GetAssignedCourses(admin.Username).Count == 3, "admin sees all 3 courses");
Ok(courses.GetStudentsInCourse(admin.Username, 1).Count == 4, "admin sees the 4 students of CS101");

var adminSheet = grades.GetGrades(admin.Username, 1);
Ok(adminSheet.Count == 4, "admin grade sheet has 4 rows", adminSheet.Count.ToString());
Ok(adminSheet.All(g => g.Value.HasValue), "every CS101 row carries a mark");

Ok(attendance.GetAttendance(admin.Username, 1, today).Count == 4,
   "admin attendance sheet has 4 rows");

Rejected(() => users.UpdateUserRole(admin.Username, admin.Username, Role.TA),
         "nobody may change their own role");
Rejected(() => users.UpdateUserRole(admin.Username, "srms_guest", Role.Admin),
         "the Admin role cannot be granted through the app");

// ---------------------------------------------------------------------------
Console.WriteLine("=== 2. Instructor ===");
var instructor = Login("srms_instructor", "Instr#123");
Ok(instructor.Role == Role.Instructor && instructor.Clearance.Level == 3,
   "role is Instructor with clearance 3");

Ok(courses.GetAssignedCourses(instructor.Username).Count == 3, "instructor sees 3 courses");
Ok(courses.GetStudentsInCourse(instructor.Username, 1).Count == 4, "instructor roster of CS101");
Ok(grades.GetGrades(instructor.Username, 1).Count == 4, "instructor grade sheet of CS101");
Ok(attendance.GetAttendance(instructor.Username, 1, today).Count == 4,
   "instructor attendance sheet of CS101");
Denied(() => courses.GetStudentsInCourse(instructor.Username, 999),
       "instructor blocked from a course he does not teach");

// ---------------------------------------------------------------------------
Console.WriteLine("=== 3. TA ===");
var ta = Login("srms_ta", "TA#123");
Ok(ta.Role == Role.TA && ta.Clearance.Level == 3, "role is TA with clearance 3");

var taCourses = courses.GetAssignedCourses(ta.Username);
Ok(taCourses.Count == 1 && taCourses[0].CourseId == 1,
   "TA sees only its assigned course CS101",
   string.Join(",", taCourses.Select(c => c.CourseId)));

Ok(courses.GetStudentsInCourse(ta.Username, 1).Count == 4, "TA roster of CS101");
Denied(() => courses.GetStudentsInCourse(ta.Username, 2), "TA blocked from the CS102 roster");
Denied(() => grades.GetGrades(ta.Username, 1), "TA has no access to grades at all");
Denied(() => users.GetAllUsers(ta.Username), "TA cannot list users");
Ok(attendance.GetAttendance(ta.Username, 1, today).Count == 4,
   "TA attendance sheet of the assigned course");

// ---------------------------------------------------------------------------
Console.WriteLine("=== 4. Student ===");
var student = Login("srms_student", "Stud#123");
Ok(student.Role == Role.Student && student.Clearance.Level == 2,
   "role is Student with clearance 2");
Ok(student.Clearance.DisplayName == "Confidential", "classification name",
   student.Clearance.DisplayName);

var profile = self.GetOwnProfile(student.Username);
Ok(profile.StudentId == 1001, "own student number", profile.StudentId.ToString());
Ok(!string.IsNullOrWhiteSpace(profile.FullName) && profile.FullName.Length > 2,
   "FullName came back decrypted", profile.FullName);
Ok(!string.IsNullOrWhiteSpace(profile.Email) && profile.Email.Contains('@'),
   "Email came back decrypted", profile.Email);

var ownAttendance = self.GetOwnAttendance(student.Username);
Ok(ownAttendance.Count == 3, "own attendance rows (3 courses)", ownAttendance.Count.ToString());
Ok(ownAttendance.All(a => a.CourseName.Length > 0), "attendance rows carry a course name");

var ownGrades = self.GetOwnPublishedGrades(student.Username);
Ok(ownGrades.Count == 2, "2 published grades (MA101 is hidden by k>=3 / unpublished)",
   ownGrades.Count.ToString());
Ok(ownGrades.All(g => !g.CourseName.Contains("MA101")), "unpublished course is not shown");
Ok(ownGrades.All(g => g.Value is > 0 and <= 100), "published marks are inside 0..100");

Denied(() => users.GetAllUsers(student.Username), "student cannot list users");
Denied(() => users.CreateUser(student.Username, "srms_intruder", "Hack#123", Role.Admin, 4),
       "student cannot create application users");
Denied(() => grades.GetGrades(student.Username, 1), "student cannot open the staff grade sheet");

// ---------------------------------------------------------------------------
Console.WriteLine("=== 5. Guest ===");
var guest = Login("srms_guest", "Guest#123");
Ok(guest.Role == Role.Guest && guest.Clearance.Level == 1,
   "role is Guest with clearance 1");
Ok(guest.Clearance.DisplayName == "Unclassified", "classification name",
   guest.Clearance.DisplayName);

var catalogue = publicCourses.GetPublicCourses(guest.Username);
Ok(catalogue.Count == 3, "guest sees the 3 public courses", catalogue.Count.ToString());
Ok(catalogue.All(c => c.Name.Length > 0), "public catalogue carries course names");

Denied(() => courses.GetAssignedCourses(guest.Username), "guest cannot list assigned courses");
Denied(() => users.GetAllUsers(guest.Username), "guest cannot list users");
Denied(() => self.GetOwnProfile(guest.Username), "guest has no student profile");
Denied(() => attendance.GetAttendance(guest.Username, 1, today),
       "guest cannot open an attendance sheet");

// ---------------------------------------------------------------------------
Console.WriteLine("=== 6. Part B: role request round trip ===");
// Re-open the student session: the Guest block above left the connection
// carrying the Guest credentials, and Db is session-wide by design.
student = Login("srms_student", "Stud#123");

Rejected(() => requests.SubmitRequest(student.Username, Role.Guest,
                                      "I would like to downgrade.", null),
         "a downgrade request is refused");

requests.SubmitRequest(student.Username, Role.TA,
                       "I assist in the database security lab.",
                       "Submitted through the GUI probe.");
Ok(requests.GetMyRequests(student.Username).Count >= 1,
   "the student can read back his own request");

admin = Login("srms_admin", "Admin#123");   // the pending list is Admin-only
var pending = requests.GetPendingRequests(admin.Username);
var mine = pending.FirstOrDefault(r => r.Username == student.Username
                                    && r.RequestedRole == Role.TA);
Ok(mine is not null, "the admin sees the pending request with all fields",
   mine is null ? "not found"
                : $"{mine.Username} / {mine.CurrentRole} -> {mine.RequestedRole} / {mine.Status}");

if (mine is not null)
{
    Ok(mine.Reason.Length > 0, "reason was stored", mine.Reason);
    Ok(mine.Comments is not null, "optional comments were stored", mine.Comments);
    Ok(mine.SubmittedAt != default, "submission timestamp was stored",
       mine.SubmittedAt.ToString("yyyy-MM-dd HH:mm"));

    requests.DenyRequest(mine.RequestId, admin.Username);

    var stillPending = requests.GetPendingRequests(admin.Username)
        .Any(r => r.RequestId == mine.RequestId);
    Ok(!stillPending, "the processed request left the pending list");
}

student = Login("srms_student", "Stud#123");   // back to the requester session

if (mine is not null)
{
    var after = requests.GetMyRequests(student.Username)
        .First(r => r.RequestId == mine.RequestId);
    Ok(after.Status == RequestStatus.Denied, "status is Denied", after.Status.ToString());
}

Denied(() => requests.GetPendingRequests(student.Username),
       "a non-admin cannot list pending requests");
Denied(() => requests.ApproveRequest(1, student.Username),
       "a non-admin cannot approve a request");

// ---------------------------------------------------------------------------
Console.WriteLine();
Console.WriteLine($"RESULT: {pass} PASS / {fail} FAIL");
return fail == 0 ? 0 : 1;
