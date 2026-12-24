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
  readonly isContentEditable?: boolean;
  readonly contentEditable?: string;
  blur?: () => void;
  getAttribute?: (name: string) => string | null;
}

/** Returns true when `el` is an `<input>`, `<textarea>`, or `contentEditable` element. */
export function isTextInputElement(el: FocusElementLike | null | undefined): boolean {
  if (el === null || el === undefined) {
    return false;
  }
  const tag = (el.tagName ?? "").toUpperCase();
  if (tag === "INPUT" || tag === "TEXTAREA") {
    return true;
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
  let consumed = false;
  if (isImeComposingEvent(ev)) {
    onCancelComposition?.();
    consumed = true;
  }
  const target = resolveActiveElement(activeElement);
  if (isTextInputElement(target)) {
    if (typeof target?.blur === "function") {
      target.blur();
    }
    consumed = true;
  }
  if (consumed) {
    ev.preventDefault?.();
  }
  return consumed;
}
