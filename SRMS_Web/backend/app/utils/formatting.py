"""Formatting helpers for course names, percentages, grade buckets, and dates."""

from __future__ import annotations

import datetime


def split_course_name(course_name: str | None) -> tuple[str, str]:
    """Split 'CS101 - Database Security' into ('CS101', 'Database Security')."""
    raw = (course_name or "").strip()
    if " - " in raw:
        code, title = raw.split(" - ", 1)
        return code.strip(), title.strip()
    return raw, raw


def percent(part: int, whole: int) -> int:
    """Return rounded integer percentage (0 when whole is 0)."""
    if whole <= 0:
        return 0
    return int(round(100.0 * part / whole))


def to_iso_string(value: object) -> str | None:
    """Convert date/datetime values to ISO 8601 strings."""
    if value is None:
        return None
    if isinstance(value, (datetime.datetime, datetime.date)):
        return value.isoformat()
    return str(value)


def build_grade_buckets(values: list[float]) -> list[tuple[str, int]]:
    """Group numeric 0..100 marks into standard score bands."""
    return [
        ("0–59", sum(1 for x in values if x < 60)),
        ("60–69", sum(1 for x in values if 60 <= x < 70)),
        ("70–79", sum(1 for x in values if 70 <= x < 80)),
        ("80–89", sum(1 for x in values if 80 <= x < 90)),
        ("90–100", sum(1 for x in values if 90 <= x <= 100)),
    ]
