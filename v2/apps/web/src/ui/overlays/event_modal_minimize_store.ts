/**
 * Tiny pure-TS external store syncing `EventDialogueModal` minimize ("Peek Map") state
 * across `ShellWindowHosts` (`inert` release) and `useShellHotkeys` (deterministic Escape unwind)
 * without polluting `modal_focus.ts`'s global `escLayers` stack (`RC-W5B6-01`, `RC-W5B6-02`).
 *
 * Pure `.ts` helper module so `overlay_registry.ts`'s `*.tsx` glob skips it automatically.
 */

import { useSyncExternalStore } from "react";

let minimizedState = false;
let restoreCallback: (() => void) | null = null;
const listeners = new Set<() => void>();

function emitChange(): void {
  for (const listener of Array.from(listeners)) {
    listener();
  }
}

/** Returns true while `EventDialogueModal` is actively minimized in Peek Map mode. */
export function isEventModalMinimized(): boolean {
  return minimizedState;
}

/** Updates minimized state and the active restore callback (layout-phase sync from `EventDialogueModal`). */
export function setEventModalMinimized(
  minimized: boolean,
  onRestore?: (() => void) | null,
): void {
  restoreCallback = minimized ? (onRestore ?? null) : null;
  if (minimizedState !== minimized) {
    minimizedState = minimized;
    emitChange();
  }
}

/** Restores the minimized `EventDialogueModal` when active; returns true if a minimized modal was restored. */
export function requestRestoreMinimizedEventModal(): boolean {
  if (!minimizedState || restoreCallback === null) {
    return false;
  }
  const cb = restoreCallback;
  minimizedState = false;
  restoreCallback = null;
  emitChange();
  cb();
  return true;
}

/** Subscribes to `EventDialogueModal` minimize state transitions (compatible with `useSyncExternalStore`). */
export function subscribeEventModalMinimized(listener: () => void): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

/** React hook reading live `EventDialogueModal` minimize state synchronously. */
export function useEventModalMinimized(): boolean {
  return useSyncExternalStore(
    subscribeEventModalMinimized,
    isEventModalMinimized,
    isEventModalMinimized,
  );
}

/** Resets store state and listeners for deterministic unit tests. */
export function resetEventModalMinimizedStore(): void {
  minimizedState = false;
  restoreCallback = null;
  listeners.clear();
}
