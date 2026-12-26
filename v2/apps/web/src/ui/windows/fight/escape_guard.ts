/**
 * Shared bubble-phase Escape guard for 8B full-screen windows & sub-overlays (`RC608-P1-29`).
 *
 * Ensures IME composition (`isComposing` / `keyCode === 229`), focused text inputs,
 * already-handled events, and higher-z shell modals/tooltips are NEVER hijacked.
 */

import {
  isImeComposingEvent,
  isTextInputActive,
  type FocusElementLike,
  type KeyboardEventLike,
} from "../../input/input_guards.js";

const HIGHER_Z_OVERLAY_SELECTOR = [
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
