/**
 * Shared modal keyboard plumbing (`S20-P1-04`, `RC-067`, `RC-070`):
 * - `useModalFocusTrap`: `Tab` / `Shift+Tab` wrapping, initial focus, and focus restoration.
 * - `useModalEscLayer`: LIFO Escape stack for window sub-modals, unwound only by `useShellHotkeys`.
 * - `useInertFocusRestore`: hands focus back to a background host once it stops being `inert`.
 *
 * Pure `.ts` helper module (ignored by `overlay_registry.ts` glob of `*.tsx`).
 */

import { useEffect, useLayoutEffect, useRef, type RefObject } from "react";
import { isFocusInLockedTooltip } from "../tooltip/tooltip_layout.js";

const FOCUSABLE_SELECTOR = [
  'button:not([disabled])',
  'a[href]',
  'input:not([disabled]):not([type="hidden"])',
  'select:not([disabled])',
  'textarea:not([disabled])',
  '[tabindex]:not([tabindex="-1"])',
].join(",");

/** Trap rank of the map right-click menu, which paints below window sub-modals and unwinds after them. */
export const MAP_CONTEXT_TRAP_RANK = -1;
/** Trap rank of window sub-modals, which paint below every shell overlay. */
export const WINDOW_MODAL_TRAP_RANK = 0;
/** Trap rank of shell overlays (event dialogue, game menu, settings, ...). */
export const SHELL_OVERLAY_TRAP_RANK = 1;

function listFocusable(container: HTMLElement): HTMLElement[] {
  return Array.from(container.querySelectorAll<HTMLElement>(FOCUSABLE_SELECTOR)).filter(
    (el) => el.getClientRects().length > 0 && getComputedStyle(el).visibility !== "hidden",
  );
}

function currentFocus(): HTMLElement | null {
  if (typeof document === "undefined") return null;
  const el = document.activeElement;
  return el instanceof HTMLElement && el !== document.body ? el : null;
}

/** Moves focus into `container`, preferring `preferred`, then the first focusable, then the container. */
function focusInto(container: HTMLElement, preferred: HTMLElement | null = null): void {
  for (const el of [preferred, listFocusable(container)[0] ?? null, container]) {
    el?.focus({ preventScroll: true });
    if (container.contains(document.activeElement)) return;
  }
}

export interface TrapEntry {
  readonly rank: number;
  readonly container: () => HTMLElement | null;
}

/** Inserts `entry` above its peers but below higher-ranked traps (a late sub-modal never outranks a shell overlay). */
export function insertTrapByRank<T extends { readonly rank: number }>(stack: T[], entry: T): void {
  const at = stack.findIndex((other) => other.rank > entry.rank);
  stack.splice(at < 0 ? stack.length : at, 0, entry);
}

const trapStack: TrapEntry[] = [];

export interface ModalFocusTrapOptions {
  readonly rank?: number;
  readonly initialFocusRef?: RefObject<HTMLElement | null> | undefined;
}

/**
 * Traps keyboard `Tab` / `Shift+Tab` inside `dialogRef` while mounted (LIFO stack so
 * stacked modals never fight over focus) and restores focus on unmount.
 */
export function useModalFocusTrap(
  dialogRef: RefObject<HTMLElement | null>,
  active = true,
  { rank = SHELL_OVERLAY_TRAP_RANK, initialFocusRef }: ModalFocusTrapOptions = {},
): void {
  // Capture the opener while rendering: by effect time `autoFocus` or `inert` has already moved focus.
  const openerRef = useRef<HTMLElement | null>(null);
  const wasActiveRef = useRef(false);
  if (active && !wasActiveRef.current) openerRef.current = currentFocus();
  wasActiveRef.current = active;

  useEffect(() => {
    if (!active || typeof document === "undefined") {
      return undefined;
    }
    const token: TrapEntry = { rank, container: () => dialogRef.current };
    insertTrapByRank(trapStack, token);
    const container = dialogRef.current;
    if (container !== null) {
      if (!container.hasAttribute("tabindex")) {
        container.tabIndex = -1;
      }
      if (trapStack[trapStack.length - 1] === token && !container.contains(document.activeElement)) {
        focusInto(container, initialFocusRef?.current ?? null);
      }
    }

    const onKeyDown = (ev: KeyboardEvent): void => {
      if (ev.defaultPrevented) {
        return;
      }
      // A locked tooltip card paints above every modal and wraps `Tab` itself.
      if (ev.key !== "Tab" || trapStack[trapStack.length - 1] !== token || isFocusInLockedTooltip()) {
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
        if (current === first || current === node || !node.contains(current)) {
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
      const idx = trapStack.indexOf(token);
      if (idx >= 0) trapStack.splice(idx, 1);
      const opener = openerRef.current;
      const covering = trapStack[trapStack.length - 1]?.container() ?? null;
      if (covering !== null && (opener === null || !covering.contains(opener))) {
        // Another modal is still open: keep focus in it instead of handing it to the covered opener.
        if (!covering.contains(document.activeElement)) focusInto(covering);
      } else if (opener !== null && opener.isConnected) {
        opener.focus({ preventScroll: true });
      }
    };
  }, [active, dialogRef, initialFocusRef, rank]);
}

interface ModalEscLayer {
  readonly dismiss: () => void;
}

const escLayers: ModalEscLayer[] = [];

/** Pushes a sub-modal onto the Escape stack; returns its idempotent unregister callback. */
export function pushModalEscLayer(dismiss: () => void): () => void {
  const layer: ModalEscLayer = { dismiss };
  escLayers.push(layer);
  return () => {
    const idx = escLayers.indexOf(layer);
    if (idx >= 0) escLayers.splice(idx, 1);
  };
}

/** Returns true while any window sub-modal is open (shell hotkeys must stand down). */
export function hasOpenModalEscLayer(): boolean {
  return escLayers.length > 0;
}

/** Dismisses only the most recently opened sub-modal; returns false when none is open. */
export function unwindTopModalEscLayer(): boolean {
  const top = escLayers[escLayers.length - 1];
  if (top === undefined) return false;
  top.dismiss();
  return true;
}

/** Registers a mounted sub-modal on the Escape stack; `dismiss` always sees the latest render's closure. */
export function useModalEscLayer(dismiss: () => void, active: boolean): void {
  const dismissRef = useRef(dismiss);
  dismissRef.current = dismiss;
  useLayoutEffect(() => {
    if (!active) return undefined;
    return pushModalEscLayer(() => dismissRef.current());
  }, [active]);
}

/**
 * Remembers which control inside `hostRef` held focus when it became `inert`, and refocuses it when
 * the host is interactive again and nothing else claimed focus. Call after the effect that sets `inert`.
 */
export function useInertFocusRestore(hostRef: RefObject<HTMLElement | null>, inert: boolean): void {
  const savedRef = useRef<HTMLElement | null>(null);
  useLayoutEffect(() => {
    if (inert) return undefined;
    const saved = savedRef.current;
    savedRef.current = null;
    if (saved !== null && saved.isConnected && currentFocus() === null) {
      saved.focus({ preventScroll: true });
    }
    // Runs in the commit that turns the host inert, before the new surface's `autoFocus`.
    return () => {
      const el = currentFocus();
      savedRef.current = el !== null && hostRef.current?.contains(el) === true ? el : null;
    };
  }, [hostRef, inert]);
}
