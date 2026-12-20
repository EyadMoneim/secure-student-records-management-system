import { useCallback, useEffect, useState } from "react";
import { getPendingRoleRequests, reviewRoleRequest } from "../../api/admin";
import { DataTable, type DataColumn } from "../../components/common/DataTable";
import { ErrorBanner } from "../../components/common/ErrorBanner";
import { HeroBanner } from "../../components/common/HeroBanner";
import { LoadingState } from "../../components/common/LoadingState";
import { StatCard } from "../../components/common/StatCard";
import { StatusBadge } from "../../components/common/StatusBadge";
import { Toast } from "../../components/common/Toast";
import { useAuth } from "../../context/AuthContext";
import { ApiError } from "../../types/api";
import type { PendingRoleRequestItem } from "../../types/domain";

function formatDateTime(iso: string | null): string {
  if (!iso) {
    return "—";
  }
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) {
    return iso;
  }
  return d.toLocaleString(undefined, {
    year: "numeric",
    month: "short",
    day: "numeric",
    hour: "2-digit",
    minute: "2-digit",
  });
}

export function AdminRoleRequestsPage() {
  const { user, csrfToken } = useAuth();
  const [requests, setRequests] = useState<PendingRoleRequestItem[]>([]);
  const [selectedId, setSelectedId] = useState<number | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<{
    message: string;
    tone: "success" | "error";
  } | null>(null);

  // Review confirmation modal state
  const [reviewAction, setReviewAction] = useState<{
    request: PendingRoleRequestItem;
    decision: "Approved" | "Denied";
  } | null>(null);
  const [reviewComments, setReviewComments] = useState("");
  const [submitting, setSubmitting] = useState(false);
  const [reviewError, setReviewError] = useState<string | null>(null);

  const loadPending = useCallback(async (signal?: AbortSignal) => {
    setLoading(true);
    setError(null);
    try {
      const data = await getPendingRoleRequests(signal);
      if (!signal?.aborted) {
        setRequests(data);
        setSelectedId((prev) =>
          prev && data.some((r) => r.requestId === prev)
            ? prev
            : (data[0]?.requestId ?? null)
        );
      }
    } catch (err: unknown) {
      if (err instanceof DOMException && err.name === "AbortError") {
        return;
      }
      setError(
        err instanceof ApiError
          ? err.detail
          : "Unable to load pending role requests right now."
      );
    } finally {
      if (!signal?.aborted) {
        setLoading(false);
      }
    }
  }, []);

  useEffect(() => {
    const controller = new AbortController();
    void loadPending(controller.signal);
    return () => controller.abort();
  }, [loadPending]);

  const openReviewModal = (
    request: PendingRoleRequestItem,
    decision: "Approved" | "Denied"
  ) => {
    setReviewAction({ request, decision });
    setReviewComments("");
    setReviewError(null);
  };

  const confirmReview = async () => {
    if (!reviewAction || !csrfToken) {
      return;
    }

    setSubmitting(true);
    setReviewError(null);
    try {
      const res = await reviewRoleRequest(
        reviewAction.request.requestId,
        {
          decision: reviewAction.decision,
          comments: reviewComments.trim() || null,
        },
        csrfToken
      );
      setReviewAction(null);
      setToast({
        message:
          res.decision === "Approved"
            ? `Request #${res.requestId} approved. Role updated for '${reviewAction.request.username}' to ${reviewAction.request.requestedRole}.`
            : `Request #${res.requestId} denied. Role for '${reviewAction.request.username}' was not changed.`,
        tone: "success",
      });
      await loadPending();
    } catch (err: unknown) {
      setReviewError(
        err instanceof ApiError
          ? err.detail
          : "Unable to process this role request right now."
      );
    } finally {
      setSubmitting(false);
    }
  };

  const selectedRequest =
    requests.find((r) => r.requestId === selectedId) ?? null;

  const studentToTaCount = requests.filter(
    (r) => r.currentRole === "Student" && r.requestedRole === "TA"
  ).length;
  const taToInstructorCount = requests.filter(
    (r) => r.currentRole === "TA" && r.requestedRole === "Instructor"
  ).length;

  const columns: DataColumn<PendingRoleRequestItem>[] = [
    {
      key: "id",
      header: "ID",
      render: (row) => <code>#{row.requestId}</code>,
    },
    {
      key: "username",
      header: "Username",
      render: (row) => <strong>{row.username}</strong>,
    },
    {
      key: "transition",
      header: "Transition",
      render: (row) => (
        <StatusBadge
          label={`${row.currentRole} → ${row.requestedRole}`}
          variant="neutral"
        />
      ),
    },
    {
      key: "reason",
      header: "Reason",
      render: (row) => (
        <div>
          <div>{row.reason}</div>
          {row.comments && (
            <div className="table-subtext">Comments: {row.comments}</div>
          )}
        </div>
      ),
    },
    {
      key: "submitted",
      header: "Submitted",
      render: (row) => formatDateTime(row.dateSubmitted),
    },
    {
      key: "status",
      header: "Status",
      render: (row) => <StatusBadge label={row.status} variant="warning" />,
    },
    {
      key: "actions",
      header: "Actions",
      align: "right",
      render: (row) => (
        <div className="row-actions">
          <button
            type="button"
            className="secondary-button button-sm"
            onClick={() => setSelectedId(row.requestId)}
          >
            Details
          </button>
          <button
            type="button"
            className="primary-button button-sm"
            onClick={() => openReviewModal(row, "Approved")}
          >
            Approve
          </button>
          <button
            type="button"
            className="danger-button button-sm"
            onClick={() => openReviewModal(row, "Denied")}
          >
            Deny
          </button>
        </div>
      ),
    },
  ];

  return (
    <div className="shell-content">
      <HeroBanner
        title="Pending Role Requests"
        subtitle="Review pending upgrade submissions via sec.usp_ListPendingRoleRequests and sec.usp_ReviewRoleRequest. Nothing changes until approved."
        chip={
          user
            ? `Admin · ${user.clearanceLabel} (${user.clearance})`
            : "Admin"
        }
      />

      {toast && (
        <Toast
          message={toast.message}
          tone={toast.tone}
          onDismiss={() => setToast(null)}
        />
      )}

      <div className="three-col-grid">
        <StatCard
          label="Pending Queue"
          value={String(requests.length)}
          note="awaiting review"
          surface="dark"
        />
        <StatCard
          label="Student → TA"
          value={String(studentToTaCount)}
          note="pending requests"
          surface="mint"
        />
        <StatCard
          label="TA → Instructor"
          value={String(taToInstructorCount)}
          note="pending requests"
          surface="cream"
        />
      </div>

      <section className="status-card">
        <div className="section-header-row">
          <div>
            <h2 className="section-heading">Pending Queue</h2>
            <p className="card-description" style={{ marginBottom: 0 }}>
              Only currently pending requests are returned by SQL Server (no
              all-users historical archive procedure exists).
            </p>
          </div>
          <button
            type="button"
            className="secondary-button button-sm"
            onClick={() => void loadPending()}
            disabled={loading}
          >
            Refresh
          </button>
        </div>

        {error && (
          <ErrorBanner message={error} onRetry={() => void loadPending()} />
        )}

        {loading ? (
          <LoadingState
            variant="table"
            message="Loading pending role requests..."
          />
        ) : !error ? (
          <DataTable
            columns={columns}
            rows={requests}
            rowKey={(row) => row.requestId}
            emptyMessage="There are no pending role upgrade requests right now."
          />
        ) : null}
      </section>

      {selectedRequest && (
        <section className="status-card status-card--lavender">
          <h2 className="section-heading">
            Request #{selectedRequest.requestId} Details
          </h2>
          <ul className="details-list" style={{ marginBottom: 0 }}>
            <li className="details-row">
              <span className="details-key">Applicant</span>
              <span className="details-value">{selectedRequest.username}</span>
            </li>
            <li className="details-row">
              <span className="details-key">Requested Transition</span>
              <span className="details-value">
                {selectedRequest.currentRole} &rarr;{" "}
                {selectedRequest.requestedRole}
              </span>
            </li>
            <li className="details-row">
              <span className="details-key">Submitted</span>
              <span className="details-value">
                {formatDateTime(selectedRequest.dateSubmitted)}
              </span>
            </li>
            <li className="details-row">
              <span className="details-key">Reason</span>
              <span className="details-value">{selectedRequest.reason}</span>
            </li>
            <li className="details-row">
              <span className="details-key">Comments</span>
              <span className="details-value">
                {selectedRequest.comments ?? "(none)"}
              </span>
            </li>
          </ul>
        </section>
      )}

      {/* ---------- Approve / Deny Confirmation Modal ---------- */}
      {reviewAction && (
        <div
          className="modal-backdrop"
          role="dialog"
          aria-modal="true"
          aria-labelledby="review-request-modal-title"
          onClick={(e) => {
            if (e.target === e.currentTarget && !submitting) {
              setReviewAction(null);
            }
          }}
        >
          <div className="modal-card modal-card--wide">
            <h3 id="review-request-modal-title" className="section-heading">
              Confirm{" "}
              {reviewAction.decision === "Approved" ? "Approval" : "Denial"} —
              Request #{reviewAction.request.requestId}
            </h3>
            <p className="card-description">
              {reviewAction.decision === "Approved" ? (
                <>
                  Approving this request will promote{" "}
                  <strong>{reviewAction.request.username}</strong> from{" "}
                  <strong>{reviewAction.request.currentRole}</strong> to{" "}
                  <strong>{reviewAction.request.requestedRole}</strong>, raise
                  clearance to the role minimum, and synchronize SQL database
                  role membership inside <code>sec.usp_ReviewRoleRequest</code>.
                </>
              ) : (
                <>
                  Denying this request marks Request #
                  {reviewAction.request.requestId} as <strong>Denied</strong>{" "}
                  without changing{" "}
                  <strong>{reviewAction.request.username}</strong>&apos;s
                  current role.
                </>
              )}
            </p>

            <div className="form-field">
              <label htmlFor="review-comments" className="form-label">
                Reviewer Comments (optional)
              </label>
              <textarea
                id="review-comments"
                className="form-input form-textarea"
                rows={2}
                maxLength={500}
                placeholder="Optional note recorded on the request..."
                value={reviewComments}
                onChange={(e) => setReviewComments(e.target.value)}
                disabled={submitting}
              />
            </div>

            {reviewError && (
              <p className="error-note" role="alert">
                {reviewError}
              </p>
            )}

            <div className="modal-actions">
              <button
                type="button"
                className="secondary-button"
                onClick={() => setReviewAction(null)}
                disabled={submitting}
              >
                Cancel
              </button>
              <button
                type="button"
                className={
                  reviewAction.decision === "Approved"
                    ? "primary-button"
                    : "danger-button"
                }
                onClick={() => void confirmReview()}
                disabled={submitting}
              >
                {submitting
                  ? "Submitting..."
                  : reviewAction.decision === "Approved"
                    ? "Confirm Approval"
                    : "Confirm Denial"}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
