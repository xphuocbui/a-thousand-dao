/**
 * Real 7-flipbook asset catalog and cue table ported from v1 `non_combat_vfx_fx.gd`.
 *
 * Strictly zero React imports, zero `three` imports, zero raw `#hex` literals.
 * All flipbook paths match verified files under `assets/vfx/flipbooks/`.
 */

export type RgbTuple = readonly [number, number, number];

/** All 7 verified painted 4x4 flipbooks used by v1 `non_combat_vfx_fx.gd`. */
export const NON_COMBAT_FLIPBOOKS = {
  lotusBloom: "/assets/vfx/flipbooks/heal_lotus_bloom.webp",
  jadeRain: "/assets/vfx/flipbooks/heal_jade_rain.webp",
  goldenFurnace: "/assets/vfx/flipbooks/heal_golden_furnace.webp",
  talismanDetonate: "/assets/vfx/flipbooks/imp_talisman_detonate.webp",
  cinnabarSeal: "/assets/vfx/flipbooks/imp_cinnabar_seal.webp",
  heavenShatter: "/assets/vfx/flipbooks/imp_ko_heaven_shatter.webp",
  thunderCloud: "/assets/vfx/flipbooks/imp_thunder_cloud.webp",
} as const;

export type NonCombatFlipbookKey = keyof typeof NON_COMBAT_FLIPBOOKS;

export const NON_COMBAT_FLIPBOOK_URLS: readonly string[] = Object.values(NON_COMBAT_FLIPBOOKS);

/** Legacy Wave-4 FX kinds preserved for 100% backward compatibility. */
export type LegacyNonCombatFxKind =
  | "breakthrough_aura"
  | "breakthrough_stamp"
  | "mastery_chime"
  | "seal_glow"
  | "tribulation_flash"
  | "divine_ripple"
  | "way_unlock";

/** Full set of non-combat screen cues ported from `non_combat_vfx_fx.gd`. */
export type NonCombatScreenCue =
  | "breakthrough"
  | "alchemy"
  | "refining"
  | "talisman"
  | "tribulation"
  | "abode_heal"
  | "cultivation_surge"
  | "heart_demon_clear"
  | "harvest"
  | "craft_masterwork"
  | "succession"
  | "auction_win"
  | "sect_rank_up"
  | "dao_companion_bond"
  | "destiny_perk"
  | "dao_do_allocate"
  | "beast_hatch"
  | "minor_stage_up"
  | "sect_head_accession"
  | "formal_adoption"
  | "subtree_respec"
  | "spirit_array"
  | "samsara_backdrop";

export type NonCombatFxKind = LegacyNonCombatFxKind | NonCombatScreenCue;

export interface NonCombatFxSpec {
  readonly kind: NonCombatFxKind;
  readonly flipbookUrl: string | null;
  readonly cols: number;
  readonly rows: number;
  readonly additive: boolean;
  readonly durationSec: number;
  readonly flashClass: boolean;
  readonly auraColumn: boolean;
  readonly sparkCount: number;
  readonly ringCount: 1 | 2 | 3;
  readonly centerXNorm: number;
  readonly centerYNorm: number;
  readonly sizePx: number;
  readonly accentRgb: RgbTuple;
  readonly coreRgb: RgbTuple;
  readonly persistentBackdrop: "none" | "storm_sky" | "spirit_array" | "samsara";
}

export interface FlipbookFrameSample {
  readonly frameIndex: number;
  readonly col: number;
  readonly row: number;
  readonly bgPosXPercent: number;
  readonly bgPosYPercent: number;
  readonly opacity: number;
}

export interface SparkMoteSample {
  readonly xOffsetPct: number;
  readonly yOffsetPct: number;
  readonly radiusPx: number;
  readonly alpha: number;
}

const GOLD: RgbTuple = [0.95, 0.78, 0.30];
const CORE_IVORY: RgbTuple = [0.99, 0.94, 0.80];
const JADE: RgbTuple = [0.36, 0.86, 0.58];
const CYAN: RgbTuple = [0.44, 0.86, 0.94];
const CINNABAR: RgbTuple = [0.92, 0.42, 0.24];
const PEACH: RgbTuple = [0.96, 0.72, 0.62];
const THUNDER: RgbTuple = [0.64, 0.46, 0.94];
const INDIGO: RgbTuple = [0.46, 0.44, 0.86];
const AMBER: RgbTuple = [0.96, 0.66, 0.24];
const DIVINE_GOLD: RgbTuple = [0.788, 0.635, 0.353];

function makeSpec(
  kind: NonCombatFxKind,
  flipbookUrl: string | null,
  accentRgb: RgbTuple,
  durationSec: number,
  overrides: Partial<Omit<NonCombatFxSpec, "kind" | "flipbookUrl" | "accentRgb" | "durationSec">> = {},
): NonCombatFxSpec {
  return {
    kind,
    flipbookUrl,
    cols: overrides.cols ?? 4,
    rows: overrides.rows ?? 4,
    // Painted sheets composite normally; opt in to `additive` per cue (additive cues are also rate-limited).
    additive: overrides.additive ?? false,
    durationSec,
    flashClass: overrides.flashClass ?? false,
    auraColumn: overrides.auraColumn ?? false,
    sparkCount: overrides.sparkCount ?? 12,
    ringCount: overrides.ringCount ?? 2,
    centerXNorm: overrides.centerXNorm ?? 0.5,
    centerYNorm: overrides.centerYNorm ?? 0.44,
    sizePx: overrides.sizePx ?? 280,
    accentRgb,
    coreRgb: overrides.coreRgb ?? CORE_IVORY,
    persistentBackdrop: overrides.persistentBackdrop ?? "none",
  };
}

/** Complete table binding every screen cue and legacy FX kind to real flipbook art. */
export const NON_COMBAT_FX_SPECS: Readonly<Record<NonCombatFxKind, NonCombatFxSpec>> = {
  // Legacy Wave-4 FX kinds (exact flash-class compatibility with Wave 4D tests)
  breakthrough_aura: makeSpec("breakthrough_aura", NON_COMBAT_FLIPBOOKS.lotusBloom, GOLD, 1.4, { auraColumn: true, sizePx: 340 }),
  breakthrough_stamp: makeSpec("breakthrough_stamp", NON_COMBAT_FLIPBOOKS.cinnabarSeal, CINNABAR, 0.9, { additive: false, flashClass: true, sizePx: 290 }),
  mastery_chime: makeSpec("mastery_chime", NON_COMBAT_FLIPBOOKS.jadeRain, CYAN, 0.75, { sizePx: 260 }),
  seal_glow: makeSpec("seal_glow", NON_COMBAT_FLIPBOOKS.cinnabarSeal, JADE, 1.1, { additive: false, sizePx: 270 }),
  tribulation_flash: makeSpec("tribulation_flash", NON_COMBAT_FLIPBOOKS.thunderCloud, THUNDER, 0.45, { flashClass: true, sizePx: 420 }),
  divine_ripple: makeSpec("divine_ripple", NON_COMBAT_FLIPBOOKS.cinnabarSeal, DIVINE_GOLD, 0.85, { additive: false, flashClass: true, sparkCount: 10 }),
  way_unlock: makeSpec("way_unlock", NON_COMBAT_FLIPBOOKS.lotusBloom, CYAN, 1.25, { auraColumn: true, sizePx: 320 }),

  // Core 11 non-combat screen cues (all 7 flipbooks exercised!)
  breakthrough: makeSpec("breakthrough", NON_COMBAT_FLIPBOOKS.heavenShatter, GOLD, 1.45, { flashClass: true, auraColumn: true, ringCount: 3, sizePx: 360 }),
  // Furnace fire is emissive: it stays additive, which also keeps both cues under the flash limiter.
  alchemy: makeSpec("alchemy", NON_COMBAT_FLIPBOOKS.goldenFurnace, AMBER, 1.2, { additive: true, auraColumn: true, sizePx: 300 }),
  refining: makeSpec("refining", NON_COMBAT_FLIPBOOKS.goldenFurnace, CINNABAR, 1.15, { additive: true, auraColumn: false, sizePx: 310 }),
  talisman: makeSpec("talisman", NON_COMBAT_FLIPBOOKS.talismanDetonate, CINNABAR, 1.05, { flashClass: true, sizePx: 300 }),
  tribulation: makeSpec("tribulation", NON_COMBAT_FLIPBOOKS.thunderCloud, THUNDER, 1.3, { flashClass: true, auraColumn: true, ringCount: 3, sizePx: 420, persistentBackdrop: "storm_sky" }),
  abode_heal: makeSpec("abode_heal", NON_COMBAT_FLIPBOOKS.lotusBloom, JADE, 1.2, { sizePx: 290, persistentBackdrop: "spirit_array" }),
  cultivation_surge: makeSpec("cultivation_surge", NON_COMBAT_FLIPBOOKS.jadeRain, JADE, 1.1, { auraColumn: true, sizePx: 300 }),
  heart_demon_clear: makeSpec("heart_demon_clear", NON_COMBAT_FLIPBOOKS.lotusBloom, CYAN, 1.25, { auraColumn: true, ringCount: 3, sizePx: 320 }),
  harvest: makeSpec("harvest", NON_COMBAT_FLIPBOOKS.jadeRain, JADE, 1.05, { sizePx: 270 }),
  craft_masterwork: makeSpec("craft_masterwork", NON_COMBAT_FLIPBOOKS.cinnabarSeal, GOLD, 1.15, { additive: false, auraColumn: true, ringCount: 3, sizePx: 320 }),
  succession: makeSpec("succession", NON_COMBAT_FLIPBOOKS.heavenShatter, INDIGO, 1.5, { flashClass: true, auraColumn: true, ringCount: 3, sizePx: 360, persistentBackdrop: "samsara" }),

  // v1 `non_combat_vfx_fx.gd` milestone aliases
  auction_win: makeSpec("auction_win", NON_COMBAT_FLIPBOOKS.cinnabarSeal, GOLD, 1.02, { additive: false, centerYNorm: 0.36 }),
  sect_rank_up: makeSpec("sect_rank_up", NON_COMBAT_FLIPBOOKS.cinnabarSeal, CINNABAR, 1.02, { additive: false, centerYNorm: 0.28 }),
  dao_companion_bond: makeSpec("dao_companion_bond", NON_COMBAT_FLIPBOOKS.lotusBloom, PEACH, 1.12, { centerYNorm: 0.36 }),
  destiny_perk: makeSpec("destiny_perk", NON_COMBAT_FLIPBOOKS.lotusBloom, GOLD, 1.08, { centerYNorm: 0.50 }),
  dao_do_allocate: makeSpec("dao_do_allocate", NON_COMBAT_FLIPBOOKS.lotusBloom, GOLD, 0.96, { centerYNorm: 0.50 }),
  beast_hatch: makeSpec("beast_hatch", NON_COMBAT_FLIPBOOKS.jadeRain, JADE, 1.08, { centerYNorm: 0.42 }),
  minor_stage_up: makeSpec("minor_stage_up", NON_COMBAT_FLIPBOOKS.jadeRain, JADE, 1.02, { centerYNorm: 0.36 }),
  sect_head_accession: makeSpec("sect_head_accession", NON_COMBAT_FLIPBOOKS.cinnabarSeal, AMBER, 1.18, { additive: false, auraColumn: true, centerYNorm: 0.32 }),
  formal_adoption: makeSpec("formal_adoption", NON_COMBAT_FLIPBOOKS.lotusBloom, PEACH, 1.08, { centerYNorm: 0.36 }),
  subtree_respec: makeSpec("subtree_respec", NON_COMBAT_FLIPBOOKS.jadeRain, CYAN, 1.02, { centerYNorm: 0.50 }),
  spirit_array: makeSpec("spirit_array", NON_COMBAT_FLIPBOOKS.jadeRain, JADE, 1.6, { persistentBackdrop: "spirit_array", sparkCount: 14, centerXNorm: 0.76, centerYNorm: 0.50 }),
  samsara_backdrop: makeSpec("samsara_backdrop", NON_COMBAT_FLIPBOOKS.lotusBloom, INDIGO, 1.8, { persistentBackdrop: "samsara", sparkCount: 10, centerYNorm: 0.50 }),
};

/** Resolves a cue spec safely from `NON_COMBAT_FX_SPECS`. */
export function resolveNonCombatFxSpec(kind: NonCombatFxKind): NonCombatFxSpec {
  return NON_COMBAT_FX_SPECS[kind];
}

/** Formats normalized `[0..1]` RGB tuple as a CSS `rgba(...)` string without `#hex` literals. */
export function rgbTupleToCss(rgb: RgbTuple, alpha = 1): string {
  const r = Math.round(Math.min(1, Math.max(0, rgb[0])) * 255);
  const g = Math.round(Math.min(1, Math.max(0, rgb[1])) * 255);
  const b = Math.round(Math.min(1, Math.max(0, rgb[2])) * 255);
  return `rgba(${r}, ${g}, ${b}, ${Math.min(1, Math.max(0, alpha)).toFixed(3)})`;
}

/** Computes exact 4x4 CSS sprite-sheet cell and background position for progress `[0..1]`. */
export function computeFlipbookFrame(
  progress01: number,
  cols = 4,
  rows = 4,
): FlipbookFrameSample {
  const safeCols = Math.max(1, Math.floor(cols));
  const safeRows = Math.max(1, Math.floor(rows));
  const total = safeCols * safeRows;
  const t = Math.min(1, Math.max(0, Number.isFinite(progress01) ? progress01 : 0));
  const frameIndex = Math.min(total - 1, Math.floor(t * (total - 0.001)));
  const col = frameIndex % safeCols;
  const row = Math.floor(frameIndex / safeCols);
  const bgPosXPercent = safeCols > 1 ? (col / (safeCols - 1)) * 100 : 0;
  const bgPosYPercent = safeRows > 1 ? (row / (safeRows - 1)) * 100 : 0;
  const fadeIn = Math.min(1, t / 0.08);
  const fadeOut = Math.min(1, (1 - t) / 0.14);
  return {
    frameIndex,
    col,
    row,
    bgPosXPercent,
    bgPosYPercent,
    opacity: Math.max(0, Math.min(fadeIn, fadeOut)),
  };
}

function frac(x: number): number {
  return x - Math.floor(x);
}

/**
 * Generates deterministic rising spark-mote coordinates matching v1 `_SparkBurstCanvas`
 * (10–14 sparks, zero global RNG, calm static halo under `reducedMotion`).
 */
export function sampleSparkMotes(
  seed: number,
  count: number,
  progress01: number,
  reducedMotion: boolean,
): readonly SparkMoteSample[] {
  const n = Math.min(14, Math.max(10, Math.floor(count)));
  const t = Math.min(1, Math.max(0, progress01));
  const out: SparkMoteSample[] = [];
  for (let i = 0; i < n; i += 1) {
    const fi = i;
    const h1 = frac(Math.sin((fi + 1) * 12.9898 + seed * 78.233) * 43758.5453);
    const h2 = frac(Math.sin((fi + 3.7) * 39.3468 + seed * 11.135) * 24634.6345);
    const angle = (Math.PI * 2 * fi) / n + (h1 - 0.5) * 0.34;
    const radius = 14 + h1 * 24;
    const rise = 14 + h2 * 20;
    const phase = h1 * 0.18;
    const localT = Math.min(1, Math.max(0, (t - phase) / Math.max(0.15, 1 - phase)));
    if (reducedMotion) {
      out.push({
        xOffsetPct: Math.cos(angle) * radius * 0.62,
        yOffsetPct: Math.sin(angle) * radius * 0.62,
        radiusPx: 2.2 + h2 * 2.4,
        alpha: (1 - t) * 0.48,
      });
    } else {
      const easeOut = 1 - Math.pow(1 - localT, 2.2);
      const rad = radius * easeOut;
      const lift = rise * Math.pow(localT, 1.15);
      const fadeIn = Math.min(1, localT / 0.14);
      const fadeOut = Math.min(1, (1 - localT) / 0.44);
      out.push({
        xOffsetPct: Math.cos(angle) * rad,
        yOffsetPct: Math.sin(angle) * rad * 0.72 - lift,
        radiusPx: 2.4 + h2 * 3.0,
        alpha: fadeIn * fadeOut * 0.88,
      });
    }
  }
  return out;
}
