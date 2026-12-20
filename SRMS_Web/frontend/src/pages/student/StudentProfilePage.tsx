import { useCallback, useEffect, useState } from "react";
import { getStudentProfile } from "../../api/student";
import { ErrorBanner } from "../../components/common/ErrorBanner";
import { HeroBanner } from "../../components/common/HeroBanner";
import { LoadingState } from "../../components/common/LoadingState";
import { StatusBadge } from "../../components/common/StatusBadge";
import { ApiError } from "../../types/api";
import type { StudentProfile } from "../../types/domain";

function formatDob(iso: string | null): string {
  if (!iso) {
    return "—";
  }
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) {
    return iso;
  }
  return date.toLocaleDateString(undefined, {
    year: "numeric",
    month: "long",
    day: "numeric",
  });
}

export function StudentProfilePage() {
  const [profile, setProfile] = useState<StudentProfile | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const loadProfile = useCallback(async (signal?: AbortSignal) => {
    setLoading(true);
    setError(null);
    try {
      const data = await getStudentProfile(signal);
      if (!signal?.aborted) {
        setProfile(data);
      }
    } catch (err: unknown) {
      if (err instanceof DOMException && err.name === "AbortError") {
        return;
      }
      setError(
        err instanceof ApiError
          ? err.detail
          : "Unable to load your student profile right now."
      );
    } finally {
      if (!signal?.aborted) {
        setLoading(false);
      }
    }
  }, []);

  useEffect(() => {
    const controller = new AbortController();
    void loadProfile(controller.signal);
    return () => controller.abort();
  }, [loadProfile]);

  if (loading) {
    return (
      <div className="shell-content">
        <LoadingState
          variant="profile"
          message="Loading your personal profile..."
        />
      </div>
    );
  }

  if (error || !profile) {
    return (
      <div className="shell-content">
        <ErrorBanner
          message={error ?? "Unable to load your student profile."}
          onRetry={() => void loadProfile()}
        />
      </div>
    );
  }

  const initials = profile.fullName
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((part) => part[0].toUpperCase())
    .join("");

  return (
    <div className="shell-content">
      <HeroBanner
        title="My Profile"
        subtitle="Decrypted for your account by SQL Server. Student profile records are read-only."
        chip={`Clearance: ${profile.clearanceLabel} (${profile.clearanceLevel})`}
      />

      <div className="profile-grid">
        <section className="status-card profile-identity-card">
          <div className="profile-avatar" aria-hidden="true">
            {initials || "ST"}
          </div>
          <h2 className="profile-name">{profile.fullName}</h2>
          <p className="profile-meta">
            Student ID {profile.studentNumber} &middot; {profile.department}
          </p>
          <div style={{ marginTop: 4 }}>
            <StatusBadge label="Read-Only Record" variant="neutral" />
          </div>
          <p className="scope-note" style={{ marginTop: 10 }}>
            Contact an administrator if any personal details require correction.
          </p>
        </section>

        <section className="status-card">
          <h2 className="section-heading">Personal Record</h2>
          <p className="card-description">
            Confidential student attributes retrieved exclusively for{" "}
            <code>USER_NAME()</code>.
          </p>

          <ul className="details-list" style={{ marginBottom: 0 }}>
            <li className="details-row">
              <span className="details-key">Student ID</span>
              <span className="details-value">
                <code>{profile.studentNumber}</code>
              </span>
            </li>
            <li className="details-row">
              <span className="details-key">Full Name</span>
              <span className="details-value">{profile.fullName}</span>
            </li>
            <li className="details-row">
              <span className="details-key">Email</span>
              <span className="details-value">{profile.email}</span>
            </li>
            <li className="details-row">
              <span className="details-key">Phone</span>
              <span className="details-value">{profile.phone}</span>
            </li>
            <li className="details-row">
              <span className="details-key">Date of Birth</span>
              <span className="details-value">{formatDob(profile.dob)}</span>
            </li>
            <li className="details-row">
              <span className="details-key">Department</span>
              <span className="details-value">{profile.department}</span>
            </li>
            <li className="details-row">
              <span className="details-key">Classification</span>
              <span className="details-value">
                <StatusBadge
                  label={`${profile.clearanceLabel} (Level ${profile.clearanceLevel})`}
                  variant="dark"
                />
              </span>
            </li>
          </ul>
        </section>
      </div>
    </div>
  );
}
