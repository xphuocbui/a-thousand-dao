/**
 * Effective reduced-motion helper shared across Wave 13 8B FX windows (`RC608-P2-22`, `IC-M4-04`).
 *
 * Strictly ORs OS `prefers-reduced-motion: reduce` with `settings.reduced_motion` so that
 * accessibility preferences are never overridden by a `false` saved setting.
 */

import { useEffect, useState } from "react";

/** Reads the current OS `prefers-reduced-motion: reduce` media query safely (Node/SSR-safe). */
export function readOsReducedMotion(): boolean {
  if (typeof window === "undefined" || typeof window.matchMedia !== "function") {
    return false;
  }
  return window.matchMedia("(prefers-reduced-motion: reduce)").matches;
}

/** Pure combiner: effective reduced motion is true if EITHER OS or saved setting requests it. */
export function combineReducedMotion(
  settingsReducedMotion: boolean | null | undefined,
  osReducedMotion: boolean,
): boolean {
  return osReducedMotion || settingsReducedMotion === true;
}

/** Reactive hook subscribing to OS `prefers-reduced-motion` changes and ORing with settings. */
export function useEffectiveReducedMotion(
  settingsReducedMotion: boolean | null | undefined,
): boolean {
  const [osReduced, setOsReduced] = useState<boolean>(readOsReducedMotion);

  useEffect(() => {
    if (typeof window === "undefined" || typeof window.matchMedia !== "function") {
      return undefined;
    }
    const mq = window.matchMedia("(prefers-reduced-motion: reduce)");
    setOsReduced(mq.matches);
    const onChange = (ev: MediaQueryListEvent): void => setOsReduced(ev.matches);
    if (typeof mq.addEventListener === "function") {
      mq.addEventListener("change", onChange);
      return () => mq.removeEventListener("change", onChange);
    }
    return undefined;
  }, []);

  return combineReducedMotion(settingsReducedMotion, osReduced);
}
