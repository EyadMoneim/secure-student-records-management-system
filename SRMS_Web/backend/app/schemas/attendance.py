"""Schemas for attendance stats, daily rosters, saves, and 30-day trends."""

from __future__ import annotations

import datetime

from pydantic import BaseModel, Field, field_validator


class AttendanceStatsItem(BaseModel):
    """Course-level attendance aggregate from sec.usp_GetAttendanceSummary (k >= 3)."""

    courseId: int
    totalRecords: int
    studentCount: int
    presentCount: int
    absentCount: int


class AttendanceRow(BaseModel):
    """Single student attendance state for a course date (None = unmarked)."""

    studentId: int
    studentName: str
    present: bool | None


class AttendanceSaveRow(BaseModel):
    """Single student present/absent mark submitted to sec.usp_SaveAttendanceRoster."""

    studentId: int = Field(..., ge=1)
    present: bool


class AttendanceSavePayload(BaseModel):
    """Payload for PUT /api/courses/{course_id}/attendance."""

    date: datetime.date
    rows: list[AttendanceSaveRow] = Field(..., min_length=1)

    @field_validator("date")
    @classmethod
    def _reject_future_date(cls, value: datetime.date) -> datetime.date:
        if value > datetime.date.today():
            raise ValueError("Future attendance dates are not allowed.")
        return value

    @field_validator("rows")
    @classmethod
    def _no_duplicate_students(
        cls,
        rows: list[AttendanceSaveRow],
    ) -> list[AttendanceSaveRow]:
        seen: set[int] = set()
        for row in rows:
            if row.studentId in seen:
                raise ValueError(
                    f"Duplicate studentId {row.studentId} in attendance payload."
                )
            seen.add(row.studentId)
        return rows


class AttendanceSaveResponse(BaseModel):
    """Confirmation after atomic sec.usp_SaveAttendanceRoster execution."""

    savedCount: int
    date: str


class AttendanceTrendPoint(BaseModel):
    """Chronological attendance session point over the recent window."""

    date: str
    label: str
    presentCount: int
    recordedCount: int
    attendanceRate: int


class AttendanceStatusBreakdown(BaseModel):
    """Present vs absent counts derived from sec.usp_GetAttendanceSummary."""

    present: int
    absent: int
    total: int
