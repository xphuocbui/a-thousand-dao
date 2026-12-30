/**
 * Pure, scrub-exact multi-beat interpreter for Fight playback.
 *
 * `evalFightFrame(playback, recipes, tMs, options)` is a pure function of `tMs`:
 * stepping forward, scrubbing backward, pausing, or skipping to end always produces
 * the exact same pose, concurrent `recipe.beats`, active VFX layers, ward textures,
 * tribulation boss overlays, xianxia rig sprite, status auras, companion strike,
 * HP/Qi/ward ratios, stance badges, floating numbers, and `<= 3 flash/s`-clamped flashes.
 */

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import {
  boltModeForHeadStyle,
  normalizeVfxUrl,
  PROP_TEXTURE_PATHS,
  resolveArchetype,
  sampleSignaturePath,
  volleyWindow,
} from "./archetypes.js";
import { PORTRAIT_CARD_W, type Pose, type Vec2 } from "./fighter_visual.js";
import {
  clampFlashEvents,
  resolveElementPalette,
  rgbFromHex,
  type ElementPalette,
} from "./palette.js";
import {
  projectWorldToScreen01,
  resolveFighterStance,
  resolveWardShellUrl,
  type CompanionStrikeState,
  type FighterStance,
  type FloatingDamageNumber,
  type StatusAuraState,
  type WardVisualState,
} from "./persistent_layer.js";
import {
  resolveRigSpec,
  resolveXianxiaOverlay,
  sampleRigParticles,
  type RigParticleSample,
  type XianxiaRigOverlayState,
} from "./rigs.js";
import {
  evalActiveBeats,
  resolveTribulationVfxState,
  type ActiveBeatSample,
  type TribulationVfxState,
} from "./vfx_beats.js";
import {
  lookupVfxRecipe,
  lookupWardRecipe,
  type VfxRecipesBundle,
} from "./vfx_recipes_loader.js";
import { isRealKoRow } from "../../audio/combat_row_state.js";
import { resolveFrameFlashAdmission, resolveRowVfxRecipeKey, scanFightTimeline } from "./vfx_timeline_scan.js";
import type { FightTimelineCursor } from "./fight_timeline_cursor.js";
import { evaluateFightFlipbook, type FightFlipbookState } from "./vfx_flipbook_eval.js";
import { BOLT_POOL_SIZE, DUEL_HALF_X, DUEL_HALF_Y, SUBDUED_WARD_RIPPLE_MAX } from "./fight_constants.js";
export { DUEL_HALF_X, DUEL_HALF_Y, BOLT_POOL_SIZE };
export const SIDE_A_BASE: Vec2 = { x: -3.55, y: -0.15 };
export const SIDE_B_BASE: Vec2 = { x: 3.55, y: -0.15 };

export interface EvalFrameOptions {
  readonly reducedMotion: boolean;
  readonly playbackSpeed?: number | undefined;
  readonly isTribulation?: boolean | undefined;
  readonly tribulationBossId?: string | null | undefined;
  readonly elapsedSeconds?: number | undefined;
  readonly sideAX?: number | undefined;
  readonly sideBX?: number | undefined;
  readonly sideAY?: number | undefined;
  readonly sideBY?: number | undefined;
  readonly visibleHalfX?: number | undefined;
  readonly visibleHalfY?: number | undefined;
  readonly cursor?: FightTimelineCursor | undefined;
}

export interface BoltVisualCmd {
  readonly active: boolean;
  readonly x: number;
  readonly y: number;
  readonly angle: number;
  readonly scale: number;
  readonly progress: number;
  readonly mode: 0 | 1 | 2 | 3;
  readonly palette: ElementPalette;
  readonly spriteUrl: string | null;
}

export interface FightFrameState {
  readonly tMs: number;
  readonly durationMs: number;
  readonly progress01: number;
  readonly isTribulation: boolean;
  readonly activeArtName: string;
  readonly activeArchetype: string;
  readonly activeBeatKind: string;
  readonly activeBeats: readonly ActiveBeatSample[];
  readonly activeRowIndex: number;
  readonly activeSide: "A" | "B";
  readonly sideAHp: number;
  readonly sideAQi: number;
  readonly sideBHp: number;
  readonly sideBQi: number;
  readonly sideAWard: WardVisualState;
  readonly sideBWard: WardVisualState;
  readonly sideAScreenX01: number;
  readonly sideBScreenX01: number;
  readonly sideAStance: FighterStance;
  readonly sideBStance: FighterStance;
  readonly poseA: Pose;
  readonly poseB: Pose;
  readonly poseT01: number;
  readonly poseAT01: number;
  readonly poseBT01: number;
  readonly shakeX: number;
  readonly shakeY: number;
  readonly flashIntensity: number;
  readonly flashAdmitted: boolean;
  readonly flashesInWindow: number;
  readonly suppressedFlashes: number;
  readonly latestFlashMs: number | null;
  readonly activeFlashBeatKeys?: readonly string[] | undefined;
  readonly domainWash: { readonly active: boolean; readonly progress: number; readonly maskUrl: string | null; readonly palette: ElementPalette };
  readonly daoArray: { readonly active: boolean; readonly x: number; readonly y: number; readonly scale: number; readonly progress: number; readonly motif: number; readonly outerBand: number; readonly symmetryN: number; readonly ringCount: number; readonly palette: ElementPalette; readonly accentRgb: readonly [number, number, number] };
  readonly auraA: { readonly active: boolean; readonly mode: number; readonly progress: number; readonly palette: ElementPalette };
  readonly auraB: { readonly active: boolean; readonly mode: number; readonly progress: number; readonly palette: ElementPalette };
  readonly bladeArc: { readonly active: boolean; readonly x: number; readonly y: number; readonly flipDir: number; readonly rotZ: number; readonly scale: number; readonly progress: number; readonly palette: ElementPalette };
  readonly qiBeam: { readonly active: boolean; readonly x: number; readonly y: number; readonly width: number; readonly height: number; readonly angle: number; readonly style: number; readonly progress: number; readonly palette: ElementPalette };
  readonly bolts: readonly BoltVisualCmd[];
  readonly inkRing: { readonly active: boolean; readonly x: number; readonly y: number; readonly scale: number; readonly count: number; readonly progress: number; readonly palette: ElementPalette };
  readonly inkRibbon: { readonly active: boolean; readonly x: number; readonly y: number; readonly angle: number; readonly scale: number; readonly headT: number; readonly tailT: number; readonly palette: ElementPalette };
  readonly fissure: { readonly active: boolean; readonly x: number; readonly y: number; readonly scale: number; readonly progress: number; readonly palette: ElementPalette };
  readonly bloom: { readonly active: boolean; readonly x: number; readonly y: number; readonly mode: number; readonly scale: number; readonly progress: number; readonly palette: ElementPalette };
  readonly flipbook: FightFlipbookState;
  readonly propBurn: { readonly active: boolean; readonly x: number; readonly y: number; readonly scale: number; readonly dissolve: number; readonly url: string | null; readonly palette: ElementPalette };
  readonly xianxiaRig: XianxiaRigOverlayState;
  readonly tribulation: TribulationVfxState;
  readonly particles: readonly RigParticleSample[];
  readonly statuses: readonly StatusAuraState[];
  readonly companion: CompanionStrikeState | null;
  readonly floatingNumbers: readonly FloatingDamageNumber[];
}

function isActionRow(row: LogRowDto): boolean {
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

function otherSide(side: "A" | "B"): "A" | "B" {
  return side === "A" ? "B" : "A";
}

/**
 * Side whose action a row shows. The sim logs `evade`/`down`/`cull` under the DEFENDER
 * (`engine/hit.rs`, `engine/defeat.rs`), so for those the actor is the opponent.
 */
function actingSide(row: LogRowDto): "A" | "B" {
  const side = row.side === "B" ? "B" : "A";
  return row.kind === "evade" || row.kind === "down" || row.kind === "cull" ? otherSide(side) : side;
}

/** Rows a fighter emits in answer to the opponent's action; they never take the stage from that action. */
function isReactionRow(row: LogRowDto): boolean {
  return row.kind === "evade" || row.kind === "down" || row.kind === "cull" || row.kind === "reflect" || row.kind === "return";
}

function beatDurationMs(durationMs: number | undefined): number {
  return Math.max(durationMs ?? 640, 260);
}

function maxBeatEndMs(recipe: ReturnType<typeof lookupVfxRecipe>): number {
  const beats = recipe?.beats ?? [];
  let maxEnd = 0;
  for (let i = 0; i < beats.length; i += 1) {
    const b = beats[i];
    if (b === undefined) continue;
    const end = b.delay_ms + Math.max(40, b.duration_ms);
    if (end > maxEnd) maxEnd = end;
  }
  return maxEnd;
}

function effectiveRecipeDurationMs(recipe: ReturnType<typeof lookupVfxRecipe>): number {
  return Math.max(beatDurationMs(recipe?.duration_ms), maxBeatEndMs(recipe));
}

/**
 * Picks the single row that drives recipe, beat timer AND direction. An art keeps the stage for its
 * whole recipe (including any beat whose `delay_ms + duration_ms` outlasts `duration_ms`; RC07-P3-09);
 * once that ends, a newer action by the opponent takes over.
 */
function chooseStageRow(
  recipes: VfxRecipesBundle | null,
  recipeRow: LogRowDto | null,
  activeRow: LogRowDto | null,
  tMs: number,
): LogRowDto | null {
  if (recipeRow === null || activeRow === null) return recipeRow ?? activeRow;
  const recipe = lookupVfxRecipe(recipes, resolveRowVfxRecipeKey(recipes, recipeRow));
  const recipeDone = tMs - recipeRow.t_ms > effectiveRecipeDurationMs(recipe);
  const opponentActed = actingSide(activeRow) !== actingSide(recipeRow) && !isReactionRow(activeRow);
  return recipeDone && opponentActed ? activeRow : recipeRow;
}

/**
 * Detects whether a `FightPlaybackView` represents a Heavenly Tribulation battle.
 * Exported as a single source of truth for `FightScene` and `FightScreen` audio wiring (RC07-P1-19).
 */
export function isTribulationPlayback(
  playback: FightPlaybackView | null,
  options: Pick<EvalFrameOptions, "isTribulation" | "tribulationBossId"> = {},
): boolean {
  if (options.isTribulation === true) return true;
  if (detectTribulationBossId(playback, options) !== null) return true;
  return (
    playback?.log_rows.some(
      (r) => r.name === "tribulation_strike" || r.vfx_recipe_key === "tribulation_strike",
    ) ?? false
  );
}

function detectTribulationBossId(
  playback: FightPlaybackView | null,
  options: Pick<EvalFrameOptions, "isTribulation" | "tribulationBossId">,
): string | null {
  if (options.tribulationBossId !== undefined && options.tribulationBossId !== null && options.tribulationBossId.length > 0) {
    return options.tribulationBossId;
  }
  const sideBId = playback?.side_b.person_id ?? "";
  if (sideBId.startsWith("tk_")) return sideBId;
  const sideBName = playback?.side_b.name ?? "";
  if (sideBName.startsWith("tk_")) return sideBName;
  const sideBPortrait = playback?.side_b.portrait_path ?? "";
  const match = sideBPortrait.match(/(tk_[a-z0-9_]+)/i);
  if (match?.[1] !== undefined) return match[1].toLowerCase().replace(/__p2$/, "");
  for (const row of playback?.log_rows ?? []) {
    if (row.name.startsWith("tk_")) return row.name;
    if (row.vfx_recipe_key?.startsWith("tk_")) return row.vfx_recipe_key;
  }
  return null;
}

/** Collects ordered beat timestamps for keyboard Step-Prev / Step-Next controls. */
export function collectBeatTimestamps(playback: FightPlaybackView | null): number[] {
  if (playback === null) return [0];
  const seen = new Set<number>([0, Math.max(0, playback.duration_ms)]);
  for (const row of playback.log_rows) {
    if (isActionRow(row)) seen.add(Math.max(0, Math.min(playback.duration_ms, row.t_ms)));
  }
  return Array.from(seen).sort((a, b) => a - b);
}

/**
 * Evaluates the exact fight visual & HUD state at timestamp `tMs`.
 * Strictly pure, deterministic, and scrub-exact in both directions.
 */
export function evalFightFrame(
  playback: FightPlaybackView | null,
  recipes: VfxRecipesBundle | null,
  rawTMs: number,
  options: EvalFrameOptions,
): FightFrameState {
  const durationMs = Math.max(playback?.duration_ms ?? 1000, 1);
  const tMs = Math.min(durationMs, Math.max(0, rawTMs));
  const progress01 = tMs / durationMs;
  const elapsed = options.reducedMotion ? 0 : (options.elapsedSeconds ?? tMs / 1000);
  const detectedBossId = detectTribulationBossId(playback, options);
  const isTrib = isTribulationPlayback(playback, options);

  const palA = resolveElementPalette(playback?.side_a.element ?? "metal");
  const palB = resolveElementPalette(playback?.side_b.element ?? "fire");
  const baseA: Vec2 = { x: options.sideAX ?? SIDE_A_BASE.x, y: options.sideAY ?? SIDE_A_BASE.y };
  const baseB: Vec2 = { x: options.sideBX ?? SIDE_B_BASE.x, y: options.sideBY ?? SIDE_B_BASE.y };
  const halfX = options.visibleHalfX ?? DUEL_HALF_X;
  const halfY = options.visibleHalfY ?? DUEL_HALF_Y;

  const scan = options.cursor !== undefined
    ? options.cursor.scan(playback, recipes, tMs, baseA, baseB, halfX, halfY, options.reducedMotion, isTrib)
    : scanFightTimeline(playback, recipes, tMs, baseA, baseB, halfX, halfY, options.reducedMotion, isTrib);
  const {
    sideAHp, sideAQi, sideBHp, sideBQi, recentToA, recentToB,
    wardA, wardB, candidateFlashMs, floatingNumbers, statuses,
    activeRow, activeRowIndex, recipeRow, companion,
  } = scan;
  let downA = scan.downA;
  let downB = scan.downB;
  if (progress01 >= 0.985 && playback !== null) {
    if (playback.side_a.down) downA = true;
    if (playback.side_b.down) downB = true;
  }

  const koActive = downA || downB;
  const koFallbackMs = koActive && scan.koRowMs === null ? Math.round(durationMs * 0.985) : null;
  const allFlashCandidates = koFallbackMs !== null ? [...candidateFlashMs, koFallbackMs] : candidateFlashMs;
  const flash = clampFlashEvents(allFlashCandidates, tMs, options.reducedMotion, {
    playbackSpeed: options.playbackSpeed,
  });
  const chosenRow = chooseStageRow(recipes, recipeRow, activeRow, tMs);
  const artKey = resolveRowVfxRecipeKey(recipes, chosenRow, isTrib);
  const recipe = lookupVfxRecipe(recipes, artKey);
  const archName = recipe?.archetype ?? (isTrib ? "lightning_pillar" : "single_slash");
  const arch = resolveArchetype(archName);
  const activeSide: "A" | "B" = chosenRow !== null ? actingSide(chosenRow) : "A";
  const isActing = activeRow !== null || recipeRow !== null;
  const beatDur = effectiveRecipeDurationMs(recipe);
  const beatElapsedMs = chosenRow !== null ? Math.max(0, tMs - chosenRow.t_ms) : progress01 * beatDur;
  // End action visuals once `beatElapsedMs` exceeds `beatDur` so completed beats never freeze mid-stage (`W21-06-01`).
  const isRowAnimating = chosenRow !== null && beatElapsedMs <= beatDur;
  const localT = chosenRow !== null ? Math.min(1, beatElapsedMs / beatDur) : (progress01 * 4) % 1;
  const beatMix = evalActiveBeats(recipe, beatElapsedMs, localT, options.reducedMotion);
  const isTribBossTurn =
    isTrib && isActing && (activeSide === "B" || artKey === "tribulation_strike");
  const {
    flashAdmitted,
    flipbookAdmitted,
    tribPillarAdmitted,
    absorbAdmittedA,
    absorbAdmittedB,
    effFlashIntensity,
    activeFlashBeatKeys,
  } = resolveFrameFlashAdmission(
    recipes, tMs, options.reducedMotion, isTrib, isTribBossTurn, koActive,
    chosenRow, activeRow, beatElapsedMs, beatDur, scan,
    flash.admittedSet, flash.flashIntensity, flash.latestFlashMs, koFallbackMs,
  );

  const beatPal: ElementPalette = recipe?.icon_primary_hex !== undefined
    ? {
        ink: rgbFromHex(recipe.icon_shadow_hex, palA.ink),
        mid: rgbFromHex(recipe.icon_primary_hex, palA.mid),
        core: rgbFromHex(recipe.icon_highlight_hex, palA.core),
      }
    : resolveElementPalette(recipe?.element ?? (activeSide === "A" ? playback?.side_a.element ?? "metal" : playback?.side_b.element ?? "fire"));

  const fromPos = activeSide === "A" ? { x: baseA.x + 1.1, y: baseA.y + 0.1 } : { x: baseB.x - 1.1, y: baseB.y + 0.1 };
  const toPos = activeSide === "A" ? { x: baseB.x - 0.15, y: baseB.y + 0.15 } : { x: baseA.x + 0.15, y: baseA.y + 0.15 };
  const dir = activeSide === "A" ? 1 : -1;
  // RC07-P1-12: delayed-impact recipes fire strictly on `beatMix.hasImpact` (zero t=0 double-fire / snap).
  const recipeHasImpactBeat = recipe?.beats.some((b) => b.kind === "impact") ?? false;
  const strikeBeat = recipe?.beats.find((b) => b.kind === "strike" || b.kind === "travel");
  const strikeArrivalMs = strikeBeat !== undefined ? strikeBeat.delay_ms + strikeBeat.duration_ms * 0.72 : 0;
  const landedHit = activeRow !== null && (activeRow.kind === "hit" || activeRow.kind === "soul");
  const isHit = recipeHasImpactBeat
    ? beatMix.hasImpact
    : (landedHit && actingSide(activeRow) === activeSide && beatElapsedMs >= strikeArrivalMs) || beatMix.hasImpact;
  // The struck fighter flashes even while the opponent's own art still holds the stage (RC507-P3-14).
  const activeRowIsStage = activeRow !== null && actingSide(activeRow) === activeSide;
  const struckSide: "A" | "B" | null =
    activeRow !== null && ((landedHit && (!activeRowIsStage || !recipeHasImpactBeat || beatMix.hasImpact)) || isRealKoRow(activeRow))
      ? otherSide(actingSide(activeRow))
      : isActing && isHit ? otherSide(activeSide) : null;
  const rimFor = (side: "A" | "B") => (isActing && activeSide === side ? 0.92 : struckSide === side ? 0.44 : 0);

  // Gate active-turn tribulation strike overrides strictly to boss turns (RC507-P1-08, RC15-7B-P0-01).
  const tribulation = resolveTribulationVfxState(
    isTrib, recipes, detectedBossId, sideBHp, baseB, baseA,
    beatMix.hasTravelOrStrike ? beatMix.strikeProgress : localT,
    elapsed, beatPal, options.reducedMotion, isTribBossTurn, tribPillarAdmitted,
  );

  // Clock lunge, recoil, hit-stop, and shake monotonically from the impact instant (zero teleport jump).
  const impactElapsedMs = recipeHasImpactBeat
    ? (beatMix.hasImpact ? beatMix.impactElapsedMs : 0)
    : beatMix.hasImpact
      ? beatMix.impactElapsedMs
      : isHit && landedHit && activeRow !== null
        ? Math.max(0, beatElapsedMs - strikeArrivalMs)
        : 0;
  const impactDurMs = beatMix.hasImpact && beatMix.impactDurationMs > 0 ? beatMix.impactDurationMs : 280;
  const impactT01 = isHit ? Math.min(1, Math.max(0, impactElapsedMs / impactDurMs)) : 0;
  const castT01 = beatMix.hasCastSigil ? beatMix.castProgress : localT;
  const hitStopMs = recipe?.hit_stop_ms ?? 0;
  const hitstopActive = isHit && hitStopMs > 0 && impactElapsedMs >= 0 && impactElapsedMs < hitStopMs;

  const poseKindA = downA ? "ko" : isActing && activeSide === "A" ? (isHit ? "lunge" : "cast") : isActing && isHit && activeSide === "B" ? "recoil" : wardA.active && sideAHp < 0.6 ? "guard" : "idle";
  const poseKindB = downB ? "ko" : isActing && activeSide === "B" ? (isHit ? "lunge" : "cast") : isActing && isHit && activeSide === "A" ? "recoil" : wardB.active && sideBHp < 0.6 ? "guard" : "idle";
  const koT01 = chosenRow !== null ? localT : 1;
  const poseAT01 = poseKindA === "ko" ? koT01 : poseKindA === "lunge" || poseKindA === "recoil" ? impactT01 : poseKindA === "cast" ? castT01 : localT;
  const poseBT01 = poseKindB === "ko" ? koT01 : poseKindB === "lunge" || poseKindB === "recoil" ? impactT01 : poseKindB === "cast" ? castT01 : localT;

  const poseA: Pose = {
    kind: poseKindA,
    facing: 1, element: playback?.side_a.element ?? "metal",
    impactSide: isActing && isHit && activeSide === "B" ? 1 : 0,
    rimStrength: rimFor("A"),
    flashAmount: struckSide === "A" ? effFlashIntensity : 0,
    hitstop: hitstopActive,
    reducedMotion: options.reducedMotion, elapsedSeconds: elapsed,
  };
  const poseB: Pose = {
    kind: poseKindB,
    facing: -1, element: playback?.side_b.element ?? "fire",
    impactSide: isActing && isHit && activeSide === "A" ? -1 : 0,
    rimStrength: rimFor("B"),
    flashAmount: struckSide === "B" ? effFlashIntensity : 0,
    hitstop: hitstopActive,
    reducedMotion: options.reducedMotion, elapsedSeconds: elapsed,
  };

  // All pooled signature volley bolts carry real sprite URLs (`BOLT_POOL_SIZE = 7`).
  const sig = recipe?.signature;
  const boltCount = Math.min(BOLT_POOL_SIZE, Math.max(1, sig?.projectile_count ?? arch.defaultCount));
  const boltMode = boltModeForHeadStyle(sig?.head_style, arch.boltMode);
  const primaryBoltSprite = normalizeVfxUrl(sig?.projectile_sprite);
  const secondaryBoltSprite = isTribBossTurn ? (tribulation.secondaryProjectileUrl ?? primaryBoltSprite) : primaryBoltSprite;
  const boltT = beatMix.hasTravelOrStrike ? beatMix.strikeProgress : localT;
  const bolts: BoltVisualCmd[] = [];
  for (let i = 0; i < BOLT_POOL_SIZE; i += 1) {
    const [w0, w1] = volleyWindow(sig?.volley_pattern, i, boltCount);
    const bt = (boltT - w0) / Math.max(w1 - w0, 0.01);
    const showBolt = i < boltCount && bt >= 0 && bt <= 1 && (beatMix.hasTravelOrStrike || arch.style === "bolt" || arch.style === "drop" || arch.style === "swarm" || !isActing);
    const pt = sampleSignaturePath(sig?.path_style ?? arch.defaultPath, fromPos, toPos, Math.min(1, Math.max(0, bt)), i, boltCount, options.reducedMotion);
    bolts.push({
      active: showBolt && isRowAnimating,
      x: pt.x, y: pt.y, angle: pt.angle,
      scale: (recipe?.scale ?? 1.0) * (boltCount === 1 ? 1.85 : 1.35) * (beatMix.hasTravelOrStrike ? Math.max(0.85, beatMix.strikeScale * 0.9) : 1),
      progress: Math.min(1, Math.max(0, bt)),
      mode: boltMode,
      palette: isTribBossTurn && i >= 1 ? { ink: tribulation.shadow, mid: tribulation.primary, core: tribulation.core } : beatPal,
      spriteUrl: i >= 1 ? secondaryBoltSprite : primaryBoltSprite,
    });
  }

  const shakeDurMs = 260;
  const rawShake = !options.reducedMotion && isHit && impactElapsedMs >= 0 && impactElapsedMs < shakeDurMs
    ? Math.min(0.24, (recipe?.shake_px ?? 2.2) * 0.035) * (1 - impactElapsedMs / shakeDurMs)
    : 0;
  const shakeClock = tMs / 1000;
  const shakeX = rawShake * Math.sin(shakeClock * 85);
  const shakeY = rawShake * Math.cos(shakeClock * 71);

  const mandala = sig?.mandala;
  const propId = sig?.prop_id ?? "";
  const rigSpec = resolveRigSpec(sig?.support_rig ?? (koActive ? "ward_shatter" : isTrib ? "tribulation_boss" : undefined));
  const particles: RigParticleSample[] = [];
  if (rigSpec !== null && (isActing || koActive)) {
    const anchor = rigSpec.targetSelf ? (activeSide === "A" ? baseA : baseB) : (activeSide === "A" ? baseB : baseA);
    particles.push(...sampleRigParticles(rigSpec, anchor, localT, (activeRowIndex + 1) * 1.7, beatPal, options.reducedMotion, propId.length > 0 ? propId : undefined));
  } else if (isActing && propId.length > 0 && propId in PROP_TEXTURE_PATHS) {
    const propUrl = PROP_TEXTURE_PATHS[propId] ?? null;
    for (let i = 0; i < 8; i += 1) {
      const f = i / 8;
      const ang = f * Math.PI * 2 + (activeRowIndex + 1) * 0.8;
      const spread = (beatMix.hasAfterglow ? 1.45 : 0.95) * (0.5 + localT * 0.85);
      particles.push({
        x: (beatMix.hasImpact ? toPos.x : fromPos.x) + Math.cos(ang) * spread,
        y: (beatMix.hasImpact ? toPos.y : fromPos.y) + Math.sin(ang) * spread * 0.65,
        z: 2.22 + f * 0.04, scale: 0.24, rotZ: ang + localT * (options.reducedMotion ? 0 : 2.1),
        r: beatPal.mid[0] * 0.35 + beatPal.core[0] * 0.65,
        g: beatPal.mid[1] * 0.35 + beatPal.core[1] * 0.65,
        b: beatPal.mid[2] * 0.35 + beatPal.core[2] * 0.65,
        a: Math.sin(localT * Math.PI) * (options.reducedMotion ? 0.45 : 0.85),
        phase: f, propUrl,
      });
    }
  }
  for (let i = 0; i < 18 && particles.length < 64; i += 1) {
    const f = i / 18;
    const drift = options.reducedMotion ? 0 : elapsed * (0.28 + (i % 3) * 0.11);
    const mp = i % 2 === 0 ? palA : palB;
    particles.push({
      x: -5.6 + f * 11.2 + Math.sin(drift + i * 2.1) * 0.35,
      y: -2.8 + ((f * 5.3 + drift * 0.35) % 5.6),
      z: 2.25, scale: 0.11 + (i % 4) * 0.03, rotZ: drift + f * 3,
      r: mp.core[0], g: mp.core[1], b: mp.core[2], a: options.reducedMotion ? 0.16 : 0.34,
      phase: f, propUrl: null,
    });
  }

  const wardRecA = lookupWardRecipe(recipes, wardA.key ?? "porcelain");
  const wardRecB = lookupWardRecipe(recipes, wardB.key ?? (isTrib ? "obsidian" : "jade_lotus"));
  const wardStyleA = wardRecA?.style ?? "porcelain";
  const wardStyleB = wardRecB?.style ?? (isTrib ? "obsidian" : "jade_lotus");
  const wardTexA = normalizeVfxUrl(wardRecA?.texture_path) ?? resolveWardShellUrl(wardStyleA);
  const wardTexB = normalizeVfxUrl(wardRecB?.texture_path) ?? resolveWardShellUrl(wardStyleB);
  const wardPalA = resolveElementPalette(wardRecA?.element ?? playback?.side_a.element ?? "metal");
  const wardPalB = resolveElementPalette(wardRecB?.element ?? playback?.side_b.element ?? "fire");
  const wardTintA = rgbFromHex(wardRecA?.color, wardPalA.mid);
  const wardTintB = rgbFromHex(wardRecB?.color, wardPalB.mid);
  const wardRotA = ((wardRecA?.rotation_deg_per_sec ?? 25.8) * Math.PI) / 180;
  const wardRotB = ((wardRecB?.rotation_deg_per_sec ?? 25.8) * Math.PI) / 180;

  const daoPalette: ElementPalette = mandala?.primary_hex !== undefined
    ? { ink: beatPal.ink, mid: rgbFromHex(mandala.primary_hex, beatPal.mid), core: rgbFromHex(mandala.core_hex, beatPal.core) }
    : beatPal;

  const flipbook = evaluateFightFlipbook({
    recipe,
    beatMix,
    tribulation,
    isTribBossTurn,
    isActing,
    koActive,
    localT,
    fromPos,
    toPos,
    palette: beatPal,
    reducedMotion: options.reducedMotion,
    flashAdmitted: flipbookAdmitted && tribPillarAdmitted,
  });
  const isPbRow = chosenRow?.kind === "pb_start" || chosenRow?.kind === "pb_interrupt";
  const propBurnKey = isPbRow ? "prop_phubao_channel_seal" : (propId.length > 0 && propId in PROP_TEXTURE_PATHS ? propId : "");

  const xianxiaAnchor = rigSpec?.targetSelf === false ? toPos : fromPos;
  const xianxiaRig = resolveXianxiaOverlay(
    isActing || beatMix.hasCastSigil || beatMix.hasCutin,
    sig?.support_rig, recipe?.element, archName, xianxiaAnchor,
    beatMix.hasCastSigil ? beatMix.castProgress : localT, beatPal, options.reducedMotion,
  );
  const sideAScreenX01 = projectWorldToScreen01(baseA, halfX, halfY).x01;
  const sideBScreenX01 = projectWorldToScreen01(baseB, halfX, halfY).x01;
  const auraAActive = !downA && ((activeSide === "A" && isActing) || statuses.some((s) => s.side === "A"));
  const auraBActive = !downB && ((activeSide === "B" && isActing) || statuses.some((s) => s.side === "B"));

  return {
    tMs, durationMs, progress01, isTribulation: isTrib,
    activeArtName: artKey, activeArchetype: archName,
    activeBeatKind: beatMix.activeBeats.length > 0 ? beatMix.primaryKind : (activeRow?.kind ?? "idle"),
    activeBeats: beatMix.activeBeats,
    activeRowIndex, activeSide, sideAHp, sideAQi, sideBHp, sideBQi,
    sideAScreenX01, sideBScreenX01,
    sideAWard: {
      side: "A", active: wardA.active, ratio: wardA.ratio,
      style: wardStyleA, textureUrl: wardTexA, crackLevel: wardA.crackLevel,
      absorbPulse: absorbAdmittedA ? wardA.absorbPulse : 0, shatterProgress: wardA.shatterProgress,
      hitUv: wardA.hitUv, rippleProgress: wardA.rippleProgress, rippleStrength: absorbAdmittedA ? wardA.rippleStrength : Math.min(wardA.rippleStrength, SUBDUED_WARD_RIPPLE_MAX),
      tintRgb: wardTintA, coreRgb: wardPalA.core, rotationRadPerSec: wardRotA,
    },
    sideBWard: {
      side: "B", active: wardB.active, ratio: wardB.ratio,
      style: wardStyleB, textureUrl: wardTexB, crackLevel: wardB.crackLevel,
      absorbPulse: absorbAdmittedB ? wardB.absorbPulse : 0, shatterProgress: wardB.shatterProgress,
      hitUv: wardB.hitUv, rippleProgress: wardB.rippleProgress, rippleStrength: absorbAdmittedB ? wardB.rippleStrength : Math.min(wardB.rippleStrength, SUBDUED_WARD_RIPPLE_MAX),
      tintRgb: wardTintB, coreRgb: wardPalB.core, rotationRadPerSec: wardRotB,
    },
    sideAStance: resolveFighterStance(sideAHp, sideAQi, recentToB, recentToA),
    sideBStance: resolveFighterStance(sideBHp, sideBQi, recentToA, recentToB),
    poseA, poseB, poseT01: localT, poseAT01, poseBT01, shakeX, shakeY,
    flashIntensity: effFlashIntensity, flashAdmitted, flashesInWindow: flash.allowedFlashesInWindow, suppressedFlashes: flash.suppressedCount, latestFlashMs: flash.latestFlashMs, activeFlashBeatKeys,
    domainWash: {
      active: (isActing && ((recipe?.tier ?? 0) >= 2 || beatMix.hasDomainWash)) || isTrib,
      progress: beatMix.hasDomainWash ? beatMix.domainProgress : isTrib ? 0.5 : localT,
      maskUrl: beatMix.domainMaskUrl ?? normalizeVfxUrl(recipe?.domain_mask),
      palette: tribulation.active ? { ink: tribulation.shadow, mid: tribulation.primary, core: tribulation.core } : beatPal,
    },
    daoArray: {
      active: isRowAnimating || beatMix.hasCastSigil,
      x: isRowAnimating ? (activeSide === "A" ? baseA.x : baseB.x) : 0,
      y: isRowAnimating ? (activeSide === "A" ? baseA.y : baseB.y) : -0.1,
      scale: (isRowAnimating ? 4.3 : 5.4) * (beatMix.hasCastSigil ? Math.max(0.85, beatMix.castScale) : 1),
      progress: beatMix.hasCastSigil ? Math.max(0.22, beatMix.castProgress) : isRowAnimating ? Math.max(0.22, localT) : 0.45,
      motif: mandala?.inner_motif ?? arch.daoMotif, outerBand: mandala?.outer_band_style ?? arch.outerBand,
      symmetryN: mandala?.symmetry_n ?? 8, ringCount: mandala?.ring_count ?? 3, palette: daoPalette,
      accentRgb: mandala?.accent_hex !== undefined ? rgbFromHex(mandala.accent_hex, beatPal.core) : beatPal.core,
    },
    auraA: { active: auraAActive, mode: activeSide === "A" && isRowAnimating ? arch.auraMode : 4, progress: activeSide === "A" && isRowAnimating ? Math.max(0.25, localT) : 0.55, palette: palA },
    auraB: { active: auraBActive, mode: activeSide === "B" && isRowAnimating ? arch.auraMode : 4, progress: activeSide === "B" && isRowAnimating ? Math.max(0.25, localT) : 0.55, palette: palB },
    bladeArc: { active: isRowAnimating && (beatMix.strikeStyle === "ink_slash" || beatMix.hasTravelOrStrike) && (arch.style === "slash" || arch.style === "mirror"), x: toPos.x, y: toPos.y, flipDir: dir, rotZ: beatMix.hasTravelOrStrike ? beatMix.strikeRotationRad : (arch.arcSpanDeg * Math.PI) / 180, scale: 3.6 * (beatMix.hasTravelOrStrike ? Math.max(0.85, beatMix.strikeScale) : 1), progress: beatMix.hasTravelOrStrike ? beatMix.strikeProgress : localT, palette: beatPal },
    qiBeam: {
      active: isRowAnimating && (arch.style === "beam" || beatMix.strikeStyle === "tether" || beatMix.strikeStyle === "plunge" || isTribBossTurn),
      x: isTribBossTurn ? toPos.x : (baseA.x + baseB.x) * 0.5, y: isTribBossTurn ? 0.75 : (baseA.y + baseB.y) * 0.5,
      width: isTribBossTurn ? 5.8 : Math.max(0.8, (baseB.x - baseA.x) - PORTRAIT_CARD_W * 1.12), height: isTribBossTurn ? 2.4 : 1.42,
      angle: isTribBossTurn ? -Math.PI * 0.5 : (activeSide === "A" ? 0 : Math.PI),
      style: arch.beamStyle, progress: beatMix.hasTravelOrStrike ? beatMix.strikeProgress : localT, palette: beatPal,
    },
    bolts,
    inkRing: { active: isRowAnimating || beatMix.hasCastSigil || beatMix.hasImpact || (!isActing && progress01 < 0.05), x: beatMix.hasImpact ? toPos.x : isRowAnimating ? (beatMix.hasCastSigil ? fromPos.x : toPos.x) : 0, y: beatMix.hasImpact ? toPos.y : isRowAnimating ? (beatMix.hasCastSigil ? fromPos.y : toPos.y) : -0.1, scale: isRowAnimating ? 2.9 * (beatMix.hasImpact ? Math.max(1, beatMix.impactIntensity * 0.9) : 1) : 3.2, count: arch.ringCount, progress: beatMix.hasImpact ? beatMix.impactProgress : beatMix.hasCastSigil ? beatMix.castProgress : isRowAnimating ? localT : 0.36, palette: beatPal },
    inkRibbon: {
      active: isRowAnimating && (beatMix.hasTravelOrStrike || localT < 0.95) && (recipe?.ribbon === true || arch.style === "slash" || arch.style === "bolt" || beatMix.strikeStyle === "qi_arc" || beatMix.strikeStyle === "qi_thread"),
      x: (fromPos.x + toPos.x) * 0.5, y: (fromPos.y + toPos.y) * 0.5, angle: Math.atan2(toPos.y - fromPos.y, toPos.x - fromPos.x), scale: 5.4,
      headT: Math.min(1.25, (beatMix.hasTravelOrStrike ? beatMix.strikeProgress : localT) * 1.75),
      tailT: Math.max(-0.2, (beatMix.hasTravelOrStrike ? beatMix.strikeProgress : localT) * 1.65 - 0.55),
      palette: beatPal,
    },
    fissure: { active: isRowAnimating && arch.useFissure && (isHit || beatMix.hasImpact), x: toPos.x, y: toPos.y - 1.15, scale: 3.1, progress: beatMix.hasImpact ? beatMix.impactProgress : localT, palette: beatPal },
    bloom: { active: isRowAnimating && (isHit || beatMix.hasQiSpark || beatMix.hasImpact || localT > 0.35), x: isHit || beatMix.hasImpact ? toPos.x : fromPos.x, y: isHit || beatMix.hasImpact ? toPos.y : fromPos.y, mode: isHit || beatMix.hasImpact ? 0 : 1, scale: isHit || beatMix.hasImpact ? 3.5 : 2.6, progress: beatMix.hasImpact ? beatMix.impactProgress : beatMix.hasQiSpark ? beatMix.sparkProgress : localT, palette: beatPal },
    flipbook,
    propBurn: { active: isRowAnimating && !koActive && propBurnKey.length > 0, x: fromPos.x + dir * 0.35, y: fromPos.y + 0.5, scale: isPbRow ? 1.35 : 1.05, dissolve: beatMix.hasAfterglow ? beatMix.afterglowProgress : Math.max(0, (localT - 0.45) / 0.55), url: normalizeVfxUrl(propBurnKey.length > 0 ? PROP_TEXTURE_PATHS[propBurnKey] : undefined), palette: beatPal },
    xianxiaRig, tribulation, particles, statuses, companion, floatingNumbers,
  };
}
