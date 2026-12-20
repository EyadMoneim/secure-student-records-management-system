import type { AttendanceTrendPoint } from "../../types/domain";

interface TrendChartCardProps {
  title: string;
  points: AttendanceTrendPoint[];
  emptyMessage?: string;
}

export function TrendChartCard({
  title,
  points,
  emptyMessage = "No attendance sessions recorded in the last 30 days.",
}: TrendChartCardProps) {
  const width = 440;
  const height = 166;
  const padX = 32;
  const padY = 20;
  const plotW = width - padX * 2;
  const plotH = height - padY * 2;

  const coords = points.map((pt, index) => {
    const x =
      points.length === 1
        ? padX + plotW / 2
        : padX + (index / (points.length - 1)) * plotW;
    const y =
      padY +
      plotH -
      (Math.max(0, Math.min(100, pt.attendanceRate)) / 100) * plotH;
    return { x, y, pt };
  });

  const polylinePoints = coords.map((c) => `${c.x},${c.y}`).join(" ");
  const areaPoints =
    coords.length > 1
      ? `${coords[0].x},${padY + plotH} ${polylinePoints} ${coords[coords.length - 1].x},${padY + plotH}`
      : "";

  return (
    <section className="status-card chart-card">
      <h2 className="section-heading">{title}</h2>
      {points.length === 0 ? (
        <div className="empty-state-box" style={{ marginTop: 12 }}>
          <p className="empty-state-text">{emptyMessage}</p>
        </div>
      ) : (
        <div className="trend-wrap">
          <svg
            viewBox={`0 0 ${width} ${height}`}
            className="trend-svg"
            role="img"
            aria-label={`${title}: ${points.length} session(s)`}
          >
            <defs>
              <linearGradient id="srmsTrendFill" x1="0" y1="0" x2="0" y2="1">
                <stop offset="0%" stopColor="var(--srms-chart-mint)" stopOpacity="0.22" />
                <stop offset="100%" stopColor="var(--srms-chart-mint)" stopOpacity="0.01" />
              </linearGradient>
            </defs>

            {[0, 50, 100].map((pct) => {
              const y = padY + plotH - (pct / 100) * plotH;
              return (
                <g key={pct}>
                  <line
                    x1={padX}
                    y1={y}
                    x2={width - padX}
                    y2={y}
                    stroke="var(--srms-border)"
                    strokeDasharray="3 4"
                  />
                  <text x={2} y={y + 4} className="trend-axis-label">
                    {pct}%
                  </text>
                </g>
              );
            })}

            {coords.length > 1 && (
              <>
                <polygon points={areaPoints} fill="url(#srmsTrendFill)" />
                <polyline
                  fill="none"
                  stroke="var(--srms-chart-dark)"
                  strokeWidth="2.6"
                  strokeLinejoin="round"
                  strokeLinecap="round"
                  points={polylinePoints}
                  className="trend-line-anim"
                />
              </>
            )}

            {coords.map(({ x, y, pt }) => (
              <g key={pt.date}>
                <circle
                  cx={x}
                  cy={y}
                  r="4.5"
                  fill="var(--color-course-database-bg)"
                  stroke="var(--srms-chart-dark)"
                  strokeWidth="2.2"
                >
                  <title>{`${pt.date}: ${pt.presentCount}/${pt.recordedCount} (${pt.attendanceRate}%)`}</title>
                </circle>
              </g>
            ))}
          </svg>

          <ul className="trend-caption-list">
            {points.slice(-6).map((pt) => (
              <li key={pt.date} className="trend-caption-item">
                <span>{pt.label}</span>
                <strong>{pt.attendanceRate}%</strong>
                <span className="trend-caption-sub">
                  ({pt.presentCount}/{pt.recordedCount})
                </span>
              </li>
            ))}
          </ul>
        </div>
      )}
    </section>
  );
}
