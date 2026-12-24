/**
 * Pure UI shell window layout constants mirroring `assets/data/ui_windows.json`.
 */

/** Layout width threshold below which side panels use compact sizing (`1280x720` is compact). */
export const UI_COMPACT_WIDTH = 1500;

/** Default side-panel width share of the screen (`hud.md` Z6). */
export const UI_PANEL_SHARE = 0.33;

/** Maximum navigation history entries retained by `WindowHost`. */
export const UI_HISTORY_MAX = 20;

/** Maximum pinned entries allowed in the Outliner rail. */
export const UI_OUTLINER_PINS_MAX = 12;

/** Duration (seconds) a transient refusal note stays visible. */
export const UI_REFUSAL_SECONDS = 2.0;

/** All 12 per-kind width override ratios from `assets/data/ui_windows.json`. */
export const UI_WIDTH_OVERRIDE_KINDS: Readonly<Record<string, number>> = {
  character: 0.62,
  sect: 0.62,
  relationships: 0.62,
  rankings: 0.62,
  inventory: 0.60,
  wiki: 0.62,
  codex: 0.62,
  quests: 0.62,
  news: 0.58,
  beasts: 0.62,
  market: 0.62,
  barter: 0.62,
};

/**
 * Computes responsive `WindowHost` drawer width in pixels, respecting
 * `compact_width: 1500`, `panel_share: 0.33`, and `UI_WIDTH_OVERRIDE_KINDS`.
 *
 * Preserves v1 flagship drawer widths (`~780-794px` at `1280px+`) while capping
 * against `viewportWidth - 140` so right-rail chrome and map margin stay visible.
 */
export function computePanelDrawerWidthPx(viewportWidth: number, kind: string): number {
  const safeViewport = Number.isFinite(viewportWidth) && viewportWidth > 0 ? viewportWidth : 1280;
  const override = UI_WIDTH_OVERRIDE_KINDS[kind];
  const share = override ?? UI_PANEL_SHARE;
  const maxAllowed = Math.max(420, safeViewport - 140);
  if (safeViewport < UI_COMPACT_WIDTH) {
    const compactShare = Math.min(0.62, Math.max(UI_PANEL_SHARE, share));
    return Math.round(Math.min(maxAllowed, Math.max(420, safeViewport * compactShare)));
  }
  return Math.round(Math.min(maxAllowed, Math.max(440, safeViewport * Math.min(0.62, share))));
}
