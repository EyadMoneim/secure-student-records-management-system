import type { ReactNode } from "react";

interface HeroBannerProps {
  title: string;
  subtitle: string;
  chip: string;
  action?: ReactNode;
}

export function HeroBanner({ title, subtitle, chip, action }: HeroBannerProps) {
  return (
    <section className="page-header">
      <div>
        <h1 className="page-header-title">{title}</h1>
        <p className="page-header-subtitle">{subtitle}</p>
      </div>
      <div className="header-actions">
        <span className="page-header-chip">
          <span className="page-header-chip-dot" aria-hidden="true" />
          <span>{chip}</span>
        </span>
        {action}
      </div>
    </section>
  );
}
