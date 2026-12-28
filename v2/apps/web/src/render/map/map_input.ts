/**
 * Pointer, wheel, and Arrow-key keyboard navigation controller for `MapScene`.
 *
 * Strictly zero React imports, zero Three.js GPU allocations; every listener is
 * owned by the active `ResourceScope` and hotkeys yield to text inputs via
 * `shouldSuppressHotkey` and shell modifier chords.
 */

import { shouldSuppressHotkey } from "../../ui/input/input_guards.js";
import type { ResourceScope } from "../resource_scope.js";
import { DRAG_THRESHOLD_PX, MAP_ZOOM_STEP_FACTOR, type MapCameraController } from "./map_camera.js";
import { type MapLensId } from "./map_palettes.js";

/** Global event requesting a fresh context-menu hit-test at viewport coordinates after outside RMB. */
export const MAP_CONTEXT_REPICK_EVENT = "ttd:map-context-repick";

export interface MapContextRepickDetail {
  readonly clientX: number;
  readonly clientY: number;
}

/** DOM blockers that suppress campaign-map hotkeys & arrow panning (`RC607-P2-01` / `IC-M4-01` / `W22-WEB-P1-01`). */
export const MODAL_BLOCKER_SELECTOR =
  '[role="dialog"]:not([aria-modal="false"]), [role="alertdialog"], [role="menu"], [data-testid="settings-modal"], [data-testid="full-screen-host"]';

/** Window after `pointerup(button=2)` within which a right-drag suppresses Windows/Linux `contextmenu` (`RC607-P1-04`). */
const RIGHT_DRAG_SUPPRESS_WINDOW_MS = 250;

/** Target zoom (`px/tile`) for v1 double-click zoom-in (`map_view.gd:7865-7886`). */
export const MAP_DOUBLE_CLICK_REGION_PX = 12.0;

/** Multiplicative zoom step when already zoomed at or past region scale (`map_view.gd`). */
export const MAP_DOUBLE_CLICK_ZOOM_FACTOR = 1.45;

/** Computes v1 double-click zoom factor from the current `pxPerTile`. */
export function computeDoubleClickZoomFactor(pxPerTile: number): number {
  const safePx = Number.isFinite(pxPerTile) && pxPerTile > 0 ? pxPerTile : 1.55;
  if (safePx < MAP_DOUBLE_CLICK_REGION_PX - 0.25) {
    return MAP_DOUBLE_CLICK_REGION_PX / safePx;
  }
  return MAP_DOUBLE_CLICK_ZOOM_FACTOR;
}

const SHIFT_SYMBOL_TO_LENS_INDEX: Readonly<Record<string, number>> = {
  "!": 0, "@": 1, "#": 2, "$": 3, "%": 4, "^": 5, "&": 6, "*": 7, "(": 8, ")": 9,
  "1": 0, "2": 1, "3": 2, "4": 3, "5": 4, "6": 5, "7": 6, "8": 7, "9": 8, "0": 9,
};

const DIGIT_CODE_TO_LENS_INDEX: Readonly<Record<string, number>> = {
  Digit1: 0, Digit2: 1, Digit3: 2, Digit4: 3, Digit5: 4,
  Digit6: 5, Digit7: 6, Digit8: 7, Digit9: 8, Digit0: 9,
};

/** Canonical v1 `Shift+1..0` lens order matching `map_lens_specs.ts` / `MapLensPopover.tsx`. */
export const SHIFT_DIGIT_LENS_ORDER: readonly MapLensId[] = [
  "sect_realms",
  "calamity",
  "great_projects",
  "geography",
  "population",
  "tax_base",
  "trade_routes",
  "diplomatic",
  "qi_density",
  "danger_beasts",
];

/** Resolves `Shift+1..0` strategic lens hotkeys onto the 10 canonical v1-ordered map lenses (`RC607-P1-08`). */
export function resolveShiftDigitLens(ev: Pick<KeyboardEvent, "shiftKey" | "ctrlKey" | "metaKey" | "altKey" | "code" | "key">): MapLensId | null {
  if (!ev.shiftKey || ev.ctrlKey || ev.metaKey || ev.altKey) return null;
  const idx = DIGIT_CODE_TO_LENS_INDEX[ev.code] ?? SHIFT_SYMBOL_TO_LENS_INDEX[ev.key];
  if (idx === undefined) return null;
  return SHIFT_DIGIT_LENS_ORDER[idx] ?? null;
}

/** Maps PointerEvent `button` index (`0` LMB, `1` MMB, `2` RMB) to its `buttons` bitmask (`RC15-7A-P2-01`). */
function buttonBit(btn: number): number {
  if (btn === 0) return 1;
  if (btn === 1) return 4;
  if (btn === 2) return 2;
  return 0;
}

/** True when an active dialog, menu, settings modal, or full-screen host blocks map input. */
export function isMapInputBlocked(exemptSelector?: string): boolean {
  if (typeof document === "undefined") return false;
  if (exemptSelector === undefined) {
    return document.querySelector(MODAL_BLOCKER_SELECTOR) !== null;
  }
  const nodes = document.querySelectorAll(MODAL_BLOCKER_SELECTOR);
  for (let i = 0; i < nodes.length; i += 1) {
    const node = nodes[i];
    if (node !== undefined && !node.matches(exemptSelector)) return true;
  }
  return false;
}

export interface MapInputHandlers {
  readonly cameraCtrl: MapCameraController;
  readonly pressedKeys: Set<string>;
  readonly onUserMove: () => void;
  readonly onSyncCamera: () => void;
  readonly onHoverAt: (screenX: number, screenY: number) => void;
  readonly onClickAt: (screenX: number, screenY: number) => void;
  readonly onDoubleClickAt?: ((screenX: number, screenY: number) => void) | undefined;
  readonly onContextMenu?: ((screenX: number, screenY: number, clientX: number, clientY: number) => void) | undefined;
  readonly onContextRepick?: ((clientX: number, clientY: number) => void) | undefined;
  readonly onLeave: () => void;
  readonly onResetView: () => void;
  readonly onHomeKey?: (() => void) | undefined;
  readonly onZoomStep: (factor: number) => void;
  readonly onSelectLens?: ((lensId: MapLensId) => void) | undefined;
  readonly onViewportSync?: ((width: number, height: number) => void) | undefined;
  readonly onNavigationStarted?: (() => void) | undefined;
  readonly onLoopDemandChanged?: (() => void) | undefined;
  readonly isInteractive?: (() => boolean) | undefined;
}

/** Attaches canvas pointer/wheel and window keyboard navigation listeners to `scope`. */
export function bindMapCanvasEvents(
  canvas: HTMLCanvasElement,
  scope: ResourceScope,
  h: MapInputHandlers,
): void {
  let dragging = false;
  let dragMoved = false;
  let activePointerId: number | null = null;
  let activeButton: number | null = null;
  let dragStartX = 0;
  let dragStartY = 0;
  let lastPointerX = 0;
  let lastPointerY = 0;
  let rightPressPos: { x: number; y: number } | null = null;
  let rightDragged = false;
  let suppressNextContextMenu = false;
  let suppressContextMenuUntilMs = 0;

  const syncRect = (): DOMRect => {
    const rect = canvas.getBoundingClientRect();
    if (rect.width > 0 && rect.height > 0) {
      if (h.onViewportSync !== undefined) h.onViewportSync(rect.width, rect.height);
      else h.cameraCtrl.setViewport(rect.width, rect.height, false);
    }
    return rect;
  };

  const endDrag = (pointerId?: number): void => {
    const idToRelease = pointerId ?? activePointerId;
    if (idToRelease !== null && activePointerId === idToRelease) {
      try {
        if (canvas.hasPointerCapture?.(idToRelease)) canvas.releasePointerCapture(idToRelease);
      } catch {
        // Ignore browsers/synthetic events without capture state.
      }
    }
    dragging = false;
    dragMoved = false;
    activePointerId = null;
    activeButton = null;
  };

  const trackRightMove = (clientX: number, clientY: number): void => {
    if (
      rightPressPos !== null &&
      Math.hypot(clientX - rightPressPos.x, clientY - rightPressPos.y) > DRAG_THRESHOLD_PX
    ) {
      rightDragged = true;
      rightPressPos = null;
    }
  };

  const trackRightUp = (ev: PointerEvent): void => {
    if (ev.button !== 2) return;
    if (rightPressPos === null && !rightDragged) return;
    const movedOnUp =
      rightDragged ||
      (rightPressPos !== null &&
        Math.hypot(ev.clientX - rightPressPos.x, ev.clientY - rightPressPos.y) > DRAG_THRESHOLD_PX);
    if (movedOnUp) {
      suppressNextContextMenu = true;
      suppressContextMenuUntilMs = performance.now() + RIGHT_DRAG_SUPPRESS_WINDOW_MS;
    }
    rightPressPos = null;
    rightDragged = false;
  };

  const setPressedKey = (key: string, down: boolean): void => {
    const hadAny = h.pressedKeys.size > 0;
    if (down) h.pressedKeys.add(key);
    else h.pressedKeys.delete(key);
    if ((h.pressedKeys.size > 0) !== hadAny) {
      h.onLoopDemandChanged?.();
    }
  };

  const clearAllPressedKeys = (): void => {
    if (h.pressedKeys.size === 0) return;
    h.pressedKeys.clear();
    h.onLoopDemandChanged?.();
  };

  const blocked = (): boolean => isMapInputBlocked() || h.isInteractive?.() === false;

  scope.ownListener(canvas, "pointerdown", (ev) => {
    if (ev.button === 2) {
      rightPressPos = { x: ev.clientX, y: ev.clientY };
      rightDragged = false;
      suppressNextContextMenu = false;
      suppressContextMenuUntilMs = 0;
      return;
    }
    if (blocked()) return;
    if (ev.button !== 0 && ev.button !== 1) return;
    if (activePointerId !== null) return;
    dragging = true;
    dragMoved = false;
    activePointerId = ev.pointerId;
    activeButton = ev.button;
    dragStartX = ev.clientX;
    dragStartY = ev.clientY;
    lastPointerX = ev.clientX;
    lastPointerY = ev.clientY;
    try {
      canvas.setPointerCapture?.(ev.pointerId);
    } catch {
      // Synthetic PointerEvents may not support pointer capture.
    }
    if (ev.button === 1) ev.preventDefault();
  });

  scope.ownListener(canvas, "pointermove", (ev) => {
    trackRightMove(ev.clientX, ev.clientY);
    if (blocked()) {
      if (dragging) endDrag(ev.pointerId);
      return;
    }
    const rect = syncRect();
    if (dragging) {
      if (activePointerId === null || ev.pointerId !== activePointerId) return;
      if (
        activeButton !== null &&
        typeof ev.buttons === "number" &&
        (ev.buttons & buttonBit(activeButton)) === 0
      ) {
        endDrag(ev.pointerId);
        return;
      }
      const dx = ev.clientX - lastPointerX;
      const dy = ev.clientY - lastPointerY;
      lastPointerX = ev.clientX;
      lastPointerY = ev.clientY;
      if (
        !dragMoved &&
        Math.hypot(ev.clientX - dragStartX, ev.clientY - dragStartY) >= DRAG_THRESHOLD_PX
      ) {
        dragMoved = true;
        h.onNavigationStarted?.();
      }
      if (dragMoved) {
        h.onUserMove();
        h.cameraCtrl.panByScreenDelta(dx, dy);
        h.onSyncCamera();
      }
      return;
    }
    h.onHoverAt(ev.clientX - rect.left, ev.clientY - rect.top);
  });

  scope.ownListener(canvas, "pointerup", (ev) => {
    trackRightUp(ev);
    if (!dragging || activePointerId === null || ev.pointerId !== activePointerId) return;
    const buttonReleased =
      activeButton === null ||
      ev.button === activeButton ||
      (typeof ev.buttons === "number" && (ev.buttons & buttonBit(activeButton)) === 0);
    if (!buttonReleased) return;
    const wasDrag = dragMoved;
    const releasedBtn = activeButton ?? ev.button;
    endDrag(ev.pointerId);
    if (!wasDrag && releasedBtn === 0 && ev.button === 0) {
      const rect = syncRect();
      if (typeof ev.detail === "number" && ev.detail >= 2) {
        return;
      }
      h.onClickAt(ev.clientX - rect.left, ev.clientY - rect.top);
    }
  });

  scope.ownListener(canvas, "dblclick", (ev) => {
    if (ev.button !== 0 || blocked()) return;
    ev.preventDefault();
    endDrag();
    const rect = syncRect();
    const sx = ev.clientX - rect.left;
    const sy = ev.clientY - rect.top;
    const factor = computeDoubleClickZoomFactor(h.cameraCtrl.snapshot().pxPerTile);
    h.onUserMove();
    h.cameraCtrl.zoomAtScreen(sx, sy, factor);
    h.onSyncCamera();
    h.onNavigationStarted?.();
    h.onDoubleClickAt?.(sx, sy);
  });

  scope.ownListener(canvas, "pointercancel", (ev) => {
    if (activePointerId !== null && ev.pointerId === activePointerId) {
      endDrag(ev.pointerId);
    } else if (activePointerId === null) {
      rightPressPos = null;
      rightDragged = false;
    }
  });

  scope.ownListener(canvas, "pointerleave", () => {
    // Keep RMB press/drag state alive across HUD/canvas boundaries (`RC7A-P2-03`); window listeners clear it.
    if (!dragging) {
      h.onLeave();
    } else if (activePointerId === null || !canvas.hasPointerCapture?.(activePointerId)) {
      endDrag();
      h.onLeave();
    }
  });

  scope.ownListener(canvas, "contextmenu", (ev) => {
    ev.preventDefault();
    const wasDragMoved = dragMoved;
    endDrag();
    const now = performance.now();
    const suppressedByRecentRightDrag =
      suppressNextContextMenu && now <= suppressContextMenuUntilMs;
    suppressNextContextMenu = false;
    suppressContextMenuUntilMs = 0;
    const movedRight =
      suppressedByRecentRightDrag ||
      rightDragged ||
      (rightPressPos !== null &&
        Math.hypot(ev.clientX - rightPressPos.x, ev.clientY - rightPressPos.y) > DRAG_THRESHOLD_PX);
    rightPressPos = null;
    rightDragged = false;
    if (wasDragMoved || movedRight || blocked()) return;
    const rect = syncRect();
    h.onNavigationStarted?.();
    h.onContextMenu?.(ev.clientX - rect.left, ev.clientY - rect.top, ev.clientX, ev.clientY);
  });

  scope.ownListener(
    canvas,
    "wheel",
    (ev) => {
      if (blocked()) return;
      ev.preventDefault();
      if (ev.deltaY === 0) return;
      h.onUserMove();
      const rect = syncRect();
      h.cameraCtrl.zoomAtScreen(
        ev.clientX - rect.left,
        ev.clientY - rect.top,
        ev.deltaY < 0 ? MAP_ZOOM_STEP_FACTOR : 1 / MAP_ZOOM_STEP_FACTOR,
      );
      h.onSyncCamera();
      h.onNavigationStarted?.();
    },
    { passive: false },
  );

  const onWindowPointerDown = (ev: PointerEvent): void => {
    if (ev.button !== 2 || ev.target === canvas) return;
    rightPressPos = { x: ev.clientX, y: ev.clientY };
    rightDragged = false;
    suppressNextContextMenu = false;
    suppressContextMenuUntilMs = 0;
  };
  const onWindowPointerMove = (ev: PointerEvent): void => {
    trackRightMove(ev.clientX, ev.clientY);
  };
  const onWindowPointerUp = (ev: PointerEvent): void => {
    trackRightUp(ev);
  };
  const onWindowPointerCancel = (): void => {
    rightPressPos = null;
    rightDragged = false;
  };

  const onKeyDown = (ev: KeyboardEvent): void => {
    if (
      ev.defaultPrevented ||
      ev.ctrlKey ||
      ev.metaKey ||
      ev.altKey ||
      shouldSuppressHotkey(ev) ||
      blocked()
    ) {
      if (blocked()) clearAllPressedKeys();
      return;
    }
    const shiftLens = resolveShiftDigitLens(ev);
    if (shiftLens !== null) {
      // Never let Shift+0 fall through to camera reset when `onSelectLens` is absent (`RC7A-P2-04`).
      if (h.onSelectLens !== undefined) {
        ev.preventDefault();
        h.onSelectLens(shiftLens);
        h.onNavigationStarted?.();
      }
      return;
    }
    const key = ev.key.toLowerCase();
    if (!ev.shiftKey && key === "0") {
      ev.preventDefault();
      h.onResetView();
      h.onNavigationStarted?.();
    } else if (key === "home") {
      ev.preventDefault();
      if (h.onHomeKey !== undefined) h.onHomeKey();
      else h.onResetView();
      h.onNavigationStarted?.();
    } else if (key === "+" || key === "=") {
      ev.preventDefault();
      h.onZoomStep(MAP_ZOOM_STEP_FACTOR);
      h.onNavigationStarted?.();
    } else if (key === "-") {
      ev.preventDefault();
      h.onZoomStep(1 / MAP_ZOOM_STEP_FACTOR);
      h.onNavigationStarted?.();
    } else if (key.startsWith("arrow")) {
      setPressedKey(key, true);
    }
  };
  const onKeyUp = (ev: KeyboardEvent): void => {
    setPressedKey(ev.key.toLowerCase(), false);
  };
  const onBlur = (): void => {
    clearAllPressedKeys();
    endDrag();
    rightPressPos = null;
    rightDragged = false;
  };
  const onContextRepick = (ev: Event): void => {
    if (blocked()) return;
    const detail = (ev as CustomEvent<MapContextRepickDetail | undefined>).detail;
    if (detail === undefined || typeof detail.clientX !== "number" || typeof detail.clientY !== "number") return;
    h.onContextRepick?.(detail.clientX, detail.clientY);
  };

  window.addEventListener("pointerdown", onWindowPointerDown);
  window.addEventListener("pointermove", onWindowPointerMove);
  window.addEventListener("pointerup", onWindowPointerUp);
  window.addEventListener("pointercancel", onWindowPointerCancel);
  window.addEventListener("keydown", onKeyDown);
  window.addEventListener("keyup", onKeyUp);
  window.addEventListener("blur", onBlur);
  window.addEventListener(MAP_CONTEXT_REPICK_EVENT, onContextRepick);
  scope.onDispose(() => {
    window.removeEventListener("pointerdown", onWindowPointerDown);
    window.removeEventListener("pointermove", onWindowPointerMove);
    window.removeEventListener("pointerup", onWindowPointerUp);
    window.removeEventListener("pointercancel", onWindowPointerCancel);
    window.removeEventListener("keydown", onKeyDown);
    window.removeEventListener("keyup", onKeyUp);
    window.removeEventListener("blur", onBlur);
    window.removeEventListener(MAP_CONTEXT_REPICK_EVENT, onContextRepick);
    clearAllPressedKeys();
  });
}
