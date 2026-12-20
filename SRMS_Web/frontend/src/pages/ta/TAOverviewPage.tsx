import { useCallback, useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { getTAOverview } from "../../api/courses";
import { DonutChartCard } from "../../components/charts/DonutChartCard";
import { TrendChartCard } from "../../components/charts/TrendChartCard";
import { DarkKpiStrip } from "../../components/common/DarkKpiStrip";
import { DataTable, type DataColumn } from "../../components/common/DataTable";
import { ErrorBanner } from "../../components/common/ErrorBanner";
import { HeroBanner } from "../../components/common/HeroBanner";
import {
  ArrowRightIcon,
  BookIcon,
  CalendarCheckIcon,
  SparklesIcon,
  UsersIcon,
} from "../../components/common/Icons";
import { LoadingState } from "../../components/common/LoadingState";
import { StatCard } from "../../components/common/StatCard";
import { useAuth } from "../../context/AuthContext";
import { ApiError } from "../../types/api";
import type {
  StudentRosterItem,
  TAOverviewResponse,
} from "../../types/domain";
import { getCourseCategoryClass } from "../../utils/courseTheme";

const previewColumns: DataColumn<StudentRosterItem>[] = [
  {
    key: "id",
    header: "Student ID",
    render: (r) => <code>{r.studentId}</code>,
  },
  {
    key: "name",
    header: "Full Name",
    render: (r) => <strong>{r.fullName}</strong>,
  },
  {
    key: "dept",
    header: "Department",
    render: (r) => r.department,
  },
];

export function TAOverviewPage() {
  const { user } = useAuth();
  const [overview, setOverview] = useState<TAOverviewResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const loadOverview = useCallback(async (signal?: AbortSignal) => {
    setLoading(true);
    setError(null);
    try {
      const data = await getTAOverview(30, signal);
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
          : "Unable to load the TA dashboard right now."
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

  if (loading) {
    return (
      <div className="shell-content">
        <LoadingState
          variant="dashboard"
          message="Loading your TA workspace..."
        />
      </div>
    );
  }

  if (error || !overview) {
    return (
      <div className="shell-content">
        <ErrorBanner
          message={error ?? "Unable to load the TA dashboard."}
          onRetry={() => void loadOverview()}
        />
      </div>
    );
  }

  const {
    courses,
    metrics,
    attendanceTrend,
    statusBreakdown,
    rosterPreview,
    recentActivity,
  } = overview;
  const courseCodes = courses.map((c) => c.code).join(", ") || "None";

  return (
    <div className="shell-content">
      <HeroBanner
        title="Course Operations Workspace"
        subtitle={
          courses.length > 0
            ? `You assist ${courseCodes}. Manage assigned rosters and attendance — grades remain restricted to Instructors and Administrators.`
            : "No course is currently assigned in tbl.TA_COURSE. Grades are not part of the TA role."
        }
        chip={
          user ? `Clearance: ${user.clearanceLabel} (${user.clearance})` : "TA"
        }
      />

      <DarkKpiStrip
        slots={[
          {
            kind: "ring",
            label: "Attendance Rate",
            percent: metrics.attendanceRate,
            headline: `${metrics.attendanceRate}%`,
            sublabel:
              metrics.sessionsCount > 0
                ? `${metrics.sessionsCount} session(s) in 30d`
                : "k >= 3 summary",
          },
          {
            kind: "bars",
            label: "Attendance Records",
            items: [
              {
                label: "Present",
                value: statusBreakdown.present,
                highlight: true,
              },
              {
                label: "Absent",
                value: statusBreakdown.absent,
              },
            ],
            emptyText: "No attendance records yet.",
          },
          {
            kind: "metric",
            label: "Assigned Roster",
            value: String(metrics.studentsCount),
            sublabel: `${metrics.assignedCoursesCount} assigned course${metrics.assignedCoursesCount === 1 ? "" : "s"} (${courseCodes})`,
            icon: <UsersIcon width={24} height={24} />,
            orbTone: "mint",
          },
        ]}
      />

      <div className="stats-grid">
        <StatCard
          label="Assigned Courses"
          value={String(metrics.assignedCoursesCount)}
          note={courseCodes}
          surface="mint"
          icon={<BookIcon width={16} height={16} />}
        />
        <StatCard
          label="Students"
          value={String(metrics.studentsCount)}
          note="in assigned course roster"
          surface="lavender"
          icon={<UsersIcon width={16} height={16} />}
        />
        <StatCard
          label="Present Records"
          value={String(metrics.presentCount)}
          note="across k >= 3 courses"
          surface="white"
          icon={<CalendarCheckIcon width={16} height={16} />}
        />
        <StatCard
          label="Absences"
          value={String(metrics.absentCount)}
          note="recorded across k >= 3 courses"
          surface="cream"
        />
      </div>

      {/* Assigned Courses — Attendance-only operations (No Gradebook exposed!) */}
      {courses.length > 0 && (
        <section className="section-block" aria-label="Assigned lab courses">
          <div className="section-bar">
            <h2 className="section-bar-title">Assigned Course Operations</h2>
            <Link to="/courses" className="section-bar-link">
              <span>Inspect rosters</span>
              <ArrowRightIcon width={14} height={14} />
            </Link>
          </div>
          <div className="course-bento-grid">
            {courses.map((course, idx) => (
              <article
                key={course.courseId}
                className={getCourseCategoryClass(
                  `${course.code} ${course.courseName}`,
                  idx
                )}
              >
                <div>
                  <span className="course-code-pill">{course.code}</span>
                  <h3 className="course-bento-title" style={{ marginTop: 12 }}>
                    {course.title}
                  </h3>
                  <p className="course-bento-meta" style={{ marginTop: 6 }}>
                    {course.description || course.courseName}
                  </p>
                </div>
                <div className="course-bento-footer">
                  <Link
                    to={`/attendance?courseId=${course.courseId}`}
                    className="primary-button button-sm"
                  >
                    Record Attendance
                  </Link>
                </div>
              </article>
            ))}
          </div>
        </section>
      )}

      <div className="two-col-grid">
        <TrendChartCard
          title="Attendance Trend (Last 30 Days)"
          points={attendanceTrend}
        />

        <DonutChartCard
          title="Attendance Status Breakdown"
          slices={[
            {
              label: "Present",
              value: statusBreakdown.present,
              color: "var(--srms-chart-mint)",
            },
            {
              label: "Absent",
              value: statusBreakdown.absent,
              color: "var(--srms-chart-coral)",
            },
          ]}
          centerLabel="records"
          emptyMessage="No attendance records meeting k >= 3 yet."
        />
      </div>

      <div className="two-col-grid">
        <section className="status-card">
          <h2 className="section-heading">
            Assigned Roster Preview ({courseCodes})
          </h2>
          <p className="card-description">
            Need-to-know students for courses assigned to you in{" "}
            <code>tbl.TA_COURSE</code>.
          </p>
          <DataTable
            columns={previewColumns}
            rows={rosterPreview}
            rowKey={(r) => r.studentId}
            emptyMessage="No students found in your assigned courses."
          />
        </section>

        <section className="status-card">
          <h2 className="section-heading">Recent Activity &amp; Actions</h2>
          {recentActivity.length === 0 ? (
            <div className="empty-state-box" style={{ marginBottom: 18 }}>
              <p className="empty-state-text">
                No attendance sessions recorded in the last 30 days.
              </p>
            </div>
          ) : (
            <ul className="activity-list" style={{ marginBottom: 18 }}>
              {recentActivity.map((item, idx) => (
                <li
                  key={`${item.timestamp ?? idx}-${idx}`}
                  className="activity-item"
                >
                  <span className="activity-icon" aria-hidden="true">
                    <CalendarCheckIcon width={15} height={15} />
                  </span>
                  <div className="activity-body">
                    <div className="activity-title">{item.title}</div>
                    <div className="activity-meta">{item.detail}</div>
                  </div>
                  <span className="activity-meta">{item.timestamp ?? "—"}</span>
                </li>
              ))}
            </ul>
          )}

          <div className="quick-actions-stack">
            <Link to="/attendance" className="primary-button link-button">
              <CalendarCheckIcon width={15} height={15} />
              <span>Record Attendance</span>
            </Link>
            <Link to="/courses" className="secondary-button link-button">
              <BookIcon width={15} height={15} />
              <span>View Assigned Courses</span>
            </Link>
            <Link to="/role-upgrade" className="secondary-button link-button">
              <SparklesIcon width={15} height={15} />
              <span>Request Instructor Upgrade</span>
            </Link>
          </div>
        </section>
      </div>
    </div>
  );
}
