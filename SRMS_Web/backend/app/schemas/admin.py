"""Schemas for Admin overview, user management, direct role changes, and role requests."""

from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, Field, field_validator

ApplicationRole = Literal["Admin", "Instructor", "TA", "Student", "Guest"]
DirectTargetRole = Literal["Instructor", "TA", "Student"]

DBA_PROVISIONING_WARNING = (
    "Application account created in tbl.USERS and provisioned with a SQL Server "
    "login, database user, and SQL role membership. This account can sign in immediately."
)

GUEST_PROMOTION_WARNING = (
    "Role updated in tbl.USERS, but SQL Server's sec.usp_UpdateUserRole does not "
    "drop stale GuestRole membership when promoting a Guest account. Verify SQL "
    "database role membership manually as DBA."
)

DBA_REMOVAL_NOTICE = (
    "Application account removed from tbl.USERS along with its SQL Server "
    "database user and login (when present)."
)


class AdminUserItem(BaseModel):
    """Application account row returned by sec.usp_ListUsers (no password material)."""

    username: str
    role: str
    clearanceLevel: int
    clearanceLabel: str
    isActive: bool
    createdAt: str | None


class CreateUserRequest(BaseModel):
    """Payload for POST /api/admin/users -> sec.usp_CreateUser."""

    username: str = Field(..., min_length=1, max_length=50)
    password: str = Field(..., min_length=1, max_length=128)
    role: ApplicationRole
    clearanceLevel: int = Field(..., ge=1, le=4)

    @field_validator("username")
    @classmethod
    def _clean_username(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Username is required.")
        if any(ch in cleaned for ch in ("\x00", "\r", "\n")):
            raise ValueError("Username contains invalid control characters.")
        return cleaned

    @field_validator("password")
    @classmethod
    def _validate_password(cls, value: str) -> str:
        if not value or not value.strip():
            raise ValueError("Password is required.")
        if any(ch in value for ch in ("\x00", "\r", "\n")):
            raise ValueError("Password contains invalid control characters.")
        return value

    @field_validator("role")
    @classmethod
    def _reject_new_admin(cls, value: ApplicationRole) -> ApplicationRole:
        if value == "Admin":
            raise ValueError(
                "Only one Admin account is permitted. Creating a new Admin user is refused."
            )
        return value


class CreateUserResponse(BaseModel):
    """Safe creation confirmation (never includes password or hash)."""

    created: bool = True
    username: str
    role: ApplicationRole
    clearanceLevel: int
    clearanceLabel: str
    dbaProvisioningRequired: bool = False
    notice: str = DBA_PROVISIONING_WARNING


class UpdateUserRoleRequest(BaseModel):
    """Payload for PATCH /api/admin/users/{username}/role -> sec.usp_UpdateUserRole.

    Only Student, TA, and Instructor are accepted. Assigning Admin is reserved
    for the DBA, and assigning Guest is blocked due to the SQL GuestRole bug.
    """

    newRole: DirectTargetRole


class UpdateUserRoleResponse(BaseModel):
    """Result of sec.usp_UpdateUserRole with optional SQL limitation warning."""

    username: str
    newRole: DirectTargetRole
    warning: str | None = None


class DeleteUserResponse(BaseModel):
    """Confirmation after sec.usp_DeleteUser removes an account from tbl.USERS."""

    deleted: bool = True
    username: str
    notice: str = DBA_REMOVAL_NOTICE


class PendingRoleRequestItem(BaseModel):
    """Pending role-request row returned by sec.usp_ListPendingRoleRequests."""

    requestId: int
    username: str
    currentRole: str
    requestedRole: str
    reason: str
    comments: str | None
    status: str
    dateSubmitted: str | None
    reviewedBy: str | None
    reviewedAt: str | None


class ReviewRoleRequestPayload(BaseModel):
    """Payload for POST /api/admin/role-requests/{request_id}/review -> sec.usp_ReviewRoleRequest."""

    decision: Literal["Approved", "Denied"]
    comments: str | None = Field(default=None, max_length=500)

    @field_validator("comments")
    @classmethod
    def _clean_comments(cls, value: str | None) -> str | None:
        if value is None:
            return None
        cleaned = value.strip()
        return cleaned or None


class ReviewRoleRequestResponse(BaseModel):
    """Confirmation after sec.usp_ReviewRoleRequest completes."""

    requestId: int
    decision: Literal["Approved", "Denied"]
    comments: str | None = None


class RoleCountItem(BaseModel):
    """Count of application accounts per role."""

    role: str
    count: int


class CourseEnrollmentItem(BaseModel):
    """Course roster count derived from sec.usp_GetStudentsInCourse."""

    courseId: int
    courseCode: str
    courseName: str
    studentCount: int


class WeeklyRequestPoint(BaseModel):
    """Pending role-request count by weekday over the last 7 days."""

    day: str
    count: int


class AdminActivityItem(BaseModel):
    """Recent activity item derived strictly from database timestamps."""

    title: str
    detail: str
    timestamp: str | None


class AdminOverviewMetrics(BaseModel):
    """Headline Admin dashboard metrics derived strictly from SQL results."""

    totalUsers: int
    rolesRepresented: int
    studentsEnrolled: int
    totalCourses: int
    publicCoursesCount: int
    pendingRequestsCount: int
    oldestPendingDate: str | None


class AdminOverviewResponse(BaseModel):
    """Aggregated Admin dashboard response."""

    metrics: AdminOverviewMetrics
    usersByRole: list[RoleCountItem]
    enrollmentByCourse: list[CourseEnrollmentItem]
    requestsThisWeek: list[WeeklyRequestPoint]
    recentActivity: list[AdminActivityItem]
