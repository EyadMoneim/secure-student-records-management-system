"""Cross-role Public Course Catalog endpoint backed by rpt.vw_CoursePublic.

Decision 2 (SRMS_WEB_ARCHITECTURE_PLAN.md):
Queries rpt.vw_CoursePublic directly (read-only, fixed static SQL) because
SQL Server grants SELECT on rpt.vw_CoursePublic to all five roles
(Admin, Instructor, TA, Student, GuestRole), whereas sec.usp_GetPublicCourses
is granted only to Admin and GuestRole.
"""

from __future__ import annotations

from fastapi import APIRouter, Depends

from app.auth.dependencies import get_current_session
from app.auth.session_store import SessionRecord
from app.db.executor import query_sanctioned_view
from app.schemas.public import PublicCourseItem
from app.utils.formatting import split_course_name

router = APIRouter(prefix="/public", tags=["public"])


@router.get("/courses", response_model=list[PublicCourseItem])
def get_public_courses(
    session: SessionRecord = Depends(get_current_session),
) -> list[PublicCourseItem]:
    """Return Unclassified public courses visible to all five authenticated roles."""
    rows = query_sanctioned_view(
        session.username,
        session.password,
        "rpt.vw_CoursePublic",
    )

    items: list[PublicCourseItem] = []
    for row in rows:
        course_name = str(row.get("CourseName") or "")
        code, title = split_course_name(course_name)
        items.append(
            PublicCourseItem(
                courseId=int(row["CourseID"]),
                courseName=course_name,
                code=code,
                title=title,
                publicInfo=str(row.get("PublicInfo") or ""),
            )
        )
    return items
