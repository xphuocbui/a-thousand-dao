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

/**
 * Resolves post-retire navigation flags (`IC-W16-M4-01`, `RC16-8C-P1-05`):
 * Continue-mode peaceful retirement stays on Succession for heir selection (`exitOnSuccess: false, openTitleOnSuccess: false`),
 * while `one_life` / non-continue retirement exits and opens the Title screen.
 */
export function resolveRetireNavigationFlags(
  playthroughMode: string | null | undefined,
): { readonly exitOnSuccess: boolean; readonly openTitleOnSuccess: boolean } {
  if (playthroughMode === "continue") {
    return { exitOnSuccess: false, openTitleOnSuccess: false };
  }
  return { exitOnSuccess: true, openTitleOnSuccess: true };
}
