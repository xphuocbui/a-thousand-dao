/**
 * Lightweight modal focus-trap hook (`Tab` / `Shift+Tab` wrapping, initial focus move,
 * and focus restoration on close) shared across all `ui/overlays/*` dialogs (`S20-P1-04`).
 *
 * Pure `.ts` helper module (ignored by `overlay_registry.ts` glob of `*.tsx`).
 */

import { useEffect, type RefObject } from "react";

const FOCUSABLE_SELECTOR = [
  'button:not([disabled])',
  'a[href]',
  'input:not([disabled]):not([type="hidden"])',
  'select:not([disabled])',
  'textarea:not([disabled])',
  '[tabindex]:not([tabindex="-1"])',
].join(",");

function listFocusable(container: HTMLElement): HTMLElement[] {
  return Array.from(container.querySelectorAll<HTMLElement>(FOCUSABLE_SELECTOR)).filter(
    (el) => el.getClientRects().length > 0 && getComputedStyle(el).visibility !== "hidden",
  );
}

const trapStack: symbol[] = [];

/**
 * Traps keyboard `Tab` / `Shift+Tab` inside `dialogRef` while mounted (LIFO stack so
 * stacked modals never fight over focus) and restores focus on unmount.
 */
export function useModalFocusTrap(dialogRef: RefObject<HTMLElement | null>, active = true): void {
  useEffect(() => {
    if (!active || typeof document === "undefined") {
      return undefined;
    }
    const token = Symbol("modal-trap");
    trapStack.push(token);
    const prevFocused =
      document.activeElement instanceof HTMLElement ? document.activeElement : null;
    const container = dialogRef.current;
    if (container !== null) {
      if (!container.hasAttribute("tabindex")) {
        container.tabIndex = -1;
      }
      const focusables = listFocusable(container);
      if (!container.contains(document.activeElement)) {
        (focusables[0] ?? container).focus({ preventScroll: true });
      }
    }

    const onKeyDown = (ev: KeyboardEvent): void => {
      if (ev.defaultPrevented) {
        return;
      }
      if (ev.key !== "Tab" || trapStack[trapStack.length - 1] !== token) {
        return;
      }
      const node = dialogRef.current;
      if (node === null) {
        return;
      }
      const focusables = listFocusable(node);
      if (focusables.length === 0) {
        ev.preventDefault();
        node.focus({ preventScroll: true });
        return;
      }
      const first = focusables[0]!;
      const last = focusables[focusables.length - 1]!;
      const current = document.activeElement;
      if (ev.shiftKey) {
        if (current === first || !node.contains(current)) {
          ev.preventDefault();
          last.focus();
        }
      } else if (current === last || !node.contains(current)) {
        ev.preventDefault();
        first.focus();
      }
    };

    document.addEventListener("keydown", onKeyDown);
    return () => {
      document.removeEventListener("keydown", onKeyDown);
      const idx = trapStack.lastIndexOf(token);
      if (idx >= 0) trapStack.splice(idx, 1);
      if (prevFocused !== null && prevFocused.isConnected) {
        prevFocused.focus({ preventScroll: true });
      }
    };
  }, [active, dialogRef]);
}
