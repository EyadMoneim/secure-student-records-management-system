import { useCallback, useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { getAssignedCourses, getCourseStudents } from "../../api/courses";
import { DataTable, type DataColumn } from "../../components/common/DataTable";
import { ErrorBanner } from "../../components/common/ErrorBanner";
import { HeroBanner } from "../../components/common/HeroBanner";
import {
  CalendarCheckIcon,
  ClipboardIcon,
} from "../../components/common/Icons";
import { LoadingState } from "../../components/common/LoadingState";
import { StatusBadge } from "../../components/common/StatusBadge";
import { useAuth } from "../../context/AuthContext";
import { ApiError } from "../../types/api";
import type { CourseItem, StudentRosterItem } from "../../types/domain";

const rosterColumns: DataColumn<StudentRosterItem>[] = [
  {
    key: "studentId",
    header: "Student ID",
    render: (row) => <code>{row.studentId}</code>,
  },
  {
    key: "fullName",
    header: "Full Name",
    render: (row) => <strong>{row.fullName}</strong>,
  },
  {
    key: "email",
    header: "Email",
    render: (row) => row.email,
  },
  {
    key: "department",
    header: "Department",
    render: (row) => <StatusBadge label={row.department} variant="neutral" />,
  },
];

export function CoursesPage() {
  const { user } = useAuth();
  const [courses, setCourses] = useState<CourseItem[]>([]);
  const [selectedCourseId, setSelectedCourseId] = useState<number | null>(null);
  const [roster, setRoster] = useState<StudentRosterItem[]>([]);
  const [loadingCourses, setLoadingCourses] = useState(true);
  const [loadingRoster, setLoadingRoster] = useState(false);
  const [coursesError, setCoursesError] = useState<string | null>(null);
  const [rosterError, setRosterError] = useState<string | null>(null);

  const loadCourses = useCallback(async (signal?: AbortSignal) => {
    setLoadingCourses(true);
    setCoursesError(null);
    try {
      const data = await getAssignedCourses(signal);
      if (!signal?.aborted) {
        setCourses(data);
        setSelectedCourseId((prev) =>
          prev && data.some((c) => c.courseId === prev)
            ? prev
            : (data[0]?.courseId ?? null)
        );
      }
    } catch (err: unknown) {
      if (err instanceof DOMException && err.name === "AbortError") {
        return;
      }
      setCoursesError(
        err instanceof ApiError
          ? err.detail
          : "Unable to load your assigned courses right now."
      );
    } finally {
      if (!signal?.aborted) {
        setLoadingCourses(false);
      }
    }
  }, []);

  useEffect(() => {
    const controller = new AbortController();
    void loadCourses(controller.signal);
    return () => controller.abort();
  }, [loadCourses]);

  const loadRoster = useCallback(
    async (courseId: number, signal?: AbortSignal) => {
      setLoadingRoster(true);
      setRosterError(null);
      try {
        const data = await getCourseStudents(courseId, signal);
        if (!signal?.aborted) {
          setRoster(data);
        }
      } catch (err: unknown) {
        if (err instanceof DOMException && err.name === "AbortError") {
          return;
        }
        setRoster([]);
        setRosterError(
          err instanceof ApiError
            ? err.detail
            : "Unable to load the roster for this course."
        );
      } finally {
        if (!signal?.aborted) {
          setLoadingRoster(false);
        }
      }
    },
    []
  );

  useEffect(() => {
    if (selectedCourseId === null) {
      setRoster([]);
      return;
    }
    const controller = new AbortController();
    void loadRoster(selectedCourseId, controller.signal);
    return () => controller.abort();
  }, [selectedCourseId, loadRoster]);

  const selectedCourse =
    courses.find((c) => c.courseId === selectedCourseId) ?? null;
  const canViewGrades = user?.role === "Instructor" || user?.role === "Admin";

  return (
    <div className="shell-content">
      <HeroBanner
        title="Courses & Student Rosters"
        subtitle="Authorized course assignments and need-to-know rosters enforced directly by SQL Server."
        chip={
          user
            ? `${user.role} · ${user.clearanceLabel} (${user.clearance})`
            : "Staff"
        }
      />

      {coursesError && (
        <ErrorBanner
          message={coursesError}
          onRetry={() => void loadCourses()}
        />
      )}

      {loadingCourses ? (
        <LoadingState variant="cards" message="Loading your assigned courses..." />
      ) : !coursesError ? (
        <>
          {courses.length === 0 ? (
            <section className="status-card">
              <div className="empty-state-box">
                <p className="empty-state-text">
                  No courses are currently assigned to your account.
                </p>
              </div>
            </section>
          ) : (
            <>
              <div className="catalog-grid">
                {courses.map((course) => {
                  const isSelected = course.courseId === selectedCourseId;
                  return (
                    <button
                      key={course.courseId}
                      type="button"
                      className={
                        isSelected
                          ? "catalog-card course-select-card course-select-card--active"
                          : "catalog-card course-select-card"
                      }
                      onClick={() => setSelectedCourseId(course.courseId)}
                      aria-pressed={isSelected}
                    >
                      <span className="catalog-code">{course.code}</span>
                      <div className="catalog-title">{course.title}</div>
                      <p className="catalog-info">
                        {course.description || "No course description recorded."}
                      </p>
                    </button>
                  );
                })}
              </div>

              {selectedCourse && (
                <section className="status-card">
                  <div className="section-header-row">
                    <div>
                      <h2 className="section-heading">
                        Student Roster &mdash; {selectedCourse.courseName}
                      </h2>
                      <p className="card-description" style={{ marginBottom: 0 }}>
                        Derived from existing course grade and attendance
                        records via <code>sec.usp_GetStudentsInCourse</code>.
                      </p>
                    </div>
                    <div className="header-actions">
                      <Link
                        to={`/attendance?courseId=${selectedCourse.courseId}`}
                        className="primary-button link-button"
                      >
                        <CalendarCheckIcon width={15} height={15} />
                        <span>Manage Attendance</span>
                      </Link>
                      {canViewGrades && (
                        <Link
                          to={`/grades?courseId=${selectedCourse.courseId}`}
                          className="secondary-button link-button"
                        >
                          <ClipboardIcon width={15} height={15} />
                          <span>Open Gradebook</span>
                        </Link>
                      )}
                    </div>
                  </div>

                  {rosterError && (
                    <ErrorBanner
                      message={rosterError}
                      onRetry={() => void loadRoster(selectedCourse.courseId)}
                    />
                  )}

                  {loadingRoster ? (
                    <LoadingState
                      variant="table"
                      message="Loading course roster..."
                    />
                  ) : !rosterError ? (
                    <DataTable
                      columns={rosterColumns}
                      rows={roster}
                      rowKey={(row) => row.studentId}
                      emptyMessage="No students are currently listed for this course."
                    />
                  ) : null}
                </section>
              )}
            </>
          )}
        </>
      ) : null}
    </div>
  );
}
