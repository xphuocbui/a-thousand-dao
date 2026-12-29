/** Keeps the live window's minimum size matched to the display it is on (`T-114`). */

import { resolveDesktopWindowFloor } from "./settings-store.js";

interface Size {
  readonly width: number;
  readonly height: number;
}

interface Bounds extends Size {
  readonly x: number;
  readonly y: number;
}

/** The `BrowserWindow` surface `followDisplayWindowFloor` drives. */
export interface WindowFloorTarget {
  isDestroyed(): boolean;
  getBounds(): Bounds;
  setMinimumSize(width: number, height: number): void;
  on(event: "moved", listener: () => void): unknown;
  once(event: "closed", listener: () => void): unknown;
}

/** The Electron `screen` surface `followDisplayWindowFloor` reads. */
export interface WindowFloorScreen {
  getDisplayMatching(rect: Bounds): { readonly size: Size };
  on(event: "display-metrics-changed", listener: () => void): unknown;
  off(event: "display-metrics-changed", listener: () => void): unknown;
}

/**
 * Re-resolves the minimum when the window changes monitor or a display's resolution or OS scaling changes, starting
 * from the `initial` minimum the window was built with. `screen` outlives the window, so its listener goes on close.
 */
export function followDisplayWindowFloor(win: WindowFloorTarget, screen: WindowFloorScreen, initial: Size): void {
  let last = initial;
  const syncWindowFloor = (): void => {
    if (win.isDestroyed()) return;
    const next = resolveDesktopWindowFloor(screen.getDisplayMatching(win.getBounds()).size);
    if (next.width === last.width && next.height === last.height) return;
    last = next;
    win.setMinimumSize(next.width, next.height);
  };
  screen.on("display-metrics-changed", syncWindowFloor);
  win.on("moved", syncWindowFloor);
  win.once("closed", () => { screen.off("display-metrics-changed", syncWindowFloor); });
}
