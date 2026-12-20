import { useEffect, useState, type ReactNode } from "react";

export interface DarkMiniBar {
  label: string;
  value: number;
  highlight?: boolean;
}

export interface DarkKpiRingSlot {
  kind: "ring";
  label: string;
  percent: number;
  headline: string;
  sublabel: string;
}

export interface DarkKpiBarsSlot {
  kind: "bars";
  label: string;
  items: DarkMiniBar[];
  emptyText?: string;
}

export interface DarkKpiMetricSlot {
  kind: "metric";
  label: string;
  value: string;
  sublabel: string;
  icon?: ReactNode;
  orbTone?: "mint" | "cream" | "lavender";
}

export type DarkKpiSlot =
  | DarkKpiRingSlot
  | DarkKpiBarsSlot
  | DarkKpiMetricSlot;

interface DarkKpiStripProps {
  slots: [DarkKpiSlot, DarkKpiSlot, DarkKpiSlot];
}

export function DarkKpiStrip({ slots }: DarkKpiStripProps) {
  const [mounted, setMounted] = useState(false);

  useEffect(() => {
    const id = window.requestAnimationFrame(() => setMounted(true));
    return () => window.cancelAnimationFrame(id);
  }, []);

  return (
    <section className="dark-kpi-strip" aria-label="Key academic metrics">
      {slots.map((slot, idx) => {
        if (slot.kind === "ring") {
          const clamped = Math.max(0, Math.min(100, slot.percent));
          const radius = 24;
          const circumference = 2 * Math.PI * radius;
          const targetOffset = circumference * (1 - clamped / 100);

          return (
            <div key={idx} className="dark-kpi-slot">
              <span className="dark-kpi-label">{slot.label}</span>
              <div className="dark-kpi-ring-row">
                <svg
                  className="dark-kpi-ring-svg"
                  viewBox="0 0 62 62"
                  aria-hidden="true"
                >
                  <circle
                    cx="31"
                    cy="31"
                    r={radius}
                    fill="none"
                    stroke="rgba(255, 255, 255, 0.14)"
                    strokeWidth="6.5"
                  />
                  <circle
                    cx="31"
                    cy="31"
                    r={radius}
                    fill="none"
                    stroke="#ffffff"
                    strokeWidth="6.5"
                    strokeLinecap="round"
                    strokeDasharray={circumference}
                    strokeDashoffset={mounted ? targetOffset : circumference}
                    transform="rotate(-90 31 31)"
                    className="dark-kpi-ring-arc"
                  />
                </svg>
                <div>
                  <div className="dark-kpi-big-value">{slot.headline}</div>
                  <div className="dark-kpi-sub">{slot.sublabel}</div>
                </div>
              </div>
            </div>
          );
        }

        if (slot.kind === "bars") {
          const maxVal = Math.max(...slot.items.map((item) => item.value), 1);
          return (
            <div key={idx} className="dark-kpi-slot">
              <span className="dark-kpi-label">{slot.label}</span>
              {slot.items.length === 0 ? (
                <div className="dark-kpi-sub">
                  {slot.emptyText ?? "No records yet."}
                </div>
              ) : (
                <div className="dark-kpi-bars" role="list">
                  {slot.items.slice(0, 7).map((item) => {
                    const pct = Math.max(
                      12,
                      Math.round((item.value / maxVal) * 100)
                    );
                    return (
                      <div
                        key={item.label}
                        className="dark-kpi-bar-col"
                        role="listitem"
                        title={`${item.label}: ${item.value}`}
                      >
                        <div className="dark-kpi-bar-track">
                          <div
                            className={
                              item.highlight
                                ? "dark-kpi-bar-fill dark-kpi-bar-fill--accent"
                                : "dark-kpi-bar-fill"
                            }
                            style={{ height: mounted ? `${pct}%` : "10%" }}
                          />
                        </div>
                        <span className="dark-kpi-bar-label">{item.label}</span>
                      </div>
                    );
                  })}
                </div>
              )}
            </div>
          );
        }

        const orbToneClass =
          slot.orbTone === "cream"
            ? "dark-kpi-badge-orb dark-kpi-badge-orb--cream"
            : slot.orbTone === "lavender"
              ? "dark-kpi-badge-orb dark-kpi-badge-orb--lavender"
              : "dark-kpi-badge-orb";

        return (
          <div key={idx} className="dark-kpi-slot">
            <span className="dark-kpi-label">{slot.label}</span>
            <div className="dark-kpi-accent-row">
              <div>
                <div className="dark-kpi-big-value">{slot.value}</div>
                <div className="dark-kpi-sub">{slot.sublabel}</div>
              </div>
              {slot.icon && (
                <div className={orbToneClass} aria-hidden="true">
                  {slot.icon}
                </div>
              )}
            </div>
          </div>
        );
      })}
    </section>
  );
}
