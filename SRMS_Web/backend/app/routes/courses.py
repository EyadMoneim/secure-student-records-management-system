"""Instructor, TA, and Admin academic endpoints:
- Courses & rosters (sec.usp_GetAssignedCourses, sec.usp_GetStudentsInCourse)
- Gradebook & grade stats (sec.usp_GetCourseGrades, sec.usp_AddGrade, sec.usp_GetGradeStats)
- Attendance rosters, saves & stats (sec.usp_GetAttendanceRoster, sec.usp_SaveAttendanceRoster, sec.usp_GetAttendanceSummary)
- Instructor & TA dashboards (batched over single per-request connections)
"""

from __future__ import annotations

import datetime
import json
from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Path, Query

from app.auth.dependencies import get_current_session, require_authenticated_mutation
from app.auth.session_store import SessionRecord
from app.db.executor import (
    call_procedure_batch,
    call_procedure_execute,
    call_procedure_query,
)
from app.schemas.academic import (
    ActivityItem,
    CourseItem,
    GradeBucketItem,
    GradeRow,
    GradeSavePayload,
    GradeSaveResponse,
    GradeStatsItem,
    InstructorOverviewMetrics,
    InstructorOverviewResponse,
    StudentRosterItem,
    TAOverviewMetrics,
    TAOverviewResponse,
)
from app.schemas.attendance import (
    AttendanceRow,
    AttendanceSavePayload,
    AttendanceSaveResponse,
    AttendanceStatsItem,
    AttendanceStatusBreakdown,
    AttendanceTrendPoint,
)
from app.utils.formatting import (
    build_grade_buckets,
    percent,
    split_course_name,
    to_iso_string,
)

router = APIRouter(tags=["academic"])


def _map_courses(rows: list[dict[str, Any]]) -> list[CourseItem]:
    items: list[CourseItem] = []
    for row in rows:
        name = str(row.get("CourseName") or "")
        code, title = split_course_name(name)
        items.append(
            CourseItem(
                courseId=int(row["CourseID"]),
                courseName=name,
                code=code,
                title=title,
                description=str(row.get("Description") or ""),
            )
        )
    return items


def _map_roster(rows: list[dict[str, Any]]) -> list[StudentRosterItem]:
    return [
        StudentRosterItem(
            studentId=int(row["StudentID"]),
            fullName=str(row.get("FullName") or ""),
            email=str(row.get("Email") or ""),
            department=str(row.get("Department") or ""),
        )
        for row in rows
    ]


def _map_grade_rows(rows: list[dict[str, Any]]) -> list[GradeRow]:
    return [
        GradeRow(
            studentId=int(row["StudentID"]),
            studentName=str(row.get("StudentName") or ""),
            value=float(row["Value"]) if row.get("Value") is not None else None,
            dateEntered=to_iso_string(row.get("DateEntered")),
        )
        for row in rows
    ]


def _map_grade_stats(rows: list[dict[str, Any]]) -> list[GradeStatsItem]:
    return [
        GradeStatsItem(
            courseId=int(row["CourseID"]),
            gradeCount=int(row["GradeCount"]),
            studentCount=int(row["StudentCount"]),
            avgGrade=round(float(row["AvgGrade"]), 2),
            minGrade=round(float(row["MinGrade"]), 2),
            maxGrade=round(float(row["MaxGrade"]), 2),
        )
        for row in rows
    ]


def _map_attendance_stats(rows: list[dict[str, Any]]) -> list[AttendanceStatsItem]:
    return [
        AttendanceStatsItem(
            courseId=int(row["CourseID"]),
            totalRecords=int(row["TotalRecords"]),
            studentCount=int(row["StudentCount"]),
            presentCount=int(row["PresentCount"]),
            absentCount=int(row["AbsentCount"]),
        )
        for row in rows
    ]


def _map_attendance_roster(rows: list[dict[str, Any]]) -> list[AttendanceRow]:
    return [
        AttendanceRow(
            studentId=int(row["StudentID"]),
            studentName=str(row.get("StudentName") or ""),
            present=bool(row["Present"]) if row.get("Present") is not None else None,
        )
        for row in rows
    ]


def _build_attendance_trend(
    days: list[datetime.date],
    course_ids: list[int],
    batch_results: list[list[dict[str, Any]]],
) -> list[AttendanceTrendPoint]:
    """Aggregate batched sec.usp_GetAttendanceRoster calls into chronological session points."""
    if not course_ids:
        return []
    course_count = len(course_ids)
    sessions: list[tuple[datetime.date, int, int]] = []
    for day_idx, day in enumerate(days):
        slice_rows = batch_results[
            day_idx * course_count : (day_idx + 1) * course_count
        ]
        present = 0
        recorded = 0
        for roster in slice_rows:
            for row in roster:
                if row.get("Present") is not None:
                    recorded += 1
                    if row["Present"]:
                        present += 1
        if recorded > 0:
            sessions.append((day, present, recorded))

    sessions.sort(key=lambda item: item[0])
    return [
        AttendanceTrendPoint(
            date=day.isoformat(),
            label=day.strftime("%d %b"),
            presentCount=present,
            recordedCount=recorded,
            attendanceRate=percent(present, recorded),
        )
        for day, present, recorded in sessions
    ]


# ---------------------------------------------------------------------------
# Courses & Statistics (static paths registered before /courses/{course_id})
# ---------------------------------------------------------------------------
@router.get("/courses", response_model=list[CourseItem])
def list_assigned_courses(
    session: SessionRecord = Depends(get_current_session),
) -> list[CourseItem]:
    """Return courses assigned to the authenticated Instructor/TA (or all for Admin)."""
    rows = call_procedure_query(
        session.username,
        session.password,
        "sec.usp_GetAssignedCourses",
    )
    return _map_courses(rows)


@router.get("/courses/stats/grades", response_model=list[GradeStatsItem])
def get_grade_stats(
    courseId: int | None = Query(default=None, ge=1),
    session: SessionRecord = Depends(get_current_session),
) -> list[GradeStatsItem]:
    """Return k-anonymous (k >= 3) grade statistics via sec.usp_GetGradeStats."""
    if courseId is not None:
        rows = call_procedure_query(
            session.username,
            session.password,
            "sec.usp_GetGradeStats",
            courseId,
        )
    else:
        rows = call_procedure_query(
            session.username,
            session.password,
            "sec.usp_GetGradeStats",
        )
    return _map_grade_stats(rows)


@router.get("/courses/stats/attendance", response_model=list[AttendanceStatsItem])
def get_attendance_stats(
    courseId: int | None = Query(default=None, ge=1),
    session: SessionRecord = Depends(get_current_session),
) -> list[AttendanceStatsItem]:
    """Return k-anonymous (k >= 3) attendance statistics via sec.usp_GetAttendanceSummary."""
    if courseId is not None:
        rows = call_procedure_query(
            session.username,
            session.password,
            "sec.usp_GetAttendanceSummary",
            courseId,
        )
    else:
        rows = call_procedure_query(
            session.username,
            session.password,
            "sec.usp_GetAttendanceSummary",
        )
    return _map_attendance_stats(rows)


# ---------------------------------------------------------------------------
# Course Roster, Gradebook & Attendance
# ---------------------------------------------------------------------------
@router.get("/courses/{course_id}/students", response_model=list[StudentRosterItem])
def get_course_students(
    course_id: int = Path(..., ge=1),
    session: SessionRecord = Depends(get_current_session),
) -> list[StudentRosterItem]:
    """Return student roster for an authorized course via sec.usp_GetStudentsInCourse."""
    rows = call_procedure_query(
        session.username,
        session.password,
        "sec.usp_GetStudentsInCourse",
        course_id,
    )
    return _map_roster(rows)


@router.get("/courses/{course_id}/grades", response_model=list[GradeRow])
def get_course_grades(
    course_id: int = Path(..., ge=1),
    session: SessionRecord = Depends(get_current_session),
) -> list[GradeRow]:
    """Return grade sheet for an authorized course (Instructor/Admin only; TA denied)."""
    rows = call_procedure_query(
        session.username,
        session.password,
        "sec.usp_GetCourseGrades",
        course_id,
    )
    return _map_grade_rows(rows)


@router.put("/courses/{course_id}/grades", response_model=GradeSaveResponse)
def save_course_grades(
    payload: GradeSavePayload,
    course_id: int = Path(..., ge=1),
    session: SessionRecord = Depends(require_authenticated_mutation),
) -> GradeSaveResponse:
    """Save one or more student grades via sec.usp_AddGrade (always unpublished).

    All entries are pre-validated by Pydantic (0..100, unique studentId) before
    calling SQL Server. Multi-student saves execute sec.usp_AddGrade per student
    and are not atomic across students.
    """
    for entry in payload.entries:
        call_procedure_execute(
            session.username,
            session.password,
            "sec.usp_AddGrade",
            entry.studentId,
            course_id,
            entry.gradeValue,
        )
    return GradeSaveResponse(savedCount=len(payload.entries))


@router.get("/courses/{course_id}/attendance", response_model=list[AttendanceRow])
def get_course_attendance(
    course_id: int = Path(..., ge=1),
    date: datetime.date | None = Query(default=None),
    session: SessionRecord = Depends(get_current_session),
) -> list[AttendanceRow]:
    """Return attendance roster for an authorized course and date (rejects future dates)."""
    selected_date = date or datetime.date.today()
    if selected_date > datetime.date.today():
        raise HTTPException(
            status_code=400,
            detail="Future attendance dates are not allowed.",
        )

    rows = call_procedure_query(
        session.username,
        session.password,
        "sec.usp_GetAttendanceRoster",
        course_id,
        selected_date,
    )
    return _map_attendance_roster(rows)


@router.put("/courses/{course_id}/attendance", response_model=AttendanceSaveResponse)
def save_course_attendance(
    payload: AttendanceSavePayload,
    course_id: int = Path(..., ge=1),
    session: SessionRecord = Depends(require_authenticated_mutation),
) -> AttendanceSaveResponse:
    """Atomically save a course attendance roster for a date via sec.usp_SaveAttendanceRoster."""
    json_rows = json.dumps(
        [{"id": row.studentId, "p": row.present} for row in payload.rows],
        separators=(",", ":"),
    )
    call_procedure_execute(
        session.username,
        session.password,
        "sec.usp_SaveAttendanceRoster",
        course_id,
        payload.date,
        json_rows,
    )
    return AttendanceSaveResponse(
        savedCount=len(payload.rows),
        date=payload.date.isoformat(),
    )


# ---------------------------------------------------------------------------
# Role Dashboards (Batched Over Single Per-Request Connections)
# ---------------------------------------------------------------------------
@router.get("/instructor/overview", response_model=InstructorOverviewResponse)
def get_instructor_overview(
    windowDays: int = Query(default=30, ge=1, le=30),
    session: SessionRecord = Depends(get_current_session),
) -> InstructorOverviewResponse:
    """Aggregated Instructor dashboard built strictly from live SQL results.

    Calls sec.usp_GetGradeStats first so SQL Server denies TA, Student, and Guest
    with HTTP 403 immediately. Preserves k >= 3 suppression on aggregate stats.
    """
    gstats_rows, course_rows, astats_rows = call_procedure_batch(
        session.username,
        session.password,
        [
            ("sec.usp_GetGradeStats", ()),
            ("sec.usp_GetAssignedCourses", ()),
            ("sec.usp_GetAttendanceSummary", ()),
        ],
    )

    courses = _map_courses(course_rows)
    grade_stats = _map_grade_stats(gstats_rows)
    attendance_stats = _map_attendance_stats(astats_rows)
    course_ids = [c.courseId for c in courses]
    eligible_grade_course_ids = [g.courseId for g in grade_stats]
    course_code_by_id = {c.courseId: c.code for c in courses}

    today = datetime.date.today()
    days = [today - datetime.timedelta(days=i) for i in range(windowDays)]

    roster_calls: list[tuple[str, tuple[Any, ...]]] = [
        ("sec.usp_GetStudentsInCourse", (cid,)) for cid in course_ids
    ]
    grade_sheet_calls: list[tuple[str, tuple[Any, ...]]] = [
        ("sec.usp_GetCourseGrades", (cid,)) for cid in eligible_grade_course_ids
    ]
    attendance_window_calls: list[tuple[str, tuple[Any, ...]]] = [
        ("sec.usp_GetAttendanceRoster", (cid, day))
        for day in days
        for cid in course_ids
    ]

    batched = (
        call_procedure_batch(
            session.username,
            session.password,
            roster_calls + grade_sheet_calls + attendance_window_calls,
        )
        if (roster_calls or grade_sheet_calls or attendance_window_calls)
        else []
    )

    n_rosters = len(roster_calls)
    n_sheets = len(grade_sheet_calls)
    roster_results = batched[:n_rosters]
    sheet_results = batched[n_rosters : n_rosters + n_sheets]
    attendance_results = batched[n_rosters + n_sheets :]

    unique_students = {
        int(row["StudentID"]) for rows in roster_results for row in rows
    }

    # Aggregate class average & distribution strictly over k >= 3 eligible courses
    total_graded = sum(g.gradeCount for g in grade_stats)
    class_average = (
        round(
            sum(g.avgGrade * g.gradeCount for g in grade_stats) / total_graded,
            1,
        )
        if total_graded > 0
        else None
    )

    present_total = sum(a.presentCount for a in attendance_stats)
    recorded_total = sum(a.totalRecords for a in attendance_stats)

    eligible_values: list[float] = []
    grade_events: list[tuple[datetime.datetime, ActivityItem]] = []
    for cid, rows in zip(eligible_grade_course_ids, sheet_results):
        for row in rows:
            if row.get("Value") is not None:
                eligible_values.append(float(row["Value"]))
            entered = row.get("DateEntered")
            if isinstance(entered, datetime.datetime):
                grade_events.append(
                    (
                        entered,
                        ActivityItem(
                            title="Grade recorded",
                            detail=f"{row.get('StudentName', 'Student')} · {course_code_by_id.get(cid, str(cid))}",
                            timestamp=entered.isoformat(),
                        ),
                    )
                )

    grade_distribution = [
        GradeBucketItem(label=label, count=count)
        for label, count in build_grade_buckets(eligible_values)
    ]

    attendance_trend = _build_attendance_trend(days, course_ids, attendance_results)
    recorded_today = any(point.date == today.isoformat() for point in attendance_trend)

    grade_events.sort(key=lambda item: item[0], reverse=True)
    recent_activity = [item for _, item in grade_events[:5]]
    if not recent_activity:
        recent_activity = [
            ActivityItem(
                title="Attendance session",
                detail=f"{point.presentCount}/{point.recordedCount} present ({point.attendanceRate}%)",
                timestamp=point.date,
            )
            for point in reversed(attendance_trend[-5:])
        ]

    return InstructorOverviewResponse(
        courses=courses,
        metrics=InstructorOverviewMetrics(
            assignedCoursesCount=len(courses),
            studentsCount=len(unique_students),
            classAverage=class_average,
            attendanceRate=percent(present_total, recorded_total),
            sessionsCount=len(attendance_trend),
            recordedToday=recorded_today,
        ),
        gradeStats=grade_stats,
        attendanceStats=attendance_stats,
        gradeDistribution=grade_distribution,
        attendanceTrend=attendance_trend,
        recentActivity=recent_activity,
    )


@router.get("/ta/overview", response_model=TAOverviewResponse)
def get_ta_overview(
    windowDays: int = Query(default=30, ge=1, le=30),
    session: SessionRecord = Depends(get_current_session),
) -> TAOverviewResponse:
    """Aggregated TA dashboard built strictly from live SQL results (never touches grades)."""
    course_rows, astats_rows = call_procedure_batch(
        session.username,
        session.password,
        [
            ("sec.usp_GetAssignedCourses", ()),
            ("sec.usp_GetAttendanceSummary", ()),
        ],
    )

    courses = _map_courses(course_rows)
    attendance_stats = _map_attendance_stats(astats_rows)
    course_ids = [c.courseId for c in courses]

    today = datetime.date.today()
    days = [today - datetime.timedelta(days=i) for i in range(windowDays)]

    roster_calls: list[tuple[str, tuple[Any, ...]]] = [
        ("sec.usp_GetStudentsInCourse", (cid,)) for cid in course_ids
    ]
    attendance_window_calls: list[tuple[str, tuple[Any, ...]]] = [
        ("sec.usp_GetAttendanceRoster", (cid, day))
        for day in days
        for cid in course_ids
    ]

    batched = (
        call_procedure_batch(
            session.username,
            session.password,
            roster_calls + attendance_window_calls,
        )
        if (roster_calls or attendance_window_calls)
        else []
    )

    n_rosters = len(roster_calls)
    roster_results = batched[:n_rosters]
    attendance_results = batched[n_rosters:]

    roster_by_id: dict[int, StudentRosterItem] = {}
    for rows in roster_results:
        for item in _map_roster(rows):
            roster_by_id.setdefault(item.studentId, item)

    roster_preview = sorted(roster_by_id.values(), key=lambda s: s.fullName)[:8]

    present_total = sum(a.presentCount for a in attendance_stats)
    absent_total = sum(a.absentCount for a in attendance_stats)
    recorded_total = present_total + absent_total

    attendance_trend = _build_attendance_trend(days, course_ids, attendance_results)
    recent_activity = [
        ActivityItem(
            title="Attendance recorded",
            detail=f"{point.presentCount}/{point.recordedCount} present ({point.attendanceRate}%)",
            timestamp=point.date,
        )
        for point in reversed(attendance_trend[-5:])
    ]

    return TAOverviewResponse(
        courses=courses,
        metrics=TAOverviewMetrics(
            assignedCoursesCount=len(courses),
            studentsCount=len(roster_by_id),
            attendanceRate=percent(present_total, recorded_total),
            presentCount=present_total,
            absentCount=absent_total,
            sessionsCount=len(attendance_trend),
        ),
        attendanceStats=attendance_stats,
        attendanceTrend=attendance_trend,
        statusBreakdown=AttendanceStatusBreakdown(
            present=present_total,
            absent=absent_total,
            total=recorded_total,
        ),
        rosterPreview=roster_preview,
        recentActivity=recent_activity,
    )
