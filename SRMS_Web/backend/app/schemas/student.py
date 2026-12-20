"""Schemas for Student self-service endpoints."""

from __future__ import annotations

from pydantic import BaseModel


class StudentProfile(BaseModel):
    """Read-only decrypted personal profile returned by sec.usp_GetStudentProfile."""

    studentId: int
    studentNumber: str
    fullName: str
    email: str
    phone: str
    dob: str | None
    department: str
    clearanceLevel: int
    clearanceLabel: str


class StudentGradeItem(BaseModel):
    """Published grade item returned by sec.usp_GetStudentGrades."""

    gradeId: int
    courseId: int
    courseName: str
    courseCode: str
    gradeValue: float
    dateEntered: str | None
    isPublished: bool
    publishedAt: str | None


class StudentAttendanceItem(BaseModel):
    """Own attendance record returned by sec.usp_GetOwnAttendance."""

    attendanceId: int
    courseId: int
    courseName: str
    courseCode: str
    status: bool
    dateRecorded: str | None


class AttendanceByCourseItem(BaseModel):
    """Attendance breakdown derived directly from own attendance rows."""

    courseId: int
    courseCode: str
    courseName: str
    presentCount: int
    totalCount: int
    attendanceRate: int


class StudentSessionCounts(BaseModel):
    """Present vs absent session counts derived from own attendance rows."""

    present: int
    absent: int
    total: int


class StudentOverviewMetrics(BaseModel):
    """Headline metrics derived strictly from SQL student self-service results."""

    coursesCount: int
    attendanceRate: int
    presentSessions: int
    totalSessions: int
    publishedGradesCount: int
    publishedAverage: float | None


class StudentOverviewResponse(BaseModel):
    """Aggregated Student dashboard response from existing self-service procedures."""

    profile: StudentProfile
    metrics: StudentOverviewMetrics
    attendanceByCourse: list[AttendanceByCourseItem]
    sessionCounts: StudentSessionCounts
    publishedGrades: list[StudentGradeItem]
    attendance: list[StudentAttendanceItem]
