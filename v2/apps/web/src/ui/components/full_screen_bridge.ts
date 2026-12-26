/**
 * Decoupled bridge connecting full-screen routes (notably `succession/route.tsx`)
 * to `ShellWindowHosts`'s `FullScreenHost` reducer without DOM `.click()` hacks.
 */

import type { HostedFullScreenKind } from "../shell/full_screen_host.js";

export interface FullScreenControlsBinding {
  readonly close: () => void;
  readonly syncBackVisible: (visible: boolean, kind?: HostedFullScreenKind) => void;
  readonly clearPostDeath: () => void;
  readonly isLocked: () => boolean;
}

export type RefiningEscHandler = () => boolean;

let boundControls: FullScreenControlsBinding | null = null;
let refiningEscHandler: RefiningEscHandler | null = null;

/** Registers or clears the active shell's `FullScreenHost` control callbacks. */
export function bindFullScreenControls(controls: FullScreenControlsBinding | null): void {
  boundControls = controls;
}

/** Registers `RefiningWindow`'s inner Escape unwind handler (`result_card_open`, `confirm_armed`). */
export function bindRefiningEscHandler(handler: RefiningEscHandler | null): void {
  refiningEscHandler = handler;
}

/** Attempts to unwind `RefiningWindow` inner state on Escape; returns true if consumed. */
export function tryUnwindRefiningEsc(): boolean {
  return refiningEscHandler?.() ?? false;
}

/** Closes and unlocks the active `FullScreenHost` surface (e.g. after post-death succession completes). */
export function closeActiveFullScreen(): void {
  if (boundControls !== null) {
    boundControls.close();
    return;
  }
  if (typeof document !== "undefined") {
    const btn = document.querySelector<HTMLButtonElement>('[data-testid="btn-fullscreen-back"]');
    btn?.click();
  }
}

/** Updates the active full-screen surface's `← Back to map` / lock visibility (unlocking `postDeathSuccession` only when `kind === "succession"`). */
export function syncFullScreenBackVisible(visible: boolean, kind?: HostedFullScreenKind): void {
  boundControls?.syncBackVisible(visible, kind);
}

/** Clears the `postDeathSuccession` lock flag on the active full screen without closing it. */
export function clearPostDeathSuccession(): void {
  boundControls?.clearPostDeath();
}

/** Returns true when the currently visible full screen is locked (e.g. post-death Succession). */
export function isActiveFullScreenLocked(): boolean {
  return boundControls?.isLocked() ?? false;
}
