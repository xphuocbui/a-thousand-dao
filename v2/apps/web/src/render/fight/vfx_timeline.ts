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
  isAdditiveFlipbookUrl,
  normalizeVfxUrl,
  PROP_TEXTURE_PATHS,
  resolveArchetype,
  sampleSignaturePath,
  volleyWindow,
} from "./archetypes.js";
import type { Pose, Vec2 } from "./fighter_visual.js";
import {
  clampFlashEvents,
  resolveElementPalette,
  rgbFromHex,
  type ElementPalette,
} from "./palette.js";
import {
  floatingAnchorFor,
  projectWorldToScreen01,
  resolveCompanionUrl,
  resolveFighterStance,
  resolveStatusAuraUrl,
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

/** World-space bounds of the Duel Scroll plane (`z = 0`). */
export const DUEL_HALF_X = 6.6;
export const DUEL_HALF_Y = 3.7;
export const SIDE_A_BASE: Vec2 = { x: -3.55, y: -0.15 };
export const SIDE_B_BASE: Vec2 = { x: 3.55, y: -0.15 };

export interface EvalFrameOptions {
  readonly reducedMotion: boolean;
  readonly isTribulation?: boolean | undefined;
  readonly tribulationBossId?: string | null | undefined;
  readonly elapsedSeconds?: number | undefined;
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
  readonly sideAStance: FighterStance;
  readonly sideBStance: FighterStance;
  readonly poseA: Pose;
  readonly poseB: Pose;
  readonly poseT01: number;
  readonly shakeX: number;
  readonly shakeY: number;
  readonly flashIntensity: number;
  readonly flashesInWindow: number;
  readonly suppressedFlashes: number;
  readonly domainWash: { readonly active: boolean; readonly progress: number; readonly maskUrl: string | null; readonly palette: ElementPalette };
  readonly daoArray: { readonly active: boolean; readonly x: number; readonly y: number; readonly scale: number; readonly progress: number; readonly motif: number; readonly outerBand: number; readonly symmetryN: number; readonly ringCount: number; readonly palette: ElementPalette };
  readonly auraA: { readonly active: boolean; readonly mode: number; readonly progress: number; readonly palette: ElementPalette };
  readonly auraB: { readonly active: boolean; readonly mode: number; readonly progress: number; readonly palette: ElementPalette };
  readonly bladeArc: { readonly active: boolean; readonly x: number; readonly y: number; readonly flipDir: number; readonly rotZ: number; readonly scale: number; readonly progress: number; readonly palette: ElementPalette };
  readonly qiBeam: { readonly active: boolean; readonly x: number; readonly y: number; readonly width: number; readonly height: number; readonly angle: number; readonly style: number; readonly progress: number; readonly palette: ElementPalette };
  readonly bolts: readonly BoltVisualCmd[];
  readonly inkRing: { readonly active: boolean; readonly x: number; readonly y: number; readonly scale: number; readonly count: number; readonly progress: number; readonly palette: ElementPalette };
  readonly inkRibbon: { readonly active: boolean; readonly x: number; readonly y: number; readonly angle: number; readonly scale: number; readonly headT: number; readonly tailT: number; readonly palette: ElementPalette };
  readonly fissure: { readonly active: boolean; readonly x: number; readonly y: number; readonly scale: number; readonly progress: number; readonly palette: ElementPalette };
  readonly bloom: { readonly active: boolean; readonly x: number; readonly y: number; readonly mode: number; readonly scale: number; readonly progress: number; readonly palette: ElementPalette };
  readonly flipbook: { readonly active: boolean; readonly additive: boolean; readonly x: number; readonly y: number; readonly scale: number; readonly progress: number; readonly url: string | null; readonly palette: ElementPalette };
  readonly propBurn: { readonly active: boolean; readonly x: number; readonly y: number; readonly scale: number; readonly dissolve: number; readonly url: string | null; readonly palette: ElementPalette };
  readonly xianxiaRig: XianxiaRigOverlayState;
  readonly tribulation: TribulationVfxState;
  readonly particles: readonly RigParticleSample[];
  readonly statuses: readonly StatusAuraState[];
  readonly companion: CompanionStrikeState | null;
  readonly floatingNumbers: readonly FloatingDamageNumber[];
}

const COMPANION_KEYWORDS = [
  "beast", "companion", "swarm", "insect", "crane", "dragon",
  "phoenix", "fox", "tiger", "tortoise", "wolf",
] as const;

function estimateDamage(row: LogRowDto): number {
  const v0 = row.values[0];
  return v0 !== undefined && Number.isFinite(v0) && v0 > 0 ? v0 : 0;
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
    row.kind === "pb_interrupt"
  );
}

function isCompanionRow(row: LogRowDto): boolean {
  if (row.kind !== "art" && row.kind !== "status") return false;
  const key = `${row.name} ${row.vfx_recipe_key ?? ""}`.toLowerCase();
  return COMPANION_KEYWORDS.some((kw) => key.includes(kw));
}

function detectTribulationBossId(
  playback: FightPlaybackView | null,
  options: EvalFrameOptions,
): string | null {
  if (options.tribulationBossId !== undefined && options.tribulationBossId !== null && options.tribulationBossId.length > 0) {
    return options.tribulationBossId;
  }
  const sideBId = playback?.side_b.person_id ?? "";
  if (sideBId.startsWith("tk_")) return sideBId;
  const sideBName = playback?.side_b.name ?? "";
  if (sideBName.startsWith("tk_")) return sideBName;
  const sideAPortrait = playback?.side_b.portrait_path ?? "";
  const match = sideAPortrait.match(/(tk_[a-z0-9_]+)/i);
  if (match?.[1] !== undefined) return match[1].toLowerCase().replace(/__p2$/, "");
  for (const row of playback?.log_rows ?? []) {
    if (row.name.startsWith("tk_")) return row.name;
    if (row.vfx_recipe_key?.startsWith("tk_")) return row.vfx_recipe_key;
  }
  return null;
}

function hasExplicitRecipe(recipes: VfxRecipesBundle | null, row: LogRowDto): boolean {
  if (recipes === null) return false;
  if (row.vfx_recipe_key !== null && row.vfx_recipe_key.length > 0) return true;
  const k = row.name.trim();
  if (k.length === 0) return false;
  return k in recipes.arts || k in recipes.special || k in recipes.talismans;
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
  const isTrib =
    options.isTribulation === true ||
    detectedBossId !== null ||
    (playback?.log_rows.some((r) => r.name === "tribulation_strike" || r.vfx_recipe_key === "tribulation_strike") ?? false);

  const palA = resolveElementPalette(playback?.side_a.element ?? "metal");
  const palB = resolveElementPalette(playback?.side_b.element ?? "fire");
  const hpMaxA = Math.max(playback?.side_a.hp_max ?? 100, 1);
  const hpMaxB = Math.max(playback?.side_b.hp_max ?? 100, 1);
  const qiMaxA = Math.max(playback?.side_a.qi_max ?? 100, 1);
  const qiMaxB = Math.max(playback?.side_b.qi_max ?? 100, 1);

  let dmgToA = 0;
  let dmgToB = 0;
  let recentToA = 0;
  let recentToB = 0;
  let wardAbsorbA = 0;
  let wardAbsorbB = 0;
  let wardActiveA = (playback?.side_a.ward_paid ?? 0) > 0;
  let wardActiveB = (playback?.side_b.ward_paid ?? 0) > 0;
  let wardKeyA: string | null = null;
  let wardKeyB: string | null = null;
  let downA = false;
  let downB = false;

  const candidateFlashMs: number[] = [];
  const floatingNumbers: FloatingDamageNumber[] = [];
  const statuses: StatusAuraState[] = [];
  const statusSeen = new Set<string>();
  let activeRow: LogRowDto | null = null;
  let activeRowIndex = -1;
  let recipeRow: LogRowDto | null = null;
  let companion: CompanionStrikeState | null = null;

  for (const row of playback?.log_rows ?? []) {
    if ((row.kind === "hit" || row.kind === "soul" || row.kind === "down" || row.kind === "cull") && estimateDamage(row) > 0) {
      candidateFlashMs.push(row.t_ms);
    }
    if (row.t_ms > tMs) continue;
    const dmg = estimateDamage(row);
    if (row.kind === "hit" || row.kind === "soul" || row.kind === "tick") {
      const target = row.other ?? (row.side === "A" ? "B" : "A");
      if (target === "A") {
        dmgToA += dmg;
        if (tMs - row.t_ms <= 2600) recentToA += dmg;
      } else {
        dmgToB += dmg;
        if (tMs - row.t_ms <= 2600) recentToB += dmg;
      }
    } else if (row.kind === "tal_ward") {
      if (row.side === "A") {
        wardActiveA = true;
        wardAbsorbA = Math.min(1, wardAbsorbA + 0.18);
        if (row.name.length > 0) wardKeyA = row.name;
      } else {
        wardActiveB = true;
        wardAbsorbB = Math.min(1, wardAbsorbB + 0.18);
        if (row.name.length > 0) wardKeyB = row.name;
      }
    } else if (row.kind === "status" && row.name.length > 0 && tMs - row.t_ms <= 5000) {
      if (lookupWardRecipe(recipes, row.name) !== null) {
        if (row.side === "A") wardKeyA = row.name;
        else wardKeyB = row.name;
      }
      const skey = `${row.side}:${row.name}`;
      if (!statusSeen.has(skey)) {
        statusSeen.add(skey);
        statuses.push({
          side: row.side === "B" ? "B" : "A",
          key: row.name,
          textureUrl: resolveStatusAuraUrl(row.name),
          intensity: Math.max(0.35, 1 - (tMs - row.t_ms) / 5000),
        });
      }
    } else if (row.kind === "down" || row.kind === "cull") {
      if (row.side === "A") downA = true;
      else downB = true;
    }

    if (isActionRow(row) && tMs - row.t_ms <= 1250) {
      if (!isCompanionRow(row) || hasExplicitRecipe(recipes, row) || activeRow === null) {
        activeRow = row;
        activeRowIndex = row.index;
      }
      if (hasExplicitRecipe(recipes, row)) {
        recipeRow = row;
      }
    }

    const age = tMs - row.t_ms;
    if (age >= 0 && age <= 1100 && floatingNumbers.length < 10) {
      const isHit = row.kind === "hit" || row.kind === "soul";
      const isEvade = row.kind === "evade";
      const isKo = row.kind === "down" || row.kind === "cull";
      const isWard = row.kind === "tal_ward";
      if (isHit || isEvade || isKo || isWard) {
        const targetSide: "A" | "B" = isHit
          ? row.other === "A" || (row.other === null && row.side === "B") ? "A" : "B"
          : row.side === "B" ? "B" : "A";
        const base = targetSide === "A" ? SIDE_A_BASE : SIDE_B_BASE;
        const driftY = (age / 1100) * (options.reducedMotion ? 0.25 : 0.95);
        const jitterX = ((row.index % 5) - 2) * 0.28;
        const proj = projectWorldToScreen01(
          { x: base.x + jitterX, y: base.y + (floatingAnchorFor(isKo ? "ko" : "damage") === "head" ? 1.15 : 0.45) + driftY },
          DUEL_HALF_X,
          DUEL_HALF_Y,
        );
        const amount = Math.round(dmg);
        floatingNumbers.push({
          id: row.index,
          side: targetSide,
          text: isKo ? "KO!" : isEvade ? "EVADE" : isWard ? "WARD" : row.hit_kind === "crit" ? `${amount}!` : `${amount}`,
          kind: isKo ? "ko" : isEvade ? "evade" : isWard ? "ward" : row.hit_kind === "crit" ? "crit" : "damage",
          screenX01: proj.x01,
          screenY01: proj.y01,
          opacity: Math.max(0, 1 - Math.pow(age / 1100, 1.8)),
          scale: isKo ? 1.25 : row.hit_kind === "crit" ? 1.18 : 1.0,
        });
      }
    }

    if (isCompanionRow(row) && age >= 0 && age <= 750) {
      const bp = age / 750;
      const from = row.side === "A" ? SIDE_A_BASE : SIDE_B_BASE;
      const to = row.side === "A" ? SIDE_B_BASE : SIDE_A_BASE;
      companion = {
        side: row.side === "B" ? "B" : "A",
        companionKey: row.name,
        textureUrl: resolveCompanionUrl(row.name),
        progress: bp,
        x: from.x + (to.x - from.x) * bp,
        y: from.y + Math.sin(bp * Math.PI) * 1.15,
      };
    }
  }

  const endHpA = playback?.side_a.hp_end ?? hpMaxA;
  const endHpB = playback?.side_b.hp_end ?? hpMaxB;
  const sideAHp = Math.min(1, Math.max(0, dmgToA > 0 ? 1 - dmgToA / hpMaxA : 1 + (endHpA / hpMaxA - 1) * progress01));
  const sideBHp = Math.min(1, Math.max(0, dmgToB > 0 ? 1 - dmgToB / hpMaxB : 1 + (endHpB / hpMaxB - 1) * progress01));
  const sideAQi = Math.min(1, Math.max(0, 1 + ((playback?.side_a.qi_end ?? qiMaxA) / qiMaxA - 1) * progress01));
  const sideBQi = Math.min(1, Math.max(0, 1 + ((playback?.side_b.qi_end ?? qiMaxB) / qiMaxB - 1) * progress01));
  if (progress01 >= 0.985 && playback !== null) {
    if (playback.side_a.down) downA = true;
    if (playback.side_b.down) downB = true;
  }

  const flash = clampFlashEvents(candidateFlashMs, tMs, options.reducedMotion);
  const chosenRow = recipeRow ?? activeRow;
  const artKey = chosenRow?.vfx_recipe_key ?? chosenRow?.name ?? (isTrib ? "tribulation_strike" : "basic_attack");
  const recipe = lookupVfxRecipe(recipes, artKey);
  const archName = recipe?.archetype ?? (isTrib ? "lightning_pillar" : "single_slash");
  const arch = resolveArchetype(archName);
  const activeSide: "A" | "B" = activeRow?.side === "B" ? "B" : "A";
  const isActing = activeRow !== null || recipeRow !== null;
  const beatDur = Math.max(recipe?.duration_ms ?? 640, 260);
  const beatElapsedMs = chosenRow !== null ? Math.max(0, tMs - chosenRow.t_ms) : progress01 * beatDur;
  const localT = chosenRow !== null ? Math.min(1, beatElapsedMs / beatDur) : (progress01 * 4) % 1;
  const beatMix = evalActiveBeats(recipe, beatElapsedMs, localT, options.reducedMotion);

  const beatPal: ElementPalette = recipe?.icon_primary_hex !== undefined
    ? {
        ink: rgbFromHex(recipe.icon_shadow_hex, palA.ink),
        mid: rgbFromHex(recipe.icon_primary_hex, palA.mid),
        core: rgbFromHex(recipe.icon_highlight_hex, palA.core),
      }
    : resolveElementPalette(recipe?.element ?? (activeSide === "A" ? playback?.side_a.element ?? "metal" : playback?.side_b.element ?? "fire"));

  const fromPos = activeSide === "A" ? { x: SIDE_A_BASE.x + 1.1, y: SIDE_A_BASE.y + 0.1 } : { x: SIDE_B_BASE.x - 1.1, y: SIDE_B_BASE.y + 0.1 };
  const toPos = activeSide === "A" ? { x: SIDE_B_BASE.x - 0.15, y: SIDE_B_BASE.y + 0.15 } : { x: SIDE_A_BASE.x + 0.15, y: SIDE_A_BASE.y + 0.15 };
  const dir = activeSide === "A" ? 1 : -1;
  const isHit = activeRow?.kind === "hit" || activeRow?.kind === "soul" || beatMix.hasImpact;
  const koActive = downA || downB;

  const tribulation = resolveTribulationVfxState(
    isTrib,
    recipes,
    detectedBossId,
    sideBHp,
    SIDE_B_BASE,
    SIDE_A_BASE,
    beatMix.hasTravelOrStrike ? beatMix.strikeProgress : localT,
    elapsed,
    beatPal,
    options.reducedMotion,
  );

  const poseA: Pose = {
    kind: downA ? "ko" : isActing && activeSide === "A" ? (isHit ? "lunge" : "cast") : isActing && isHit && activeSide === "B" ? "recoil" : wardActiveA && sideAHp < 0.6 ? "guard" : "idle",
    facing: 1, element: playback?.side_a.element ?? "metal",
    impactSide: isActing && isHit && activeSide === "B" ? 1 : 0,
    rimStrength: activeSide === "A" ? 0.92 : 0.44,
    flashAmount: activeSide === "B" && isHit ? flash.flashIntensity : 0,
    hitstop: isHit && localT < 0.12 && (recipe?.hit_stop_ms ?? 0) > 0,
    reducedMotion: options.reducedMotion, elapsedSeconds: elapsed,
  };
  const poseB: Pose = {
    kind: downB ? "ko" : isActing && activeSide === "B" ? (isHit ? "lunge" : "cast") : isActing && isHit && activeSide === "A" ? "recoil" : wardActiveB && sideBHp < 0.6 ? "guard" : "idle",
    facing: -1, element: playback?.side_b.element ?? "fire",
    impactSide: isActing && isHit && activeSide === "A" ? -1 : 0,
    rimStrength: activeSide === "B" ? 0.92 : 0.44,
    flashAmount: activeSide === "A" && isHit ? flash.flashIntensity : 0,
    hitstop: isHit && localT < 0.12 && (recipe?.hit_stop_ms ?? 0) > 0,
    reducedMotion: options.reducedMotion, elapsedSeconds: elapsed,
  };

  // All 4 signature volley bolts carry real sprite URLs (tribulation injects `secondary_projectile`).
  const sig = recipe?.signature;
  const boltCount = Math.min(4, Math.max(1, sig?.projectile_count ?? arch.defaultCount));
  const boltMode = boltModeForHeadStyle(sig?.head_style, arch.boltMode);
  const primaryBoltSprite = normalizeVfxUrl(sig?.projectile_sprite);
  const secondaryBoltSprite = tribulation.active ? (tribulation.secondaryProjectileUrl ?? primaryBoltSprite) : primaryBoltSprite;
  const boltT = beatMix.hasTravelOrStrike ? beatMix.strikeProgress : localT;
  const bolts: BoltVisualCmd[] = [];
  for (let i = 0; i < 4; i += 1) {
    const [w0, w1] = volleyWindow(sig?.volley_pattern, i, boltCount);
    const bt = (boltT - w0) / Math.max(w1 - w0, 0.01);
    const showBolt = i < boltCount && bt >= 0 && bt <= 1 && (beatMix.hasTravelOrStrike || arch.style === "bolt" || arch.style === "drop" || arch.style === "swarm" || !isActing);
    const pt = sampleSignaturePath(sig?.path_style ?? arch.defaultPath, fromPos, toPos, Math.min(1, Math.max(0, bt)), i, boltCount, options.reducedMotion);
    bolts.push({
      active: showBolt && isActing,
      x: pt.x, y: pt.y, angle: pt.angle,
      scale: (recipe?.scale ?? 1.0) * (boltCount === 1 ? 1.85 : 1.35) * (beatMix.hasTravelOrStrike ? Math.max(0.85, beatMix.strikeScale * 0.9) : 1),
      progress: Math.min(1, Math.max(0, bt)),
      mode: boltMode,
      palette: tribulation.active && i >= 1 ? { ink: tribulation.shadow, mid: tribulation.primary, core: tribulation.core } : beatPal,
      spriteUrl: i >= 1 ? secondaryBoltSprite : primaryBoltSprite,
    });
  }

  const rawShake = !options.reducedMotion && isHit && localT < 0.25 ? Math.min(0.24, (recipe?.shake_px ?? 2.2) * 0.035) * (1 - localT / 0.25) : 0;
  const shakeX = rawShake * Math.sin(elapsed * 85);
  const shakeY = rawShake * Math.cos(elapsed * 71);

  const mandala = sig?.mandala;
  const propId = sig?.prop_id ?? "";
  const rigSpec = resolveRigSpec(sig?.support_rig ?? (koActive ? "ward_shatter" : isTrib ? "tribulation_boss" : undefined));
  const particles: RigParticleSample[] = [];
  if (rigSpec !== null && (isActing || koActive)) {
    const anchor = rigSpec.targetSelf ? (activeSide === "A" ? SIDE_A_BASE : SIDE_B_BASE) : (activeSide === "A" ? SIDE_B_BASE : SIDE_A_BASE);
    particles.push(...sampleRigParticles(rigSpec, anchor, localT, (activeRowIndex + 1) * 1.7, beatPal, options.reducedMotion, propId.length > 0 ? propId : undefined));
  } else if (isActing && propId.length > 0 && propId in PROP_TEXTURE_PATHS) {
    // Emit recipe's painted prop texture particles even when `support_rig` is empty.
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

  const wardRecA = lookupWardRecipe(recipes, wardKeyA ?? "porcelain");
  const wardRecB = lookupWardRecipe(recipes, wardKeyB ?? (isTrib ? "obsidian" : "jade_lotus"));
  const wardStyleA = wardRecA?.style ?? "porcelain";
  const wardStyleB = wardRecB?.style ?? (isTrib ? "obsidian" : "jade_lotus");
  const wardTexA = normalizeVfxUrl(wardRecA?.texture_path) ?? resolveWardShellUrl(wardStyleA);
  const wardTexB = normalizeVfxUrl(wardRecB?.texture_path) ?? resolveWardShellUrl(wardStyleB);

  const daoPalette: ElementPalette = mandala?.primary_hex !== undefined
    ? { ink: beatPal.ink, mid: rgbFromHex(mandala.primary_hex, beatPal.mid), core: rgbFromHex(mandala.core_hex, beatPal.core) }
    : beatPal;

  const isHealCast = (recipe?.cast_role ?? "").toLowerCase().includes("heal") || (sig?.heal_flipbook ?? "").length > 0;
  const rawFlip = koActive
    ? "/assets/vfx/flipbooks/imp_ko_heaven_shatter.webp"
    : tribulation.active && tribulation.flipbookUrl !== null
      ? tribulation.flipbookUrl
      : (sig?.heal_flipbook && sig.heal_flipbook.length > 0 ? sig.heal_flipbook : sig?.impact_flipbook);
  const flipUrl = normalizeVfxUrl(rawFlip);
  const flipAdditive = isAdditiveFlipbookUrl(flipUrl, isHealCast && !koActive);

  const xianxiaAnchor = rigSpec?.targetSelf === false ? toPos : fromPos;
  const xianxiaRig = resolveXianxiaOverlay(
    isActing || beatMix.hasCastSigil || beatMix.hasCutin,
    sig?.support_rig,
    recipe?.element,
    archName,
    xianxiaAnchor,
    beatMix.hasCastSigil ? beatMix.castProgress : localT,
    beatPal,
    options.reducedMotion,
  );

  return {
    tMs, durationMs, progress01, isTribulation: isTrib,
    activeArtName: artKey, activeArchetype: archName,
    activeBeatKind: beatMix.activeBeats.length > 0 ? beatMix.primaryKind : (activeRow?.kind ?? "idle"),
    activeBeats: beatMix.activeBeats,
    activeRowIndex, activeSide, sideAHp, sideAQi, sideBHp, sideBQi,
    sideAWard: {
      side: "A", active: wardActiveA || sideAHp > 0.25, ratio: Math.max(0.15, 1 - wardAbsorbA * 0.6),
      style: wardStyleA, textureUrl: wardTexA, crackLevel: Math.min(1, wardAbsorbA),
      absorbPulse: activeSide === "B" && isHit ? Math.max(0, 1 - localT * 2.5) : 0,
      shatterProgress: downA ? Math.min(1, localT * 1.4) : 0,
    },
    sideBWard: {
      side: "B", active: wardActiveB || sideBHp > 0.25, ratio: Math.max(0.15, 1 - wardAbsorbB * 0.6),
      style: wardStyleB, textureUrl: wardTexB, crackLevel: Math.min(1, wardAbsorbB),
      absorbPulse: activeSide === "A" && isHit ? Math.max(0, 1 - localT * 2.5) : 0,
      shatterProgress: downB ? Math.min(1, localT * 1.4) : 0,
    },
    sideAStance: resolveFighterStance(sideAHp, sideAQi, recentToB, recentToA),
    sideBStance: resolveFighterStance(sideBHp, sideBQi, recentToA, recentToB),
    poseA, poseB, poseT01: localT, shakeX, shakeY,
    flashIntensity: flash.flashIntensity, flashesInWindow: flash.allowedFlashesInWindow, suppressedFlashes: flash.suppressedCount,
    domainWash: {
      active: (isActing && ((recipe?.tier ?? 0) >= 2 || beatMix.hasDomainWash)) || isTrib,
      progress: beatMix.hasDomainWash ? beatMix.domainProgress : isTrib ? 0.5 : localT,
      maskUrl: beatMix.domainMaskUrl ?? normalizeVfxUrl(recipe?.domain_mask),
      palette: tribulation.active ? { ink: tribulation.shadow, mid: tribulation.primary, core: tribulation.core } : beatPal,
    },
    daoArray: {
      active: true,
      x: isActing ? (activeSide === "A" ? SIDE_A_BASE.x : SIDE_B_BASE.x) : 0,
      y: isActing ? -0.15 : -0.1,
      scale: (isActing ? 4.3 : 5.4) * (beatMix.hasCastSigil ? Math.max(0.85, beatMix.castScale) : 1),
      progress: beatMix.hasCastSigil ? Math.max(0.22, beatMix.castProgress) : isActing ? Math.max(0.22, localT) : 0.45,
      motif: mandala?.inner_motif ?? arch.daoMotif, outerBand: mandala?.outer_band_style ?? arch.outerBand,
      symmetryN: mandala?.symmetry_n ?? 8, ringCount: mandala?.ring_count ?? 3, palette: daoPalette,
    },
    auraA: { active: true, mode: activeSide === "A" && isActing ? arch.auraMode : 4, progress: activeSide === "A" && isActing ? Math.max(0.25, localT) : 0.55, palette: palA },
    auraB: { active: true, mode: activeSide === "B" && isActing ? arch.auraMode : 4, progress: activeSide === "B" && isActing ? Math.max(0.25, localT) : 0.55, palette: palB },
    bladeArc: { active: isActing && (beatMix.strikeStyle === "ink_slash" || beatMix.hasTravelOrStrike) && (arch.style === "slash" || arch.style === "mirror"), x: toPos.x, y: toPos.y, flipDir: dir, rotZ: beatMix.hasTravelOrStrike ? beatMix.strikeRotationRad : (arch.arcSpanDeg * Math.PI) / 180, scale: 3.4 * (beatMix.hasTravelOrStrike ? Math.max(0.8, beatMix.strikeScale) : 1), progress: beatMix.hasTravelOrStrike ? beatMix.strikeProgress : localT, palette: beatPal },
    qiBeam: {
      active: isActing && (arch.style === "beam" || beatMix.strikeStyle === "tether" || beatMix.strikeStyle === "plunge" || isTrib),
      x: isTrib ? toPos.x : (fromPos.x + toPos.x) * 0.5, y: isTrib ? 0.75 : (fromPos.y + toPos.y) * 0.5,
      width: isTrib ? 5.8 : Math.hypot(toPos.x - fromPos.x, toPos.y - fromPos.y) * 1.05, height: isTrib ? 2.8 : 2.1,
      angle: isTrib ? -Math.PI * 0.5 : Math.atan2(toPos.y - fromPos.y, toPos.x - fromPos.x),
      style: arch.beamStyle, progress: beatMix.hasTravelOrStrike ? beatMix.strikeProgress : localT, palette: beatPal,
    },
    bolts,
    inkRing: { active: isActing || beatMix.hasCastSigil || beatMix.hasImpact || progress01 < 0.05, x: beatMix.hasImpact ? toPos.x : isActing ? (beatMix.hasCastSigil ? fromPos.x : toPos.x) : 0, y: isActing ? toPos.y : -0.1, scale: isActing ? 2.8 * (beatMix.hasImpact ? Math.max(1, beatMix.impactIntensity * 0.9) : 1) : 3.2, count: arch.ringCount, progress: beatMix.hasImpact ? beatMix.impactProgress : beatMix.hasCastSigil ? beatMix.castProgress : isActing ? localT : 0.36, palette: beatPal },
    inkRibbon: { active: isActing && (recipe?.ribbon === true || arch.style === "slash" || arch.style === "bolt" || beatMix.strikeStyle === "qi_arc" || beatMix.strikeStyle === "qi_thread"), x: (fromPos.x + toPos.x) * 0.5, y: (fromPos.y + toPos.y) * 0.5, angle: Math.atan2(toPos.y - fromPos.y, toPos.x - fromPos.x), scale: 5.4, headT: Math.min(1.25, (beatMix.hasTravelOrStrike ? beatMix.strikeProgress : localT) * 1.65), tailT: Math.max(-0.2, (beatMix.hasTravelOrStrike ? beatMix.strikeProgress : localT) * 1.2 - 0.55), palette: beatPal },
    fissure: { active: isActing && (arch.useFissure || isHit || beatMix.hasImpact), x: toPos.x, y: toPos.y - 1.15, scale: 3.1, progress: beatMix.hasImpact ? beatMix.impactProgress : localT, palette: beatPal },
    bloom: { active: isActing && (isHit || beatMix.hasQiSpark || beatMix.hasImpact || localT > 0.35), x: isHit || beatMix.hasImpact ? toPos.x : fromPos.x, y: isHit || beatMix.hasImpact ? toPos.y : fromPos.y, mode: isHit || beatMix.hasImpact ? 0 : 1, scale: isHit || beatMix.hasImpact ? 3.2 : 2.4, progress: beatMix.hasImpact ? beatMix.impactProgress : beatMix.hasQiSpark ? beatMix.sparkProgress : localT, palette: beatPal },
    flipbook: { active: (isActing && (beatMix.hasImpact || beatMix.hasAfterglow || localT >= 0.15)) || koActive, additive: flipAdditive, x: isHealCast && !koActive ? fromPos.x : toPos.x, y: isHealCast && !koActive ? fromPos.y : toPos.y, scale: koActive ? 5.2 : 3.2, progress: beatMix.hasImpact ? beatMix.impactProgress : localT, url: flipUrl, palette: beatPal },
    propBurn: { active: isActing && propId.length > 0, x: fromPos.x + dir * 0.7, y: fromPos.y + 0.5, scale: 1.05, dissolve: beatMix.hasAfterglow ? beatMix.afterglowProgress : Math.max(0, (localT - 0.45) / 0.55), url: normalizeVfxUrl(propId.length > 0 ? `/assets/vfx/props/${propId}.webp` : undefined), palette: beatPal },
    xianxiaRig, tribulation, particles, statuses, companion, floatingNumbers,
  };
}
