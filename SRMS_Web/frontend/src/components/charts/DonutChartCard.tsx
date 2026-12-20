import { useEffect, useState } from "react";

export interface DonutSlice {
  label: string;
  value: number;
  color: string;
}

interface DonutChartCardProps {
  title: string;
  slices: DonutSlice[];
  centerLabel: string;
  emptyMessage?: string;
}

export function DonutChartCard({
  title,
  slices,
  centerLabel,
  emptyMessage = "No sessions recorded yet.",
}: DonutChartCardProps) {
  const [ready, setReady] = useState(false);

  useEffect(() => {
    const id = window.requestAnimationFrame(() => setReady(true));
    return () => window.cancelAnimationFrame(id);
  }, []);

  const total = slices.reduce((sum, slice) => sum + slice.value, 0);
  const radius = 50;
  const circumference = 2 * Math.PI * radius;

  let cumulativeOffset = 0;

  return (
    <section className="status-card chart-card">
      <h2 className="section-heading">{title}</h2>
      {total === 0 ? (
        <div className="empty-state-box" style={{ marginTop: 12 }}>
          <p className="empty-state-text">{emptyMessage}</p>
        </div>
      ) : (
        <div className="donut-layout">
          <svg
            width="136"
            height="136"
            viewBox="0 0 136 136"
            className="donut-svg"
            role="img"
            aria-label={`${title}: ${total} ${centerLabel}`}
          >
            <circle
              cx="68"
              cy="68"
              r={radius}
              fill="none"
              stroke="var(--srms-chart-track)"
              strokeWidth="15"
            />
            {slices.map((slice) => {
              if (slice.value <= 0) {
                return null;
              }
              const segmentLength = (slice.value / total) * circumference;
              const dashArray = ready
                ? `${segmentLength} ${circumference - segmentLength}`
                : `0 ${circumference}`;
              const dashOffset = -cumulativeOffset;
              cumulativeOffset += segmentLength;
              return (
                <circle
                  key={slice.label}
                  cx="68"
                  cy="68"
                  r={radius}
                  fill="none"
                  stroke={slice.color}
                  strokeWidth="15"
                  strokeDasharray={dashArray}
                  strokeDashoffset={dashOffset}
                  transform="rotate(-90 68 68)"
                  style={{
                    transition:
                      "stroke-dasharray 640ms cubic-bezier(0.22, 1, 0.36, 1)",
                  }}
                />
              );
            })}
            <text
              x="68"
              y="66"
              textAnchor="middle"
              className="donut-center-value"
            >
              {total}
            </text>
            <text
              x="68"
              y="83"
              textAnchor="middle"
              className="donut-center-label"
            >
              {centerLabel}
            </text>
          </svg>

          <ul className="donut-legend">
            {slices.map((slice) => (
              <li key={slice.label} className="donut-legend-item">
                <span
                  className="donut-swatch"
                  style={{ backgroundColor: slice.color }}
                  aria-hidden="true"
                />
                <span className="donut-legend-label">{slice.label}</span>
                <span className="donut-legend-value">{slice.value}</span>
              </li>
            ))}
          </ul>
        </div>
      )}
    </section>
  );
}
