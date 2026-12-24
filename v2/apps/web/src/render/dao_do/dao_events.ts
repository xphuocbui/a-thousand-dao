/**
 * Capture-phase pointer, wheel, and keyboard handlers for `DaoDoScene`.
 *
 * Keeps `MapScene` bubble listeners isolated while Dao Do is active on the shared canvas.
 * Zero React imports, zero DOM creation, zero `#hex` literals.
 */

import { shouldSuppressHotkey } from "../../ui/input/index.js";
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
}

/** Attaches capture-phase listeners owned by `scope` onto the persistent `<canvas>`. */
export function bindDaoCanvasEvents(
  canvas: HTMLCanvasElement,
  scope: ResourceScope,
  deps: DaoEventBindingsDeps,
): void {
  let dragging = false;
  let dragMoved = false;
  let dragStartX = 0;
  let dragStartY = 0;
  let lastPointerX = 0;
  let lastPointerY = 0;
  let lastHoverKey = "";

  const captureOpts: AddEventListenerOptions = { capture: true };
  const wheelOpts: AddEventListenerOptions = { capture: true, passive: false };

  scope.ownListener(
    canvas,
    "pointerdown",
    (ev) => {
      ev.stopImmediatePropagation();
      if (ev.button !== 0 && ev.button !== 1) return;
      dragging = true;
      dragMoved = false;
      dragStartX = ev.clientX;
      dragStartY = ev.clientY;
      lastPointerX = ev.clientX;
      lastPointerY = ev.clientY;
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
        deps.callbacks.onHover?.(pick, sx, sy);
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
      const wasDrag = dragMoved;
      dragging = false;
      dragMoved = false;
      if (!wasDrag && ev.button === 0) {
        const rect = canvas.getBoundingClientRect();
        deps.onViewport(rect.width, rect.height);
        const sx = ev.clientX - rect.left;
        const sy = ev.clientY - rect.top;
        const [wx, wy] = deps.cameraCtrl.screenToWorld(sx, sy);
        const pick = deps.picker.pick(wx, wy, deps.cameraCtrl.snapshot().scale);
        deps.callbacks.onClick?.(pick, sx, sy);
      }
    },
    captureOpts,
  );

  scope.ownListener(
    canvas,
    "pointerleave",
    (ev) => {
      ev.stopImmediatePropagation();
      dragging = false;
      dragMoved = false;
      if (lastHoverKey !== "-1:-1") {
        lastHoverKey = "-1:-1";
        deps.callbacks.onHover?.({ nodeDense: -1, nodeRawId: null, clusterId: null }, 0, 0);
      }
    },
    captureOpts,
  );

  scope.ownListener(
    canvas,
    "wheel",
    (ev) => {
      ev.preventDefault();
      ev.stopImmediatePropagation();
      const rect = canvas.getBoundingClientRect();
      deps.onViewport(rect.width, rect.height);
      const factor = ev.deltaY < 0 ? 1.18 : 1 / 1.18;
      deps.cameraCtrl.zoomAtScreen(ev.clientX - rect.left, ev.clientY - rect.top, factor);
      deps.onCameraMoved();
    },
    wheelOpts,
  );

  const onKeyDown = (ev: KeyboardEvent): void => {
    if (shouldSuppressHotkey(ev)) return;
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
    } else if (key === "arrowright" || key === "d") {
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
  scope.onDispose(() => {
    window.removeEventListener("keydown", onKeyDown, true);
  });
}
