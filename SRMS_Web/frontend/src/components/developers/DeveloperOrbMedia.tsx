import { useEffect, useState } from "react";

interface DeveloperOrbMediaProps {
  photoUrl?: string;
  initial: string;
  alt: string;
  imgClassName: string;
  initialClassName: string;
}

/**
 * Renders a verified developer portrait inside an orb or avatar pill,
 * falling back cleanly to a stylized initial if no photo is supplied or loading fails.
 */
export function DeveloperOrbMedia({
  photoUrl,
  initial,
  alt,
  imgClassName,
  initialClassName,
}: DeveloperOrbMediaProps) {
  const [hasError, setHasError] = useState(false);

  useEffect(() => {
    setHasError(false);
  }, [photoUrl]);

  if (photoUrl && !hasError) {
    return (
      <img
        src={photoUrl}
        alt={alt}
        className={imgClassName}
        loading="eager"
        decoding="async"
        draggable={false}
        onError={() => setHasError(true)}
      />
    );
  }

  return <span className={initialClassName}>{initial}</span>;
}
