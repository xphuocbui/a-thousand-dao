/**
 * Capture-phase pointer, wheel, and keyboard handlers for `DaoDoScene`.
 *
 * Keeps `MapScene` bubble listeners isolated while Dao Do is active on the shared canvas.
 * Zero React imports, zero DOM creation, zero `#hex` literals.
 */

import { shouldSuppressHotkey } from "../../ui/input/input_guards.js";
import type { ResourceScope } from "../resource_scope.js";
import { DRAG_THRESHOLD_PX, type DaoCameraController } from "./dao_camera.js";
import type { SpatialGridPicker } from "./grid_picker.js";
import type { DaoSceneCallbacks } from "./types.js";

export interface DaoEventBindingsDeps {
  readonly cameraCtrl: DaoCameraController;
  readonly picker: SpatialGridPicker;
  readonly callbacks: DaoSceneCallbacks;
  readonly onViewport: (width: number, height: number) => void;
  readonly onCameraMoved: () => void;
  readonly onFitView: () => void;
  readonly onZoomStep: (factor: number) => void;
  readonly onPanScreen: (dx: number, dy: number) => void;
  /** Optional gate disabling hotkeys while `side_trees` or overlays block the canvas (RC507-P1-09). */
  readonly isInteractive?: (() => boolean) | undefined;
}

/** Attaches capture-phase listeners owned by `scope` onto the persistent `<canvas>`. */
export function bindDaoCanvasEvents(
  canvas: HTMLCanvasElement,
  scope: ResourceScope,
  deps: DaoEventBindingsDeps,
): void {
  let dragging = false;
  let dragMoved = false;
  let activePointerId: number | null = null;
  let activeButton: number | null = null;
  let dragStartX = 0;
  let dragStartY = 0;
  let lastPointerX = 0;
  let lastPointerY = 0;
  let lastHoverKey = "";

  const captureOpts: AddEventListenerOptions = { capture: true };
  const wheelOpts: AddEventListenerOptions = { capture: true, passive: false };
  const buttonBit = (btn: number): number => (btn === 0 ? 1 : btn === 1 ? 4 : btn === 2 ? 2 : 0);
  const activeButtonReleased = (ev: PointerEvent): boolean =>
    activeButton !== null && typeof ev.buttons === "number" && (ev.buttons & buttonBit(activeButton)) === 0;

  const endDrag = (): void => {
    if (activePointerId !== null) {
      try {
        canvas.releasePointerCapture?.(activePointerId);
      } catch {
        // Ignore if capture was already released by the browser.
      }
    }
    dragging = false;
    dragMoved = false;
    activePointerId = null;
    activeButton = null;
  };

  scope.ownListener(
    canvas,
    "pointerdown",
    (ev) => {
      ev.stopImmediatePropagation();
      if (activePointerId !== null) return;
      if (ev.button !== 0 && ev.button !== 1) return;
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
        // Ignore synthetic test events without an active pointer ID.
      }
      if (ev.button === 1) ev.preventDefault();
    },
    captureOpts,
  );

  scope.ownListener(
    canvas,
    "pointermove",
    (ev) => {
      ev.stopImmediatePropagation();
      const rect = canvas.getBoundingClientRect();
      deps.onViewport(rect.width, rect.height);
      const sx = ev.clientX - rect.left;
      const sy = ev.clientY - rect.top;

      if (dragging) {
        if (activePointerId !== null && ev.pointerId !== activePointerId) return;
        if (activeButtonReleased(ev)) {
          endDrag();
          return;
        }
        const dx = ev.clientX - lastPointerX;
        const dy = ev.clientY - lastPointerY;
        lastPointerX = ev.clientX;
        lastPointerY = ev.clientY;
        if (!dragMoved && Math.hypot(ev.clientX - dragStartX, ev.clientY - dragStartY) >= DRAG_THRESHOLD_PX) {
          dragMoved = true;
        }
        if (dragMoved) {
          deps.cameraCtrl.panByScreenDelta(dx, dy);
          deps.onCameraMoved();
        }
        return;
      }

      const [wx, wy] = deps.cameraCtrl.screenToWorld(sx, sy);
      const pick = deps.picker.pick(wx, wy, deps.cameraCtrl.snapshot().scale);
      const key = `${pick.nodeRawId ?? -1}:${pick.clusterId ?? -1}`;
      if (key !== lastHoverKey) {
        lastHoverKey = key;
        deps.callbacks.onHover?.(pick, ev.clientX, ev.clientY);
      }
    },
    captureOpts,
  );

  scope.ownListener(
    canvas,
    "pointerup",
    (ev) => {
      ev.stopImmediatePropagation();
      if (!dragging) return;
      if (activePointerId !== null && ev.pointerId !== activePointerId) return;
      if (activeButton !== null && ev.button !== activeButton) {
        if (activeButtonReleased(ev)) endDrag();
        return;
      }
      const wasDrag = dragMoved;
      endDrag();
      if (!wasDrag && ev.button === 0) {
        const rect = canvas.getBoundingClientRect();
        deps.onViewport(rect.width, rect.height);
        const sx = ev.clientX - rect.left;
        const sy = ev.clientY - rect.top;
        const [wx, wy] = deps.cameraCtrl.screenToWorld(sx, sy);
        const pick = deps.picker.pick(wx, wy, deps.cameraCtrl.snapshot().scale);
        deps.callbacks.onClick?.(pick, ev.clientX, ev.clientY);
      }
    },
    captureOpts,
  );

  scope.ownListener(
    canvas,
    "pointercancel",
    (ev) => {
      ev.stopImmediatePropagation();
      if (activePointerId === null || ev.pointerId === activePointerId) endDrag();
    },
    captureOpts,
  );

  scope.ownListener(
    canvas,
    "pointerleave",
    (ev) => {
      ev.stopImmediatePropagation();
      if (activePointerId === null || activeButtonReleased(ev)) {
        endDrag();
      }
      if (!dragging && lastHoverKey !== "-1:-1") {
        lastHoverKey = "-1:-1";
        deps.callbacks.onHover?.({ nodeDense: -1, nodeRawId: null, clusterId: null }, 0, 0);
      }
    },
    captureOpts,
  );

  scope.ownListener(
    canvas,
    "contextmenu",
    (ev) => {
      ev.preventDefault();
      ev.stopImmediatePropagation();
    },
    captureOpts,
  );

  scope.ownListener(
    canvas,
    "wheel",
    (ev) => {
      ev.preventDefault();
      ev.stopImmediatePropagation();
      if (ev.deltaY === 0) return;
      const rect = canvas.getBoundingClientRect();
      deps.onViewport(rect.width, rect.height);
      const factor = ev.deltaY < 0 ? 1.18 : 1 / 1.18;
      deps.cameraCtrl.zoomAtScreen(ev.clientX - rect.left, ev.clientY - rect.top, factor);
      deps.onCameraMoved();
    },
    wheelOpts,
  );

  const onKeyDown = (ev: KeyboardEvent): void => {
    if (
      ev.defaultPrevented ||
      ev.ctrlKey ||
      ev.metaKey ||
      ev.altKey ||
      shouldSuppressHotkey(ev) ||
      deps.isInteractive?.() === false
    ) {
      return;
    }
    const key = ev.key.toLowerCase();
    if (key === "0") {
      ev.stopImmediatePropagation();
      deps.onFitView();
    } else if (key === "+" || key === "=") {
      ev.stopImmediatePropagation();
      deps.onZoomStep(1.28);
    } else if (key === "-") {
      ev.stopImmediatePropagation();
      deps.onZoomStep(1 / 1.28);
    } else if (key === "arrowleft" || key === "a") {
      ev.stopImmediatePropagation();
      deps.onPanScreen(90, 0);
    } else if (key === "arrowright") {
      ev.stopImmediatePropagation();
      deps.onPanScreen(-90, 0);
    } else if (key === "arrowup" || key === "w") {
      ev.stopImmediatePropagation();
      deps.onPanScreen(0, 90);
    } else if (key === "arrowdown" || key === "s") {
      ev.stopImmediatePropagation();
      deps.onPanScreen(0, -90);
    }
  };
  window.addEventListener("keydown", onKeyDown, true);
  window.addEventListener("blur", endDrag);
  scope.onDispose(() => {
    endDrag();
    window.removeEventListener("keydown", onKeyDown, true);
    window.removeEventListener("blur", endDrag);
  });
}
