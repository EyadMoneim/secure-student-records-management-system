"""Schemas for the cross-role public course catalog (rpt.vw_CoursePublic)."""

from __future__ import annotations

from pydantic import BaseModel


class PublicCourseItem(BaseModel):
    """Unclassified public course entry returned from rpt.vw_CoursePublic."""

    courseId: int
    courseName: str
    code: str
    title: str
    publicInfo: str
