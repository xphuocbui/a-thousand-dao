/**
 * Vietnamese IME & text-input hotkey guards mirroring `src/ui/input/input_guards.gd`.
 *
 * On Windows, Unikey and EVKey bypass TSF preedit and inject synthetic `Backspace`
 * + `WM_CHAR` events, so the focused `<input>` / `<textarea>` / `contentEditable`
 * check is authoritative alongside `isComposing` and `keyCode === 229`.
 */

/** Minimal keyboard event shape inspected by hotkey/IME guards. */
export interface KeyboardEventLike {
  readonly key?: string;
  readonly isComposing?: boolean;
  readonly keyCode?: number;
  readonly which?: number;
  readonly ctrlKey?: boolean;
  readonly altKey?: boolean;
  readonly metaKey?: boolean;
  readonly preventDefault?: () => void;
}

/** Minimal DOM element shape for focus/blur text-input guards (Node-testable). */
export interface FocusElementLike {
  readonly tagName?: string;
  readonly type?: string;
  readonly isContentEditable?: boolean;
  readonly contentEditable?: string;
  blur?: () => void;
  getAttribute?: (name: string) => string | null;
}

const NON_TEXT_INPUT_TYPES: ReadonlySet<string> = new Set([
  "checkbox",
  "radio",
  "range",
  "button",
  "submit",
  "reset",
  "image",
  "file",
  "color",
  "hidden",
]);

/** Returns true when `el` is a text-entry `<input>`, `<textarea>`, or `contentEditable` element (`RC608-P1-03`). */
export function isTextInputElement(el: FocusElementLike | null | undefined): boolean {
  if (el === null || el === undefined) {
    return false;
  }
  const tag = (el.tagName ?? "").toUpperCase();
  if (tag === "TEXTAREA") {
    return true;
  }
  if (tag === "INPUT") {
    const rawType = (el.type ?? el.getAttribute?.("type") ?? "text").trim().toLowerCase();
    return !NON_TEXT_INPUT_TYPES.has(rawType);
  }
  if (el.isContentEditable === true) {
    return true;
  }
  const attr = el.contentEditable ?? el.getAttribute?.("contenteditable") ?? null;
  if (attr === "" || attr === "true" || attr === "plaintext-only") {
    return true;
  }
  return false;
}

/** Canonical overlay IDs covering background popovers (synced dynamically from `overlayRegistry` at runtime). */
const DEFAULT_HIGHER_OVERLAY_IDS: readonly string[] = [
  "game_menu",
  "title_new_game",
  "event_modal",
  "material_picker",
  "god_mode",
  "observer_journal",
  "perk_picker",
  "places_panel",
  "map_context",
];

let registeredHigherOverlayIds: readonly string[] = DEFAULT_HIGHER_OVERLAY_IDS;

/** Syncs the active `overlayRegistry` IDs into the Node-safe `isCoveredByHigherSurface()` selector (`RC8A-P1-02`). */
export function setRegisteredOverlayIds(ids: readonly string[]): void {
  const merged = new Set<string>(DEFAULT_HIGHER_OVERLAY_IDS);
  for (const id of ids) {
    const clean = id.trim();
    if (clean.length > 0) merged.add(clean);
  }
  registeredHigherOverlayIds = Array.from(merged);
}

export interface HigherSurfaceOptions {
  /** Leaves the tooltip layer out: a tooltip may own `Escape`, but it does not cover the popover it describes. */
  readonly ignoreTooltips?: boolean;
}

/** Builds the CSS selector for surfaces that cover background popovers (`RC8A-P1-02`, `RC8A-P3-03`, `RC15-8A-P1-08`). */
export function buildHigherSurfaceSelector(opts: HigherSurfaceOptions = {}): string {
  const parts = [
    ...(opts.ignoreTooltips === true ? [] : ['[data-testid="tooltip-layer"]']),
    '[data-testid="settings-modal"]',
    '[data-testid="map-lens-popover"]',
    '[data-testid="full-screen-host"]',
    '[data-testid="window-host-drawer"]',
    '[data-testid="season-pause-banner"]',
    '[data-testid="season-pause-banner-pill"]',
    ...registeredHigherOverlayIds.map((id) => `[data-testid="overlay-${id}"]`),
  ];
  return parts.join(", ");
}

interface HudPopoverEscEntry {
  readonly id: string;
  readonly zRank: number;
  readonly openSeq: number;
  readonly close?: () => void;
}

const hudPopoverEscRegistry = new Map<string, HudPopoverEscEntry>();
let nextHudPopoverEscSeq = 1;

function pickTopHudPopoverEsc(): HudPopoverEscEntry | null {
  let best: HudPopoverEscEntry | null = null;
  for (const entry of hudPopoverEscRegistry.values()) {
    if (
      best === null ||
      entry.zRank > best.zRank ||
      (entry.zRank === best.zRank && entry.openSeq > best.openSeq)
    ) {
      best = entry;
    }
  }
  return best;
}

/** Registers an open HUD popover for z-order / LIFO Escape arbitration (`RC15-8A-P1-08`). */
export function registerHudPopoverEsc(
  id: string,
  zRank: number,
  close?: () => void,
): () => void {
  const openSeq = nextHudPopoverEscSeq++;
  const entry: HudPopoverEscEntry = close !== undefined ? { id, zRank, openSeq, close } : { id, zRank, openSeq };
  hudPopoverEscRegistry.set(id, entry);
  return () => {
    if (hudPopoverEscRegistry.get(id)?.openSeq === openSeq) {
      hudPopoverEscRegistry.delete(id);
    }
  };
}

/** Returns true when `id` is the highest-z / most-recently-opened HUD popover (`RC15-8A-P1-08`). */
export function isTopHudPopoverEsc(id: string): boolean {
  const top = pickTopHudPopoverEsc();
  return top === null || top.id === id;
}

/** Closes the topmost registered HUD popover when not covered by a higher surface (for tests/imperative unwind). */
export function dismissTopHudPopoverEsc(): boolean {
  if (isCoveredByHigherSurface()) {
    return false;
  }
  const top = pickTopHudPopoverEsc();
  if (top === null) {
    return false;
  }
  hudPopoverEscRegistry.delete(top.id);
  top.close?.();
  return true;
}

/**
 * Returns true when a higher-priority modal, Z7 overlay, full-screen route, or open tooltip layer covers
 * background popovers (`RC8A-P1-02`) so local popovers never steal `Escape`.
 */
export function isCoveredByHigherSurface(opts: HigherSurfaceOptions = {}): boolean {
  if (typeof document === "undefined") {
    return false;
  }
  return document.querySelector(buildHigherSurfaceSelector(opts)) !== null;
}

/** Returns true when the keyboard event belongs to an active IME composition pass. */
export function isImeComposingEvent(ev: KeyboardEventLike | null | undefined): boolean {
  if (ev === null || ev === undefined) {
    return false;
  }
  return ev.isComposing === true || ev.keyCode === 229 || ev.which === 229;
}

function resolveActiveElement(
  explicit?: FocusElementLike | null,
): FocusElementLike | null {
  if (explicit !== undefined) {
    return explicit;
  }
  if (typeof document !== "undefined") {
    return document.activeElement as FocusElementLike | null;
  }
  return null;
}

/**
 * Returns true whenever IME composition is active (`isComposing || keyCode === 229`)
 * OR the active focus target is `<input>`, `<textarea>`, or `contentEditable`.
 */
export function isTextInputActive(
  ev?: KeyboardEventLike | null,
  activeElement?: FocusElementLike | null,
): boolean {
  if (isImeComposingEvent(ev)) {
    return true;
  }
  return isTextInputElement(resolveActiveElement(activeElement));
}

/**
 * Returns true when global single-letter/navigation hotkeys must be suppressed.
 * Allows `Escape` (handled by first-Esc blur-before-close) and `Ctrl+Alt+*` chords.
 */
export function shouldSuppressHotkey(
  ev: KeyboardEventLike,
  activeElement?: FocusElementLike | null,
): boolean {
  if (!isTextInputActive(ev, activeElement)) {
    return false;
  }
  if (ev.key === "Escape") {
    return false;
  }
  if (ev.ctrlKey === true && ev.altKey === true && !isImeComposingEvent(ev)) {
    return false;
  }
  return true;
}

/**
 * First-`Esc` blur-before-close helper matching `InputGuards.cancel_text_input`.
 *
 * When a text field is focused or IME composition is active, blurs the field /
 * calls `onCancelComposition` and returns `true` so callers consume the Escape
 * before passing it to `EscRouter`. Returns `false` otherwise.
 */
export function handleEscapeBlurFirst(
  ev: KeyboardEventLike,
  activeElement?: FocusElementLike | null,
  onCancelComposition?: () => void,
): boolean {
  if (ev.key !== "Escape") {
    return false;
  }
  // Mid-IME composition: notify caller and let the OS/IME cancel the preedit without ripping focus (`RC608-P1-04`).
  if (isImeComposingEvent(ev)) {
    onCancelComposition?.();
    return true;
  }
  const target = resolveActiveElement(activeElement);
  if (isTextInputElement(target)) {
    if (typeof target?.blur === "function") {
      target.blur();
    }
    ev.preventDefault?.();
    return true;
  }
  return false;
}
