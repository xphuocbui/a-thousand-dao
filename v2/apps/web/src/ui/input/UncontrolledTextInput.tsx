/**
 * Uncontrolled `<input>` safe for Windows Unikey / EVKey Vietnamese typing.
 *
 * Rules enforced (see `design/gdd/localization.md` Rule 12 & `wave2-spec.md`):
 * 1. Uses `defaultValue` + `ref` ONLY — NEVER controlled `value={state}` on keystrokes.
 * 2. Never sets HTML `maxLength` (breaks synthetic `Backspace + WM_CHAR` mid-tone).
 *    Optional `maxLengthCommit` clamps only during commit/blur normalization.
 * 3. Runs `nfc()` ONLY on `blur` or `Enter` commit (never while composing/typing).
 * 4. Emits an optional 120 ms debounced `(raw, folded)` callback via `fold()` for search filtering.
 * 5. First `Escape` blurs the input before closing enclosing modals/panels.
 * 6. To mirror React state, pass `syncValue={x} onRawInput={setX}`: typed text is never written back, while
 *    programmatic changes (Clear, map pick, world switch) reach the DOM even when focused (`ImeValueSync`).
 *
 * Raw controlled text inputs under `v2/apps/web/src/` are rejected by `v2_check.py --only banned` (T-115).
 */

import {
  useEffect,
  useLayoutEffect,
  useRef,
  type CSSProperties,
  type FocusEvent,
  type KeyboardEvent,
  type RefObject,
} from "react";
import { fold, nfc } from "../../l10n/text_norm.js";
import { handleEscapeBlurFirst, isImeComposingEvent } from "./input_guards.js";
import { ImeValueSync } from "./ime_value_sync.js";

const DEFAULT_DEBOUNCE_MS = 120;

export interface UncontrolledTextInputProps {
  /** Initial text; later changes apply only while the input is not focused. Ignored when `syncValue` is set. */
  readonly defaultValue?: string;
  /** Parent state mirrored verbatim from `onRawInput`; any other change is applied as a programmatic reset. */
  readonly syncValue?: string;
  readonly placeholder?: string;
  readonly className?: string;
  readonly style?: CSSProperties;
  readonly "data-testid"?: string;
  readonly id?: string;
  readonly name?: string;
  readonly type?: "text" | "search";
  readonly ariaLabel?: string;
  readonly disabled?: boolean;
  readonly autoFocus?: boolean;
  readonly debounceMs?: number;
  readonly maxLengthCommit?: number;
  readonly inputRef?: RefObject<HTMLInputElement | null>;
  readonly onCommit?: (nfcValue: string) => void;
  readonly onEnterCommit?: (nfcValue: string) => void;
  readonly onRawInput?: (rawValue: string) => void;
  readonly onDebouncedChange?: (rawValue: string, foldedValue: string) => void;
  readonly onEscapeBlur?: () => void;
  /** Runs before the built-in Escape/Enter handling, which is skipped if it calls `preventDefault()`. */
  readonly onKeyDown?: (ev: KeyboardEvent<HTMLInputElement>) => void;
}

function clampCommittedValue(value: string, maxLengthCommit?: number): string {
  if (maxLengthCommit === undefined || maxLengthCommit <= 0) {
    return value;
  }
  const chars = Array.from(value);
  return chars.length > maxLengthCommit
    ? chars.slice(0, maxLengthCommit).join("")
    : value;
}

/**
 * Uncontrolled text input that preserves Vietnamese IME composition under Unikey/EVKey.
 */
export function UncontrolledTextInput({
  defaultValue = "",
  syncValue,
  placeholder,
  className,
  style,
  "data-testid": dataTestId,
  id,
  name,
  type = "text",
  ariaLabel,
  disabled = false,
  autoFocus = false,
  debounceMs = DEFAULT_DEBOUNCE_MS,
  maxLengthCommit,
  inputRef,
  onCommit,
  onEnterCommit,
  onRawInput,
  onDebouncedChange,
  onEscapeBlur,
  onKeyDown,
}: UncontrolledTextInputProps) {
  const internalRef = useRef<HTMLInputElement | null>(null);
  const composingRef = useRef(false);
  const skipNextBlurCommitRef = useRef(false);
  const timerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const targetRef = inputRef ?? internalRef;
  const syncRef = useRef<ImeValueSync | null>(null);
  syncRef.current ??= new ImeValueSync();
  const valueSync = syncRef.current;
  // Frozen in mirrored mode so React never touches the DOM `value` attribute while the user types.
  const initialSyncValueRef = useRef(syncValue === undefined ? null : nfc(syncValue));
  const mirrored = syncValue !== undefined;

  const clearDebounce = (): void => {
    if (timerRef.current !== null) {
      clearTimeout(timerRef.current);
      timerRef.current = null;
    }
  };

  useEffect(() => {
    return clearDebounce;
  }, []);

  // Layout effect: a programmatic reset must land before the next native keystroke can be processed.
  useLayoutEffect(() => {
    const el = targetRef.current;
    if (el !== null && syncValue !== undefined) {
      const outcome = valueSync.sync(el, syncValue, composingRef.current);
      if (outcome === "written" && timerRef.current !== null) {
        // A reset supersedes the debounced emit of the text it replaced.
        clearTimeout(timerRef.current);
        timerRef.current = null;
      }
    }
  }, [syncValue, targetRef, valueSync]);

  // Only sync external defaultValue changes when the element is NOT focused or composing.
  useEffect(() => {
    const el = targetRef.current;
    if (mirrored || el === null || composingRef.current) {
      return;
    }
    if (typeof document !== "undefined" && document.activeElement === el) {
      return;
    }
    const next = nfc(defaultValue);
    if (el.value !== next) {
      el.value = next;
    }
  }, [defaultValue, mirrored, targetRef]);

  const scheduleDebouncedEmit = (rawValue: string): void => {
    if (onDebouncedChange === undefined) {
      return;
    }
    clearDebounce();
    timerRef.current = setTimeout(() => {
      timerRef.current = null;
      onDebouncedChange(rawValue, fold(rawValue));
    }, Math.max(0, debounceMs));
  };

  const emitRaw = (raw: string): void => {
    valueSync.noteInput(raw);
    onRawInput?.(raw);
  };

  const commitValue = (el: HTMLInputElement): string => {
    clearDebounce();
    const normalized = clampCommittedValue(nfc(el.value), maxLengthCommit);
    if (el.value !== normalized) {
      el.value = normalized;
      if (mirrored) {
        emitRaw(normalized);
      }
    }
    onDebouncedChange?.(normalized, fold(normalized));
    onCommit?.(normalized);
    return normalized;
  };

  const handleCompositionStart = (): void => {
    composingRef.current = true;
    const el = targetRef.current;
    if (el !== null) {
      valueSync.beginComposition(el);
    }
  };

  const handleCompositionEnd = (): void => {
    composingRef.current = false;
    const el = targetRef.current;
    if (el !== null) {
      const unreported = valueSync.endComposition(el);
      if (unreported !== null) {
        onRawInput?.(unreported);
      }
      scheduleDebouncedEmit(el.value);
    }
  };

  const handleFocus = (): void => {
    skipNextBlurCommitRef.current = false;
  };

  const handleInput = (): void => {
    skipNextBlurCommitRef.current = false;
    const el = targetRef.current;
    if (el !== null) {
      emitRaw(el.value);
      scheduleDebouncedEmit(el.value);
    }
  };

  const handleBlur = (ev: FocusEvent<HTMLInputElement>): void => {
    composingRef.current = false;
    valueSync.settle(ev.currentTarget);
    if (skipNextBlurCommitRef.current) {
      skipNextBlurCommitRef.current = false;
      clearDebounce();
      return;
    }
    commitValue(ev.currentTarget);
  };

  const handleKeyDown = (ev: KeyboardEvent<HTMLInputElement>): void => {
    if (onKeyDown !== undefined) {
      onKeyDown(ev);
      if (ev.defaultPrevented) {
        return;
      }
    }
    if (ev.key === "Escape") {
      if (composingRef.current || isImeComposingEvent(ev.nativeEvent)) {
        // Let OS IME cancel composition preedit natively without closing enclosing modals (`RC16-8A-P1-02`).
        ev.stopPropagation();
        composingRef.current = false;
        return;
      }
      // Prevent blur triggered by Escape from firing `onCommit` mutation (`RC608-P1-04`).
      skipNextBlurCommitRef.current = true;
      const consumed = handleEscapeBlurFirst(ev.nativeEvent, ev.currentTarget, () => {
        composingRef.current = false;
      });
      if (consumed) {
        ev.stopPropagation();
        onEscapeBlur?.();
      } else {
        skipNextBlurCommitRef.current = false;
      }
      return;
    }
    if (ev.key === "Enter" && !composingRef.current && !isImeComposingEvent(ev.nativeEvent)) {
      const normalized = commitValue(ev.currentTarget);
      onEnterCommit?.(normalized);
    }
  };

  return (
    <input
      ref={targetRef}
      type={type}
      id={id}
      name={name}
      className={className}
      style={style}
      data-testid={dataTestId}
      placeholder={placeholder}
      aria-label={ariaLabel}
      disabled={disabled}
      autoFocus={autoFocus}
      defaultValue={initialSyncValueRef.current ?? defaultValue}
      autoComplete="off"
      spellCheck={false}
      onCompositionStart={handleCompositionStart}
      onCompositionEnd={handleCompositionEnd}
      onFocus={handleFocus}
      onInput={handleInput}
      onBlur={handleBlur}
      onKeyDown={handleKeyDown}
    />
  );
}
