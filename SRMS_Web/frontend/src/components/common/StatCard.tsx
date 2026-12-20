import { useEffect, useState, type ReactNode } from "react";

export type StatSurface = "white" | "mint" | "lavender" | "cream" | "dark";

interface StatCardProps {
  label: string;
  value: string;
  note: string;
  tone?: "navy" | "gold" | "terracotta";
  surface?: StatSurface;
  icon?: ReactNode;
}

function useAnimatedValue(rawValue: string): string {
  const [display, setDisplay] = useState(rawValue);

  useEffect(() => {
    const match = rawValue.match(/^(\d+(?:\.\d+)?)(%?)$/);
    if (!match) {
      setDisplay(rawValue);
      return;
    }

    const reducedMotion = window.matchMedia(
      "(prefers-reduced-motion: reduce)"
    ).matches;
    if (reducedMotion) {
      setDisplay(rawValue);
      return;
    }

    const target = Number(match[1]);
    const suffix = match[2] ?? "";
    const decimals = match[1].includes(".")
      ? match[1].split(".")[1].length
      : 0;

    if (!Number.isFinite(target) || target === 0) {
      setDisplay(rawValue);
      return;
    }

    let rafId = 0;
    const duration = 520;
    const start = performance.now();

    const step = (now: number) => {
      const progress = Math.min(1, (now - start) / duration);
      const eased = 1 - Math.pow(1 - progress, 3);
      const current = target * eased;
      setDisplay(`${current.toFixed(decimals)}${suffix}`);
      if (progress < 1) {
        rafId = window.requestAnimationFrame(step);
      } else {
        setDisplay(rawValue);
      }
    };

    rafId = window.requestAnimationFrame(step);
    return () => window.cancelAnimationFrame(rafId);
  }, [rawValue]);

  return display;
}

export function StatCard({
  label,
  value,
  note,
  tone = "navy",
  surface = "white",
  icon,
}: StatCardProps) {
  const animatedValue = useAnimatedValue(value);
  const surfaceClass =
    surface === "white" ? "stat-card" : `stat-card stat-card--${surface}`;
  const valueToneClass =
    surface === "white" ? `stat-value stat-value--${tone}` : "stat-value";

  return (
    <div className={surfaceClass}>
      <div className="stat-card-top">
        <div className="stat-label">{label}</div>
        {icon && <span className="stat-icon">{icon}</span>}
      </div>
      <div className={valueToneClass}>{animatedValue}</div>
      <div className="stat-note">{note}</div>
    </div>
  );
}
