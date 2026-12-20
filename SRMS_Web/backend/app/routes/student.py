"""Student self-service endpoints backed by sec.usp_GetStudentProfile,
sec.usp_GetStudentGrades, and sec.usp_GetOwnAttendance.

No arbitrary @StudentID is ever accepted from the client: SQL Server resolves
the student exclusively from USER_NAME().
"""

from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Query

from app.auth.dependencies import get_current_session
from app.auth.session_store import SessionRecord
from app.db.executor import call_procedure_batch, call_procedure_query
from app.schemas.auth import clearance_label
from app.schemas.student import (
    AttendanceByCourseItem,
    StudentAttendanceItem,
    StudentGradeItem,
    StudentOverviewMetrics,
    StudentOverviewResponse,
    StudentProfile,
    StudentSessionCounts,
)
from app.utils.formatting import percent, split_course_name, to_iso_string

router = APIRouter(prefix="/student", tags=["student"])


def _map_profile(row: dict[str, Any]) -> StudentProfile:
    clr = int(row.get("ClearanceLevel") or 2)
    return StudentProfile(
        studentId=int(row["StudentID"]),
        studentNumber=str(row.get("StudentNumber") or row["StudentID"]),
        fullName=str(row.get("FullName") or ""),
        email=str(row.get("Email") or ""),
        phone=str(row.get("Phone") or ""),
        dob=to_iso_string(row.get("DOB")),
        department=str(row.get("Department") or ""),
        clearanceLevel=clr,
        clearanceLabel=clearance_label(clr),
    )


def _map_grades(rows: list[dict[str, Any]]) -> list[StudentGradeItem]:
    items: list[StudentGradeItem] = []
    for row in rows:
        # Defense-in-depth: SQL Server filters IsPublished = 1 for Student;
        # never emit an unpublished grade through student self-service.
        if not bool(row.get("IsPublished")):
            continue
        course_name = str(row.get("CourseName") or "")
        code, _ = split_course_name(course_name)
        items.append(
            StudentGradeItem(
                gradeId=int(row["GradeID"]),
                courseId=int(row["CourseID"]),
                courseName=course_name,
                courseCode=code,
                gradeValue=float(row["GradeValue"]),
                dateEntered=to_iso_string(row.get("DateEntered")),
                isPublished=True,
                publishedAt=to_iso_string(row.get("PublishedAt")),
            )
        )
    return items


def _map_attendance(rows: list[dict[str, Any]]) -> list[StudentAttendanceItem]:
    items: list[StudentAttendanceItem] = []
    for row in rows:
        course_name = str(row.get("CourseName") or "")
        code, _ = split_course_name(course_name)
        items.append(
            StudentAttendanceItem(
                attendanceId=int(row["AttendanceID"]),
                courseId=int(row["CourseID"]),
                courseName=course_name,
                courseCode=code,
                status=bool(row["Status"]),
                dateRecorded=to_iso_string(row.get("DateRecorded")),
            )
        )
    return items


@router.get("/profile", response_model=StudentProfile)
def get_student_profile(
    session: SessionRecord = Depends(get_current_session),
) -> StudentProfile:
    """Return the authenticated student's own decrypted read-only profile."""
    rows = call_procedure_query(
        session.username,
        session.password,
        "sec.usp_GetStudentProfile",
    )
    if not rows:
        raise HTTPException(
            status_code=404,
            detail="Student profile record not found.",
        )
    return _map_profile(rows[0])


@router.get("/grades", response_model=list[StudentGradeItem])
def get_student_grades(
    courseId: int | None = Query(default=None, ge=1),
    session: SessionRecord = Depends(get_current_session),
) -> list[StudentGradeItem]:
    """Return the authenticated student's own published grades only."""
    if courseId is not None:
        rows = call_procedure_query(
            session.username,
            session.password,
            "sec.usp_GetStudentGrades",
            None,
            courseId,
        )
    else:
        rows = call_procedure_query(
            session.username,
            session.password,
            "sec.usp_GetStudentGrades",
        )
    return _map_grades(rows)


@router.get("/attendance", response_model=list[StudentAttendanceItem])
def get_student_attendance(
    courseId: int | None = Query(default=None, ge=1),
    session: SessionRecord = Depends(get_current_session),
) -> list[StudentAttendanceItem]:
    """Return the authenticated student's own attendance records."""
    if courseId is not None:
        rows = call_procedure_query(
            session.username,
            session.password,
            "sec.usp_GetOwnAttendance",
            courseId,
        )
    else:
        rows = call_procedure_query(
            session.username,
            session.password,
            "sec.usp_GetOwnAttendance",
        )
    return _map_attendance(rows)


@router.get("/overview", response_model=StudentOverviewResponse)
def get_student_overview(
    session: SessionRecord = Depends(get_current_session),
) -> StudentOverviewResponse:
    """Aggregated Student dashboard built strictly from live SQL self-service results.

    Ordered with sec.usp_GetOwnAttendance first so SQL Server enforces the
    Student-only check (229 / 50057 -> HTTP 403) before any other call.
    """
    attendance_rows, profile_rows, grade_rows = call_procedure_batch(
        session.username,
        session.password,
        [
            ("sec.usp_GetOwnAttendance", ()),
            ("sec.usp_GetStudentProfile", ()),
            ("sec.usp_GetStudentGrades", ()),
        ],
    )

    if not profile_rows:
        raise HTTPException(
            status_code=404,
            detail="Student profile record not found.",
        )

    profile = _map_profile(profile_rows[0])
    grades = _map_grades(grade_rows)
    attendance = _map_attendance(attendance_rows)

    courses_seen = {g.courseId for g in grades} | {a.courseId for a in attendance}
    present_total = sum(1 for a in attendance if a.status)
    total_sessions = len(attendance)
    absent_total = total_sessions - present_total

    published_average = (
        round(sum(g.gradeValue for g in grades) / len(grades), 1)
        if grades
        else None
    )

    by_course_map: dict[int, dict[str, Any]] = {}
    for item in attendance:
        bucket = by_course_map.setdefault(
            item.courseId,
            {
                "courseId": item.courseId,
                "courseCode": item.courseCode,
                "courseName": item.courseName,
                "presentCount": 0,
                "totalCount": 0,
            },
        )
        bucket["totalCount"] += 1
        if item.status:
            bucket["presentCount"] += 1

    attendance_by_course = [
        AttendanceByCourseItem(
            courseId=entry["courseId"],
            courseCode=entry["courseCode"],
            courseName=entry["courseName"],
            presentCount=entry["presentCount"],
            totalCount=entry["totalCount"],
            attendanceRate=percent(entry["presentCount"], entry["totalCount"]),
        )
        for entry in sorted(by_course_map.values(), key=lambda x: x["courseCode"])
    ]

    return StudentOverviewResponse(
        profile=profile,
        metrics=StudentOverviewMetrics(
            coursesCount=len(courses_seen),
            attendanceRate=percent(present_total, total_sessions),
            presentSessions=present_total,
            totalSessions=total_sessions,
            publishedGradesCount=len(grades),
            publishedAverage=published_average,
        ),
        attendanceByCourse=attendance_by_course,
        sessionCounts=StudentSessionCounts(
            present=present_total,
            absent=absent_total,
            total=total_sessions,
        ),
        publishedGrades=grades,
        attendance=attendance,
    )
