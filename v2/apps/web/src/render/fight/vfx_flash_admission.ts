/**
 * Per-row VFX recipe resolution, flash-candidate onset detection, and per-frame
 * photosensitive flash admission extracted from `vfx_timeline_scan.ts` so every
 * production module stays well under the 600-LOC cap (`RC16-7B-P0-01`, `RC16-7B-P0-02`,
 * `RC16-7B-P2-01`).
 */

import type { LogRowDto } from "@ttd/bridge-types";
import { isRealKoRow, postMitigationDamage } from "../../audio/combat_row_state.js";
import { isAdditiveFlipbookUrl, isStrobeFlipbookUrl, normalizeVfxUrl } from "./archetypes.js";
import { lookupVfxRecipe, type VfxRecipesBundle } from "./vfx_recipes_loader.js";
import type { TimelineScanResult } from "./vfx_timeline_scan.js";

export interface RowFlashOnsets {
  readonly impactDelayMs: number;
  readonly damageOrKoT: number | null;
  readonly flipbookT: number | null;
  readonly tribPillarT: number | null;
  readonly beatDurationMs: number;
}

export interface FrameFlashAdmission {
  readonly flashAdmitted: boolean;
  readonly flipbookAdmitted: boolean;
  readonly tribPillarAdmitted: boolean;
  readonly absorbAdmittedA: boolean;
  readonly absorbAdmittedB: boolean;
  readonly effFlashIntensity: number;
  readonly activeFlashBeatKeys: readonly string[];
}

export function isActionRow(row: LogRowDto): boolean {
  return (
    row.kind === "art" ||
    row.kind === "hit" ||
    row.kind === "soul" ||
    row.kind === "cleanse" ||
    row.kind === "tal_ward" ||
    row.kind === "evade" ||
    row.kind === "down" ||
    row.kind === "cull" ||
    row.kind === "pb_start" ||
    row.kind === "pb_interrupt" ||
    row.kind === "reflect" ||
    row.kind === "return"
  );
}

export function isReactionRow(row: LogRowDto): boolean {
  return (
    row.kind === "evade" ||
    row.kind === "down" ||
    row.kind === "cull" ||
    row.kind === "reflect" ||
    row.kind === "return"
  );
}

export function rowActingSide(row: LogRowDto): "A" | "B" {
  const side = row.side === "B" ? "B" : "A";
  return row.kind === "evade" || row.kind === "down" || row.kind === "cull"
    ? side === "A"
      ? "B"
      : "A"
    : side;
}

function hasRecipeKey(recipes: VfxRecipesBundle | null, raw: string): boolean {
  if (recipes === null) return false;
  const k = raw.trim();
  if (k.length === 0) return false;
  if (k in recipes.arts || k in recipes.special || k in recipes.talismans) return true;
  const low = k.toLowerCase();
  const hyphen = low.replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
  return low in recipes.arts || hyphen in recipes.arts || low in recipes.special || low in recipes.talismans;
}

/**
 * Resolves the authoritative VFX recipe key for a `LogRowDto` (`RC16-7B-P2-01`).
 * Falls back to `row.kind` (e.g. `"pb_start"` / `"pb_interrupt"`) when `vfx_recipe_key` is null
 * and `row.name` holds an item ID rather than a recipe key.
 */
export function resolveRowVfxRecipeKey(
  recipes: VfxRecipesBundle | null,
  row: LogRowDto | null,
  isTrib = false,
): string {
  if (row === null) return isTrib ? "tribulation_strike" : "basic_attack";
  if (row.vfx_recipe_key !== null && row.vfx_recipe_key.trim().length > 0) return row.vfx_recipe_key;
  if (hasRecipeKey(recipes, row.name)) return row.name;
  if (recipes !== null && row.kind in recipes.special) return row.kind;
  if (row.kind === "pb_start" || row.kind === "pb_interrupt") return row.kind;
  return row.name.trim().length > 0 ? row.name : (isTrib ? "tribulation_strike" : "basic_attack");
}

export function hasExplicitRecipe(recipes: VfxRecipesBundle | null, row: LogRowDto): boolean {
  if (recipes === null) return false;
  if (row.vfx_recipe_key !== null && row.vfx_recipe_key.length > 0) return true;
  if (hasRecipeKey(recipes, row.name)) return true;
  return (row.kind === "pb_start" || row.kind === "pb_interrupt") && row.kind in recipes.special;
}

/**
 * Computes all photosensitive flash-candidate onset timestamps for one `LogRowDto` (`RC15-7B-P0-01`, `RC16-7B-P0-01`):
 * - damage/KO/reflect/return flash at impact beat (or `row.t_ms`)
 * - additive AND strobe non-additive (`imp_*`, `t3_*`, `trib_*`) flipbook onset at impact or afterglow beat
 * - tribulation bolt pillar & boss flipbook onset on boss strike turns
 */
export function computeRowFlashOnsets(
  recipes: VfxRecipesBundle | null,
  row: LogRowDto,
  isTrib: boolean,
): RowFlashOnsets {
  const isDamageRow =
    row.kind === "hit" || row.kind === "soul" || row.kind === "reflect" || row.kind === "return";
  const dmg = postMitigationDamage(row);
  const rec = isActionRow(row) ? lookupVfxRecipe(recipes, resolveRowVfxRecipeKey(recipes, row, isTrib)) : null;
  let earliestImpact = Infinity;
  let earliestAfterglow = Infinity;
  let earliestStrike = Infinity;
  let maxEnd = 0;
  for (const b of rec?.beats ?? []) {
    const end = b.delay_ms + Math.max(40, b.duration_ms);
    if (end > maxEnd) maxEnd = end;
    if (b.kind === "impact" && b.delay_ms >= 0 && b.delay_ms < earliestImpact) earliestImpact = b.delay_ms;
    if (b.kind === "afterglow" && b.delay_ms >= 0 && b.delay_ms < earliestAfterglow) earliestAfterglow = b.delay_ms;
    if ((b.kind === "strike" || b.kind === "travel") && b.delay_ms >= 0 && b.delay_ms < earliestStrike) {
      earliestStrike = b.delay_ms;
    }
  }
  const beatDurationMs = Math.max(rec?.duration_ms ?? 640, 260, maxEnd);
  const impactDelayMs = Number.isFinite(earliestImpact) ? earliestImpact : 0;
  const damageOrKoT = isDamageRow && dmg > 0 ? row.t_ms + impactDelayMs : isRealKoRow(row) ? row.t_ms : null;

  const isTribBossRow =
    isTrib &&
    isActionRow(row) &&
    !isReactionRow(row) &&
    (rowActingSide(row) === "B" || row.name === "tribulation_strike" || row.vfx_recipe_key === "tribulation_strike");
  const tribPillarT = isTribBossRow ? row.t_ms + (Number.isFinite(earliestStrike) ? earliestStrike : 0) : null;

  let flipbookT: number | null = null;
  const sig = rec?.signature;
  const isHealCast = (rec?.cast_role ?? "").toLowerCase().includes("heal") || (sig?.heal_flipbook ?? "").length > 0;
  const rawFlip = sig?.heal_flipbook && sig.heal_flipbook.length > 0 ? sig.heal_flipbook : sig?.impact_flipbook;
  const flipUrl = normalizeVfxUrl(rawFlip);
  const hasStrobeFlip =
    flipUrl !== null && (isAdditiveFlipbookUrl(flipUrl, isHealCast) || isStrobeFlipbookUrl(flipUrl));
  if (isActionRow(row) && !isReactionRow(row) && (hasStrobeFlip || isTribBossRow)) {
    const flipDelay = Number.isFinite(earliestImpact)
      ? earliestImpact
      : Number.isFinite(earliestAfterglow)
        ? earliestAfterglow
        : isTribBossRow && Number.isFinite(earliestStrike)
          ? earliestStrike
          : (rec?.beats.length ?? 0) === 0
            ? Math.round(beatDurationMs * 0.15)
            : 0;
    flipbookT = row.t_ms + flipDelay;
  }

  return { impactDelayMs, damageOrKoT, flipbookT, tribPillarT, beatDurationMs };
}

/** Resolves per-event beat admission and active beat keys for `evalFightFrame` (`RC15-7B-P0-01`, `RC16-7B-P0-01/02`). */
export function resolveFrameFlashAdmission(
  recipes: VfxRecipesBundle | null,
  tMs: number,
  reducedMotion: boolean,
  isTrib: boolean,
  isTribBossTurn: boolean,
  koActive: boolean,
  chosenRow: LogRowDto | null,
  activeRow: LogRowDto | null,
  beatElapsedMs: number,
  beatDur: number,
  scan: TimelineScanResult,
  admittedSet: ReadonlySet<number>,
  flashIntensity: number,
  latestFlashMs: number | null,
  koFallbackMs: number | null = null,
): FrameFlashAdmission {
  const isAdmittedTs = (ts: number | null): boolean =>
    reducedMotion ? false : ts === null || ts > tMs ? true : admittedSet.has(ts);
  const chosenOnsets = chosenRow !== null ? computeRowFlashOnsets(recipes, chosenRow, isTrib) : null;
  const activeOnsets = activeRow !== null ? computeRowFlashOnsets(recipes, activeRow, isTrib) : null;
  const koTs = scan.koRowMs ?? koFallbackMs;
  const activeRowAdmitted =
    !reducedMotion &&
    isAdmittedTs(chosenOnsets?.damageOrKoT ?? null) &&
    isAdmittedTs(activeOnsets?.damageOrKoT ?? null);
  const flipbookAdmitted =
    !reducedMotion &&
    activeRowAdmitted &&
    isAdmittedTs(chosenOnsets?.flipbookT ?? null) &&
    (!koActive || isAdmittedTs(koTs));
  const shatterAdmittedA = !reducedMotion && isAdmittedTs(scan.wardA.shatterStartMs);
  const shatterAdmittedB = !reducedMotion && isAdmittedTs(scan.wardB.shatterStartMs);
  const absorbAdmittedA = !reducedMotion && isAdmittedTs(scan.wardA.absorbStartMs);
  const absorbAdmittedB = !reducedMotion && isAdmittedTs(scan.wardB.absorbStartMs);
  const tribPillarAdmitted =
    !reducedMotion &&
    (!isTribBossTurn ||
      (isAdmittedTs(chosenOnsets?.tribPillarT ?? null) && isAdmittedTs(chosenOnsets?.flipbookT ?? null)));
  const flashAdmitted = reducedMotion
    ? false
    : activeRowAdmitted &&
      flipbookAdmitted &&
      shatterAdmittedA &&
      shatterAdmittedB &&
      absorbAdmittedA &&
      absorbAdmittedB &&
      tribPillarAdmitted;
  const effFlashIntensity = flashAdmitted ? flashIntensity : 0;

  const beatKeySet = new Set<string>();
  const addKey = (ts: number | null, alive: boolean): void => {
    if (alive && ts !== null && ts <= tMs) beatKeySet.add(`ts:${ts}`);
  };
  const chosenAlive = chosenRow !== null && beatElapsedMs <= beatDur;
  const activeAlive = activeRow !== null && activeOnsets !== null && tMs - activeRow.t_ms <= activeOnsets.beatDurationMs;
  addKey(chosenOnsets?.damageOrKoT ?? null, chosenAlive);
  addKey(chosenOnsets?.flipbookT ?? null, chosenAlive);
  addKey(chosenOnsets?.tribPillarT ?? null, chosenAlive && isTribBossTurn);
  addKey(activeOnsets?.damageOrKoT ?? null, activeAlive);
  addKey(scan.wardA.shatterStartMs, scan.wardA.shatterProgress > 0);
  addKey(scan.wardB.shatterStartMs, scan.wardB.shatterProgress > 0);
  addKey(scan.wardA.absorbStartMs, scan.wardA.absorbPulse > 0 || scan.wardA.rippleStrength > 0);
  addKey(scan.wardB.absorbStartMs, scan.wardB.absorbPulse > 0 || scan.wardB.rippleStrength > 0);
  if (koActive) beatKeySet.add(scan.koRowMs !== null ? `ko:${scan.koRowMs}` : "ko:end");
  if (latestFlashMs !== null && effFlashIntensity > 0) beatKeySet.add(`ts:${latestFlashMs}`);
  return {
    flashAdmitted,
    flipbookAdmitted,
    tribPillarAdmitted,
    absorbAdmittedA,
    absorbAdmittedB,
    effFlashIntensity,
    activeFlashBeatKeys: Array.from(beatKeySet),
  };
}
