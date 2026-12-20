import { useCallback, useEffect, useMemo, useState } from "react";
import { Link } from "react-router-dom";
import { getStudentOverview } from "../../api/student";
import { BarChartCard } from "../../components/charts/BarChartCard";
import { DonutChartCard } from "../../components/charts/DonutChartCard";
import { DarkKpiStrip } from "../../components/common/DarkKpiStrip";
import { DataTable, type DataColumn } from "../../components/common/DataTable";
import { ErrorBanner } from "../../components/common/ErrorBanner";
import { HeroBanner } from "../../components/common/HeroBanner";
import {
  ArrowRightIcon,
  AwardIcon,
  CalendarCheckIcon,
  CompassIcon,
  SparklesIcon,
  UserIcon,
} from "../../components/common/Icons";
import { LoadingState } from "../../components/common/LoadingState";
import { SecretBanner } from "../../components/common/SecretBanner";
import { StatusBadge } from "../../components/common/StatusBadge";
import { ApiError } from "../../types/api";
import type {
  StudentAttendanceItem,
  StudentGradeItem,
  StudentOverviewResponse,
} from "../../types/domain";
import { getCourseCategoryClass } from "../../utils/courseTheme";

function formatDisplayDate(iso: string | null): string {
  if (!iso) {
    return "—";
  }
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) {
    return iso;
  }
  return date.toLocaleDateString(undefined, {
    year: "numeric",
    month: "short",
    day: "numeric",
  });
}

const gradeColumns: DataColumn<StudentGradeItem>[] = [
  {
    key: "course",
    header: "Course",
    render: (row) => (
      <div>
        <strong>{row.courseName}</strong>
        {row.courseCode && <div className="table-subtext">{row.courseCode}</div>}
      </div>
    ),
  },
  {
    key: "grade",
    header: "Published Grade",
    align: "right",
    render: (row) => (
      <StatusBadge
        label={row.gradeValue.toFixed(1)}
        variant={
          row.gradeValue >= 75
            ? "success"
            : row.gradeValue >= 60
              ? "warning"
              : "danger"
        }
      />
    ),
  },
  {
    key: "dateEntered",
    header: "Date Entered",
    align: "right",
    render: (row) => formatDisplayDate(row.dateEntered),
  },
];

const attendanceColumns: DataColumn<StudentAttendanceItem>[] = [
  {
    key: "course",
    header: "Course",
    render: (row) => <strong>{row.courseName}</strong>,
  },
  {
    key: "date",
    header: "Date Recorded",
    render: (row) => formatDisplayDate(row.dateRecorded),
  },
  {
    key: "status",
    header: "Status",
    align: "right",
    render: (row) => (
      <StatusBadge
        label={row.status ? "Present" : "Absent"}
        variant={row.status ? "success" : "danger"}
      />
    ),
  },
];

export function StudentOverviewPage() {
  const [overview, setOverview] = useState<StudentOverviewResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const loadOverview = useCallback(async (signal?: AbortSignal) => {
    setLoading(true);
    setError(null);
    try {
      const data = await getStudentOverview(signal);
      if (!signal?.aborted) {
        setOverview(data);
      }
    } catch (err: unknown) {
      if (err instanceof DOMException && err.name === "AbortError") {
        return;
      }
      setError(
        err instanceof ApiError
          ? err.detail
          : "Unable to load your student dashboard right now."
      );
    } finally {
      if (!signal?.aborted) {
        setLoading(false);
      }
    }
  }, []);

  useEffect(() => {
    const controller = new AbortController();
    void loadOverview(controller.signal);
    return () => controller.abort();
  }, [loadOverview]);

  const enrolledCourseCards = useMemo(() => {
    if (!overview) return [];
    const map = new Map<
      number,
      {
        courseId: number;
        code: string;
        name: string;
        attendanceRate: number | null;
        presentCount: number;
        totalCount: number;
        publishedGrade: number | null;
      }
    >();

    for (const c of overview.attendanceByCourse) {
      map.set(c.courseId, {
        courseId: c.courseId,
        code: c.courseCode,
        name: c.courseName,
        attendanceRate: c.attendanceRate,
        presentCount: c.presentCount,
        totalCount: c.totalCount,
        publishedGrade: null,
      });
    }

    for (const g of overview.publishedGrades) {
      const existing = map.get(g.courseId);
      if (existing) {
        existing.publishedGrade = g.gradeValue;
      } else {
        map.set(g.courseId, {
          courseId: g.courseId,
          code: g.courseCode || `C${g.courseId}`,
          name: g.courseName,
          attendanceRate: null,
          presentCount: 0,
          totalCount: 0,
          publishedGrade: g.gradeValue,
        });
      }
    }

    return Array.from(map.values());
  }, [overview]);

  if (loading) {
    return (
      <div className="shell-content">
        <LoadingState
          variant="dashboard"
          message="Loading your academic records..."
        />
      </div>
    );
  }

  if (error || !overview) {
    return (
      <div className="shell-content">
        <ErrorBanner
          message={error ?? "Unable to load your student dashboard."}
          onRetry={() => void loadOverview()}
        />
      </div>
    );
  }

  const {
    profile,
    metrics,
    attendanceByCourse,
    sessionCounts,
    publishedGrades,
    attendance,
  } = overview;
  const firstName = (
    profile.fullName.split(" ")[0] || profile.studentNumber
  ).trim();

  return (
    <div className="shell-content">
      <HeroBanner
        title={`Hi, ${firstName}`}
        subtitle={`Student ID ${profile.studentNumber} · ${profile.department} — Your published grades, enrolled courses, and attendance in one place.`}
        chip={`Clearance: ${profile.clearanceLabel} (${profile.clearanceLevel})`}
      />

      <div className="bento-dashboard-grid">
        {/* Left Main Bento Column */}
        <div className="bento-main-col">
          <DarkKpiStrip
            slots={[
              {
                kind: "ring",
                label: "Attendance Progress",
                percent: metrics.attendanceRate,
                headline: `${metrics.attendanceRate}%`,
                sublabel: `${metrics.presentSessions} of ${metrics.totalSessions} sessions`,
              },
              {
                kind: "bars",
                label: "Course Attendance",
                items: attendanceByCourse.map((c) => ({
                  label: c.courseCode,
                  value: c.attendanceRate,
                  highlight: c.attendanceRate >= 80,
                })),
                emptyText: "No attendance bars yet.",
              },
              {
                kind: "metric",
                label: "Published Average",
                value:
                  metrics.publishedAverage !== null
                    ? metrics.publishedAverage.toFixed(1)
                    : "—",
                sublabel: `${metrics.publishedGradesCount} published · ${metrics.coursesCount} course${metrics.coursesCount === 1 ? "" : "s"}`,
                icon: <AwardIcon width={24} height={24} />,
                orbTone: "cream",
              },
            ]}
          />

          {/* Enrolled Courses Pastel Cards */}
          <section className="section-block" aria-label="My courses">
            <div className="section-bar">
              <h2 className="section-bar-title">My Courses</h2>
              <Link to="/public/courses" className="section-bar-link">
                <span>Browse catalog</span>
                <ArrowRightIcon width={14} height={14} />
              </Link>
            </div>

            {enrolledCourseCards.length === 0 ? (
              <div className="empty-state-box">
                <p className="empty-state-text">
                  No enrolled courses with grades or attendance records yet.
                </p>
              </div>
            ) : (
              <div className="course-bento-grid">
                {enrolledCourseCards.map((course, idx) => (
                  <article
                    key={course.courseId}
                    className={getCourseCategoryClass(
                      `${course.code} ${course.name}`,
                      idx
                    )}
                  >
                    <div>
                      <span className="course-code-pill">{course.code}</span>
                      <h3
                        className="course-bento-title"
                        style={{ marginTop: 12 }}
                      >
                        {course.name}
                      </h3>
                    </div>

                    <div className="course-bento-footer">
                      <span className="course-bento-meta">
                        {course.attendanceRate !== null
                          ? `Attendance: ${course.attendanceRate}% (${course.presentCount}/${course.totalCount})`
                          : "No sessions recorded"}
                      </span>
                      {course.publishedGrade !== null && (
                        <StatusBadge
                          label={`Grade ${course.publishedGrade.toFixed(1)}`}
                          variant="dark"
                        />
                      )}
                    </div>
                  </article>
                ))}
              </div>
            )}
          </section>

          {/* Bottom Pastel Feature Shortcuts (Cream + Lavender Reference Pattern) */}
          <section className="bento-action-row" aria-label="Student shortcuts">
            <Link to="/role-upgrade" className="feature-card feature-card--cream">
              <div className="feature-card-head">
                <div>
                  <h3 className="feature-card-title">Role Upgrade</h3>
                  <p className="feature-card-copy">
                    Request a TA or Instructor role upgrade for administrator
                    review.
                  </p>
                </div>
                <span className="feature-card-icon" aria-hidden="true">
                  <SparklesIcon width={18} height={18} />
                </span>
              </div>
              <span className="feature-card-cta">
                <span>Submit request</span>
                <ArrowRightIcon width={14} height={14} />
              </span>
            </Link>

            <Link
              to="/student/profile"
              className="feature-card feature-card--lavender"
            >
              <div className="feature-card-head">
                <div>
                  <h3 className="feature-card-title">My Profile</h3>
                  <p className="feature-card-copy">
                    View your confidential read-only student record.
                  </p>
                </div>
                <span className="feature-card-icon" aria-hidden="true">
                  <UserIcon width={18} height={18} />
                </span>
              </div>
              <span className="feature-card-cta">
                <span>Open profile</span>
                <ArrowRightIcon width={14} height={14} />
              </span>
            </Link>

            <Link
              to="/public/courses"
              className="feature-card feature-card--lavender"
            >
              <div className="feature-card-head">
                <div>
                  <h3 className="feature-card-title">Course Catalog</h3>
                  <p className="feature-card-copy">
                    Explore unclassified courses in the public catalog.
                  </p>
                </div>
                <span className="feature-card-icon" aria-hidden="true">
                  <CompassIcon width={18} height={18} />
                </span>
              </div>
              <span className="feature-card-cta">
                <span>View catalog</span>
                <ArrowRightIcon width={14} height={14} />
              </span>
            </Link>
          </section>

          {/* Published Grades Table with SECRET Deterrent */}
          <section className="status-card">
            <div className="section-header-row">
              <div>
                <h2 className="section-heading">My Published Grades</h2>
                <p className="card-description" style={{ marginBottom: 0 }}>
                  SQL Server releases only grades that have been published by
                  your instructor.
                </p>
              </div>
            </div>

            <SecretBanner message="SECRET — your published grades are classified. Copying and export are disabled in the UI." />

            <DataTable
              columns={gradeColumns}
              rows={publishedGrades}
              rowKey={(row) => row.gradeId}
              emptyMessage="No published grades are available yet."
              secretDeterrent
            />
          </section>
        </div>

        {/* Right Rail Bento Column (White Bordered Panels matching Reference) */}
        <aside className="bento-rail-col" aria-label="Attendance breakdown">
          <DonutChartCard
            title="Attendance Sessions"
            slices={[
              {
                label: "Present",
                value: sessionCounts.present,
                color: "var(--srms-chart-mint)",
              },
              {
                label: "Absent",
                value: sessionCounts.absent,
                color: "var(--srms-chart-coral)",
              },
            ]}
            centerLabel="sessions"
            emptyMessage="No attendance sessions recorded yet."
          />

          <BarChartCard
            title="Attendance by Course (%)"
            items={attendanceByCourse.map((c) => ({
              label: c.courseCode,
              value: c.attendanceRate,
              displayValue: `${c.attendanceRate}% (${c.presentCount}/${c.totalCount})`,
            }))}
            maxValue={100}
            accent="mint"
            emptyMessage="No attendance records found."
          />

          <section className="status-card">
            <div className="section-bar" style={{ marginBottom: 14 }}>
              <h2 className="section-heading" style={{ margin: 0 }}>
                Recent Attendance
              </h2>
              <CalendarCheckIcon width={17} height={17} />
            </div>

            {attendance.length === 0 ? (
              <div className="empty-state-box">
                <p className="empty-state-text">
                  No attendance records have been logged yet.
                </p>
              </div>
            ) : (
              <ul className="activity-list">
                {attendance.slice(0, 6).map((item) => (
                  <li key={item.attendanceId} className="activity-item">
                    <span
                      className={
                        item.status
                          ? "activity-icon"
                          : "activity-icon activity-icon--cream"
                      }
                      aria-hidden="true"
                    >
                      <CalendarCheckIcon width={15} height={15} />
                    </span>
                    <div className="activity-body">
                      <div className="activity-title">{item.courseName}</div>
                      <div className="activity-meta">
                        {formatDisplayDate(item.dateRecorded)}
                      </div>
                    </div>
                    <StatusBadge
                      label={item.status ? "Present" : "Absent"}
                      variant={item.status ? "success" : "danger"}
                    />
                  </li>
                ))}
              </ul>
            )}
          </section>
        </aside>
      </div>

      {/* Full Read-Only Attendance History Table */}
      <section className="status-card">
        <h2 className="section-heading">Full Attendance History</h2>
        <p className="card-description">
          Complete read-only attendance log bound to your student account.
        </p>
        <DataTable
          columns={attendanceColumns}
          rows={attendance}
          rowKey={(row) => row.attendanceId}
          emptyMessage="No attendance records have been logged yet."
        />
      </section>
    </div>
  );
}
