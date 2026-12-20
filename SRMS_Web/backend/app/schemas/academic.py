"""Schemas for courses, rosters, gradebook, stats, and Instructor/TA dashboards."""

from __future__ import annotations

import math

from pydantic import BaseModel, Field, field_validator

from app.schemas.attendance import (
    AttendanceStatsItem,
    AttendanceStatusBreakdown,
    AttendanceTrendPoint,
)


class CourseItem(BaseModel):
    """Assigned course returned by sec.usp_GetAssignedCourses."""

    courseId: int
    courseName: str
    code: str
    title: str
    description: str


class StudentRosterItem(BaseModel):
    """Student row returned by sec.usp_GetStudentsInCourse."""

    studentId: int
    fullName: str
    email: str
    department: str


class GradeRow(BaseModel):
    """Gradebook row returned by sec.usp_GetCourseGrades (no GradeID / IsPublished)."""

    studentId: int
    studentName: str
    value: float | None
    dateEntered: str | None


class GradeEntryInput(BaseModel):
    """Single student grade entry submitted to sec.usp_AddGrade."""

    studentId: int = Field(..., ge=1)
    gradeValue: float

    @field_validator("gradeValue")
    @classmethod
    def _validate_range(cls, value: float) -> float:
        if not math.isfinite(value) or value < 0 or value > 100:
            raise ValueError("GradeValue must be a finite number between 0 and 100.")
        return round(value, 2)


class GradeSavePayload(BaseModel):
    """Payload for PUT /api/courses/{course_id}/grades."""

    entries: list[GradeEntryInput] = Field(..., min_length=1)

    @field_validator("entries")
    @classmethod
    def _no_duplicate_students(
        cls,
        entries: list[GradeEntryInput],
    ) -> list[GradeEntryInput]:
        seen: set[int] = set()
        for entry in entries:
            if entry.studentId in seen:
                raise ValueError(
                    f"Duplicate studentId {entry.studentId} in grades payload."
                )
            seen.add(entry.studentId)
        return entries


class GradeSaveResponse(BaseModel):
    """Confirmation after saving grade entries via sec.usp_AddGrade (unpublished)."""

    savedCount: int
    published: bool = False
    note: str = (
        "Grades saved as unpublished. Updating an existing published grade "
        "withdraws it from student view until published in SQL Server."
    )


class GradeStatsItem(BaseModel):
    """Course-level grade aggregate from sec.usp_GetGradeStats (k >= 3)."""

    courseId: int
    gradeCount: int
    studentCount: int
    avgGrade: float
    minGrade: float
    maxGrade: float


class GradeBucketItem(BaseModel):
    """Score-band distribution count for k-anonymous eligible courses."""

    label: str
    count: int


class ActivityItem(BaseModel):
    """Recent academic event derived strictly from actual SQL timestamps."""

    title: str
    detail: str
    timestamp: str | None


class InstructorOverviewMetrics(BaseModel):
    """Headline metrics derived strictly from SQL Instructor procedures."""

    assignedCoursesCount: int
    studentsCount: int
    classAverage: float | None
    attendanceRate: int
    sessionsCount: int
    recordedToday: bool


class InstructorOverviewResponse(BaseModel):
    """Aggregated Instructor dashboard built strictly from live SQL results."""

    courses: list[CourseItem]
    metrics: InstructorOverviewMetrics
    gradeStats: list[GradeStatsItem]
    attendanceStats: list[AttendanceStatsItem]
    gradeDistribution: list[GradeBucketItem]
    attendanceTrend: list[AttendanceTrendPoint]
    recentActivity: list[ActivityItem]


class TAOverviewMetrics(BaseModel):
    """Headline metrics derived strictly from SQL TA procedures (no grades)."""

    assignedCoursesCount: int
    studentsCount: int
    attendanceRate: int
    presentCount: int
    absentCount: int
    sessionsCount: int


class TAOverviewResponse(BaseModel):
    """Aggregated TA dashboard built strictly from live SQL results (no grades)."""

    courses: list[CourseItem]
    metrics: TAOverviewMetrics
    attendanceStats: list[AttendanceStatsItem]
    attendanceTrend: list[AttendanceTrendPoint]
    statusBreakdown: AttendanceStatusBreakdown
    rosterPreview: list[StudentRosterItem]
    recentActivity: list[ActivityItem]
