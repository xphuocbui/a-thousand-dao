/**
 * Leave guard of the `D` hotkey (`T-033`). The shell closes this full screen on `D` without asking, but it ignores
 * a key press somebody already handled. The shell listens on `window`, so while a plan is pending this takes `D` one
 * step earlier, on `document`, and asks first, like Back and Esc do.
 */

import { useEffect, useRef } from "react";
import { isImeComposingEvent, shouldSuppressHotkey } from "../../input/input_guards.js";
import { getCachedPersistedSettings } from "../../settings/settings_helpers.js";
import { hasBlockingDaoOverlay } from "./dao_screen_helpers.js";

type LeaveKeyEvent = Pick<
  KeyboardEvent,
  "key" | "defaultPrevented" | "repeat" | "ctrlKey" | "metaKey" | "altKey" | "isComposing" | "keyCode" | "target"
>;

/** True when `ev` is the `D` press that would make the shell close Dao Do. */
export function isDaoLeaveHotkey(ev: LeaveKeyEvent): boolean {
  return (
    !ev.defaultPrevented && !ev.ctrlKey && !ev.metaKey && !ev.altKey &&
    ev.key.toLowerCase() === "d" && !isImeComposingEvent(ev) && !shouldSuppressHotkey(ev)
  );
}

/** The debug console takes every key while it is open; the shell stands down for it as well. */
function isDebugConsoleOpen(): boolean {
  return document.querySelector('[data-testid="debug-console-drawer"]') !== null;
}

/**
 * Calls `onRequestLeave` instead of letting `D` close the screen while `hasPlan`. `letterHotkeys` is the live
 * setting; until it has loaded the persisted one counts.
 */
export function useDaoLeaveHotkey(hasPlan: boolean, onRequestLeave: () => void, letterHotkeys?: boolean | null): void {
  const requestRef = useRef(onRequestLeave);
  requestRef.current = onRequestLeave;
  const letterHotkeysRef = useRef(letterHotkeys);
  letterHotkeysRef.current = letterHotkeys;
  useEffect(() => {
    if (!hasPlan) return undefined;
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (!isDaoLeaveHotkey(ev)) return;
      const isEnabled = letterHotkeysRef.current ?? getCachedPersistedSettings().letter_hotkeys !== false;
      if (!isEnabled || isDebugConsoleOpen() || hasBlockingDaoOverlay()) return;
      ev.preventDefault();
      if (!ev.repeat) requestRef.current();
    };
    document.addEventListener("keydown", onKeyDown);
    return () => document.removeEventListener("keydown", onKeyDown);
  }, [hasPlan]);
}
