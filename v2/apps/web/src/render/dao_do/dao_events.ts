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

export interface DaoCanvasBindOptions {
  /** Optional gate disabling hotkeys while `side_trees` or overlays block the canvas (RC507-P1-09). */
  readonly isInteractive?: (() => boolean) | undefined;
  /** Optional v1 keyboard callbacks (`RC16-7B-P1-02`, `IC-W17-M4-INT-01`: Shift+Arrow, Home, Enter/P). */
  readonly onStepSelection?: ((dx: number, dy: number) => void) | undefined;
  readonly onCenterOpen?: (() => void) | undefined;
  readonly onActivateSelected?: (() => void) | undefined;
}

export interface DaoEventBindingsDeps extends DaoCanvasBindOptions {
  readonly cameraCtrl: DaoCameraController;
  readonly picker: SpatialGridPicker;
  readonly callbacks: DaoSceneCallbacks;
  readonly onViewport: (width: number, height: number) => void;
  readonly onCameraMoved: () => void;
  readonly onFitView: () => void;
  readonly onZoomStep: (factor: number) => void;
  readonly onPanScreen: (dx: number, dy: number) => void;
}

/** Minimal DOM element shape for focus/target interactive-control guards (Node-testable). */
export interface InteractiveElementLike {
  readonly tagName?: string;
  readonly role?: string | null;
  readonly tabIndex?: number;
  readonly isContentEditable?: boolean;
  readonly contentEditable?: string;
  readonly href?: string;
  readonly parentElement?: InteractiveElementLike | null;
  readonly getAttribute?: (name: string) => string | null;
  readonly closest?: (selector: string) => unknown;
}

const INTERACTIVE_TAGS: ReadonlySet<string> = new Set([
  "BUTTON", "INPUT", "SELECT", "TEXTAREA", "SUMMARY", "OPTION",
]);

const INTERACTIVE_ROLES: ReadonlySet<string> = new Set([
  "button", "tab", "link", "menuitem", "menuitemcheckbox", "menuitemradio",
  "option", "checkbox", "radio", "switch", "combobox", "listbox", "slider",
  "spinbutton", "textbox", "searchbox",
]);

const INTERACTIVE_CONTROL_SELECTOR =
  'button, a[href], input, select, textarea, summary, option, [role="button"], [role="tab"], [role="link"], [role="menuitem"], [role="menuitemcheckbox"], [role="menuitemradio"], [role="checkbox"], [role="radio"], [role="switch"], [role="option"], [role="combobox"], [role="listbox"], [role="slider"], [role="spinbutton"], [role="textbox"], [role="searchbox"], [contenteditable=""], [contenteditable="true"], [contenteditable="plaintext-only"]';

function isInteractiveElement(el: InteractiveElementLike | null | undefined): boolean {
  if (el === null || el === undefined) return false;
  const leafTag = (el.tagName ?? "").toUpperCase();
  if (leafTag !== "BODY" && leafTag !== "HTML" && leafTag !== "CANVAS") {
    const tiAttr = el.getAttribute?.("tabindex");
    if (tiAttr === "0" || (tiAttr == null && typeof el.tabIndex === "number" && el.tabIndex >= 0)) {
      return true;
    }
  }
  if (typeof el.closest === "function") {
    try {
      if (el.closest(INTERACTIVE_CONTROL_SELECTOR) !== null) return true;
    } catch {
      // Ignore selector errors on synthetic stubs.
    }
  }
  let cur: InteractiveElementLike | null | undefined = el;
  for (let depth = 0; depth < 12 && cur !== null && cur !== undefined; depth += 1) {
    const tag = (cur.tagName ?? "").toUpperCase();
    if (tag === "BODY" || tag === "HTML") break;
    if (INTERACTIVE_TAGS.has(tag)) return true;
    if (tag === "A" && (cur.getAttribute?.("href") != null || (typeof cur.href === "string" && cur.href.length > 0))) {
      return true;
    }
    const role = (cur.getAttribute?.("role") ?? cur.role ?? "").trim().toLowerCase();
    if (INTERACTIVE_ROLES.has(role)) return true;
    if (cur.isContentEditable === true) return true;
    const ce = cur.contentEditable ?? cur.getAttribute?.("contenteditable") ?? null;
    if (ce === "" || ce === "true" || ce === "plaintext-only") return true;
    cur = cur.parentElement;
  }
  return false;
}

/**
 * Returns true when `activeElement` (or `eventTarget`) is a focused interactive control
 * (`<button>`, `[role="button"]` like `DaoDoMinimap`, `[role="tab"]`, `a[href]`, form control,
 * or focusable `[tabindex="0"]` control) so capture-phase canvas hotkeys never swallow native `Enter`.
 */
export function isInteractiveActionTarget(
  activeElement?: InteractiveElementLike | null,
  eventTarget?: EventTarget | null,
): boolean {
  const active =
    activeElement !== undefined
      ? activeElement
      : typeof document !== "undefined"
        ? (document.activeElement as InteractiveElementLike | null)
        : null;
  if (isInteractiveElement(active)) return true;
  if (eventTarget !== undefined && eventTarget !== null && typeof eventTarget === "object") {
    if (isInteractiveElement(eventTarget as InteractiveElementLike)) return true;
  }
  return false;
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
  let lastMoveTimeMs = 0;
  let dragVelX = 0;
  let dragVelY = 0;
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
      lastMoveTimeMs = typeof performance !== "undefined" ? performance.now() : Date.now();
      dragVelX = 0;
      dragVelY = 0;
      deps.cameraCtrl.cancelMotion();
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
        const nowMs = typeof performance !== "undefined" ? performance.now() : Date.now();
        const dtSec = Math.max(0.004, Math.min(0.1, (nowMs - lastMoveTimeMs) / 1000));
        lastMoveTimeMs = nowMs;
        if (!dragMoved && Math.hypot(ev.clientX - dragStartX, ev.clientY - dragStartY) >= DRAG_THRESHOLD_PX) {
          dragMoved = true;
        }
        if (dragMoved) {
          dragVelX = dragVelX * 0.45 + (dx / dtSec) * 0.55;
          dragVelY = dragVelY * 0.45 + (dy / dtSec) * 0.55;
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
      const vx = dragVelX;
      const vy = dragVelY;
      const releaseAgeMs = (typeof performance !== "undefined" ? performance.now() : Date.now()) - lastMoveTimeMs;
      endDrag();
      if (wasDrag) {
        if (releaseAgeMs < 90) {
          deps.cameraCtrl.applyPanImpulse(vx, vy);
          deps.onCameraMoved();
        }
      } else if (ev.button === 0) {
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
    const interactiveFocus = isInteractiveActionTarget(undefined, ev.target);
    if (key === "0") {
      ev.stopImmediatePropagation();
      deps.onFitView();
    } else if (key === "+" || key === "=") {
      ev.stopImmediatePropagation();
      deps.onZoomStep(1.28);
    } else if (key === "-") {
      ev.stopImmediatePropagation();
      deps.onZoomStep(1 / 1.28);
    } else if (key === "home") {
      if (!interactiveFocus && deps.onCenterOpen !== undefined) {
        ev.stopImmediatePropagation();
        deps.onCenterOpen();
      }
    } else if (key === "enter" || key === "p") {
      if (!interactiveFocus && deps.onActivateSelected !== undefined) {
        ev.stopImmediatePropagation();
        deps.onActivateSelected();
      }
    } else if (key === "arrowleft") {
      if (ev.shiftKey) {
        if (deps.onStepSelection !== undefined) {
          ev.stopImmediatePropagation();
          deps.onStepSelection(-1, 0);
        }
      } else {
        ev.stopImmediatePropagation();
        deps.onPanScreen(90, 0);
      }
    } else if (key === "arrowright") {
      if (ev.shiftKey) {
        if (deps.onStepSelection !== undefined) {
          ev.stopImmediatePropagation();
          deps.onStepSelection(1, 0);
        }
      } else {
        ev.stopImmediatePropagation();
        deps.onPanScreen(-90, 0);
      }
    } else if (key === "arrowup") {
      if (ev.shiftKey) {
        if (deps.onStepSelection !== undefined) {
          ev.stopImmediatePropagation();
          deps.onStepSelection(0, -1);
        }
      } else {
        ev.stopImmediatePropagation();
        deps.onPanScreen(0, 90);
      }
    } else if (key === "arrowdown") {
      if (ev.shiftKey) {
        if (deps.onStepSelection !== undefined) {
          ev.stopImmediatePropagation();
          deps.onStepSelection(0, 1);
        }
      } else {
        ev.stopImmediatePropagation();
        deps.onPanScreen(0, -90);
      }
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
