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

/** Unit screen direction of each arrow key. */
const ARROW_DIRECTIONS: ReadonlyMap<string, readonly [number, number]> = new Map([
  ["arrowleft", [-1, 0]], ["arrowright", [1, 0]], ["arrowup", [0, -1]], ["arrowdown", [0, 1]],
]);
const ARROW_PAN_PX = 90;

const ARROW_ROLES: ReadonlySet<string> = new Set([
  "slider", "spinbutton", "listbox", "option", "combobox", "radio", "menuitem", "menuitemcheckbox", "menuitemradio",
]);
const ARROW_INPUT_TYPES: ReadonlySet<string> = new Set(["radio", "range", "number"]);

const ARROW_CONTROL_SELECTOR = [
  "select", "textarea",
  ...[...ARROW_INPUT_TYPES].map((type) => `input[type="${type}"]`),
  ...[...ARROW_ROLES].map((role) => `[role="${role}"]`),
].join(", ");

/**
 * True when the focused control, or a widget it sits in (a `<span>` inside `[role="option"]`), moves its own value
 * or option with arrow keys, so the canvas must leave them alone. Plain buttons do not: arrows still pan after a click.
 */
export function consumesArrowKeys(target: EventTarget | InteractiveElementLike | null | undefined): boolean {
  if (target === null || target === undefined) return false;
  const el = target as InteractiveElementLike;
  if (typeof el.closest === "function") {
    try {
      if ((el.closest(ARROW_CONTROL_SELECTOR) ?? null) !== null) return true;
    } catch {
      // Ignore selector errors on synthetic stubs.
    }
  }
  let cur: InteractiveElementLike | null | undefined = el;
  for (let depth = 0; depth < 12 && cur !== null && cur !== undefined; depth += 1) {
    const tag = (cur.tagName ?? "").toUpperCase();
    if (tag === "BODY" || tag === "HTML") break;
    if (tag === "SELECT" || tag === "TEXTAREA") return true;
    if (tag === "INPUT" && ARROW_INPUT_TYPES.has((cur.getAttribute?.("type") ?? "text").toLowerCase())) return true;
    if (ARROW_ROLES.has((cur.getAttribute?.("role") ?? cur.role ?? "").trim().toLowerCase())) return true;
    cur = cur.parentElement;
  }
  return false;
}

/** Takes a key for the canvas: no other listener sees it and no focused panel scrolls because of it. */
function claimKey(ev: { stopImmediatePropagation(): void; preventDefault?(): void }): void {
  ev.stopImmediatePropagation();
  ev.preventDefault?.();
}

/** The wheel fields the canvas reads. */
export interface WheelInput {
  readonly deltaX?: number;
  readonly deltaY: number;
  readonly deltaMode?: number;
  readonly shiftKey?: boolean;
  readonly ctrlKey?: boolean;
}

export type WheelAction =
  | { readonly kind: "zoom"; readonly factor: number }
  | { readonly kind: "pan"; readonly dx: number };

/** Zoom per wheel pixel: a 100 px mouse notch is about 1.16x, a 2 px trackpad tick about 1.003x. */
const WHEEL_ZOOM_BASE = 1.0015;
/** One event never moves the camera further than this, however hard the wheel or trackpad is flicked. */
const WHEEL_MAX_DELTA_PX = 240;
/** Firefox reports three lines per notch. */
const WHEEL_LINE_PX = 100 / 3;
/** Browsers report trackpad pinches as ctrl+wheel with very small deltas. */
const PINCH_GAIN = 6;
/** The gain fades out here, just under a 100 px mouse notch, so ctrl + mouse wheel zooms like the plain wheel. */
const PINCH_CAP_PX = 96;

/** Converts a wheel delta to CSS pixels (`deltaMode` 0 = pixels, 1 = lines, 2 = pages), clamped per event. */
export function normalizeWheelDelta(delta: number | undefined, deltaMode: number | undefined, pagePx: number): number {
  if (delta === undefined || !Number.isFinite(delta)) return 0;
  const page = Number.isFinite(pagePx) ? Math.max(pagePx, 1) : 1;
  const px = delta * (deltaMode === 1 ? WHEEL_LINE_PX : deltaMode === 2 ? page : 1);
  return Math.max(-WHEEL_MAX_DELTA_PX, Math.min(WHEEL_MAX_DELTA_PX, px));
}

/**
 * Maps a wheel event to a proportional zoom, or to a sideways pan for Shift+wheel and horizontal trackpad swipes
 * (browsers turn Shift+wheel into `deltaX`, which must never zoom). `null` when the event carries no movement.
 */
export function resolveWheelAction(ev: WheelInput, pagePx: number): WheelAction | null {
  const dx = normalizeWheelDelta(ev.deltaX, ev.deltaMode, pagePx);
  const dy = normalizeWheelDelta(ev.deltaY, ev.deltaMode, pagePx);
  const pinch = ev.ctrlKey === true;
  if (!pinch && (ev.shiftKey === true || Math.abs(dx) > Math.abs(dy))) {
    const pan = Math.abs(dx) > Math.abs(dy) ? dx : dy;
    return pan === 0 ? null : { kind: "pan", dx: pan };
  }
  if (dy === 0) return null;
  const absDy = Math.abs(dy);
  const zoomPx = pinch ? Math.sign(dy) * Math.max(absDy, Math.min(absDy * PINCH_GAIN, PINCH_CAP_PX)) : dy;
  return { kind: "zoom", factor: Math.pow(WHEEL_ZOOM_BASE, -zoomPx) };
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
      const rect = canvas.getBoundingClientRect();
      const action = resolveWheelAction(ev, rect.height);
      if (action === null) return;
      deps.onViewport(rect.width, rect.height);
      if (action.kind === "pan") deps.cameraCtrl.panByScreenDelta(-action.dx, 0);
      else deps.cameraCtrl.zoomAtScreen(ev.clientX - rect.left, ev.clientY - rect.top, action.factor);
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
        claimKey(ev);
        deps.onCenterOpen();
      }
    } else if (key === "enter" || key === "p") {
      if (!interactiveFocus && deps.onActivateSelected !== undefined) {
        ev.stopImmediatePropagation();
        deps.onActivateSelected();
      }
    } else {
      const dir = ARROW_DIRECTIONS.get(key);
      const focused = typeof document !== "undefined" ? document.activeElement : null;
      if (dir === undefined || consumesArrowKeys(ev.target) || consumesArrowKeys(focused)) return;
      if (!ev.shiftKey) {
        claimKey(ev);
        deps.onPanScreen(0 - dir[0] * ARROW_PAN_PX, 0 - dir[1] * ARROW_PAN_PX);
      } else if (deps.onStepSelection !== undefined) {
        claimKey(ev);
        deps.onStepSelection(dir[0], dir[1]);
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
