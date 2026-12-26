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
 */

import {
  useEffect,
  useRef,
  type FocusEvent,
  type KeyboardEvent,
  type RefObject,
} from "react";
import { fold, nfc } from "../../l10n/text_norm.js";
import { handleEscapeBlurFirst, isImeComposingEvent } from "./input_guards.js";

const DEFAULT_DEBOUNCE_MS = 120;

export interface UncontrolledTextInputProps {
  readonly defaultValue?: string;
  readonly placeholder?: string;
  readonly className?: string;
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
  placeholder,
  className,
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
}: UncontrolledTextInputProps) {
  const internalRef = useRef<HTMLInputElement | null>(null);
  const composingRef = useRef(false);
  const skipNextBlurCommitRef = useRef(false);
  const timerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const targetRef = inputRef ?? internalRef;

  const clearDebounce = (): void => {
    if (timerRef.current !== null) {
      clearTimeout(timerRef.current);
      timerRef.current = null;
    }
  };

  useEffect(() => {
    return clearDebounce;
  }, []);

  // Only sync external defaultValue changes when the element is NOT focused or composing.
  useEffect(() => {
    const el = targetRef.current;
    if (el === null || composingRef.current) {
      return;
    }
    if (typeof document !== "undefined" && document.activeElement === el) {
      return;
    }
    const next = nfc(defaultValue);
    if (el.value !== next) {
      el.value = next;
    }
  }, [defaultValue, targetRef]);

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

  const commitValue = (el: HTMLInputElement): string => {
    clearDebounce();
    const normalized = clampCommittedValue(nfc(el.value), maxLengthCommit);
    if (el.value !== normalized) {
      el.value = normalized;
    }
    onDebouncedChange?.(normalized, fold(normalized));
    onCommit?.(normalized);
    return normalized;
  };

  const handleCompositionStart = (): void => {
    composingRef.current = true;
  };

  const handleCompositionEnd = (): void => {
    composingRef.current = false;
    const el = targetRef.current;
    if (el !== null) {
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
      onRawInput?.(el.value);
      scheduleDebouncedEmit(el.value);
    }
  };

  const handleBlur = (ev: FocusEvent<HTMLInputElement>): void => {
    composingRef.current = false;
    if (skipNextBlurCommitRef.current) {
      skipNextBlurCommitRef.current = false;
      clearDebounce();
      return;
    }
    commitValue(ev.currentTarget);
  };

  const handleKeyDown = (ev: KeyboardEvent<HTMLInputElement>): void => {
    if (ev.key === "Escape") {
      if (composingRef.current || isImeComposingEvent(ev.nativeEvent)) {
        // Cancel IME composition without blurring or committing preedit text (`RC15-8A-P1-08`).
        ev.preventDefault();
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
      placeholder={placeholder}
      aria-label={ariaLabel}
      disabled={disabled}
      autoFocus={autoFocus}
      defaultValue={defaultValue}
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
