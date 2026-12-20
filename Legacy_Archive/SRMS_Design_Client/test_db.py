"""Exercises db.py against the live SRMS database - every role, happy and sad.

Run:  python test_db.py
"""
import sys
import db

PASS = FAIL = 0


def check(name, condition, detail=""):
    global PASS, FAIL
    if condition:
        PASS += 1
        print("PASS: %s" % name)
    else:
        FAIL += 1
        print("FAIL: %s %s" % (name, detail))


def expect_denied(name, fn):
    """The call must be refused by the database, not by the client."""
    try:
        fn()
        check(name, False, "- was allowed!")
    except db.AccessDenied as e:
        check(name, True)
        print("      -> %s" % str(e)[:90])
    except db.DbError as e:
        check(name, True, "(business refusal)")
        print("      -> %s" % str(e)[:90])


# ---------------------------------------------------------------- 1. login
check("bad password rejected", db.authenticate("srms_admin", "wrong") is None)
check("unknown user rejected", db.authenticate("ghost", "x") is None)
account = db.authenticate("srms_admin", "Admin#123")
check("admin login", account is not None and account["role"] == "Admin", str(account))
check("admin clearance 4", account and account["clearance"] == 4)

# ------------------------------------------------------- 2. admin overview
users = db.query("sec.usp_ListUsers")
check("ListUsers = 5 rows", len(users) == 5, "got %d" % len(users))
reqs = db.query("sec.usp_ListPendingRoleRequests")
check("ListPendingRoleRequests runs", isinstance(reqs, list))
courses = db.query("sec.usp_GetAssignedCourses")
check("admin sees 3 courses", len(courses) == 3, "got %d" % len(courses))
public = db.query("sec.usp_GetPublicCourses")
check("public catalogue = 3", len(public) == 3, "got %d" % len(public))
roster = db.query("sec.usp_GetStudentsInCourse", courses[0]["CourseID"])
check("CS101 roster = 4", len(roster) == 4, "got %d" % len(roster))
gstats = db.query("sec.usp_GetGradeStats")
check("grade stats include CS101", any(g["CourseID"] == courses[0]["CourseID"] for g in gstats), str(gstats))
astats = db.query("sec.usp_GetAttendanceSummary")
check("attendance stats include CS101", any(a["CourseID"] == courses[0]["CourseID"] for a in astats), str(astats))
sheet = db.query("sec.usp_GetCourseGrades", courses[0]["CourseID"])
check("CS101 grade sheet = 4", len(sheet) == 4, "got %d" % len(sheet))

# ------------------------------------------------------- 3. error translation
def _instructor_list_users():
    db.authenticate("srms_instructor", "Instr#123")
    db.query("sec.usp_ListUsers")
expect_denied("ListUsers denied for instructor", _instructor_list_users)
db.authenticate("srms_admin", "Admin#123")           # back to admin
try:
    db.execute("sec.usp_CreateUser", "ghost", "x", "Nonsense", 1)
    check("bad role refused", False)
except db.DbError as e:
    check("bad role refused", "Invalid role" in str(e), str(e))

# ------------------------------------------------------------ 4. instructor
db.authenticate("srms_instructor", "Instr#123")
check("instructor login", db.current_role() == "Instructor")
icourses = db.query("sec.usp_GetAssignedCourses")
check("instructor assigned courses", len(icourses) >= 1, str(icourses))
isheet = db.query("sec.usp_GetCourseGrades", icourses[0]["CourseID"])
check("instructor grade sheet", len(isheet) >= 1)
roster2 = db.query("sec.usp_GetAttendanceRoster", icourses[0]["CourseID"], __import__("datetime").date.today())
check("attendance roster runs", isinstance(roster2, list))
expect_denied("instructor cannot list users", lambda: db.query("sec.usp_ListUsers"))

# ------------------------------------------------------------------- 5. TA
db.authenticate("srms_ta", "TA#123")
check("ta login", db.current_role() == "TA")
tcourses = db.query("sec.usp_GetAssignedCourses")
check("ta assigned CS101 only", len(tcourses) == 1, str(tcourses))
expect_denied("ta cannot read grades", lambda: db.query("sec.usp_GetCourseGrades", tcourses[0]["CourseID"]))
expect_denied("ta cannot list users", lambda: db.query("sec.usp_ListUsers"))

# -------------------------------------------------------------- 6. student
db.authenticate("srms_student", "Stud#123")
check("student login", db.current_role() == "Student")
grades = db.query("sec.usp_GetStudentGrades")
check("student sees only published grades", len(grades) == 2, "got %d" % len(grades))
att = db.query("sec.usp_GetOwnAttendance")
check("student own attendance", len(att) >= 1, "got %d" % len(att))
profile = db.query("sec.usp_GetStudentProfile")
check("profile decrypted", profile and profile[0].get("FullName") == "Shahd Student", str(profile))
expect_denied("student cannot list users", lambda: db.query("sec.usp_ListUsers"))
expect_denied("student cannot list pending requests",
              lambda: db.query("sec.usp_ListPendingRoleRequests"))

# ----------------------------------------------------------------- 7. guest
db.authenticate("srms_guest", "Guest#123")
check("guest login", db.current_role() == "Guest")
check("guest public catalogue", len(db.query("sec.usp_GetPublicCourses")) == 3)
expect_denied("guest cannot list users", lambda: db.query("sec.usp_ListUsers"))
expect_denied("guest cannot read grades",
              lambda: db.query("sec.usp_GetCourseGrades", 1))

# ------------------------------------------- 8. role request round trip
# The design's upgrade page belongs to the Student role (Guest has no
# EXECUTE on usp_SubmitRoleRequest by design), so the round trip runs as
# the seeded student: Student -> TA.
db.authenticate("srms_student", "Stud#123")
existing = [r for r in db.query("sec.usp_GetMyRoleRequests") if r["Status"] == "Pending"]
if existing:
    rid = existing[0]["RequestID"]
    check("student already had a pending request (reused)", True)
else:
    try:
        db.execute("sec.usp_SubmitRoleRequest", "TA", "testing the Part B workflow")
        submitted = True
    except db.DbError as e:
        submitted = False
        print("      submit error: %s" % e)
    check("student submits role request", submitted)
    my = db.query("sec.usp_GetMyRoleRequests")
    check("my requests lists it", any(r["Status"] == "Pending" for r in my), str(my))
    rid = next(r["RequestID"] for r in my if r["Status"] == "Pending")

db.authenticate("srms_admin", "Admin#123")
pending = db.query("sec.usp_ListPendingRoleRequests")
check("admin sees the pending request", any(r["RequestID"] == rid for r in pending))
db.execute("sec.usp_ReviewRoleRequest", rid, "Denied", "test only")
pending = db.query("sec.usp_ListPendingRoleRequests")
check("request reviewed (gone from pending)", not any(r["RequestID"] == rid for r in pending))
db.authenticate("srms_student", "Stud#123")
after = db.query("sec.usp_GetMyRoleRequests")
check("decision recorded", any(r["RequestID"] == rid and r["Status"] == "Denied" for r in after))

# ------------------------------------------------------------ 9. session
db.sign_out()
try:
    db.query("sec.usp_ListUsers")
    check("signed-out calls refused", False)
except db.DbError:
    check("signed-out calls refused", True)

print()
print("%d PASS / %d FAIL" % (PASS, FAIL))
sys.exit(1 if FAIL else 0)
