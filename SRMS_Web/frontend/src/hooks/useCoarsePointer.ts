import { useEffect, useState } from "react";

const COARSE_POINTER_QUERY = "(pointer: coarse), (hover: none)";

function readCoarsePointer(): boolean {
  if (typeof window === "undefined" || !window.matchMedia) {
    return false;
  }
  return window.matchMedia(COARSE_POINTER_QUERY).matches;
}

/**
 * Detects touch / coarse-pointer environments so desktop pointer magnetism
 * stays disabled on touch devices.
 */
export function useCoarsePointer(): boolean {
  const [coarse, setCoarse] = useState<boolean>(readCoarsePointer);

  useEffect(() => {
    if (typeof window === "undefined" || !window.matchMedia) {
      return undefined;
    }

    const mediaQuery = window.matchMedia(COARSE_POINTER_QUERY);
    const onChange = (event: MediaQueryListEvent) => {
      setCoarse(event.matches);
    };

    setCoarse(mediaQuery.matches);
    if (typeof mediaQuery.addEventListener === "function") {
      mediaQuery.addEventListener("change", onChange);
      return () => mediaQuery.removeEventListener("change", onChange);
    }

    mediaQuery.addListener(onChange);
    return () => mediaQuery.removeListener(onChange);
  }, []);

  return coarse;
}
