import { useState } from "react";
import { LockIcon } from "./Icons";

interface SecretBannerProps {
  message?: string;
}

/**
 * Flow-control UI deterrent for SECRET panels (mirrors ExportGuard.cs & preview.py).
 * Note: Browser-side copy/export blocking is strictly a UI deterrent, not a
 * security boundary against user inspection via DevTools or network responses.
 */
export function SecretBanner({
  message = "SECRET — classified academic records. Copying and export are disabled in the UI.",
}: SecretBannerProps) {
  const [modalOpen, setModalOpen] = useState(false);

  return (
    <>
      <div className="secret-banner">
        <div className="secret-banner-left">
          <span className="secret-banner-icon" aria-hidden="true">
            <LockIcon width={16} height={16} />
          </span>
          <span className="secret-banner-text">{message}</span>
        </div>
        <button
          type="button"
          className="secondary-button button-sm"
          onClick={() => setModalOpen(true)}
        >
          Export
        </button>
      </div>

      {modalOpen && (
        <div
          className="modal-backdrop"
          role="dialog"
          aria-modal="true"
          aria-labelledby="export-blocked-title"
          onClick={(e) => {
            if (e.target === e.currentTarget) setModalOpen(false);
          }}
        >
          <div className="modal-card">
            <h3 id="export-blocked-title" className="section-heading">
              Export blocked
            </h3>
            <p className="card-description" style={{ marginBottom: 0 }}>
              This information is classified <strong>SECRET</strong> and has no
              export, download, or print workflow in SRMS.
            </p>
            <div className="modal-actions">
              <button
                type="button"
                className="primary-button"
                onClick={() => setModalOpen(false)}
              >
                OK
              </button>
            </div>
          </div>
        </div>
      )}
    </>
  );
}
