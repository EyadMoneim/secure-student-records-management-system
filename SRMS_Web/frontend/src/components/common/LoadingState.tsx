interface LoadingStateProps {
  message?: string;
  variant?: "dashboard" | "table" | "cards" | "profile";
}

export function LoadingState({
  message = "Loading...",
  variant = "dashboard",
}: LoadingStateProps) {
  return (
    <div className="skeleton-wrap" role="status" aria-live="polite">
      <span className="sr-only">{message}</span>

      {variant === "table" && (
        <>
          <div className="skeleton-block skeleton-table-row" />
          <div className="skeleton-block skeleton-table-row" />
          <div className="skeleton-block skeleton-table-row" />
          <div className="skeleton-block skeleton-table-row" />
        </>
      )}

      {variant === "cards" && (
        <div className="skeleton-grid-4">
          <div className="skeleton-block skeleton-panel" />
          <div className="skeleton-block skeleton-panel" />
          <div className="skeleton-block skeleton-panel" />
          <div className="skeleton-block skeleton-panel" />
        </div>
      )}

      {variant === "profile" && (
        <div className="skeleton-grid-2">
          <div className="skeleton-block skeleton-panel" />
          <div className="skeleton-block skeleton-panel" />
        </div>
      )}

      {variant === "dashboard" && (
        <>
          <div className="skeleton-block skeleton-hero" />
          <div className="skeleton-grid-4">
            <div className="skeleton-block skeleton-card" />
            <div className="skeleton-block skeleton-card" />
            <div className="skeleton-block skeleton-card" />
            <div className="skeleton-block skeleton-card" />
          </div>
          <div className="skeleton-grid-2">
            <div className="skeleton-block skeleton-panel" />
            <div className="skeleton-block skeleton-panel" />
          </div>
        </>
      )}
    </div>
  );
}
