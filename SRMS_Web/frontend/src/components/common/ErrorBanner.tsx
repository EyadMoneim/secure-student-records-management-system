import { AlertCircleIcon } from "./Icons";

interface ErrorBannerProps {
  message: string;
  onRetry?: () => void;
}

export function ErrorBanner({ message, onRetry }: ErrorBannerProps) {
  return (
    <div className="error-banner" role="alert">
      <div className="error-banner-left">
        <AlertCircleIcon width={18} height={18} />
        <span>{message}</span>
      </div>
      {onRetry && (
        <button type="button" className="secondary-button button-sm" onClick={onRetry}>
          Try again
        </button>
      )}
    </div>
  );
}
