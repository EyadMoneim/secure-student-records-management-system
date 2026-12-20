export type BadgeVariant =
  | "success"
  | "warning"
  | "danger"
  | "neutral"
  | "dark";

interface StatusBadgeProps {
  label: string;
  variant?: BadgeVariant;
}

export function StatusBadge({ label, variant = "neutral" }: StatusBadgeProps) {
  return (
    <span className={`status-pill status-pill--${variant}`}>{label}</span>
  );
}
