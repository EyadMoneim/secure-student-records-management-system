"""Admin workflows backed by existing SRMS stored procedures and sanctioned views:
- GET  /api/admin/overview                     (batched read-only procedures + rpt.vw_CoursePublic)
- GET  /api/admin/users                        (sec.usp_ListUsers)
- POST /api/admin/users                        (sec.usp_CreateUser — tbl.USERS only, DBA notice)
- PATCH /api/admin/users/{username}/role       (sec.usp_UpdateUserRole — Student/TA/Instructor only)
- DELETE /api/admin/users/{username}           (sec.usp_DeleteUser — removes tbl.USERS row)
- GET  /api/admin/role-requests/pending        (sec.usp_ListPendingRoleRequests)
- POST /api/admin/role-requests/{id}/review    (sec.usp_ReviewRoleRequest — Approved / Denied)
"""

from __future__ import annotations

import datetime
from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Path, Query

from app.auth.dependencies import get_current_session, require_authenticated_mutation
from app.auth.session_store import SessionRecord
from app.db.executor import (
    call_procedure_batch,
    call_procedure_execute,
    call_procedure_query,
    query_sanctioned_view,
)
from app.schemas.admin import (
    DBA_PROVISIONING_WARNING,
    DBA_REMOVAL_NOTICE,
    GUEST_PROMOTION_WARNING,
    AdminActivityItem,
    AdminOverviewMetrics,
    AdminOverviewResponse,
    AdminUserItem,
    CourseEnrollmentItem,
    CreateUserRequest,
    CreateUserResponse,
    DeleteUserResponse,
    PendingRoleRequestItem,
    ReviewRoleRequestPayload,
    ReviewRoleRequestResponse,
    RoleCountItem,
    UpdateUserRoleRequest,
    UpdateUserRoleResponse,
    WeeklyRequestPoint,
)
from app.schemas.auth import clearance_label
from app.utils.formatting import split_course_name, to_iso_string

router = APIRouter(prefix="/admin", tags=["admin"])

_ORDERED_ROLES = ("Admin", "Instructor", "TA", "Student", "Guest")
_DAY_NAMES = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")


def _map_users(rows: list[dict[str, Any]]) -> list[AdminUserItem]:
    items: list[AdminUserItem] = []
    for row in rows:
        clr = int(row["ClearanceLevel"])
        items.append(
            AdminUserItem(
                username=str(row["Username"]),
                role=str(row["Role"]),
                clearanceLevel=clr,
                clearanceLabel=clearance_label(clr),
                isActive=bool(row["IsActive"]),
                createdAt=to_iso_string(row.get("CreatedAt")),
            )
        )
    return items


def _map_pending_requests(rows: list[dict[str, Any]]) -> list[PendingRoleRequestItem]:
    return [
        PendingRoleRequestItem(
            requestId=int(row["RequestID"]),
            username=str(row["Username"]),
            currentRole=str(row.get("CurrentRole") or ""),
            requestedRole=str(row.get("RequestedRole") or ""),
            reason=str(row.get("Reason") or ""),
            comments=(
                str(row["Comments"])
                if row.get("Comments") is not None
                else None
            ),
            status=str(row.get("Status") or "Pending"),
            dateSubmitted=to_iso_string(row.get("DateSubmitted")),
            reviewedBy=(
                str(row["ReviewedBy"])
                if row.get("ReviewedBy") is not None
                else None
            ),
            reviewedAt=to_iso_string(row.get("ReviewedAt")),
        )
        for row in rows
    ]


@router.get("/overview", response_model=AdminOverviewResponse)
def get_admin_overview(
    session: SessionRecord = Depends(get_current_session),
) -> AdminOverviewResponse:
    """Aggregated Admin dashboard built strictly from live SQL Server results.

    Calls sec.usp_ListUsers first so SQL Server denies non-Admin roles (403)
    immediately before fetching additional views or rosters.
    """
    user_rows, req_rows, course_rows = call_procedure_batch(
        session.username,
        session.password,
        [
            ("sec.usp_ListUsers", ()),
            ("sec.usp_ListPendingRoleRequests", ()),
            ("sec.usp_GetAssignedCourses", ()),
        ],
    )

    public_rows = query_sanctioned_view(
        session.username,
        session.password,
        "rpt.vw_CoursePublic",
    )

    course_ids = [int(c["CourseID"]) for c in course_rows]
    roster_results = (
        call_procedure_batch(
            session.username,
            session.password,
            [("sec.usp_GetStudentsInCourse", (cid,)) for cid in course_ids],
        )
        if course_ids
        else []
    )

    users = _map_users(user_rows)
    pending_reqs = _map_pending_requests(req_rows)

    role_counts: dict[str, int] = {}
    for u in users:
        role_counts[u.role] = role_counts.get(u.role, 0) + 1

    users_by_role = [
        RoleCountItem(role=role_name, count=role_counts.get(role_name, 0))
        for role_name in _ORDERED_ROLES
    ]

    enrolled_ids: set[int] = set()
    enrollment_by_course: list[CourseEnrollmentItem] = []
    for course_row, roster in zip(course_rows, roster_results):
        cid = int(course_row["CourseID"])
        cname = str(course_row.get("CourseName") or "")
        code, _ = split_course_name(cname)
        for student in roster:
            enrolled_ids.add(int(student["StudentID"]))
        enrollment_by_course.append(
            CourseEnrollmentItem(
                courseId=cid,
                courseCode=code,
                courseName=cname,
                studentCount=len(roster),
            )
        )

    today = datetime.date.today()
    week_counts = [0] * 7
    for req in req_rows:
        submitted = req.get("DateSubmitted")
        submitted_date = (
            submitted.date()
            if isinstance(submitted, datetime.datetime)
            else submitted
        )
        if isinstance(submitted_date, datetime.date):
            delta = (today - submitted_date).days
            if 0 <= delta < 7:
                week_counts[submitted_date.weekday()] += 1

    requests_this_week = [
        WeeklyRequestPoint(day=_DAY_NAMES[idx], count=week_counts[idx])
        for idx in range(7)
    ]

    events: list[tuple[datetime.datetime, AdminActivityItem]] = []
    for req in req_rows:
        submitted = req.get("DateSubmitted")
        if isinstance(submitted, datetime.datetime):
            events.append(
                (
                    submitted,
                    AdminActivityItem(
                        title="Role request submitted",
                        detail=f"{req.get('Username')} requested {req.get('RequestedRole')}",
                        timestamp=submitted.isoformat(),
                    ),
                )
            )
    for urow in user_rows:
        created = urow.get("CreatedAt")
        if isinstance(created, datetime.datetime):
            events.append(
                (
                    created,
                    AdminActivityItem(
                        title="Account created",
                        detail=f"{urow.get('Username')} ({urow.get('Role')})",
                        timestamp=created.isoformat(),
                    ),
                )
            )
    events.sort(key=lambda item: item[0], reverse=True)
    recent_activity = [item for _, item in events[:5]]

    oldest_pending = pending_reqs[0].dateSubmitted if pending_reqs else None

    return AdminOverviewResponse(
        metrics=AdminOverviewMetrics(
            totalUsers=len(users),
            rolesRepresented=sum(1 for count in role_counts.values() if count > 0),
            studentsEnrolled=len(enrolled_ids),
            totalCourses=len(course_rows),
            publicCoursesCount=len(public_rows),
            pendingRequestsCount=len(pending_reqs),
            oldestPendingDate=oldest_pending,
        ),
        usersByRole=users_by_role,
        enrollmentByCourse=enrollment_by_course,
        requestsThisWeek=requests_this_week,
        recentActivity=recent_activity,
    )


@router.get("/users", response_model=list[AdminUserItem])
def list_users(
    search: str | None = Query(default=None, max_length=50),
    role: str | None = Query(default=None, max_length=20),
    session: SessionRecord = Depends(get_current_session),
) -> list[AdminUserItem]:
    """List application accounts via sec.usp_ListUsers (Admin only; no password material)."""
    rows = call_procedure_query(
        session.username,
        session.password,
        "sec.usp_ListUsers",
    )
    users = _map_users(rows)

    if search and search.strip():
        needle = search.strip().lower()
        users = [u for u in users if needle in u.username.lower()]

    if role and role.strip() and role.strip().lower() != "all":
        target_role = role.strip().lower()
        users = [u for u in users if u.role.lower() == target_role]

    return users


@router.post("/users", response_model=CreateUserResponse, status_code=201)
def create_user(
    payload: CreateUserRequest,
    session: SessionRecord = Depends(require_authenticated_mutation),
) -> CreateUserResponse:
    """Insert an application account into tbl.USERS via sec.usp_CreateUser
    and provision its SQL Server login, database user, and SQL role.

    Refuses creating additional Admin accounts (only one Admin is permitted).
    Never logs or echoes the submitted password.
    """
    if payload.role == "Admin":
        raise HTTPException(
            status_code=400,
            detail="Only one Admin account is permitted. Creating a new Admin user is refused.",
        )

    call_procedure_execute(
        session.username,
        session.password,
        "sec.usp_CreateUser",
        payload.username,
        payload.password,
        payload.role,
        payload.clearanceLevel,
    )
    return CreateUserResponse(
        created=True,
        username=payload.username,
        role=payload.role,
        clearanceLevel=payload.clearanceLevel,
        clearanceLabel=clearance_label(payload.clearanceLevel),
        dbaProvisioningRequired=False,
        notice=DBA_PROVISIONING_WARNING,
    )


@router.patch("/users/{username}/role", response_model=UpdateUserRoleResponse)
def update_user_role(
    payload: UpdateUserRoleRequest,
    username: str = Path(..., min_length=1, max_length=50),
    session: SessionRecord = Depends(require_authenticated_mutation),
) -> UpdateUserRoleResponse:
    """Directly update an account's role via sec.usp_UpdateUserRole.

    Blocks Admin and Guest as target roles (schema-enforced) and blocks
    changing the authenticated Admin's own role before calling SQL Server.
    """
    target_username = username.strip()
    if not target_username:
        raise HTTPException(status_code=400, detail="Target username is required.")

    # Check Admin permission & current role via SQL Server first (read-only),
    # so non-Admins always receive HTTP 403 from SQL Server even when targeting
    # themselves, and so we can detect Guest promotion for the GuestRole warning.
    existing_rows = call_procedure_query(
        session.username,
        session.password,
        "sec.usp_ListUsers",
    )

    if target_username.lower() == session.username.lower():
        raise HTTPException(
            status_code=400,
            detail="You cannot change your own role.",
        )

    existing_target = next(
        (
            row
            for row in existing_rows
            if str(row.get("Username") or "").lower() == target_username.lower()
        ),
        None,
    )
    was_guest = (
        existing_target is not None
        and str(existing_target.get("Role") or "") == "Guest"
    )

    call_procedure_execute(
        session.username,
        session.password,
        "sec.usp_UpdateUserRole",
        target_username,
        payload.newRole,
    )

    return UpdateUserRoleResponse(
        username=target_username,
        newRole=payload.newRole,
        warning=GUEST_PROMOTION_WARNING if was_guest else None,
    )


@router.delete("/users/{username}", response_model=DeleteUserResponse)
def delete_user(
    username: str = Path(..., min_length=1, max_length=50),
    session: SessionRecord = Depends(require_authenticated_mutation),
) -> DeleteUserResponse:
    """Remove an application account from tbl.USERS via sec.usp_DeleteUser.

    Checks Admin permission via SQL Server first, blocks removing the caller's
    own active account, and delegates FK cleanup and deletion to SQL Server.
    """
    target_username = username.strip()
    if not target_username:
        raise HTTPException(status_code=400, detail="Target username is required.")

    call_procedure_query(
        session.username,
        session.password,
        "sec.usp_ListUsers",
    )

    if target_username.lower() == session.username.lower():
        raise HTTPException(
            status_code=400,
            detail="You cannot remove your own account.",
        )

    call_procedure_execute(
        session.username,
        session.password,
        "sec.usp_DeleteUser",
        target_username,
    )

    return DeleteUserResponse(
        deleted=True,
        username=target_username,
        notice=DBA_REMOVAL_NOTICE,
    )


@router.get(
    "/role-requests/pending",
    response_model=list[PendingRoleRequestItem],
)
def list_pending_role_requests(
    session: SessionRecord = Depends(get_current_session),
) -> list[PendingRoleRequestItem]:
    """List pending role-upgrade requests via sec.usp_ListPendingRoleRequests."""
    rows = call_procedure_query(
        session.username,
        session.password,
        "sec.usp_ListPendingRoleRequests",
    )
    return _map_pending_requests(rows)


@router.post(
    "/role-requests/{request_id}/review",
    response_model=ReviewRoleRequestResponse,
)
def review_role_request(
    payload: ReviewRoleRequestPayload,
    request_id: int = Path(..., ge=1),
    session: SessionRecord = Depends(require_authenticated_mutation),
) -> ReviewRoleRequestResponse:
    """Approve or deny a pending role request via sec.usp_ReviewRoleRequest.

    SQL Server uses one unified procedure sec.usp_ReviewRoleRequest(@RequestID,
    @Decision, @Comments) where @Decision is 'Approved' or 'Denied'.
    """
    call_procedure_execute(
        session.username,
        session.password,
        "sec.usp_ReviewRoleRequest",
        request_id,
        payload.decision,
        payload.comments,
    )
    return ReviewRoleRequestResponse(
        requestId=request_id,
        decision=payload.decision,
        comments=payload.comments,
    )
