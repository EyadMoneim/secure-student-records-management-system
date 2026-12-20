export interface BarDatum {
  label: string;
  value: number;
  displayValue?: string;
}

interface BarChartCardProps {
  title: string;
  items: BarDatum[];
  maxValue?: number;
  unit?: string;
  emptyMessage?: string;
  accent?: "dark" | "mint";
}

export function BarChartCard({
  title,
  items,
  maxValue = 100,
  unit = "",
  emptyMessage = "No data available.",
  accent = "dark",
}: BarChartCardProps) {
  const effectiveMax = Math.max(
    maxValue,
    ...items.map((item) => item.value),
    1
  );

  return (
    <section className="status-card chart-card">
      <h2 className="section-heading">{title}</h2>
      {items.length === 0 ? (
        <div className="empty-state-box" style={{ marginTop: 12 }}>
          <p className="empty-state-text">{emptyMessage}</p>
        </div>
      ) : (
        <div className="bar-list">
          {items.map((item, idx) => {
            const widthPct = Math.max(
              0,
              Math.min(100, Math.round((item.value / effectiveMax) * 100))
            );
            return (
              <div key={item.label} className="bar-row">
                <div className="bar-row-header">
                  <span className="bar-label">{item.label}</span>
                  <span className="bar-value">
                    {item.displayValue ?? `${item.value}${unit}`}
                  </span>
                </div>
                <div className="bar-track" aria-hidden="true">
                  <div
                    className={
                      accent === "mint"
                        ? "bar-fill bar-fill--mint"
                        : "bar-fill"
                    }
                    style={{
                      width: `${widthPct}%`,
                      animationDelay: `${idx * 45}ms`,
                    }}
                  />
                </div>
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}
