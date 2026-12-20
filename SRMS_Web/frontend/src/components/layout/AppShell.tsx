import { useEffect, useState, type ReactNode } from "react";
import { Link, NavLink, Outlet, useLocation, useNavigate } from "react-router-dom";
import { useAuth } from "../../context/AuthContext";
import { ROLE_HOME_PATHS, type UserRole } from "../../types/auth";
import {
  BookIcon,
  CalendarCheckIcon,
  ClipboardIcon,
  CloseIcon,
  CompassIcon,
  HomeIcon,
  LogOutIcon,
  MenuIcon,
  OrbitIcon,
  ShieldCheckIcon,
  SparklesIcon,
  UserIcon,
  UsersIcon,
} from "../common/Icons";
import { ThemeToggle } from "../common/ThemeToggle";

interface NavItem {
  label: string;
  to: string;
  icon: ReactNode;
}

function getNavItems(role: UserRole): NavItem[] {
  switch (role) {
    case "Admin":
      return [
        { label: "Overview", to: ROLE_HOME_PATHS.Admin, icon: <HomeIcon /> },
        { label: "Users", to: "/admin/users", icon: <UsersIcon /> },
        { label: "Role Requests", to: "/admin/requests", icon: <ShieldCheckIcon /> },
        { label: "Courses & Rosters", to: "/courses", icon: <BookIcon /> },
        { label: "Gradebook", to: "/grades", icon: <ClipboardIcon /> },
        { label: "Attendance", to: "/attendance", icon: <CalendarCheckIcon /> },
        { label: "Public Catalog", to: "/public/courses", icon: <CompassIcon /> },
        { label: "Developers", to: "/developers", icon: <OrbitIcon /> },
      ];
    case "Instructor":
      return [
        { label: "Overview", to: ROLE_HOME_PATHS.Instructor, icon: <HomeIcon /> },
        { label: "Courses & Rosters", to: "/courses", icon: <BookIcon /> },
        { label: "Gradebook", to: "/grades", icon: <ClipboardIcon /> },
        { label: "Attendance", to: "/attendance", icon: <CalendarCheckIcon /> },
        { label: "Public Catalog", to: "/public/courses", icon: <CompassIcon /> },
        { label: "Developers", to: "/developers", icon: <OrbitIcon /> },
      ];
    case "TA":
      return [
        { label: "Overview", to: ROLE_HOME_PATHS.TA, icon: <HomeIcon /> },
        { label: "Courses & Rosters", to: "/courses", icon: <BookIcon /> },
        { label: "Attendance", to: "/attendance", icon: <CalendarCheckIcon /> },
        { label: "Role Upgrade", to: "/role-upgrade", icon: <SparklesIcon /> },
        { label: "Public Catalog", to: "/public/courses", icon: <CompassIcon /> },
        { label: "Developers", to: "/developers", icon: <OrbitIcon /> },
      ];
    case "Student":
      return [
        { label: "Overview", to: ROLE_HOME_PATHS.Student, icon: <HomeIcon /> },
        { label: "My Profile", to: "/student/profile", icon: <UserIcon /> },
        { label: "Role Upgrade", to: "/role-upgrade", icon: <SparklesIcon /> },
        { label: "Public Catalog", to: "/public/courses", icon: <CompassIcon /> },
        { label: "Developers", to: "/developers", icon: <OrbitIcon /> },
      ];
    case "Guest":
      return [
        { label: "Public Catalog", to: "/public/courses", icon: <CompassIcon /> },
        { label: "Developers", to: "/developers", icon: <OrbitIcon /> },
      ];
  }
}

function getInitials(name: string): string {
  const cleaned = name.replace(/^srms_/i, "").trim();
  const parts = cleaned.split(/[\s._-]+/).filter(Boolean);
  if (parts.length >= 2) {
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }
  return (cleaned.slice(0, 2) || "SR").toUpperCase();
}

export function AppShell() {
  const { user, logout } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const [signingOut, setSigningOut] = useState(false);
  const [mobileNavOpen, setMobileNavOpen] = useState(false);

  // Close mobile drawer automatically on route change
  useEffect(() => {
    setMobileNavOpen(false);
  }, [location.pathname]);

  // Allow ESC to dismiss mobile drawer
  useEffect(() => {
    if (!mobileNavOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") setMobileNavOpen(false);
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [mobileNavOpen]);

  if (!user) {
    return null;
  }

  const navItems = getNavItems(user.role);
  const homePath = ROLE_HOME_PATHS[user.role];
  const initials = getInitials(user.username);

  const handleSignOut = async () => {
    setSigningOut(true);
    try {
      await logout();
      navigate("/login", { replace: true });
    } finally {
      setSigningOut(false);
    }
  };

  return (
    <div className="app-shell">
      {mobileNavOpen && (
        <div
          className="sidebar-backdrop"
          onClick={() => setMobileNavOpen(false)}
          aria-hidden="true"
        />
      )}

      <aside
        className={mobileNavOpen ? "sidebar sidebar--open" : "sidebar"}
        aria-label="Sidebar navigation"
      >
        <div className="sidebar-top-row">
          <Link to={homePath} className="sidebar-brand">
            <div className="brand-mark" aria-hidden="true">
              <img
                src="/app-icon.png"
                alt=""
                className="brand-mark-img"
                draggable={false}
              />
            </div>
            <div>
              <div className="sidebar-title">SRMS</div>
              <div className="sidebar-subtitle">Student Records</div>
            </div>
          </Link>

          <button
            type="button"
            className="sidebar-close-btn"
            onClick={() => setMobileNavOpen(false)}
            aria-label="Close navigation menu"
          >
            <CloseIcon width={16} height={16} />
          </button>
        </div>

        <nav className="sidebar-nav" aria-label="Primary navigation">
          {navItems.map((item) => (
            <NavLink
              key={item.to}
              to={item.to}
              end
              className={({ isActive }) =>
                isActive ? "nav-link nav-link--active" : "nav-link"
              }
            >
              <span className="nav-link-icon">{item.icon}</span>
              <span>{item.label}</span>
            </NavLink>
          ))}
        </nav>

        <div className="sidebar-footer">
          <div className="sidebar-user-card">
            <span className="sidebar-user-role">{user.role} Workspace</span>
            <div className="sidebar-user-name">{user.username}</div>
            <div className="sidebar-user-clearance">
              {user.clearanceLabel} &middot; Level {user.clearance}
            </div>
          </div>

          <button
            type="button"
            className="signout-button"
            onClick={() => void handleSignOut()}
            disabled={signingOut}
          >
            <LogOutIcon width={15} height={15} />
            <span>{signingOut ? "Signing out..." : "Sign Out"}</span>
          </button>
        </div>
      </aside>

      <div className="shell-body">
        <header className="shell-topbar">
          <div className="topbar-left">
            <button
              type="button"
              className="mobile-menu-btn"
              onClick={() => setMobileNavOpen(true)}
              aria-label="Open navigation menu"
              aria-expanded={mobileNavOpen}
            >
              <MenuIcon width={18} height={18} />
            </button>
            <span className="topbar-context">
              <span className="topbar-dot" aria-hidden="true" />
              <span>SRMS Academic Portal</span>
            </span>
          </div>

          <div className="topbar-right">
            <ThemeToggle compact />

            {user.role === "Student" ? (
              <Link
                to="/student/profile"
                className="topbar-user"
                title="View my student profile"
              >
                <span className="topbar-avatar" aria-hidden="true">
                  {initials}
                </span>
                <span className="topbar-user-text">
                  <span className="topbar-user-name">{user.username}</span>
                  <span className="topbar-user-role">
                    {user.role} &middot; {user.clearanceLabel}
                  </span>
                </span>
              </Link>
            ) : (
              <div className="topbar-user">
                <span className="topbar-avatar" aria-hidden="true">
                  {initials}
                </span>
                <span className="topbar-user-text">
                  <span className="topbar-user-name">{user.username}</span>
                  <span className="topbar-user-role">
                    {user.role} &middot; {user.clearanceLabel}
                  </span>
                </span>
              </div>
            )}
          </div>
        </header>

        <main className="shell-main" key={location.pathname}>
          <Outlet />
        </main>
      </div>
    </div>
  );
}
