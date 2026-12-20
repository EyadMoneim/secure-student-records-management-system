import { useCallback, useEffect, useState, type FormEvent } from "react";
import {
  createAdminUser,
  deleteAdminUser,
  getAdminUsers,
  updateAdminUserRole,
} from "../../api/admin";
import { DataTable, type DataColumn } from "../../components/common/DataTable";
import { ErrorBanner } from "../../components/common/ErrorBanner";
import { HeroBanner } from "../../components/common/HeroBanner";
import { LoadingState } from "../../components/common/LoadingState";
import { StatusBadge } from "../../components/common/StatusBadge";
import { Toast } from "../../components/common/Toast";
import { useAuth } from "../../context/AuthContext";
import { ApiError } from "../../types/api";
import type {
  AdminUserItem,
  CreateUserPayload,
  DirectTargetRole,
} from "../../types/domain";

const DEFAULT_CLEARANCE_FOR_ROLE: Record<CreateUserPayload["role"], number> = {
  Admin: 4,
  Instructor: 3,
  TA: 3,
  Student: 2,
  Guest: 1,
};

const DIRECT_TARGET_ROLES: DirectTargetRole[] = [
  "Student",
  "TA",
  "Instructor",
];

function formatDateTime(iso: string | null): string {
  if (!iso) {
    return "—";
  }
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) {
    return iso;
  }
  return d.toLocaleDateString(undefined, {
    year: "numeric",
    month: "short",
    day: "numeric",
  });
}

function roleBadgeVariant(role: string) {
  if (role === "Admin") return "dark" as const;
  if (role === "Instructor") return "success" as const;
  if (role === "TA") return "warning" as const;
  return "neutral" as const;
}

export function AdminUsersPage() {
  const { user: currentUser, csrfToken, refreshSession } = useAuth();

  const [users, setUsers] = useState<AdminUserItem[]>([]);
  const [search, setSearch] = useState("");
  const [roleFilter, setRoleFilter] = useState("All");
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<{
    message: string;
    tone: "success" | "error";
  } | null>(null);

  // Add User modal state
  const [addOpen, setAddOpen] = useState(false);
  const [newUsername, setNewUsername] = useState("");
  const [newPassword, setNewPassword] = useState("");
  const [showNewPassword, setShowNewPassword] = useState(false);
  const [newRole, setNewRole] = useState<CreateUserPayload["role"]>("Student");
  const [newClearance, setNewClearance] = useState<number>(2);
  const [addSubmitting, setAddSubmitting] = useState(false);
  const [addError, setAddError] = useState<string | null>(null);

  // Direct Role Change modal state
  const [roleTarget, setRoleTarget] = useState<AdminUserItem | null>(null);
  const [selectedTargetRole, setSelectedTargetRole] =
    useState<DirectTargetRole>("TA");
  const [roleSubmitting, setRoleSubmitting] = useState(false);
  const [roleError, setRoleError] = useState<string | null>(null);
  const [roleWarning, setRoleWarning] = useState<string | null>(null);

  // Remove User confirmation modal state
  const [deleteTarget, setDeleteTarget] = useState<AdminUserItem | null>(null);
  const [deleteSubmitting, setDeleteSubmitting] = useState(false);
  const [deleteError, setDeleteError] = useState<string | null>(null);

  const loadUsers = useCallback(
    async (signal?: AbortSignal) => {
      setLoading(true);
      setError(null);
      try {
        const data = await getAdminUsers(
          { search, role: roleFilter },
          signal
        );
        if (!signal?.aborted) {
          setUsers(data);
        }
      } catch (err: unknown) {
        if (err instanceof DOMException && err.name === "AbortError") {
          return;
        }
        setError(
          err instanceof ApiError
            ? err.detail
            : "Unable to load application users right now."
        );
      } finally {
        if (!signal?.aborted) {
          setLoading(false);
        }
      }
    },
    [search, roleFilter]
  );

  useEffect(() => {
    const controller = new AbortController();
    void loadUsers(controller.signal);
    return () => controller.abort();
  }, [loadUsers]);

  const openAddModal = () => {
    setNewUsername("");
    setNewPassword("");
    setShowNewPassword(false);
    setNewRole("Student");
    setNewClearance(2);
    setAddError(null);
    setAddOpen(true);
  };

  const handleAddRoleSelect = (role: CreateUserPayload["role"]) => {
    setNewRole(role);
    setNewClearance(DEFAULT_CLEARANCE_FOR_ROLE[role]);
  };

  const handleAddSubmit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setAddError(null);

    const trimmedUsername = newUsername.trim();
    if (!trimmedUsername) {
      setAddError("Username is required.");
      return;
    }
    if (!newPassword.trim()) {
      setAddError("Password is required.");
      return;
    }
    if (newRole === "Admin") {
      setAddError(
        "Only one Admin account is permitted. Creating a new Admin user is refused."
      );
      return;
    }
    if (newClearance < 1 || newClearance > 4) {
      setAddError("Clearance level must be between 1 and 4.");
      return;
    }
    if (!csrfToken) {
      setAddError("Session token unavailable. Please refresh or sign in again.");
      return;
    }

    setAddSubmitting(true);
    try {
      const created = await createAdminUser(
        {
          username: trimmedUsername,
          password: newPassword,
          role: newRole,
          clearanceLevel: newClearance,
        },
        csrfToken
      );
      setNewPassword("");
      setAddOpen(false);
      setToast({
        message: `Created user '${created.username}' (${created.role}). They can sign in immediately.`,
        tone: "success",
      });
      await loadUsers();
    } catch (err: unknown) {
      setAddError(
        err instanceof ApiError
          ? err.detail
          : "Unable to create the application user."
      );
    } finally {
      setAddSubmitting(false);
    }
  };

  const openRoleModal = (target: AdminUserItem) => {
    setRoleTarget(target);
    const defaultNext: DirectTargetRole =
      target.role === "Student"
        ? "TA"
        : target.role === "TA"
          ? "Instructor"
          : "Student";
    setSelectedTargetRole(defaultNext);
    setRoleError(null);
  };

  const handleRoleChangeConfirm = async () => {
    if (!roleTarget || !csrfToken) {
      return;
    }

    if (
      currentUser &&
      roleTarget.username.toLowerCase() === currentUser.username.toLowerCase()
    ) {
      setRoleError("You cannot change your own role.");
      return;
    }

    setRoleSubmitting(true);
    setRoleError(null);
    setRoleWarning(null);
    try {
      const res = await updateAdminUserRole(
        roleTarget.username,
        { newRole: selectedTargetRole },
        csrfToken
      );
      setRoleTarget(null);
      if (res.warning) {
        setRoleWarning(res.warning);
      }
      setToast({
        message: `Updated role of '${res.username}' to ${res.newRole}.`,
        tone: "success",
      });
      await loadUsers();
      await refreshSession();
    } catch (err: unknown) {
      setRoleError(
        err instanceof ApiError
          ? err.detail
          : "Unable to update the user's role."
      );
    } finally {
      setRoleSubmitting(false);
    }
  };

  const openDeleteModal = (target: AdminUserItem) => {
    setDeleteTarget(target);
    setDeleteError(null);
  };

  const handleDeleteConfirm = async () => {
    if (!deleteTarget || !csrfToken) {
      return;
    }

    if (
      currentUser &&
      deleteTarget.username.toLowerCase() === currentUser.username.toLowerCase()
    ) {
      setDeleteError("You cannot remove your own account.");
      return;
    }

    setDeleteSubmitting(true);
    setDeleteError(null);
    try {
      const res = await deleteAdminUser(deleteTarget.username, csrfToken);
      setDeleteTarget(null);
      setToast({
        message: `Removed application user '${res.username}'.`,
        tone: "success",
      });
      await loadUsers();
      await refreshSession();
    } catch (err: unknown) {
      setDeleteError(
        err instanceof ApiError
          ? err.detail
          : "Unable to remove the application user."
      );
    } finally {
      setDeleteSubmitting(false);
    }
  };

  const columns: DataColumn<AdminUserItem>[] = [
    {
      key: "username",
      header: "Username",
      render: (row) => (
        <div>
          <strong>{row.username}</strong>
          {currentUser &&
            row.username.toLowerCase() ===
              currentUser.username.toLowerCase() && (
              <span className="table-self-tag">You</span>
            )}
        </div>
      ),
    },
    {
      key: "role",
      header: "Role",
      render: (row) => (
        <StatusBadge label={row.role} variant={roleBadgeVariant(row.role)} />
      ),
    },
    {
      key: "clearance",
      header: "Clearance",
      render: (row) => `${row.clearanceLabel} (${row.clearanceLevel})`,
    },
    {
      key: "status",
      header: "Status",
      render: (row) => (
        <StatusBadge
          label={row.isActive ? "Active" : "Inactive"}
          variant={row.isActive ? "success" : "danger"}
        />
      ),
    },
    {
      key: "createdAt",
      header: "Created",
      render: (row) => formatDateTime(row.createdAt),
    },
    {
      key: "actions",
      header: "Actions",
      align: "right",
      render: (row) => {
        const isSelf =
          currentUser !== null &&
          row.username.toLowerCase() === currentUser.username.toLowerCase();
        return isSelf ? (
          <button
            type="button"
            className="secondary-button button-sm"
            disabled
            title="You cannot change your own role or remove your own account."
          >
            Own Account
          </button>
        ) : (
          <div className="row-actions">
            <button
              type="button"
              className="secondary-button button-sm"
              onClick={() => openRoleModal(row)}
              title={`Change role for ${row.username}`}
            >
              Change Role
            </button>
            <button
              type="button"
              className="danger-button button-sm"
              onClick={() => openDeleteModal(row)}
              title={`Remove ${row.username}`}
            >
              Remove
            </button>
          </div>
        );
      },
    },
  ];

  return (
    <div className="shell-content">
      <HeroBanner
        title="User Directory"
        subtitle="Inspect application accounts, add tbl.USERS records, and update supported roles. Passwords and hashes are never returned."
        chip={
          currentUser
            ? `Admin · ${currentUser.clearanceLabel} (${currentUser.clearance})`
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

      {roleWarning && (
        <p className="info-note" role="status">
          <strong>SQL Role Synchronization Warning:</strong> {roleWarning}
        </p>
      )}

      <section className="status-card controls-card">
        <div className="users-toolbar">
          <div className="users-filters">
            <input
              type="search"
              className="form-input toolbar-search"
              placeholder="Search by username..."
              aria-label="Search users by username"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
            />
            <select
              className="form-input role-filter-select"
              aria-label="Filter by role"
              value={roleFilter}
              onChange={(e) => setRoleFilter(e.target.value)}
            >
              <option value="All">All roles</option>
              <option value="Admin">Admin</option>
              <option value="Instructor">Instructor</option>
              <option value="TA">TA</option>
              <option value="Student">Student</option>
              <option value="Guest">Guest</option>
            </select>
          </div>

          <button
            type="button"
            className="primary-button"
            onClick={openAddModal}
          >
            Add User
          </button>
        </div>
      </section>

      <section className="status-card">
        <div className="section-header-row">
          <div>
            <h2 className="section-heading">Application Accounts</h2>
            <p className="card-description" style={{ marginBottom: 0 }}>
              {users.length} account{users.length === 1 ? "" : "s"} shown.
              Direct role updates support <code>Student</code>, <code>TA</code>,
              and <code>Instructor</code> only (Admin is DBA-provisioned; Guest
              is excluded due to the SQL <code>GuestRole</code> naming
              limitation).
            </p>
          </div>
        </div>

        {error && (
          <ErrorBanner message={error} onRetry={() => void loadUsers()} />
        )}

        {loading ? (
          <LoadingState
            variant="table"
            message="Loading application accounts..."
          />
        ) : !error ? (
          <DataTable
            columns={columns}
            rows={users}
            rowKey={(row) => row.username}
            emptyMessage="No application accounts match your current filters."
          />
        ) : null}
      </section>

      {/* ---------- Add User Modal ---------- */}
      {addOpen && (
        <div
          className="modal-backdrop"
          role="dialog"
          aria-modal="true"
          aria-labelledby="add-user-modal-title"
          onClick={(e) => {
            if (e.target === e.currentTarget && !addSubmitting) {
              setAddOpen(false);
            }
          }}
        >
          <div className="modal-card modal-card--wide">
            <h3 id="add-user-modal-title" className="section-heading">
              Add Application User
            </h3>
            <p className="card-description">
              Creates a salted <code>SHA2_512</code> account row in{" "}
              <code>tbl.USERS</code> and provisions its SQL Server login,
              database user, and SQL role via <code>sec.usp_CreateUser</code> so
              the account can sign in immediately.
            </p>

            <form onSubmit={(e) => void handleAddSubmit(e)} noValidate>
              <div className="form-field">
                <label htmlFor="add-username" className="form-label">
                  Username
                </label>
                <input
                  id="add-username"
                  type="text"
                  className="form-input"
                  maxLength={50}
                  value={newUsername}
                  onChange={(e) => setNewUsername(e.target.value)}
                  disabled={addSubmitting}
                  required
                />
              </div>

              <div className="form-field">
                <label htmlFor="add-password" className="form-label">
                  Password
                </label>
                <div className="password-field">
                  <input
                    id="add-password"
                    type={showNewPassword ? "text" : "password"}
                    className="form-input password-input"
                    maxLength={128}
                    autoComplete="new-password"
                    value={newPassword}
                    onChange={(e) => setNewPassword(e.target.value)}
                    disabled={addSubmitting}
                    required
                  />
                  <button
                    type="button"
                    className="password-toggle"
                    onClick={() => setShowNewPassword((p) => !p)}
                    aria-pressed={showNewPassword}
                    disabled={addSubmitting}
                  >
                    {showNewPassword ? "Hide" : "Show"}
                  </button>
                </div>
              </div>

              <div className="controls-row" style={{ marginBottom: 16 }}>
                <div className="control-group">
                  <label htmlFor="add-role" className="form-label">
                    Role
                  </label>
                  <select
                    id="add-role"
                    className="form-input"
                    value={newRole}
                    onChange={(e) =>
                      handleAddRoleSelect(
                        e.target.value as CreateUserPayload["role"]
                      )
                    }
                    disabled={addSubmitting}
                  >
                    <option value="Student">Student</option>
                    <option value="TA">TA</option>
                    <option value="Instructor">Instructor</option>
                    <option value="Guest">Guest</option>
                    <option value="Admin" disabled>
                      Admin (Refused — Single Admin Only)
                    </option>
                  </select>
                </div>

                <div className="control-group">
                  <label htmlFor="add-clearance" className="form-label">
                    Clearance Level (1–4)
                  </label>
                  <select
                    id="add-clearance"
                    className="form-input"
                    value={newClearance}
                    onChange={(e) => setNewClearance(Number(e.target.value))}
                    disabled={addSubmitting}
                  >
                    <option value={1}>1 — Unclassified</option>
                    <option value={2}>2 — Confidential</option>
                    <option value={3}>3 — Secret</option>
                    <option value={4}>4 — Top Secret</option>
                  </select>
                </div>
              </div>

              <p className="info-note">
                Only one <code>Admin</code> account is permitted in SRMS. Any
                attempt to create another <code>Admin</code> user is
                automatically refused.
              </p>

              {addError && (
                <p className="error-note" role="alert">
                  {addError}
                </p>
              )}

              <div className="modal-actions">
                <button
                  type="button"
                  className="secondary-button"
                  onClick={() => setAddOpen(false)}
                  disabled={addSubmitting}
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  className="primary-button"
                  disabled={addSubmitting}
                >
                  {addSubmitting ? "Creating..." : "Create User Record"}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* ---------- Direct Role Change Confirmation Modal ---------- */}
      {roleTarget && (
        <div
          className="modal-backdrop"
          role="dialog"
          aria-modal="true"
          aria-labelledby="change-role-modal-title"
          onClick={(e) => {
            if (e.target === e.currentTarget && !roleSubmitting) {
              setRoleTarget(null);
            }
          }}
        >
          <div className="modal-card modal-card--wide">
            <h3 id="change-role-modal-title" className="section-heading">
              Confirm Direct Role Change
            </h3>
            <p className="card-description">
              Changing the role of <strong>{roleTarget.username}</strong>{" "}
              (currently <strong>{roleTarget.role}</strong>) updates{" "}
              <code>tbl.USERS.Role</code>, adjusts <code>ClearanceLevel</code>,
              and updates SQL database role membership via{" "}
              <code>sec.usp_UpdateUserRole</code> when a matching database user
              exists.
            </p>

            {roleTarget.role === "Guest" && (
              <p className="error-note">
                <strong>Known SQL Limitation:</strong> Promoting a{" "}
                <code>Guest</code> account does not remove stale{" "}
                <code>GuestRole</code> membership in SQL Server&apos;s{" "}
                <code>sec.usp_UpdateUserRole</code>. A DBA must verify SQL role
                membership manually afterward.
              </p>
            )}

            <div className="form-field">
              <label htmlFor="target-new-role" className="form-label">
                New Role (Student, TA, or Instructor only)
              </label>
              <select
                id="target-new-role"
                className="form-input"
                value={selectedTargetRole}
                onChange={(e) =>
                  setSelectedTargetRole(e.target.value as DirectTargetRole)
                }
                disabled={roleSubmitting}
              >
                {DIRECT_TARGET_ROLES.map((r) => (
                  <option key={r} value={r}>
                    {r}
                  </option>
                ))}
              </select>
            </div>

            {roleError && (
              <p className="error-note" role="alert">
                {roleError}
              </p>
            )}

            <div className="modal-actions">
              <button
                type="button"
                className="secondary-button"
                onClick={() => setRoleTarget(null)}
                disabled={roleSubmitting}
              >
                Cancel
              </button>
              <button
                type="button"
                className="primary-button"
                onClick={() => void handleRoleChangeConfirm()}
                disabled={roleSubmitting}
              >
                {roleSubmitting
                  ? "Updating..."
                  : `Confirm Change to ${selectedTargetRole}`}
              </button>
            </div>
          </div>
        </div>
      )}
      {/* ---------- Remove User Confirmation Modal ---------- */}
      {deleteTarget && (
        <div
          className="modal-backdrop"
          role="dialog"
          aria-modal="true"
          aria-labelledby="remove-user-modal-title"
          onClick={(e) => {
            if (e.target === e.currentTarget && !deleteSubmitting) {
              setDeleteTarget(null);
            }
          }}
        >
          <div className="modal-card modal-card--wide">
            <h3 id="remove-user-modal-title" className="section-heading">
              Confirm Remove User
            </h3>
            <p className="card-description">
              Removing <strong>{deleteTarget.username}</strong> (
              <strong>{deleteTarget.role}</strong>) deletes the account row from{" "}
              <code>tbl.USERS</code>, unlinks any profile or audit references
              while preserving academic records, removes any TA course assignments
              or role requests, and drops its SQL Server user and login via{" "}
              <code>sec.usp_DeleteUser</code>.
            </p>

            {deleteError && (
              <p className="error-note" role="alert">
                {deleteError}
              </p>
            )}

            <div className="modal-actions">
              <button
                type="button"
                className="secondary-button"
                onClick={() => setDeleteTarget(null)}
                disabled={deleteSubmitting}
              >
                Cancel
              </button>
              <button
                type="button"
                className="danger-button"
                onClick={() => void handleDeleteConfirm()}
                disabled={deleteSubmitting}
              >
                {deleteSubmitting ? "Removing..." : "Confirm Remove"}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
