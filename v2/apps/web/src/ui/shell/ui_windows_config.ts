/**
 * Pure UI shell window layout constants & exact v1 drawer width math (`IC-W20-05`).
 * Mirrors `assets/data/ui_windows.json` and v1 `desired_width_px` overrides.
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

/** Right-edge clearance reserved for the 1-col labeled rail + Outliner plate on desktop (`>= 1500px`). */
export const UI_RIGHT_CLEARANCE_DESKTOP_PX = 260;

/** Right-edge clearance reserved for the compact rail on `< 1500px` viewports. */
export const UI_RIGHT_CLEARANCE_COMPACT_PX = 132;

/** Exact v1 pixel widths for bespoke panels (`IC-W20-05`). */
export const UI_INVENTORY_MIN_WIDTH_PX = 780;
export const UI_INVENTORY_MAX_WIDTH_PX = 980;
export const UI_ECONOMY_DESKTOP_WIDTH_PX = 880;
export const UI_PROVINCE_WIDTH_CLOSED_PX = 462;
export const UI_PROVINCE_WIDTH_WING_OPEN_PX = 832;
export const UI_PLACES_MAX_WIDTH_PX = 616;
export const UI_FINDER_GOD_MODE_CLAMP_PX = 540;

/** Per-kind width override ratios (`IC-W20-05`: adds `world_legends: 0.62`, `character_finder: 0.70`, v1 `economy`). */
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
  economy: 0.46,
  world_legends: 0.62,
  character_finder: 0.70,
};

export interface DrawerWidthOptions {
  readonly provinceWorksWingOpen?: boolean;
  readonly godModeOpen?: boolean;
}

function clampNum(value: number, lo: number, hi: number): number {
  return Math.min(hi, Math.max(lo, value));
}

/** Computes right-edge clearance (`260px` desktop `>= 1500`, `132px` compact `< 1500`). */
export function computeRightClearancePx(viewportWidth: number): number {
  const safeViewport = Number.isFinite(viewportWidth) && viewportWidth > 0 ? viewportWidth : 1280;
  return safeViewport >= UI_COMPACT_WIDTH
    ? UI_RIGHT_CLEARANCE_DESKTOP_PX
    : UI_RIGHT_CLEARANCE_COMPACT_PX;
}

/**
 * Computes responsive `WindowHost` drawer width in pixels honoring v1 per-kind
 * widths (`inventory <= 980`, `economy = 880`, `world_legends = 0.62`,
 * `character_finder = 0.70`, `provinces = 462/832`, `places <= 616`) and
 * right-edge rail clearance (`260px` desktop / `132px` compact).
 */
export function computePanelDrawerWidthPx(
  viewportWidth: number,
  kind: string,
  options?: DrawerWidthOptions,
): number {
  const safeViewport = Number.isFinite(viewportWidth) && viewportWidth > 0 ? viewportWidth : 1280;
  const clearance = computeRightClearancePx(safeViewport);
  const maxAllowed = Math.max(420, safeViewport - clearance);

  if (kind === "places") {
    return Math.round(
      Math.min(maxAllowed, Math.min(UI_PLACES_MAX_WIDTH_PX, Math.max(320, safeViewport * 0.33 - 16))),
    );
  }

  if (kind === "provinces") {
    const desired =
      options?.provinceWorksWingOpen === true
        ? UI_PROVINCE_WIDTH_WING_OPEN_PX
        : UI_PROVINCE_WIDTH_CLOSED_PX;
    return Math.round(Math.min(maxAllowed, desired));
  }

  if (kind === "inventory") {
    const desired = clampNum(
      safeViewport * 0.60,
      UI_INVENTORY_MIN_WIDTH_PX,
      UI_INVENTORY_MAX_WIDTH_PX,
    );
    return Math.round(Math.min(maxAllowed, Math.max(420, desired)));
  }

  if (kind === "economy") {
    let desired: number;
    if (safeViewport >= UI_COMPACT_WIDTH) {
      desired = UI_ECONOMY_DESKTOP_WIDTH_PX;
    } else if (safeViewport >= 1100) {
      desired = clampNum(safeViewport * 0.72, 660, 820);
    } else {
      desired = clampNum(safeViewport - 32, 340, 740);
    }
    return Math.round(Math.min(maxAllowed, desired));
  }

  if (kind === "character_finder") {
    const minFloor = safeViewport < UI_COMPACT_WIDTH ? 420 : 440;
    let width = Math.round(Math.min(maxAllowed, Math.max(minFloor, safeViewport * 0.70)));
    if (options?.godModeOpen === true && safeViewport < 1600) {
      width = Math.min(width, UI_FINDER_GOD_MODE_CLAMP_PX);
    }
    return width;
  }

  const override = UI_WIDTH_OVERRIDE_KINDS[kind];
  const share = override ?? UI_PANEL_SHARE;
  const maxShare = Math.max(0.62, Math.min(0.70, share));
  if (safeViewport < UI_COMPACT_WIDTH) {
    const compactShare = Math.min(maxShare, Math.max(UI_PANEL_SHARE, share));
    return Math.round(Math.min(maxAllowed, Math.max(420, safeViewport * compactShare)));
  }
  return Math.round(Math.min(maxAllowed, Math.max(440, safeViewport * Math.min(maxShare, share))));
}
