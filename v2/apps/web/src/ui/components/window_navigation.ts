/** Window navigation: shell router binding and pending per-kind subject/section (`navigation` channel). */

import { useSyncExternalStore } from "react";
import { navigationChannel } from "./window_channels.js";
import {
  clearAllPendingWindowNav, deletePendingWindowNav, getPendingWindowSection, getPendingWindowSubject,
  setPendingWindowNav,
} from "./window_cache.js";
import { normalizeWindowSubject } from "./window_runtime_helpers.js";

let sharedNavHandler: ((kind: string, subject: string, section: string) => void) | null = null;
let clickResetInstalled = false;
let inNavigateCall = false;

/** Registers the shell's direct navigation router (preserves per-frame `subject`/`section` in history). */
export function bindWindowNavigation(
  handler: ((kind: string, subject: string, section: string) => void) | null,
): void {
  sharedNavHandler = handler;
}

/** Returns true while a shell router is bound; it may still refuse a navigation behind a blocking surface. */
export function hasWindowNavigationHandler(): boolean { return sharedNavHandler !== null; }

/** Drops a pending subject when the player opens a window from its own launcher button. */
export function installLauncherClickReset(): void {
  if (clickResetInstalled || typeof document === "undefined") return;
  clickResetInstalled = true;
  document.addEventListener(
    "click",
    (ev: MouseEvent) => {
      if (inNavigateCall || !(ev.target instanceof Element)) return;
      if (ev.target.closest('[data-testid="player-portrait-dock"]') !== null) {
        clearWindowSubject("character");
        return;
      }
      const launcherBtn = ev.target.closest<HTMLElement>('[data-testid^="btn-open-window-"]');
      const testId = launcherBtn?.getAttribute("data-testid") ?? "";
      if (testId.startsWith("btn-open-window-")) clearWindowSubject(testId.slice("btn-open-window-".length));
    },
    { capture: true },
  );
}

/** Resolves a route's active subject, honoring `WindowHost` props first then pending nav state. */
export function useResolvedSubject(kind: string, propSubject: string): string {
  const getPending = (): string => getPendingWindowSubject(kind);
  const pending = useSyncExternalStore(navigationChannel.subscribe, getPending, getPending);
  const raw = propSubject.trim();
  return normalizeWindowSubject(raw.length > 0 ? raw : pending);
}

/** Resolves a route's active section, honoring `WindowHost` props first then pending nav state. */
export function useResolvedSection(kind: string, propSection: string): string {
  const getPending = (): string => getPendingWindowSection(kind);
  const pending = useSyncExternalStore(navigationChannel.subscribe, getPending, getPending);
  const raw = propSection.trim();
  return raw.length > 0 ? raw : pending;
}

/** Clears any pending subject/section stored for `kind` so future opens reset to default. */
export function clearWindowSubject(kind: string): void {
  if (deletePendingWindowNav(kind.trim())) navigationChannel.emit();
}

/** Clears all pending subjects/sections (e.g. on Back/Forward/Close so stale subjects never leak). */
export function clearAllWindowSubjects(): void {
  if (clearAllPendingWindowNav()) navigationChannel.emit();
}

/** Pushes a window/full-screen/overlay directly via shell router (keeping per-entry history subjects). */
export function navigateToWindow(kind: string, subject = "", section = ""): void {
  const cleanKind = kind.trim();
  const cleanSubject = normalizeWindowSubject(subject);
  const cleanSection = section.trim();
  if (sharedNavHandler !== null) {
    clearWindowSubject(cleanKind);
    sharedNavHandler(cleanKind, cleanSubject, cleanSection);
    return;
  }
  setPendingWindowNav(cleanKind, cleanSubject, cleanSection);
  navigationChannel.emit();
  if (typeof document === "undefined") return;
  if (typeof window !== "undefined") {
    const evt = new CustomEvent("ttd:navigate-window", {
      detail: { kind: cleanKind, subject: cleanSubject, section: cleanSection },
      cancelable: true,
    });
    if (!window.dispatchEvent(evt)) return;
  }
  const btn = document.querySelector<HTMLButtonElement>(`[data-testid="btn-open-window-${cleanKind}"]`);
  if (btn !== null) {
    inNavigateCall = true;
    try { btn.click(); } finally { inNavigateCall = false; }
  }
}
