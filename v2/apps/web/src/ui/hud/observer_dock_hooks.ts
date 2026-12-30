/**
 * Measured layout for the docked Observer panels (`T-079`): the World Pulse dock sits right under the top bar, and
 * the watchlist ends above whatever lies below it.
 */

import { useEffect, useLayoutEffect, useRef, useState, type RefObject } from "react";
import { DUAL_DOCK_MIN_WIDTH_PX, publishPulseDockLeft, useObserverDock } from "./observer_dock_store.js";

const DOCK_TOP_GAP_PX = 8;
/** Bars above the dock. The last two are centred or right-aligned, so they count only where they cross it. */
const TOP_OBSTACLES = ["top-hud-bar", "dev-telemetry-strip", "hud-alert-row", "season-pause-banner"] as const;

export interface EdgeRect {
  readonly left: number;
  readonly right: number;
  readonly bottom: number;
}

/** Lowest edge of the obstacles that share horizontal space with the dock. */
export function lowestObstacleBottom(dock: Pick<EdgeRect, "left" | "right">, obstacles: readonly EdgeRect[]): number {
  return obstacles.reduce((low, r) => (r.right > dock.left && r.left < dock.right ? Math.max(low, r.bottom) : low), 0);
}

export function usePulseDockLayout(rootRef: RefObject<HTMLElement | null>): {
  readonly shiftPx: number;
  readonly foldForGodDrawer: boolean;
} {
  const { godDrawerOpen } = useObserverDock();
  const [shiftPx, setShiftPx] = useState(0);
  const [viewportWidth, setViewportWidth] = useState(() => (typeof window === "undefined" ? 1920 : window.innerWidth));
  const [, setTick] = useState(0);

  useEffect(() => {
    const onResize = (): void => { setViewportWidth(window.innerWidth); setTick((n) => n + 1); };
    window.addEventListener("resize", onResize);
    return () => { window.removeEventListener("resize", onResize); publishPulseDockLeft(null); };
  }, []);

  // No dependency list: the shell re-renders the dock whenever a bar above it appears or goes away.
  useLayoutEffect(() => {
    const el = rootRef.current;
    if (el === null) return;
    const rect = el.getBoundingClientRect();
    if (rect.width === 0) return;
    publishPulseDockLeft(rect.left);
    const obstacles = TOP_OBSTACLES
      .map((id) => document.querySelector(`[data-testid="${id}"]`)?.getBoundingClientRect())
      .filter((r): r is DOMRect => r !== undefined && r.height > 0);
    const next = Math.round(rect.top + shiftPx - lowestObstacleBottom(rect, obstacles) - DOCK_TOP_GAP_PX);
    if (next !== shiftPx) setShiftPx(next);
  });

  return { shiftPx, foldForGodDrawer: godDrawerOpen && viewportWidth < DUAL_DOCK_MIN_WIDTH_PX };
}

/** Panels below the watchlist; both are anchored to the bottom and grow upwards. */
const WATCHLIST_FLOOR_OBSTACLES = ["observer-spotlight-strip", "map-bottom-bar"] as const;
const VIEWPORT_MARGIN_PX = 12;

export interface FloorRect {
  readonly left: number;
  readonly right: number;
  readonly top: number;
  readonly width: number;
  readonly height: number;
}

/** Tallest a popover may be before it touches a visible obstacle below it or the bottom of the screen. */
export function computePopoverMaxHeightPx(
  popover: Pick<FloorRect, "left" | "right" | "top">,
  obstacles: readonly FloorRect[],
  viewportHeight: number,
  gapPx = 8,
  minHeightPx = 180,
): number {
  const floor = obstacles.reduce((low, r) => {
    const below = r.width > 0 && r.height > 0 && r.top > popover.top && r.right > popover.left && r.left < popover.right;
    return below ? Math.min(low, r.top - gapPx) : low;
  }, viewportHeight - VIEWPORT_MARGIN_PX);
  return Math.max(minHeightPx, Math.floor(floor - popover.top));
}

/** Live height limit for the open watchlist; `null` until measured (and in server rendering). */
export function useWatchlistMaxHeight(open: boolean, ref: RefObject<HTMLElement | null>): number | null {
  const [maxHeightPx, setMaxHeightPx] = useState<number | null>(null);
  const observedRef = useRef<{ readonly observer: ResizeObserver; readonly nodes: readonly Element[] } | null>(null);

  const measure = (): readonly Element[] => {
    const el = ref.current;
    if (el === null) return [];
    const nodes = WATCHLIST_FLOOR_OBSTACLES
      .map((id) => document.querySelector(`[data-testid="${id}"]`))
      .filter((node): node is Element => node !== null);
    setMaxHeightPx(computePopoverMaxHeightPx(el.getBoundingClientRect(), nodes.map((n) => n.getBoundingClientRect()), window.innerHeight));
    return nodes;
  };
  const measureRef = useRef(measure);
  measureRef.current = measure;

  // No dependency list: watching someone from the open list adds a card to, or first mounts, the strip below it.
  useLayoutEffect(() => {
    if (!open) return;
    const nodes = measureRef.current();
    const seen = observedRef.current?.nodes ?? [];
    if (typeof ResizeObserver === "undefined" || (nodes.length === seen.length && nodes.every((n, i) => n === seen[i]))) return;
    observedRef.current?.observer.disconnect();
    const observer = new ResizeObserver(() => { measureRef.current(); });
    nodes.forEach((n) => observer.observe(n));
    observedRef.current = { observer, nodes };
  });

  useEffect(() => {
    if (!open) return undefined;
    const onResize = (): void => { measureRef.current(); };
    window.addEventListener("resize", onResize);
    return () => {
      window.removeEventListener("resize", onResize);
      observedRef.current?.observer.disconnect();
      observedRef.current = null;
    };
  }, [open]);

  return maxHeightPx;
}
