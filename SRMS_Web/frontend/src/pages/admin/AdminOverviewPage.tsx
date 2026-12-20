import { useCallback, useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { getAdminOverview } from "../../api/admin";
import { BarChartCard } from "../../components/charts/BarChartCard";
import { DonutChartCard } from "../../components/charts/DonutChartCard";
import { DarkKpiStrip } from "../../components/common/DarkKpiStrip";
import { ErrorBanner } from "../../components/common/ErrorBanner";
import { HeroBanner } from "../../components/common/HeroBanner";
import {
  ArrowRightIcon,
  BookIcon,
  CompassIcon,
  ShieldCheckIcon,
  UsersIcon,
} from "../../components/common/Icons";
import { LoadingState } from "../../components/common/LoadingState";
import { StatCard } from "../../components/common/StatCard";
import { useAuth } from "../../context/AuthContext";
import { ApiError } from "../../types/api";
import type { AdminOverviewResponse } from "../../types/domain";

const ROLE_COLORS: Record<string, string> = {
  Admin: "var(--srms-chart-dark)",
  Instructor: "var(--srms-chart-indigo)",
  TA: "var(--srms-chart-mint)",
  Student: "var(--srms-chart-amber)",
  Guest: "var(--srms-chart-coral)",
};

function formatDate(iso: string | null): string {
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

export function AdminOverviewPage() {
  const { user } = useAuth();
  const [overview, setOverview] = useState<AdminOverviewResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const loadOverview = useCallback(async (signal?: AbortSignal) => {
    setLoading(true);
    setError(null);
    try {
      const data = await getAdminOverview(signal);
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
          : "Unable to load the administrator dashboard right now."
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
          message="Loading administrator overview..."
        />
      </div>
    );
  }

  if (error || !overview) {
    return (
      <div className="shell-content">
        <ErrorBanner
          message={error ?? "Unable to load the administrator overview."}
          onRetry={() => void loadOverview()}
        />
      </div>
    );
  }

  const {
    metrics,
    usersByRole,
    enrollmentByCourse,
    requestsThisWeek,
    recentActivity,
  } = overview;

  const heroSub =
    metrics.pendingRequestsCount > 0
      ? `${metrics.pendingRequestsCount} role request${metrics.pendingRequestsCount === 1 ? "" : "s"} waiting for your decision.`
      : "No role requests are waiting for a decision.";

  const maxWeekly = Math.max(...requestsThisWeek.map((r) => r.count), 1);
  const maxEnroll = Math.max(
    ...enrollmentByCourse.map((c) => c.studentCount),
    1
  );
  const publicCourseCoveragePct =
    metrics.totalCourses > 0
      ? Math.round((metrics.publicCoursesCount / metrics.totalCourses) * 100)
      : 0;

  return (
    <div className="shell-content">
      <HeroBanner
        title="Administrative Control Center"
        subtitle={heroSub}
        chip={
          user
            ? `Clearance: ${user.clearanceLabel} (${user.clearance})`
            : "Top Secret"
        }
      />

      <DarkKpiStrip
        slots={[
          {
            kind: "ring",
            label: "Public Catalog Coverage",
            percent: publicCourseCoveragePct,
            headline: `${metrics.publicCoursesCount} / ${metrics.totalCourses}`,
            sublabel: "courses in rpt.vw_CoursePublic",
          },
          {
            kind: "bars",
            label: "Requests This Week",
            items: requestsThisWeek.map((pt) => ({
              label: pt.day,
              value: pt.count,
              highlight: pt.count > 0,
            })),
            emptyText: "No requests in the last 7 days.",
          },
          {
            kind: "metric",
            label: "Pending Role Queue",
            value: String(metrics.pendingRequestsCount),
            sublabel: metrics.oldestPendingDate
              ? `oldest: ${formatDate(metrics.oldestPendingDate)}`
              : "queue is clear",
            icon: <ShieldCheckIcon width={24} height={24} />,
            orbTone: "cream",
          },
        ]}
      />

      <div className="stats-grid">
        <StatCard
          label="Application Users"
          value={String(metrics.totalUsers)}
          note={`${metrics.rolesRepresented} role(s) represented`}
          surface="lavender"
          icon={<UsersIcon width={16} height={16} />}
        />
        <StatCard
          label="Students Enrolled"
          value={String(metrics.studentsEnrolled)}
          note={`across ${metrics.totalCourses} course(s)`}
          surface="mint"
          icon={<BookIcon width={16} height={16} />}
        />
        <StatCard
          label="Public Courses"
          value={String(metrics.publicCoursesCount)}
          note="visible in rpt.vw_CoursePublic"
          surface="white"
          icon={<CompassIcon width={16} height={16} />}
        />
        <StatCard
          label="Pending Requests"
          value={String(metrics.pendingRequestsCount)}
          note={
            metrics.oldestPendingDate
              ? `oldest: ${formatDate(metrics.oldestPendingDate)}`
              : "queue is clear"
          }
          surface="cream"
          icon={<ShieldCheckIcon width={16} height={16} />}
        />
      </div>

      {/* Pastel Quick Action Bento Row */}
      <section className="bento-action-row" aria-label="Administrative actions">
        <Link
          to="/admin/requests"
          className="feature-card feature-card--cream"
        >
          <div className="feature-card-head">
            <div>
              <h3 className="feature-card-title">Review Role Requests</h3>
              <p className="feature-card-copy">
                Inspect pending upgrade justifications and approve or deny
                requests.
              </p>
            </div>
            <span className="feature-card-icon" aria-hidden="true">
              <ShieldCheckIcon width={18} height={18} />
            </span>
          </div>
          <span className="feature-card-cta">
            <span>Open queue ({metrics.pendingRequestsCount})</span>
            <ArrowRightIcon width={14} height={14} />
          </span>
        </Link>

        <Link to="/admin/users" className="feature-card feature-card--mint">
          <div className="feature-card-head">
            <div>
              <h3 className="feature-card-title">User Directory</h3>
              <p className="feature-card-copy">
                Search accounts, add records, and manage supported role changes.
              </p>
            </div>
            <span className="feature-card-icon" aria-hidden="true">
              <UsersIcon width={18} height={18} />
            </span>
          </div>
          <span className="feature-card-cta">
            <span>Manage users</span>
            <ArrowRightIcon width={14} height={14} />
          </span>
        </Link>

        <Link to="/courses" className="feature-card feature-card--lavender">
          <div className="feature-card-head">
            <div>
              <h3 className="feature-card-title">Courses &amp; Rosters</h3>
              <p className="feature-card-copy">
                View all course rosters, gradebooks, and attendance records.
              </p>
            </div>
            <span className="feature-card-icon" aria-hidden="true">
              <BookIcon width={18} height={18} />
            </span>
          </div>
          <span className="feature-card-cta">
            <span>Explore courses</span>
            <ArrowRightIcon width={14} height={14} />
          </span>
        </Link>
      </section>

      <div className="two-col-grid">
        <DonutChartCard
          title="Users by Role"
          slices={usersByRole.map((item) => ({
            label: item.role,
            value: item.count,
            color: ROLE_COLORS[item.role] ?? "var(--srms-chart-dark)",
          }))}
          centerLabel="users"
          emptyMessage="No user accounts found."
        />

        <BarChartCard
          title="Enrollment by Course"
          items={enrollmentByCourse.map((c) => ({
            label: c.courseCode,
            value: c.studentCount,
            displayValue: `${c.studentCount} student${c.studentCount === 1 ? "" : "s"}`,
          }))}
          maxValue={maxEnroll}
          accent="mint"
          emptyMessage="No course enrollment data found."
        />
      </div>

      <div className="two-col-grid">
        <BarChartCard
          title="Pending Role Requests This Week"
          items={requestsThisWeek.map((pt) => ({
            label: pt.day,
            value: pt.count,
            displayValue: String(pt.count),
          }))}
          maxValue={maxWeekly}
          emptyMessage="No pending requests submitted in the last 7 days."
        />

        <section className="status-card">
          <h2 className="section-heading">Recent Activity</h2>
          {recentActivity.length === 0 ? (
            <div className="empty-state-box" style={{ marginTop: 12 }}>
              <p className="empty-state-text">No recent database activity.</p>
            </div>
          ) : (
            <ul className="activity-list" style={{ marginTop: 12 }}>
              {recentActivity.map((item, idx) => (
                <li
                  key={`${item.title}-${item.timestamp ?? idx}-${idx}`}
                  className="activity-item"
                >
                  <span
                    className="activity-icon activity-icon--lavender"
                    aria-hidden="true"
                  >
                    <ShieldCheckIcon width={15} height={15} />
                  </span>
                  <div className="activity-body">
                    <div className="activity-title">{item.title}</div>
                    <div className="activity-meta">{item.detail}</div>
                  </div>
                  <span className="activity-meta">
                    {formatDate(item.timestamp)}
                  </span>
                </li>
              ))}
            </ul>
          )}
        </section>
      </div>
    </div>
  );
}
