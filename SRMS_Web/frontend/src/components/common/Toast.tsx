interface ToastProps {
  message: string;
  tone?: "success" | "error";
  onDismiss: () => void;
}

export function Toast({
  message,
  tone = "success",
  onDismiss,
}: ToastProps) {
  return (
    <div
      className={`toast toast--${tone}`}
      role="status"
      aria-live="polite"
    >
      <span>{message}</span>
      <button
        type="button"
        className="toast-close"
        onClick={onDismiss}
        aria-label="Dismiss notification"
      >
        &times;
      </button>
    </div>
  );
}
