/**
 * Pointer, wheel, and WASD/Arrow keyboard navigation controller for `MapScene`.
 *
 * Strictly zero React imports, zero Three.js GPU allocations; every listener is
 * owned by the active `ResourceScope` and hotkeys yield to text inputs via
 * `shouldSuppressHotkey`.
 */

import { shouldSuppressHotkey } from "../../ui/input/index.js";
import type { ResourceScope } from "../resource_scope.js";
import { DRAG_THRESHOLD_PX, type MapCameraController } from "./map_camera.js";

export interface MapInputHandlers {
  readonly cameraCtrl: MapCameraController;
  readonly pressedKeys: Set<string>;
  readonly onUserMove: () => void;
  readonly onSyncCamera: () => void;
  readonly onHoverAt: (screenX: number, screenY: number) => void;
  readonly onClickAt: (screenX: number, screenY: number) => void;
  readonly onLeave: () => void;
  readonly onResetView: () => void;
  readonly onZoomStep: (factor: number) => void;
  readonly onNavigationStarted?: (() => void) | undefined;
}

/** Attaches canvas pointer/wheel and window keyboard navigation listeners to `scope`. */
export function bindMapCanvasEvents(
  canvas: HTMLCanvasElement,
  scope: ResourceScope,
  h: MapInputHandlers,
): void {
  let dragging = false;
  let dragMoved = false;
  let dragStartX = 0;
  let dragStartY = 0;
  let lastPointerX = 0;
  let lastPointerY = 0;

  scope.ownListener(canvas, "pointerdown", (ev) => {
    if (ev.button !== 0 && ev.button !== 1) return;
    dragging = true;
    dragMoved = false;
    dragStartX = ev.clientX;
    dragStartY = ev.clientY;
    lastPointerX = ev.clientX;
    lastPointerY = ev.clientY;
    if (ev.button === 1) ev.preventDefault();
  });

  scope.ownListener(canvas, "pointermove", (ev) => {
    const rect = canvas.getBoundingClientRect();
    h.cameraCtrl.setViewport(rect.width, rect.height, false);
    if (dragging) {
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
    if (!dragging) return;
    const wasDrag = dragMoved;
    dragging = false;
    dragMoved = false;
    if (!wasDrag && ev.button === 0) {
      const rect = canvas.getBoundingClientRect();
      h.cameraCtrl.setViewport(rect.width, rect.height, false);
      h.onClickAt(ev.clientX - rect.left, ev.clientY - rect.top);
    }
  });

  scope.ownListener(canvas, "pointerleave", () => {
    dragging = false;
    dragMoved = false;
    h.onLeave();
  });

  scope.ownListener(
    canvas,
    "wheel",
    (ev) => {
      ev.preventDefault();
      h.onUserMove();
      const rect = canvas.getBoundingClientRect();
      h.cameraCtrl.setViewport(rect.width, rect.height, false);
      h.cameraCtrl.zoomAtScreen(
        ev.clientX - rect.left,
        ev.clientY - rect.top,
        ev.deltaY < 0 ? 1.16 : 1 / 1.16,
      );
      h.onSyncCamera();
      h.onNavigationStarted?.();
    },
    { passive: false },
  );

  const onKeyDown = (ev: KeyboardEvent): void => {
    if (shouldSuppressHotkey(ev)) return;
    const key = ev.key.toLowerCase();
    if (key === "0") {
      h.onResetView();
      h.onNavigationStarted?.();
    } else if (key === "+" || key === "=") {
      h.onZoomStep(1.25);
      h.onNavigationStarted?.();
    } else if (key === "-") {
      h.onZoomStep(0.8);
      h.onNavigationStarted?.();
    } else if (
      key === "w" ||
      key === "a" ||
      key === "s" ||
      key === "d" ||
      key.startsWith("arrow")
    ) {
      h.pressedKeys.add(key);
    }
  };
  const onKeyUp = (ev: KeyboardEvent): void => {
    h.pressedKeys.delete(ev.key.toLowerCase());
  };
  const onBlur = (): void => {
    h.pressedKeys.clear();
  };

  window.addEventListener("keydown", onKeyDown);
  window.addEventListener("keyup", onKeyUp);
  window.addEventListener("blur", onBlur);
  scope.onDispose(() => {
    window.removeEventListener("keydown", onKeyDown);
    window.removeEventListener("keyup", onKeyUp);
    window.removeEventListener("blur", onBlur);
    h.pressedKeys.clear();
  });
}
