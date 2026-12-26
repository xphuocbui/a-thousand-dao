/**
 * Pure Succession mode & retirement gating helpers extracted from `SuccessionActionBar.tsx`
 * for zero-DOM unit verification (`RC608-P1-40`).
 */

/** Returns true when `playthroughMode` blocks continuing via `succeed_life` (`RC608-P1-40`). */
export function doesModeBlockContinue(playthroughMode: string | null | undefined): boolean {
  return (
    playthroughMode !== undefined &&
    playthroughMode !== null &&
    playthroughMode.length > 0 &&
    playthroughMode !== "continue"
  );
}
