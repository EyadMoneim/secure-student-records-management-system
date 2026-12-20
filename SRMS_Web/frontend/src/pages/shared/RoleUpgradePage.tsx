import { useCallback, useEffect, useMemo, useState, type FormEvent } from "react";
import { getMyRoleRequests, submitRoleRequest } from "../../api/roleRequests";
import { DataTable, type DataColumn } from "../../components/common/DataTable";
import { ErrorBanner } from "../../components/common/ErrorBanner";
import { HeroBanner } from "../../components/common/HeroBanner";
import { LoadingState } from "../../components/common/LoadingState";
import { StatusBadge } from "../../components/common/StatusBadge";
import { Toast } from "../../components/common/Toast";
import { useAuth } from "../../context/AuthContext";
import { ApiError } from "../../types/api";
import type { UserRole } from "../../types/auth";
import type { MyRoleRequestItem, RequestableRole } from "../../types/domain";

function getEligibleRoles(currentRole: UserRole): RequestableRole[] {
  if (currentRole === "Student") {
    return ["TA", "Instructor"];
  }
  if (currentRole === "TA") {
    return ["Instructor"];
  }
  return [];
}

function formatDate(iso: string | null): string {
  if (!iso) {
    return "—";
  }
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) {
    return iso;
  }
  return date.toLocaleString(undefined, {
    year: "numeric",
    month: "short",
    day: "numeric",
    hour: "2-digit",
    minute: "2-digit",
  });
}

function requestStatusVariant(status: string) {
  const lower = status.toLowerCase();
  if (lower === "approved") return "success" as const;
  if (lower === "denied") return "danger" as const;
  return "warning" as const;
}

const requestColumns: DataColumn<MyRoleRequestItem>[] = [
  {
    key: "requestedRole",
    header: "Requested Role",
    render: (row) => <strong>{row.requestedRole}</strong>,
  },
  {
    key: "currentRole",
    header: "From Role",
    render: (row) => row.currentRole,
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
    render: (row) => formatDate(row.dateSubmitted),
  },
  {
    key: "status",
    header: "Status",
    align: "right",
    render: (row) => (
      <StatusBadge
        label={row.status}
        variant={requestStatusVariant(row.status)}
      />
    ),
  },
];

export function RoleUpgradePage() {
  const { user, csrfToken } = useAuth();
  const eligibleRoles = useMemo(
    () => (user ? getEligibleRoles(user.role) : []),
    [user]
  );

  const [requests, setRequests] = useState<MyRoleRequestItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState<string | null>(null);

  const [requestedRole, setRequestedRole] = useState<RequestableRole>(
    eligibleRoles[0] ?? "Instructor"
  );
  const [reason, setReason] = useState("");
  const [comments, setComments] = useState("");
  const [submitting, setSubmitting] = useState(false);
  const [formError, setFormError] = useState<string | null>(null);
  const [toast, setToast] = useState<{
    message: string;
    tone: "success" | "error";
  } | null>(null);

  useEffect(() => {
    if (eligibleRoles.length > 0 && !eligibleRoles.includes(requestedRole)) {
      setRequestedRole(eligibleRoles[0]);
    }
  }, [eligibleRoles, requestedRole]);

  const loadHistory = useCallback(async (signal?: AbortSignal) => {
    setLoading(true);
    setLoadError(null);
    try {
      const data = await getMyRoleRequests(signal);
      if (!signal?.aborted) {
        setRequests(data);
      }
    } catch (err: unknown) {
      if (err instanceof DOMException && err.name === "AbortError") {
        return;
      }
      setLoadError(
        err instanceof ApiError
          ? err.detail
          : "Unable to load your role request history right now."
      );
    } finally {
      if (!signal?.aborted) {
        setLoading(false);
      }
    }
  }, []);

  useEffect(() => {
    const controller = new AbortController();
    void loadHistory(controller.signal);
    return () => controller.abort();
  }, [loadHistory]);

  if (!user) {
    return null;
  }

  const hasPending = requests.some((r) => r.status === "Pending");

  const handleSubmit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setFormError(null);
    setToast(null);

    const trimmedReason = reason.trim();
    if (!trimmedReason) {
      setFormError("A reason is required for your role upgrade request.");
      return;
    }

    if (!csrfToken) {
      setFormError("Session token unavailable. Please refresh or sign in again.");
      return;
    }

    setSubmitting(true);
    try {
      await submitRoleRequest(
        {
          requestedRole,
          reason: trimmedReason,
          comments: comments.trim() || null,
        },
        csrfToken
      );
      setReason("");
      setComments("");
      setToast({
        message:
          "Request submitted as Pending. Your current role will not change unless an administrator approves it.",
        tone: "success",
      });
      await loadHistory();
    } catch (err: unknown) {
      const message =
        err instanceof ApiError
          ? err.detail
          : "Unable to submit your role request right now.";
      setFormError(message);
      setToast({ message, tone: "error" });
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="shell-content">
      <HeroBanner
        title="Request a Role Upgrade"
        subtitle="Submit an upgrade request for administrator review. Submitting never changes your current role."
        chip={`Current Role: ${user.role}`}
      />

      {toast && (
        <Toast
          message={toast.message}
          tone={toast.tone}
          onDismiss={() => setToast(null)}
        />
      )}

      <div className="two-col-grid">
        <section className="status-card">
          <h2 className="section-heading">Your Request</h2>
          <p className="card-description">
            Only higher non-Admin roles may be requested (Admin accounts are
            provisioned exclusively by the DBA).
          </p>

          {hasPending && (
            <p className="info-note" role="status" style={{ marginBottom: 16 }}>
              You currently have a <strong>Pending</strong> role request. SQL
              Server allows only one pending request per account at a time.
            </p>
          )}

          {eligibleRoles.length === 0 ? (
            <div className="empty-state-box">
              <p className="empty-state-text">
                No higher self-service role is available to request for your
                current account.
              </p>
            </div>
          ) : (
            <form onSubmit={(e) => void handleSubmit(e)} noValidate>
              <div className="form-field">
                <label htmlFor="requestedRole" className="form-label">
                  Requested Role
                </label>
                <select
                  id="requestedRole"
                  className="form-input"
                  value={requestedRole}
                  onChange={(e) =>
                    setRequestedRole(e.target.value as RequestableRole)
                  }
                  disabled={submitting}
                >
                  {eligibleRoles.map((role) => (
                    <option key={role} value={role}>
                      {role}
                    </option>
                  ))}
                </select>
              </div>

              <div className="form-field">
                <label htmlFor="reason" className="form-label">
                  Reason (required)
                </label>
                <textarea
                  id="reason"
                  className="form-input form-textarea"
                  rows={3}
                  maxLength={500}
                  placeholder="Explain why you need this higher role..."
                  value={reason}
                  onChange={(e) => setReason(e.target.value)}
                  disabled={submitting}
                  required
                />
              </div>

              <div className="form-field">
                <label htmlFor="comments" className="form-label">
                  Comments (optional)
                </label>
                <textarea
                  id="comments"
                  className="form-input form-textarea"
                  rows={2}
                  maxLength={500}
                  placeholder="Optional context for the reviewing administrator..."
                  value={comments}
                  onChange={(e) => setComments(e.target.value)}
                  disabled={submitting}
                />
              </div>

              {formError && (
                <p className="error-note" role="alert">
                  {formError}
                </p>
              )}

              <button
                type="submit"
                className="primary-button"
                disabled={submitting}
              >
                {submitting ? "Submitting..." : "Submit Request"}
              </button>
            </form>
          )}
        </section>

        <section className="status-card status-card--cream">
          <h2 className="section-heading">What Happens Next</h2>
          <p className="card-description">
            All role promotions follow a controlled database approval process.
          </p>
          <ol className="steps-list">
            <li>
              <strong>Pending submission:</strong> Your request is recorded in{" "}
              <code>tbl.RoleRequests</code> with status <em>Pending</em>.
            </li>
            <li>
              <strong>Administrator review:</strong> An Admin with Top Secret
              clearance reviews your reason and comments.
            </li>
            <li>
              <strong>Approval or denial:</strong> Your role and clearance
              change only if an administrator explicitly approves the request.
            </li>
          </ol>
        </section>
      </div>

      <section className="status-card">
        <h2 className="section-heading">Your Request History</h2>
        <p className="card-description">
          Track the status of your previous role upgrade submissions.
        </p>
        {loadError && (
          <ErrorBanner
            message={loadError}
            onRetry={() => void loadHistory()}
          />
        )}
        {loading ? (
          <LoadingState
            variant="table"
            message="Loading your previous requests..."
          />
        ) : !loadError ? (
          <DataTable
            columns={requestColumns}
            rows={requests}
            rowKey={(row) => row.requestId}
            emptyMessage="You have not submitted any role upgrade requests yet."
          />
        ) : null}
      </section>
    </div>
  );
}
