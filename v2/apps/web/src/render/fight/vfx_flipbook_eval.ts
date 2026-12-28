/**
 * Flipbook selection & `reducedMotion` (`Calm`) photosensitive gating extracted from
 * `vfx_timeline.ts` so `vfx_timeline.ts` stays well under the 600 LOC ceiling (`RC607-P0-02`).
 *
 * Mirrors v1 `fight_vfx_layer.gd:3099-3117`:
 * - Under `reducedMotion`: drops ALL additive, impact, KO, Tier-3, and tribulation flipbooks
 *   (`imp_*`, `t3_*`, `trib_tk_*`, `trib_*`, `additive === true`), and freezes calm non-additive
 *   heal flipbooks at static `progress = 0.48` with `opacity <= 0.35`.
 */

import { isAdditiveFlipbookUrl, isStrobeFlipbookUrl, normalizeVfxUrl } from "./archetypes.js";
export { isStrobeFlipbookUrl };
import type { Vec2 } from "./fighter_visual.js";
import type { ElementPalette } from "./palette.js";
import type { BeatLayerMix, TribulationVfxState } from "./vfx_beats.js";
import type { VfxArtRecipe } from "./vfx_recipes_loader.js";

export const REDUCED_MOTION_HEAL_PROGRESS = 0.48;
export const REDUCED_MOTION_HEAL_MAX_OPACITY = 0.35;

export interface FightFlipbookState {
  readonly active: boolean;
  readonly additive: boolean;
  readonly x: number;
  readonly y: number;
  readonly scale: number;
  readonly progress: number;
  readonly opacity: number;
  readonly url: string | null;
  readonly cols?: number | undefined;
  readonly rows?: number | undefined;
  readonly palette: ElementPalette;
}

export interface EvalFlipbookParams {
  readonly recipe: VfxArtRecipe | null;
  readonly beatMix: BeatLayerMix;
  readonly tribulation: TribulationVfxState;
  readonly isTribBossTurn: boolean;
  readonly isActing: boolean;
  readonly koActive: boolean;
  readonly localT: number;
  readonly fromPos: Vec2;
  readonly toPos: Vec2;
  readonly palette: ElementPalette;
  readonly reducedMotion: boolean;
  readonly flashAdmitted?: boolean | undefined;
}

/** Evaluates active flipbook command with strict `reducedMotion` suppression & calm heal clamp. */
export function evaluateFightFlipbook(params: EvalFlipbookParams): FightFlipbookState {
  const {
    recipe,
    beatMix,
    tribulation,
    isTribBossTurn,
    isActing,
    koActive,
    localT,
    fromPos,
    toPos,
    palette,
    reducedMotion,
    flashAdmitted = true,
  } = params;
  const sig = recipe?.signature;
  const isHealCast =
    (recipe?.cast_role ?? "").toLowerCase().includes("heal") ||
    (sig?.heal_flipbook ?? "").length > 0;
  const rawFlip = koActive
    ? "/assets/vfx/flipbooks/imp_ko_heaven_shatter.webp"
    : tribulation.active && isTribBossTurn && tribulation.flipbookUrl !== null
      ? tribulation.flipbookUrl
      : sig?.heal_flipbook && sig.heal_flipbook.length > 0
        ? sig.heal_flipbook
        : sig?.impact_flipbook;
  const url = normalizeVfxUrl(rawFlip);
  const additive = isAdditiveFlipbookUrl(url, isHealCast && !koActive);
  const hasRecipeBeats = (recipe?.beats.length ?? 0) > 0;
  const rawActive =
    koActive ||
    (isActing && (beatMix.hasImpact || beatMix.hasAfterglow || (!hasRecipeBeats && localT >= 0.15)));
  const usingRecipeFlip =
    !koActive && !(tribulation.active && isTribBossTurn && tribulation.flipbookUrl !== null);
  const rawCols = usingRecipeFlip ? sig?.flipbook_cols : undefined;
  const rawRows = usingRecipeFlip ? sig?.flipbook_rows : undefined;
  const cols =
    typeof rawCols === "number" && Number.isFinite(rawCols) && rawCols >= 1
      ? Math.round(rawCols)
      : 4;
  const rows =
    typeof rawRows === "number" && Number.isFinite(rawRows) && rawRows >= 1
      ? Math.round(rawRows)
      : 4;
  const x = isHealCast && !koActive ? fromPos.x : toPos.x;
  const y = isHealCast && !koActive ? fromPos.y : toPos.y;
  const scale = koActive ? 5.2 : 3.2;

  if (!rawActive || url === null) {
    return {
      active: false,
      additive,
      x,
      y,
      scale,
      progress: 0,
      opacity: 0,
      url,
      cols,
      rows,
      palette,
    };
  }

  if (reducedMotion) {
    if (koActive || additive || isStrobeFlipbookUrl(url)) {
      return {
        active: false,
        additive,
        x,
        y,
        scale,
        progress: 0,
        opacity: 0,
        url,
        cols,
        rows,
        palette,
      };
    }
    return {
      active: true,
      additive: false,
      x,
      y,
      scale,
      progress: REDUCED_MOTION_HEAL_PROGRESS,
      opacity: REDUCED_MOTION_HEAL_MAX_OPACITY,
      url,
      cols,
      rows,
      palette,
    };
  }

  if (!flashAdmitted && (koActive || additive || isStrobeFlipbookUrl(url))) {
    return {
      active: false,
      additive,
      x,
      y,
      scale,
      progress: 0,
      opacity: 0,
      url,
      cols,
      rows,
      palette,
    };
  }

  const opacity = koActive ? (additive ? 0.36 : 0.42) : additive ? 0.85 : 0.90;
  return {
    active: true,
    additive,
    x,
    y,
    scale,
    progress: beatMix.hasImpact
      ? beatMix.impactProgress
      : beatMix.hasAfterglow
        ? beatMix.afterglowProgress
        : localT,
    opacity,
    url,
    cols,
    rows,
    palette,
  };
}
