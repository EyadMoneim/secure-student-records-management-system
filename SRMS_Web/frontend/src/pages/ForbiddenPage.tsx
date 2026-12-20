import { Link } from "react-router-dom";
import { LockIcon } from "../components/common/Icons";
import { useAuth } from "../context/AuthContext";
import { ROLE_HOME_PATHS } from "../types/auth";

export function ForbiddenPage() {
  const { user } = useAuth();
  const homePath = user ? ROLE_HOME_PATHS[user.role] : "/login";

  return (
    <div className="centered-state">
      <section className="status-card status-card--compact">
        <div
          className="feature-card-icon"
          style={{
            backgroundColor: "var(--srms-danger-bg)",
            color: "var(--srms-danger)",
            marginBottom: 16,
          }}
          aria-hidden="true"
        >
          <LockIcon width={20} height={20} />
        </div>
        <h1 className="card-heading">Access Restricted</h1>
        <p className="card-description">
          Your current role{user ? ` (${user.role})` : ""} does not have access
          to this route. All data authorization is enforced directly by SQL
          Server.
        </p>
        <Link to={homePath} className="primary-button link-button">
          Return to your dashboard
        </Link>
      </section>
    </div>
  );
}
