/**
 * Pure (DOM-library-free) bookkeeping that lets an *uncontrolled* `<input>` mirror React state safely.
 *
 * A mirrored `<UncontrolledTextInput syncValue={x} onRawInput={setX} />` sees two kinds of `syncValue` change:
 * - an **echo** of text the user just typed, which must never be written back to the DOM (writing it back is
 *   exactly what drops Unikey / EVKey `Backspace + WM_CHAR` keystrokes and makes the caret jump), and
 * - a **programmatic** change (Clear button, map pick, world switch, modal reopen), which must always reach
 *   the DOM, even while the input still has focus.
 *
 * `ImeValueSync` tells them apart by remembering the raw values reported to the parent but not yet echoed.
 * A programmatic change that lands mid-composition is deferred until the composition ends.
 */

import { nfc } from "../../l10n/text_norm.js";

/** Minimal text-input shape written by `ImeValueSync` (Node-testable). */
export interface ValueElementLike {
  value: string;
}

/** What `ImeValueSync.sync()` did with an incoming `syncValue`. */
export type ImeSyncOutcome = "echo" | "unchanged" | "deferred" | "written";

/** Bounds bookkeeping when a parent ignores `onRawInput` instead of mirroring it. */
const MAX_PENDING_ECHOES = 64;

/** Tracks un-echoed keystrokes and composition-deferred resets for one mirrored uncontrolled input. */
export class ImeValueSync {
  private pendingEchoes: string[] = [];
  private deferredValue: string | null = null;
  private lastRaw: string | null = null;

  /** Records text the user typed, before it is reported to the parent. */
  noteInput(raw: string): void {
    // Newer user text supersedes a reset that was still waiting for the composition to end.
    this.deferredValue = null;
    this.lastRaw = raw;
    this.pendingEchoes.push(raw);
    if (this.pendingEchoes.length > MAX_PENDING_ECHOES) {
      this.pendingEchoes.shift();
    }
  }

  /** Handles `compositionstart`. */
  beginComposition(el: ValueElementLike): void {
    this.lastRaw = el.value;
  }

  /**
   * Handles `compositionend`: applies a deferred programmatic reset, and returns the final text when the
   * browser never reported it through an `input` event (otherwise `null`).
   */
  endComposition(el: ValueElementLike): string | null {
    if (this.flushDeferred(el) || this.lastRaw === null || el.value === this.lastRaw) {
      return null;
    }
    this.noteInput(el.value);
    return el.value;
  }

  /** Handles blur: applies any deferred reset and forgets keystrokes the parent never echoed. */
  settle(el: ValueElementLike): void {
    this.flushDeferred(el);
    this.pendingEchoes = [];
  }

  /** Applies a changed `syncValue`, writing to the element only for programmatic changes. */
  sync(el: ValueElementLike, next: string, composing: boolean): ImeSyncOutcome {
    const echoIndex = this.pendingEchoes.indexOf(next);
    if (echoIndex >= 0) {
      this.pendingEchoes.splice(0, echoIndex + 1);
      return "echo";
    }
    this.pendingEchoes = [];
    const target = nfc(next);
    if (el.value === next || el.value === target) {
      this.deferredValue = null;
      return "unchanged";
    }
    if (composing) {
      this.deferredValue = target;
      return "deferred";
    }
    this.write(el, target);
    return "written";
  }

  private flushDeferred(el: ValueElementLike): boolean {
    if (this.deferredValue === null) {
      return false;
    }
    this.write(el, this.deferredValue);
    return true;
  }

  private write(el: ValueElementLike, value: string): void {
    this.deferredValue = null;
    this.lastRaw = value;
    if (el.value !== value) {
      el.value = value;
    }
  }
}
