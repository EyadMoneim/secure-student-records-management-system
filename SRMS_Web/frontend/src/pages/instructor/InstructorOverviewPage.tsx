import { useCallback, useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { getInstructorOverview } from "../../api/courses";
import { BarChartCard } from "../../components/charts/BarChartCard";
import { TrendChartCard } from "../../components/charts/TrendChartCard";
import { DarkKpiStrip } from "../../components/common/DarkKpiStrip";
import { DataTable, type DataColumn } from "../../components/common/DataTable";
import { ErrorBanner } from "../../components/common/ErrorBanner";
import { HeroBanner } from "../../components/common/HeroBanner";
import {
  ArrowRightIcon,
  AwardIcon,
  BookIcon,
  CalendarCheckIcon,
  ClipboardIcon,
  UsersIcon,
} from "../../components/common/Icons";
import { LoadingState } from "../../components/common/LoadingState";
import { StatCard } from "../../components/common/StatCard";
import { useAuth } from "../../context/AuthContext";
import { ApiError } from "../../types/api";
import type {
  AttendanceStatsItem,
  GradeStatsItem,
  InstructorOverviewResponse,
} from "../../types/domain";
import { getCourseCategoryClass } from "../../utils/courseTheme";

function formatShortDate(iso: string | null): string {
  if (!iso) {
    return "—";
  }
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) {
    return iso;
  }
  return d.toLocaleDateString(undefined, {
    month: "short",
    day: "numeric",
    year: "numeric",
  });
}

export function InstructorOverviewPage() {
  const { user } = useAuth();
  const [overview, setOverview] = useState<InstructorOverviewResponse | null>(
    null
  );
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const loadOverview = useCallback(async (signal?: AbortSignal) => {
    setLoading(true);
    setError(null);
    try {
      const data = await getInstructorOverview(30, signal);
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
          : "Unable to load the instructor dashboard right now."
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
          message="Loading your instructor dashboard..."
        />
      </div>
    );
  }

  if (error || !overview) {
    return (
      <div className="shell-content">
        <ErrorBanner
          message={error ?? "Unable to load the instructor dashboard."}
          onRetry={() => void loadOverview()}
        />
      </div>
    );
  }

  const {
    courses,
    metrics,
    gradeStats,
    attendanceStats,
    gradeDistribution,
    attendanceTrend,
    recentActivity,
  } = overview;
  const courseCodeMap = new Map(courses.map((c) => [c.courseId, c.courseName]));
  const courseCodes = courses.map((c) => c.code).join(", ") || "None";

  const heroSub =
    courses.length === 0
      ? "No courses are currently assigned to this account."
      : metrics.recordedToday
        ? "Attendance for today has already been recorded."
        : `${courses[0].code} attendance for today has not been recorded yet.`;

  const gradeStatsColumns: DataColumn<GradeStatsItem>[] = [
    {
      key: "course",
      header: "Course",
      render: (r) => (
        <strong>
          {courseCodeMap.get(r.courseId) ?? `Course #${r.courseId}`}
        </strong>
      ),
    },
    {
      key: "students",
      header: "Students",
      align: "right",
      render: (r) => r.studentCount,
    },
    {
      key: "avg",
      header: "Average",
      align: "right",
      render: (r) => <strong>{r.avgGrade.toFixed(1)}</strong>,
    },
    {
      key: "range",
      header: "Min / Max",
      align: "right",
      render: (r) => `${r.minGrade.toFixed(1)} – ${r.maxGrade.toFixed(1)}`,
    },
  ];

  const attendanceStatsColumns: DataColumn<AttendanceStatsItem>[] = [
    {
      key: "course",
      header: "Course",
      render: (r) => (
        <strong>
          {courseCodeMap.get(r.courseId) ?? `Course #${r.courseId}`}
        </strong>
      ),
    },
    {
      key: "students",
      header: "Students",
      align: "right",
      render: (r) => r.studentCount,
    },
    {
      key: "present",
      header: "Present",
      align: "right",
      render: (r) => r.presentCount,
    },
    {
      key: "absent",
      header: "Absent",
      align: "right",
      render: (r) => r.absentCount,
    },
    {
      key: "total",
      header: "Records",
      align: "right",
      render: (r) => r.totalRecords,
    },
  ];

  return (
    <div className="shell-content">
      <HeroBanner
        title="Teaching Workspace"
        subtitle={heroSub}
        chip={
          user
            ? `Clearance: ${user.clearanceLabel} (${user.clearance})`
            : "Instructor"
        }
      />

      <DarkKpiStrip
        slots={[
          {
            kind: "ring",
            label: "30-Day Attendance",
            percent: metrics.attendanceRate,
            headline: `${metrics.attendanceRate}%`,
            sublabel:
              metrics.sessionsCount > 0
                ? `${metrics.sessionsCount} session(s) recorded`
                : "No sessions in 30d",
          },
          {
            kind: "bars",
            label: "Grade Distribution (k >= 3)",
            items: gradeDistribution.map((b) => ({
              label: b.label,
              value: b.count,
              highlight: b.count > 0,
            })),
            emptyText: "No k-anonymous grades yet.",
          },
          {
            kind: "metric",
            label: "Class Average",
            value:
              metrics.classAverage !== null
                ? metrics.classAverage.toFixed(1)
                : "—",
            sublabel: `${metrics.assignedCoursesCount} courses · ${metrics.studentsCount} students`,
            icon: <AwardIcon width={24} height={24} />,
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
          note="across assigned rosters"
          surface="lavender"
          icon={<UsersIcon width={16} height={16} />}
        />
        <StatCard
          label="Class Average"
          value={
            metrics.classAverage !== null
              ? metrics.classAverage.toFixed(1)
              : "—"
          }
          note="k >= 3 courses only"
          surface="cream"
          icon={<ClipboardIcon width={16} height={16} />}
        />
        <StatCard
          label="Attendance"
          value={`${metrics.attendanceRate}%`}
          note={
            metrics.sessionsCount > 0
              ? `${metrics.sessionsCount} session(s) in 30d`
              : "no sessions in 30d"
          }
          surface="white"
          icon={<CalendarCheckIcon width={16} height={16} />}
        />
      </div>

      {/* Assigned Course Cards with Direct Teaching Shortcuts */}
      {courses.length > 0 && (
        <section className="section-block" aria-label="Assigned courses">
          <div className="section-bar">
            <h2 className="section-bar-title">Assigned Courses</h2>
            <Link to="/courses" className="section-bar-link">
              <span>All rosters</span>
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
                    to={`/grades?courseId=${course.courseId}`}
                    className="primary-button button-sm"
                  >
                    Gradebook
                  </Link>
                  <Link
                    to={`/attendance?courseId=${course.courseId}`}
                    className="secondary-button button-sm"
                  >
                    Attendance
                  </Link>
                </div>
              </article>
            ))}
          </div>
        </section>
      )}

      <div className="two-col-grid">
        <BarChartCard
          title="Grade Distribution (k >= 3 Courses)"
          items={gradeDistribution.map((b) => ({
            label: b.label,
            value: b.count,
            displayValue: `${b.count} mark${b.count === 1 ? "" : "s"}`,
          }))}
          maxValue={Math.max(...gradeDistribution.map((b) => b.count), 1)}
          emptyMessage="No k-anonymous grade data available."
        />

        <TrendChartCard
          title="Attendance Trend (Last 30 Days)"
          points={attendanceTrend}
        />
      </div>

      <div className="two-col-grid">
        <section className="status-card">
          <h2 className="section-heading">Grade Statistics (k &ge; 3)</h2>
          <p className="card-description">
            Returned directly by <code>sec.usp_GetGradeStats</code>. Courses
            with fewer than 3 distinct students are suppressed by SQL Server.
          </p>
          <DataTable
            columns={gradeStatsColumns}
            rows={gradeStats}
            rowKey={(r) => r.courseId}
            emptyMessage="No courses currently meet the k >= 3 threshold."
          />
        </section>

        <section className="status-card">
          <h2 className="section-heading">Attendance Statistics (k &ge; 3)</h2>
          <p className="card-description">
            Returned directly by <code>sec.usp_GetAttendanceSummary</code>.
            Courses with fewer than 3 distinct students are suppressed.
          </p>
          <DataTable
            columns={attendanceStatsColumns}
            rows={attendanceStats}
            rowKey={(r) => r.courseId}
            emptyMessage="No courses currently meet the k >= 3 threshold."
          />
        </section>
      </div>

      <div className="two-col-grid">
        <section className="status-card">
          <h2 className="section-heading">Recent Academic Activity</h2>
          {recentActivity.length === 0 ? (
            <div className="empty-state-box">
              <p className="empty-state-text">
                No recent recorded activity found.
              </p>
            </div>
          ) : (
            <ul className="activity-list" style={{ marginTop: 12 }}>
              {recentActivity.map((item, idx) => (
                <li
                  key={`${item.title}-${item.timestamp ?? idx}-${idx}`}
                  className="activity-item"
                >
                  <span className="activity-icon" aria-hidden="true">
                    <ClipboardIcon width={15} height={15} />
                  </span>
                  <div className="activity-body">
                    <div className="activity-title">{item.title}</div>
                    <div className="activity-meta">{item.detail}</div>
                  </div>
                  <span className="activity-meta">
                    {formatShortDate(item.timestamp)}
                  </span>
                </li>
              ))}
            </ul>
          )}
        </section>

        <section className="status-card status-card--cream">
          <h2 className="section-heading">Teaching Shortcuts</h2>
          <p className="card-description">
            Jump directly into daily attendance capture, unpublished grade
            entry, or assigned course rosters.
          </p>
          <div className="quick-actions-stack">
            <Link to="/attendance" className="primary-button link-button">
              <CalendarCheckIcon width={15} height={15} />
              <span>Manage Attendance</span>
            </Link>
            <Link to="/grades" className="secondary-button link-button">
              <ClipboardIcon width={15} height={15} />
              <span>Open Gradebook</span>
            </Link>
            <Link to="/courses" className="secondary-button link-button">
              <BookIcon width={15} height={15} />
              <span>View Courses &amp; Rosters</span>
            </Link>
          </div>
        </section>
      </div>
    </div>
  );
}
