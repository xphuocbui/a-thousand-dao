/**
 * Shared layout & camera-follow state for the docked Observer chrome (`T-075` / `T-078` / `T-079`).
 *
 * The World Pulse dock, the Spotlight Strip and the God Mode drawer are mounted by different owners, yet they
 * must agree on two things: where the pulse dock ends (so the drawer never covers it) and which cultivator the
 * camera follows (one owner, so two follow loops never fight over the camera).
 */

import { useSyncExternalStore } from "react";

export const GOD_DRAWER_WIDTH_PX = 340;
export const GOD_DRAWER_GAP_PX = 8;
/** Below this width the pulse dock folds to its tab while the God Mode drawer is open. */
export const DUAL_DOCK_MIN_WIDTH_PX = 1540;

const PULSE_DOCK_WIDTH_PX = 340;
const PULSE_DOCK_RAIL_GAP_PX = 24;
const DEFAULT_RAIL_WIDTH_PX = 222;
const VIEWPORT_MARGIN_PX = 12;

export interface ObserverDockSnapshot {
  /** Left edge of the pulse dock (or of its folded tab) in viewport px; `null` while it is not mounted. */
  readonly pulseLeftPx: number | null;
  readonly godDrawerOpen: boolean;
  readonly followedPid: string;
}

const EMPTY: ObserverDockSnapshot = { pulseLeftPx: null, godDrawerOpen: false, followedPid: "" };
let snapshot: ObserverDockSnapshot = EMPTY;
let followHandler: ((pid: string) => void) | null = null;
const listeners = new Set<() => void>();

function patch(next: Partial<ObserverDockSnapshot>): void {
  const merged = { ...snapshot, ...next };
  if (
    merged.pulseLeftPx === snapshot.pulseLeftPx &&
    merged.godDrawerOpen === snapshot.godDrawerOpen &&
    merged.followedPid === snapshot.followedPid
  ) return;
  snapshot = merged;
  for (const listener of listeners) listener();
}

function subscribe(listener: () => void): () => void {
  listeners.add(listener);
  return () => { listeners.delete(listener); };
}

export function getObserverDockSnapshot(): ObserverDockSnapshot {
  return snapshot;
}

export function useObserverDock(): ObserverDockSnapshot {
  return useSyncExternalStore(subscribe, getObserverDockSnapshot, getObserverDockSnapshot);
}

export function publishPulseDockLeft(leftPx: number | null): void {
  patch({ pulseLeftPx: leftPx === null ? null : Math.round(leftPx) });
}

export function publishGodDrawerOpen(open: boolean): void {
  patch({ godDrawerOpen: open });
}

/** Registers the shell's camera-follow handler; the returned cleanup only clears its own registration. */
export function registerObserverFollow(followedPid: string, onFollow: (pid: string) => void): () => void {
  followHandler = onFollow;
  patch({ followedPid });
  return () => {
    if (followHandler !== onFollow) return;
    followHandler = null;
    patch({ followedPid: "" });
  };
}

/** Toggles camera follow on `pid` through the shell; false when no Observer shell is mounted. */
export function requestObserverFollow(pid: string): boolean {
  if (followHandler === null || pid.trim().length === 0) return false;
  followHandler(pid.trim());
  return true;
}

export interface GodDrawerDock {
  readonly side: "left" | "right";
  readonly offset: number | string;
}

/**
 * Where the God Mode drawer docks:
 * - spectator fight: left edge, so Fighter B (right column) stays visible
 * - Observer map: just left of the World Pulse dock or of its folded tab
 * - otherwise: beside the icon rail
 */
export function computeGodDrawerDock(opts: {
  readonly viewportWidth: number;
  readonly observerMode: boolean;
  readonly fightOpen: boolean;
  readonly pulseLeftPx: number | null;
}): GodDrawerDock {
  if (opts.fightOpen) return { side: "left", offset: VIEWPORT_MARGIN_PX };
  if (!opts.observerMode) return { side: "right", offset: "calc(var(--ttd-rail-width, 222px) + 12px)" };
  const pulseLeft =
    opts.pulseLeftPx ?? opts.viewportWidth - DEFAULT_RAIL_WIDTH_PX - PULSE_DOCK_RAIL_GAP_PX - PULSE_DOCK_WIDTH_PX;
  const right = opts.viewportWidth - pulseLeft + GOD_DRAWER_GAP_PX;
  const maxRight = Math.max(VIEWPORT_MARGIN_PX, opts.viewportWidth - GOD_DRAWER_WIDTH_PX - VIEWPORT_MARGIN_PX);
  return { side: "right", offset: Math.min(right, maxRight) };
}

/** `bottom` that ends the drawer above the map toolbar where the two cross; `null` when they do not. */
export function computeGodDrawerLift(
  drawer: { readonly left: number; readonly right: number },
  toolbar: { readonly left: number; readonly right: number; readonly top: number; readonly width: number },
  viewportHeight: number,
): number | null {
  if (toolbar.width === 0 || toolbar.right <= drawer.left || toolbar.left >= drawer.right) return null;
  return Math.round(viewportHeight - toolbar.top) + GOD_DRAWER_GAP_PX;
}
