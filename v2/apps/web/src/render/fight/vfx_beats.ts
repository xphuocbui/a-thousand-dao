/**
 * Multi-beat choreography interpreter (`recipe.beats`) and Heavenly Tribulation boss
 * state evaluator for `evalFightFrame`.
 *
 * Strictly pure, deterministic, scrub-exact, zero React, zero raw `#hex` literals.
 */

import { TRIBULATION_TEXTURE_PATHS, normalizeVfxUrl } from "./archetypes.js";
import type { Vec2 } from "./fighter_visual.js";
import { rgbFromHex, type ElementPalette, type Rgb } from "./palette.js";
import type {
  VfxArtRecipe,
  VfxRecipesBundle,
} from "./vfx_recipes_loader.js";
import { lookupTribulationRecipe } from "./vfx_recipes_loader.js";

/** One currently active beat slice sampled from `recipe.beats`. */
export interface ActiveBeatSample {
  readonly index: number;
  readonly kind: string;
  readonly strokeStyle: string;
  readonly localT: number;
  readonly env: number;
  readonly scale: number;
  readonly rotationRad: number;
  readonly intensity: number;
  readonly maskUrl: string | null;
}

/** Aggregated multi-layer activation state across concurrent beats at `elapsedMs`. */
export interface BeatLayerMix {
  readonly activeBeats: readonly ActiveBeatSample[];
  readonly primaryKind: string;
  readonly hasDomainWash: boolean;
  readonly domainMaskUrl: string | null;
  readonly domainProgress: number;
  readonly hasCastSigil: boolean;
  readonly castProgress: number;
  readonly castScale: number;
  readonly hasQiSpark: boolean;
  readonly sparkProgress: number;
  readonly hasCutin: boolean;
  readonly hasTravelOrStrike: boolean;
  readonly strikeProgress: number;
  readonly strikeRotationRad: number;
  readonly strikeScale: number;
  readonly strikeStyle: string;
  readonly hasImpact: boolean;
  readonly impactProgress: number;
  readonly impactElapsedMs: number;
  readonly impactDurationMs: number;
  readonly impactIntensity: number;
  readonly hasAfterglow: boolean;
  readonly afterglowProgress: number;
}

/** Full tribulation boss visual state driving storm vortex, heaven pillar, seal burst & flipbook. */
export interface TribulationVfxState {
  readonly active: boolean;
  readonly bossId: string;
  readonly phase: 1 | 2;
  readonly vortexUrl: string | null;
  readonly sealUrl: string | null;
  readonly pillarUrl: string | null;
  readonly flipbookUrl: string | null;
  readonly secondaryProjectileUrl: string | null;
  readonly primary: Rgb;
  readonly core: Rgb;
  readonly shadow: Rgb;
  readonly backdropPrimary: Rgb;
  readonly backdropShadow: Rgb;
  readonly vortexX: number;
  readonly vortexY: number;
  readonly vortexAngle: number;
  readonly vortexScale: number;
  readonly vortexOpacity: number;
  readonly pillarX: number;
  readonly pillarY: number;
  readonly pillarScaleX: number;
  readonly pillarScaleY: number;
  readonly pillarOpacity: number;
  readonly sealX: number;
  readonly sealY: number;
  readonly sealScale: number;
  readonly sealOpacity: number;
}

function clamp01(v: number): number {
  if (!Number.isFinite(v)) return 0;
  return Math.min(1, Math.max(0, v));
}

function beatEnvelope(t: number, reducedMotion: boolean): number {
  if (reducedMotion) return 0.65 * (1 - Math.abs(t - 0.5) * 0.6);
  return Math.sin(clamp01(t) * Math.PI);
}

/**
 * Evaluates EVERY overlapping beat inside `recipe.beats` at `elapsedMs` (relative to row `t_ms`).
 * Preserves authentic v1 multi-layer choreography (telegraph -> travel/strike -> impact -> afterglow).
 */
export function evalActiveBeats(
  recipe: VfxArtRecipe | null,
  elapsedMs: number,
  fallbackLocalT: number,
  reducedMotion: boolean,
): BeatLayerMix {
  const beats = recipe?.beats ?? [];
  if (beats.length === 0) {
    const fallbackDurMs = Math.max(260, recipe?.duration_ms ?? 640);
    const hasImp = fallbackLocalT >= 0.4;
    return {
      activeBeats: [],
      primaryKind: "strike",
      hasDomainWash: false,
      domainMaskUrl: normalizeVfxUrl(recipe?.domain_mask),
      domainProgress: fallbackLocalT,
      hasCastSigil: fallbackLocalT < 0.35,
      castProgress: clamp01(fallbackLocalT / 0.35),
      castScale: 1,
      hasQiSpark: fallbackLocalT < 0.28,
      sparkProgress: clamp01(fallbackLocalT / 0.28),
      hasCutin: false,
      hasTravelOrStrike: true,
      strikeProgress: fallbackLocalT,
      strikeRotationRad: 0,
      strikeScale: recipe?.scale ?? 1,
      strikeStyle: "qi_arc",
      hasImpact: hasImp,
      impactProgress: clamp01((fallbackLocalT - 0.4) / 0.6),
      impactElapsedMs: hasImp ? (fallbackLocalT - 0.4) * fallbackDurMs : 0,
      impactDurationMs: Math.max(180, fallbackDurMs * 0.6),
      impactIntensity: 1,
      hasAfterglow: fallbackLocalT >= 0.65,
      afterglowProgress: clamp01((fallbackLocalT - 0.65) / 0.35),
    };
  }

  const activeBeats: ActiveBeatSample[] = [];
  let hasDomainWash = false;
  let domainMaskUrl: string | null = normalizeVfxUrl(recipe?.domain_mask);
  let domainProgress = fallbackLocalT;
  let hasCastSigil = false;
  let castProgress = 0;
  let castScale = 1;
  let hasQiSpark = false;
  let sparkProgress = 0;
  let hasCutin = false;
  let hasTravelOrStrike = false;
  let strikeProgress = fallbackLocalT;
  let strikeRotationRad = 0;
  let strikeScale = recipe?.scale ?? 1;
  let strikeStyle = "qi_arc";
  let hasImpact = false;
  let impactProgress = 0;
  let impactElapsedMs = 0;
  let impactDurationMs = 0;
  let impactIntensity = 0;
  let hasAfterglow = false;
  let afterglowProgress = 0;
  let primaryKind = beats[0]?.kind ?? "strike";
  let strongestEnv = -1;

  for (let i = 0; i < beats.length; i += 1) {
    const b = beats[i];
    if (b === undefined) continue;
    const dur = Math.max(40, b.duration_ms);
    if (elapsedMs < b.delay_ms || elapsedMs > b.delay_ms + dur) {
      continue;
    }
    const localT = clamp01((elapsedMs - b.delay_ms) / dur);
    const env = beatEnvelope(localT, reducedMotion);
    const maskUrl = normalizeVfxUrl(b.mask);
    const rotRad = (b.rotation_deg * Math.PI) / 180;
    activeBeats.push({
      index: i,
      kind: b.kind,
      strokeStyle: b.stroke_style,
      localT,
      env,
      scale: b.scale,
      rotationRad: rotRad,
      intensity: b.intensity,
      maskUrl,
    });
    if (env * b.intensity >= strongestEnv) {
      strongestEnv = env * b.intensity;
      primaryKind = b.kind;
    }
    switch (b.kind) {
      case "domain_wash":
        hasDomainWash = true;
        domainProgress = localT;
        if (maskUrl !== null) domainMaskUrl = maskUrl;
        break;
      case "cutin":
        hasCutin = true;
        break;
      case "cast_sigil":
        hasCastSigil = true;
        castProgress = localT;
        castScale = b.scale;
        break;
      case "qi_spark":
        hasQiSpark = true;
        sparkProgress = localT;
        break;
      case "travel":
      case "strike":
        hasTravelOrStrike = true;
        strikeProgress = localT;
        strikeRotationRad = rotRad;
        strikeScale = b.scale;
        strikeStyle = b.stroke_style;
        break;
      case "impact":
        hasImpact = true;
        impactProgress = localT;
        impactElapsedMs = Math.max(0, elapsedMs - b.delay_ms);
        impactDurationMs = dur;
        impactIntensity = Math.max(impactIntensity, b.intensity);
        break;
      case "afterglow":
        hasAfterglow = true;
        afterglowProgress = localT;
        break;
      default:
        break;
    }
  }

  return {
    activeBeats,
    primaryKind,
    hasDomainWash,
    domainMaskUrl,
    domainProgress,
    hasCastSigil,
    castProgress,
    castScale,
    hasQiSpark,
    sparkProgress,
    hasCutin,
    hasTravelOrStrike,
    strikeProgress,
    strikeRotationRad,
    strikeScale,
    strikeStyle,
    hasImpact,
    impactProgress,
    impactElapsedMs,
    impactDurationMs,
    impactIntensity,
    hasAfterglow,
    afterglowProgress,
  };
}

/** Builds full Heavenly Tribulation boss vortex/pillar/seal/flipbook state from `vfx_recipes.json`. */
export function resolveTribulationVfxState(
  active: boolean,
  recipes: VfxRecipesBundle | null,
  bossIdHint: string | null,
  bossHpRatio: number,
  bossAnchor: Vec2,
  targetAnchor: Vec2,
  localT: number,
  elapsedSec: number,
  fallbackPalette: ElementPalette,
  reducedMotion: boolean,
  isBossStrikeTurn: boolean = active,
  flashAdmitted: boolean = true,
): TribulationVfxState {
  if (!active) {
    return {
      active: false,
      bossId: "",
      phase: 1,
      vortexUrl: null,
      sealUrl: null,
      pillarUrl: null,
      flipbookUrl: null,
      secondaryProjectileUrl: null,
      primary: fallbackPalette.mid,
      core: fallbackPalette.core,
      shadow: fallbackPalette.ink,
      backdropPrimary: fallbackPalette.mid,
      backdropShadow: fallbackPalette.ink,
      vortexX: bossAnchor.x,
      vortexY: bossAnchor.y,
      vortexAngle: 0,
      vortexScale: 1,
      vortexOpacity: 0,
      pillarX: targetAnchor.x,
      pillarY: 0,
      pillarScaleX: 1,
      pillarScaleY: 1,
      pillarOpacity: 0,
      sealX: bossAnchor.x,
      sealY: bossAnchor.y,
      sealScale: 1,
      sealOpacity: 0,
    };
  }

  const found = lookupTribulationRecipe(recipes, bossIdHint);
  const rec = found?.recipe;
  const phase: 1 | 2 = bossHpRatio <= 0.5 ? 2 : 1;
  const primary = rgbFromHex(rec?.primary, fallbackPalette.mid);
  const core = rgbFromHex(rec?.core, fallbackPalette.core);
  const shadow = rgbFromHex(rec?.shadow, fallbackPalette.ink);
  const backdropPrimary = rgbFromHex(rec?.backdrop_primary ?? rec?.primary, fallbackPalette.mid);
  const backdropShadow = rgbFromHex(rec?.backdrop_shadow ?? rec?.shadow, fallbackPalette.ink);
  const vortexUrl = normalizeVfxUrl(rec?.vortex_tex) ?? TRIBULATION_TEXTURE_PATHS.vortexHalo;
  const sealUrl = normalizeVfxUrl(rec?.seal_tex) ?? TRIBULATION_TEXTURE_PATHS.phase2Seal;
  const pillarUrl = normalizeVfxUrl(rec?.pillar_tex) ?? TRIBULATION_TEXTURE_PATHS.boltPillar;
  const flipbookUrl = normalizeVfxUrl(rec?.flipbook);
  const secondaryProjectileUrl = normalizeVfxUrl(rec?.secondary_projectile);

  // Pillar & Phase-1 strike seal fire strictly on boss turns; suppress pillar & seal burst under Calm or flash denial (`RC16-7B-P0-01`).
  const strikeEnv = isBossStrikeTurn ? Math.sin(clamp01(localT) * Math.PI) : 0;
  const effStrikeEnv = reducedMotion || !flashAdmitted ? 0 : strikeEnv;
  const pulse = reducedMotion ? 1 : 1 + 0.045 * Math.sin(elapsedSec * 3.1);
  const sealEnv = phase === 2 ? Math.max(0.28, effStrikeEnv) : effStrikeEnv * 0.45;
  const sealOpacity =
    reducedMotion || !flashAdmitted ? (phase === 2 ? 0.12 : 0) : Math.min(0.92, sealEnv * 0.9);
  return {
    active: true,
    bossId: found?.id ?? (bossIdHint ?? "tk_kim_loi_ton"),
    phase,
    vortexUrl,
    sealUrl,
    pillarUrl,
    flipbookUrl,
    secondaryProjectileUrl,
    primary,
    core,
    shadow,
    backdropPrimary,
    backdropShadow,
    vortexX: bossAnchor.x,
    vortexY: bossAnchor.y + 0.15,
    vortexAngle: reducedMotion ? 0 : elapsedSec * (phase === 2 ? 0.58 : 0.28),
    vortexScale: (phase === 2 ? 4.8 : 4.2) * pulse,
    vortexOpacity: phase === 2 ? 0.82 : 0.48,
    pillarX: targetAnchor.x,
    pillarY: 0.75,
    pillarScaleX: phase === 2 ? 2.8 : 2.2,
    pillarScaleY: 7.4,
    pillarOpacity: reducedMotion || !flashAdmitted ? 0 : Math.min(0.92, strikeEnv * 0.9),
    sealX: phase === 2 ? bossAnchor.x : targetAnchor.x,
    sealY: phase === 2 ? bossAnchor.y : targetAnchor.y,
    sealScale: phase === 2 ? (reducedMotion ? 3.9 : 3.9 + localT * 1.1) : 3.2,
    sealOpacity,
  };
}
