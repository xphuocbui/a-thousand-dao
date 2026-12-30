/**
 * Capture-phase Escape, outside-click, and higher-surface auto-close controller for
 * `MusicPlayerWidget`'s compact volume popover (`RC16-7B-P1-03`, `RC16-7B-P2-03`).
 *
 * Pure zero-React `.ts` helper so both `MusicPlayerWidget.tsx` and headless Node unit tests
 * execute the exact same capture-phase `registerHudPopoverEsc` / IME / text-input guards.
 */

import {
  isCoveredByHigherSurface,
  isImeComposingEvent,
  isTextInputActive,
  isTopHudPopoverEsc,
  registerHudPopoverEsc,
} from "../ui/input/input_guards.js";

export const MUSIC_POPOVER_ESC_ID = "music-volume-popover";
export const MUSIC_POPOVER_ESC_ZRANK = 34;

/** The popover's own buttons open a tooltip after 300 ms of hover; that must not count as being covered. */
const COVER_CHECK = { ignoreTooltips: true } as const;

/** Tooltip cards portal to `document.body`, so a click on one lands outside the popover it describes. */
function isInsideTooltip(target: EventTarget | null): boolean {
  type Closest = { closest?: (selector: string) => unknown };
  const node = target as (Closest & { parentElement?: Closest | null }) | null;
  // A text node has no `closest`; its parent element does.
  const el = typeof node?.closest === "function" ? node : node?.parentElement;
  return typeof el?.closest === "function" && Boolean(el.closest('[data-testid="tooltip-layer"]'));
}

export interface MusicPopoverDismissOptions {
  readonly onClose: () => void;
  readonly isInsidePopover?: (target: EventTarget | null) => boolean;
}

/**
 * Registers capture-phase `Escape` (via `registerHudPopoverEsc`), outside-click, and
 * `isCoveredByHigherSurface()` auto-close listeners for the compact music volume popover.
 * Returns a cleanup callback that removes every listener, observer, and Esc registration.
 */
export function bindMusicVolumePopoverDismiss(opts: MusicPopoverDismissOptions): () => void {
  if (typeof window === "undefined" || typeof document === "undefined") {
    return () => {};
  }
  if (isCoveredByHigherSurface(COVER_CHECK)) {
    opts.onClose();
    return () => {};
  }

  const unregisterEsc = registerHudPopoverEsc(
    MUSIC_POPOVER_ESC_ID,
    MUSIC_POPOVER_ESC_ZRANK,
    opts.onClose,
  );

  const onKeyDown = (ev: KeyboardEvent): void => {
    if (
      ev.key !== "Escape" ||
      ev.defaultPrevented ||
      isImeComposingEvent(ev) ||
      isTextInputActive(ev) ||
      isCoveredByHigherSurface() ||
      !isTopHudPopoverEsc(MUSIC_POPOVER_ESC_ID)
    ) {
      return;
    }
    ev.preventDefault();
    ev.stopPropagation();
    opts.onClose();
  };

  const onPointerDown = (ev: PointerEvent): void => {
    if (opts.isInsidePopover?.(ev.target) === true || isInsideTooltip(ev.target)) return;
    opts.onClose();
  };

  let observer: MutationObserver | null = null;
  if (typeof MutationObserver === "function" && document.body !== null) {
    observer = new MutationObserver(() => {
      if (isCoveredByHigherSurface(COVER_CHECK)) opts.onClose();
    });
    observer.observe(document.body, {
      childList: true,
      subtree: true,
      attributes: true,
      attributeFilter: ["data-testid"],
    });
  }

  window.addEventListener("keydown", onKeyDown, true);
  document.addEventListener("pointerdown", onPointerDown, true);

  return () => {
    unregisterEsc();
    observer?.disconnect();
    window.removeEventListener("keydown", onKeyDown, true);
    document.removeEventListener("pointerdown", onPointerDown, true);
  };
}
