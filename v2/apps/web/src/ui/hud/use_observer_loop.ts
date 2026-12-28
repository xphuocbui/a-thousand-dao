/**
 * Recursive Formula-A auto-advance loop hook extracted from `App.tsx` (`RC508-P1-04`).
 * Ensures slow seasons never collide or terminate on transient `busy`.
 */

import { useEffect, useRef, type MutableRefObject } from "react";
import { SPEED_INTERVAL_MS } from "../shell/shell_host_helpers.js";
import type { ObserverSpeed } from "../turn/TurnControls.js";

export interface UseObserverAutoAdvanceOptions {
  readonly observerRunning: boolean;
  readonly activeSpeed: ObserverSpeed;
  readonly busyRef: MutableRefObject<boolean>;
  readonly canAutoAdvanceRef: MutableRefObject<boolean>;
  readonly onNextSeason: () => Promise<"ok" | "busy" | "stopped">;
}

/** Drives post-completion recursive season ticking while observer auto-run is enabled. */
export function useObserverAutoAdvance({
  observerRunning,
  activeSpeed,
  busyRef,
  canAutoAdvanceRef,
  onNextSeason,
}: UseObserverAutoAdvanceOptions): void {
  const nextSeasonRef = useRef(onNextSeason);
  nextSeasonRef.current = onNextSeason;
  const speedRef = useRef(activeSpeed);
  speedRef.current = activeSpeed;

  useEffect(() => {
    if (!observerRunning) return undefined;
    let cancelled = false;
    let timerId: number | null = null;
    const schedule = (delayMs: number): void => {
      timerId = window.setTimeout(async () => {
        if (cancelled) return;
        const pauseBannerOpen =
          document.querySelector(
            '[data-testid="season-pause-banner"], [data-testid="season-pause-banner-pill"]',
          ) !== null;
        if (!canAutoAdvanceRef.current || busyRef.current || pauseBannerOpen) {
          schedule(120);
          return;
        }
        const t0 = performance.now();
        const res = await nextSeasonRef.current();
        if (cancelled || res === "stopped") return;
        const target = SPEED_INTERVAL_MS[speedRef.current] ?? 1200;
        const elapsed = performance.now() - t0;
        const nextDelay = res === "busy" ? 120 : Math.max(16, Math.round(target - elapsed));
        schedule(nextDelay);
      }, delayMs);
    };
    schedule(Math.max(16, SPEED_INTERVAL_MS[activeSpeed] ?? 1200));
    return () => {
      cancelled = true;
      if (timerId !== null) window.clearTimeout(timerId);
    };
  }, [activeSpeed, busyRef, canAutoAdvanceRef, observerRunning]);
}
