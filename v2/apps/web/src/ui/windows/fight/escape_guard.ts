/**
 * Shared bubble-phase Escape guard for 8B full-screen windows & sub-overlays (`RC608-P1-29`).
 *
 * Ensures IME composition (`isComposing` / `keyCode === 229`), focused text inputs,
 * already-handled events, and higher-z shell modals/tooltips are NEVER hijacked.
 */

import { useEffect, useRef } from "react";
import {
  isImeComposingEvent,
  isTextInputActive,
  type FocusElementLike,
  type KeyboardEventLike,
} from "../../input/input_guards.js";

/** Cancelable window event dispatched by `use_shell_hotkeys.ts` before exiting a full screen (`IC-W16-M4-INT-01`). */
export const FULLSCREEN_ESC_UNWIND_EVENT = "ttd:fullscreen-esc-unwind";

const HIGHER_Z_OVERLAY_SELECTOR = [
  '[data-testid="settings-modal"]',
  '[data-testid="overlay-settings_modal"]',
  '[data-testid="overlay-game_menu"]',
  '[data-testid="overlay-title_new_game"]',
  '[data-testid="overlay-event_modal"]',
  '[data-testid="overlay-perk_picker"]',
  '[data-testid="overlay-material_picker"]',
  '[data-testid^="tooltip-card-"]',
].join(", ");

/** Returns true if a shell modal or open tooltip currently covers 8B windows. */
export function isHigherZOverlayOpen(root?: { querySelector(sel: string): unknown } | null): boolean {
  const doc = root ?? (typeof document !== "undefined" ? document : null);
  if (doc === null || typeof doc.querySelector !== "function") return false;
  return doc.querySelector(HIGHER_Z_OVERLAY_SELECTOR) !== null;
}

/**
 * Returns true when an 8B window/popover Escape listener MUST stand down and leave
 * the Escape event untouched for IME, text inputs, or covering higher-z overlays.
 */
export function shouldIgnoreWindowEscape(
  ev: KeyboardEventLike & { readonly defaultPrevented?: boolean },
  activeElement?: FocusElementLike | null,
  root?: { querySelector(sel: string): unknown } | null,
): boolean {
  if (ev.key !== "Escape") return true;
  if (ev.defaultPrevented === true) return true;
  if (isImeComposingEvent(ev)) return true;
  if (isTextInputActive(ev, activeElement)) return true;
  if (isHigherZOverlayOpen(root)) return true;
  return false;
}

/**
 * Subscribes a full-screen sub-modal or armed confirm to `ttd:fullscreen-esc-unwind`
 * (`IC-W16-M4-INT-01`) with a guarded `keydown` fallback for standalone mounts.
 * `handler` returns `true` when it consumed the Escape unwind (preventing exit).
 */
export function useFullScreenEscUnwind(handler: () => boolean, active = true): void {
  const handlerRef = useRef(handler);
  handlerRef.current = handler;

  useEffect(() => {
    if (!active || typeof window === "undefined") return undefined;
    const onUnwind = (ev: Event): void => {
      if (ev.defaultPrevented) return;
      if (isHigherZOverlayOpen()) return;
      if (handlerRef.current()) {
        ev.preventDefault();
      }
    };
    const onKey = (ev: KeyboardEvent): void => {
      if (shouldIgnoreWindowEscape(ev)) return;
      if (handlerRef.current()) {
        ev.preventDefault();
      }
    };
    window.addEventListener(FULLSCREEN_ESC_UNWIND_EVENT, onUnwind);
    window.addEventListener("keydown", onKey);
    return () => {
      window.removeEventListener(FULLSCREEN_ESC_UNWIND_EVENT, onUnwind);
      window.removeEventListener("keydown", onKey);
    };
  }, [active]);
}
