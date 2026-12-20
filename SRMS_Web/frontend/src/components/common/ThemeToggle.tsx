import { useTheme } from "../../context/ThemeContext";
import { MoonIcon, SunIcon } from "./Icons";

interface ThemeToggleProps {
  /** Compact variant omits the text label on smaller viewports. */
  compact?: boolean;
  className?: string;
}

/**
 * Minimal, accessible Sun/Moon theme switcher shared across Login and AppShell.
 */
export function ThemeToggle({ compact = false, className = "" }: ThemeToggleProps) {
  const { theme, toggleTheme } = useTheme();
  const isDark = theme === "dark";
  const nextLabel = isDark ? "Switch to Light Mode" : "Switch to Dark Mode";

  return (
    <button
      type="button"
      className={`theme-toggle${compact ? " theme-toggle--compact" : ""}${className ? ` ${className}` : ""}`}
      onClick={toggleTheme}
      aria-label={nextLabel}
      aria-pressed={isDark}
      title={nextLabel}
    >
      <span className="theme-toggle__icon" aria-hidden="true">
        {isDark ? (
          <SunIcon width={16} height={16} />
        ) : (
          <MoonIcon width={16} height={16} />
        )}
      </span>
      <span className="theme-toggle__label">{isDark ? "Light" : "Dark"}</span>
    </button>
  );
}
