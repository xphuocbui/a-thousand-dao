/**
 * Pure helper predicates for `use_shell_hotkeys.ts` (`RC16-8A-P1-02`).
 * Kept as a lane-private sibling helper to keep `use_shell_hotkeys.ts` well below 600 LOC.
 */

import type { ObserverClockSpeed } from "./ObserverHudSuite.js";

const INTERACTIVE_ROLES = new Set([
  "button",
  "menuitem",
  "menuitemcheckbox",
  "menuitemradio",
  "tab",
  "row",
  "checkbox",
  "switch",
  "option",
  "radio",
  "slider",
]);

/** Returns true when `el` is an interactive control that natively consumes `Enter` or `Space`. */
export function isInteractiveActionTarget(el: Element | null): boolean {
  if (el === null) return false;
  if (
    el instanceof HTMLButtonElement ||
    el instanceof HTMLAnchorElement ||
    el instanceof HTMLSelectElement ||
    el instanceof HTMLInputElement ||
    el instanceof HTMLTextAreaElement
  ) {
    return true;
  }
  const role = el.getAttribute("role");
  if (role !== null && INTERACTIVE_ROLES.has(role.toLowerCase())) {
    return true;
  }
  return el.closest('[role="button"], [role="menuitem"], [role="tab"], [role="row"]') !== null;
}

/** Returns true when any transient HUD popover/banner is open on top of the campaign map. */
export function isTransientHudSurfaceOpen(): boolean {
  if (typeof document === "undefined") return false;
  return (
    document.querySelector(
      '[data-testid="season-pause-banner"], [data-testid="season-pause-banner-pill"], [data-testid="observer-watchlist-popover"]',
    ) !== null
  );
}

/** Returns true when ONLY the Observer Watchlist popover is open (allowing `O` to toggle it closed). */
export function isOnlyObserverWatchlistOpen(): boolean {
  if (typeof document === "undefined") return false;
  const hasPause =
    document.querySelector(
      '[data-testid="season-pause-banner"], [data-testid="season-pause-banner-pill"]',
    ) !== null;
  if (hasPause) return false;
  return document.querySelector('[data-testid="observer-watchlist-popover"]') !== null;
}

/** Cancelable request sent before a full screen handles Escape, so a docked popover above it closes first. */
export const HUD_CHROME_ESC_UNWIND_EVENT = "ttd:hud-chrome-esc-unwind";

/** Dispatches a cancelable full-screen Escape unwind request for non-fight screens (`IC-W16-M4-INT-01`). */
export function tryUnwindFullScreenSubModal(): boolean {
  if (typeof window === "undefined") return false;
  // A popover docked in the live top bar paints above the full screen, so it closes first (`T-107`).
  if (!window.dispatchEvent(new CustomEvent(HUD_CHROME_ESC_UNWIND_EVENT, { cancelable: true }))) return true;
  const unwindEv = new CustomEvent("ttd:fullscreen-esc-unwind", { cancelable: true });
  window.dispatchEvent(unwindEv);
  return unwindEv.defaultPrevented;
}

export type ObserverHotkeyAction =
  | { readonly type: "speed"; readonly speed: ObserverClockSpeed }
  | { readonly type: "step" }
  | { readonly type: "toggle_run" }
  | { readonly type: "cycle_spotlight"; readonly reverse?: boolean }
  | { readonly type: "toggle_watchlist" }
  | { readonly type: "open_finder" };

/** Dispatches an observer map hotkey action to `HudOverlaysMount` (`RC19-8A-01`). */
export function dispatchObserverHotkey(action: ObserverHotkeyAction): void {
  if (typeof window !== "undefined") {
    window.dispatchEvent(new CustomEvent("ttd:observer-hotkey", { detail: action }));
  }
}

/** Maps v1 Observer Mode campaign-map hotkeys (`1`/`2`/`3`/`.`/`]`/`Shift+]`/`O`/`F`, `map_screen.gd:20225-20254`). */
export function resolveObserverMapHotkey(
  key: string,
  letterHotkeys: boolean,
  shiftKey = false,
): ObserverHotkeyAction | null {
  if (key === "1") return { type: "speed", speed: "1x" };
  if (key === "2") return { type: "speed", speed: "4x" };
  if (key === "3") return { type: "speed", speed: "10x" };
  if (key === ".") return { type: "step" };
  if (key === "]" || key === "}") {
    return { type: "cycle_spotlight", reverse: shiftKey || key === "}" };
  }
  if (letterHotkeys) {
    const lk = key.toLowerCase();
    if (lk === "o") return { type: "toggle_watchlist" };
    if (lk === "f") return { type: "open_finder" };
  }
  return null;
}
