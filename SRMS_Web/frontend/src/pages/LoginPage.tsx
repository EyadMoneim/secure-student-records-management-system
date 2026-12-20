import { useEffect, useRef, useState, type FormEvent } from "react";
import { Navigate, useNavigate } from "react-router-dom";
import { fetchHealth } from "../api/client";
import { ThemeToggle } from "../components/common/ThemeToggle";
import {
  CharacterSquad,
  type CharacterMood,
} from "../components/login/CharacterSquad";
import { useAuth } from "../context/AuthContext";
import "../styles/login.css";
import { ApiError } from "../types/api";
import { ROLE_HOME_PATHS } from "../types/auth";

type HealthBadgeState = "checking" | "connected" | "disconnected";

function MailIcon() {
  return (
    <svg
      width="17"
      height="17"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.7"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <rect x="3" y="5" width="18" height="14" rx="2.5" />
      <path d="M3.5 7.5 12 13l8.5-5.5" />
    </svg>
  );
}

function LockIcon() {
  return (
    <svg
      width="17"
      height="17"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.7"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <rect x="4" y="11" width="16" height="10" rx="2.5" />
      <path d="M8 11V7.5a4 4 0 0 1 8 0V11" />
    </svg>
  );
}

function EyeIcon() {
  return (
    <svg
      width="17"
      height="17"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.7"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <path d="M2.5 12s3.5-6.5 9.5-6.5S21.5 12 21.5 12s-3.5 6.5-9.5 6.5S2.5 12 2.5 12Z" />
      <circle cx="12" cy="12" r="2.75" />
    </svg>
  );
}

function EyeOffIcon() {
  return (
    <svg
      width="17"
      height="17"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.7"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <path d="M10.6 5.7A9.6 9.6 0 0 1 12 5.5c6 0 9.5 6.5 9.5 6.5a16.8 16.8 0 0 1-3.3 4.2" />
      <path d="M6.7 7.1A16.5 16.5 0 0 0 2.5 12s3.5 6.5 9.5 6.5c1.8 0 3.4-.5 4.8-1.3" />
      <path d="M9.9 9.9a3 3 0 0 0 4.2 4.2" />
      <path d="M3 3l18 18" />
    </svg>
  );
}

export function LoginPage() {
  const { status, user, login } = useAuth();
  const navigate = useNavigate();

  const [username, setUsername] = useState("");
  const [password, setPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [isPasswordFocused, setIsPasswordFocused] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [celebrating, setCelebrating] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [healthState, setHealthState] = useState<HealthBadgeState>("checking");

  const passwordInputRef = useRef<HTMLInputElement | null>(null);
  const celebrateTimerRef = useRef<number | null>(null);

  // Preserve existing backend health check
  useEffect(() => {
    const controller = new AbortController();
    void fetchHealth(controller.signal)
      .then((res) => {
        if (!controller.signal.aborted) {
          setHealthState(res.connected ? "connected" : "disconnected");
        }
      })
      .catch(() => {
        if (!controller.signal.aborted) {
          setHealthState("disconnected");
        }
      });
    return () => controller.abort();
  }, []);

  useEffect(() => {
    return () => {
      if (celebrateTimerRef.current !== null) {
        window.clearTimeout(celebrateTimerRef.current);
      }
    };
  }, []);

  // Redirect already-authenticated visitors immediately, while allowing an
  // active post-login celebration animation to finish cleanly before navigating.
  if (status === "authenticated" && user && !submitting && !celebrating) {
    return <Navigate to={ROLE_HOME_PATHS[user.role]} replace />;
  }

  const characterMood: CharacterMood = celebrating
    ? "celebrate"
    : isPasswordFocused
      ? showPassword
        ? "password-peek"
        : "password-hide"
      : "normal";

  const handleTogglePasswordVisibility = () => {
    setShowPassword((prev) => {
      const next = !prev;
      if (next && !isPasswordFocused) {
        passwordInputRef.current?.focus();
      }
      return next;
    });
  };

  const handleSubmit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (submitting || celebrating) {
      return;
    }

    setErrorMessage(null);

    const trimmedUsername = username.trim();
    if (!trimmedUsername || !password) {
      setIsPasswordFocused(false);
      setShowPassword(false);
      setErrorMessage("Enter both your username and password.");
      return;
    }

    setSubmitting(true);
    try {
      const session = await login({
        username: trimmedUsername,
        password,
      });

      setPassword("");
      setShowPassword(false);
      setIsPasswordFocused(false);
      setCelebrating(true);
      setSubmitting(false);

      const prefersReducedMotion = window.matchMedia(
        "(prefers-reduced-motion: reduce)"
      ).matches;
      const celebrationDurationMs = prefersReducedMotion ? 240 : 1150;

      celebrateTimerRef.current = window.setTimeout(() => {
        navigate(ROLE_HOME_PATHS[session.role], { replace: true });
      }, celebrationDurationMs);
    } catch (error: unknown) {
      setPassword("");
      setShowPassword(false);
      setIsPasswordFocused(false);
      passwordInputRef.current?.blur();
      setSubmitting(false);

      if (error instanceof ApiError) {
        setErrorMessage(error.detail);
      } else {
        setErrorMessage("Unable to sign in right now. Please try again.");
      }
    }
  };

  const isFormLocked = submitting || celebrating;

  return (
    <main className="srms-login-page" data-backend-health={healthState}>
      <span className="srms-sr-only" aria-live="polite">
        {healthState === "checking" && "Checking backend connection."}
        {healthState === "connected" && "Backend connected."}
        {healthState === "disconnected" && "Backend disconnected."}
      </span>

      <div className="srms-login-shell">
        <section
          className="srms-login-stage"
          aria-label="Interactive SRMS character illustration"
        >
          <CharacterSquad mood={characterMood} />
        </section>

        <section className="srms-login-panel" aria-label="Sign in">
          <div className="srms-login-theme-bar">
            <ThemeToggle />
          </div>

          <div className="srms-login-panel-inner">
            <header className="srms-login-header">
              <h1 className="srms-login-heading">Your Space Awaits.</h1>
              <p className="srms-login-subtitle">Sign in to continue.</p>
            </header>

            <form
              className="srms-login-form"
              onSubmit={(e) => void handleSubmit(e)}
              noValidate
            >
              <div className="srms-field">
                <label htmlFor="username" className="srms-field-label">
                  Email or username
                </label>
                <div className="srms-input-wrap">
                  <span className="srms-input-icon">
                    <MailIcon />
                  </span>
                  <input
                    id="username"
                    name="username"
                    type="text"
                    className="srms-input"
                    autoComplete="username"
                    maxLength={50}
                    value={username}
                    onChange={(e) => setUsername(e.target.value)}
                    disabled={isFormLocked}
                    autoFocus
                    required
                  />
                </div>
              </div>

              <div className="srms-field">
                <label htmlFor="password" className="srms-field-label">
                  Password
                </label>
                <div className="srms-input-wrap">
                  <span className="srms-input-icon">
                    <LockIcon />
                  </span>
                  <input
                    ref={passwordInputRef}
                    id="password"
                    name="password"
                    type={showPassword ? "text" : "password"}
                    className="srms-input srms-input--password"
                    autoComplete="current-password"
                    maxLength={128}
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    onFocus={() => setIsPasswordFocused(true)}
                    onBlur={() => setIsPasswordFocused(false)}
                    disabled={isFormLocked}
                    required
                  />
                  <button
                    type="button"
                    className="srms-visibility-btn"
                    onMouseDown={(e) => e.preventDefault()}
                    onClick={handleTogglePasswordVisibility}
                    aria-pressed={showPassword}
                    aria-label={showPassword ? "Hide password" : "Show password"}
                    disabled={isFormLocked}
                  >
                    {showPassword ? <EyeOffIcon /> : <EyeIcon />}
                  </button>
                </div>
              </div>

              {errorMessage && (
                <p className="srms-login-error" role="alert">
                  {errorMessage}
                </p>
              )}

              <button
                type="submit"
                className="srms-login-submit"
                disabled={isFormLocked}
              >
                {submitting && (
                  <span className="srms-login-spinner" aria-hidden="true" />
                )}
                <span>
                  {submitting
                    ? "Signing in..."
                    : celebrating
                      ? "Welcome!"
                      : "Sign in"}
                </span>
              </button>
            </form>
          </div>
        </section>
      </div>
    </main>
  );
}
