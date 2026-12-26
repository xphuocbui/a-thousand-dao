/**
 * Static alias, cue-spec & decoded-PCM budget tables extracted from `combat_cues.ts`
 * so `combat_cues.ts` stays comfortably under the 600 LOC ceiling (RC07-P1-18).
 */

export type WardEventKind = "raise" | "absorb" | "shatter";
export type CinemaCueName = "t3_clash" | "ko_finisher" | "climax_pulse";
export type MechanicCueKind =
  | "cull" | "empower" | "dipper_7" | "dipper" | "cleanse" | "reflect" | "return"
  | "heal" | "belt_pill" | "combat_belt_pill" | "combo_step" | "combo" | "step"
  | "death_refusal_trigger" | "death_refusal" | "escape";

export interface StemCueSpec {
  readonly stem: string;
  readonly role: string;
  readonly pitchScale: number;
  readonly gainDb: number;
  readonly tier: number;
  readonly duckDb: number;
  readonly duckSec: number;
  readonly canonicalKey: string;
}

/** Canonical mechanic cue specifications using verified shipped combat stems. */
export const MECHANIC_CUE_SPECS: Readonly<Record<string, StemCueSpec>> = {
  cull: { canonicalKey: "cull", stem: "combat/resonance/thunder_roll", role: "impact", pitchScale: 0.94, gainDb: -1.0, tier: 2, duckDb: -3.0, duckSec: 0.45 },
  empower: { canonicalKey: "empower", stem: "combat/cast/qi_channel", role: "resonance", pitchScale: 1.25, gainDb: -4.0, tier: 1, duckDb: 0, duckSec: 0 },
  dipper_7: { canonicalKey: "dipper_7", stem: "combat/resonance/jade_chime", role: "resonance", pitchScale: 1.22, gainDb: -3.0, tier: 2, duckDb: 0, duckSec: 0 },
  cleanse: { canonicalKey: "cleanse", stem: "combat/impact/prism_chime", role: "resonance", pitchScale: 1.3, gainDb: -4.0, tier: 1, duckDb: 0, duckSec: 0 },
  reflect: { canonicalKey: "reflect", stem: "combat/cinema/ward_raise_sword_ring", role: "impact", pitchScale: 1.18, gainDb: -3.0, tier: 1, duckDb: 0, duckSec: 0 },
  heal: { canonicalKey: "heal", stem: "combat/elem/water_surge", role: "elem", pitchScale: 1.16, gainDb: -5.0, tier: 1, duckDb: 0, duckSec: 0 },
  belt_pill: { canonicalKey: "belt_pill", stem: "craft_pill/craft_pill", role: "resonance", pitchScale: 1.08, gainDb: -2.0, tier: 1, duckDb: 0, duckSec: 0 },
  combo_step: { canonicalKey: "combo_step", stem: "combat/elem/metal_shing", role: "cast", pitchScale: 1.12, gainDb: -5.5, tier: 0, duckDb: 0, duckSec: 0 },
  death_refusal_trigger: { canonicalKey: "death_refusal_trigger", stem: "combat/cinema/ward_shatter_bell", role: "shatter", pitchScale: 0.96, gainDb: 0.0, tier: 2, duckDb: -3.5, duckSec: 0.65 },
  escape: { canonicalKey: "escape", stem: "combat/elem/wind_gust", role: "elem", pitchScale: 1.18, gainDb: -4.5, tier: 1, duckDb: 0, duckSec: 0 },
};

/** Dramatic cinematography cue specifications (`combat/cinema/`). */
export const CINEMA_CUE_SPECS: Readonly<Record<CinemaCueName, StemCueSpec>> = {
  t3_clash: { canonicalKey: "t3_clash", stem: "combat/cinema/cinema_t3_clash_boom", role: "hero", pitchScale: 1.0, gainDb: 0.5, tier: 3, duckDb: -4.0, duckSec: 1.2 },
  ko_finisher: { canonicalKey: "ko_finisher", stem: "combat/cinema/cinema_ko_finisher_gong", role: "hero", pitchScale: 1.0, gainDb: 1.0, tier: 3, duckDb: -6.0, duckSec: 1.8 },
  climax_pulse: { canonicalKey: "climax_pulse", stem: "combat/cinema/cinema_climax_tension_pulse", role: "hero", pitchScale: 1.0, gainDb: -1.0, tier: 2, duckDb: 0, duckSec: 0 },
};

/** Opening tribulation stems warmed up front so cache stays `<= 6.000 MiB` (RC07-P1-18). */
export const TRIBULATION_OPENING_STEMS: readonly string[] = [
  "combat/tribulation/trib_wave_reveal",
  "combat/tribulation/trib_cloud_strike_impact",
];

/** Late-phase / outcome tribulation stems loaded lazily on demand (RC07-P1-18). */
export const TRIBULATION_LATE_STEMS: readonly string[] = [
  "combat/tribulation/trib_phase2_manifest",
  "combat/tribulation/trib_death_fall",
  "combat/tribulation/trib_survived_ascend",
];

/** All verified tribulation lifecycle transition stems (`combat/tribulation/`). */
export const TRIBULATION_TRANSITION_STEMS: readonly string[] = [
  ...TRIBULATION_OPENING_STEMS,
  ...TRIBULATION_LATE_STEMS,
];

/** Opening cinema stems preloaded under budget (`cinema_t3_clash_boom` loads lazily on Tier-3 cast). */
export const CINEMA_OPENING_STEMS: readonly string[] = [
  CINEMA_CUE_SPECS.ko_finisher.stem,
  CINEMA_CUE_SPECS.climax_pulse.stem,
];

/** Companion species/family alias map ordered specific -> broad (mirrors v1). */
export const COMPANION_ALIAS_PAIRS: readonly (readonly [string, string])[] = [
  ["frost-wolf", "frost_wolf"], ["frost_wolf", "frost_wolf"], ["frost wolf", "frost_wolf"],
  ["tuyết lang", "frost_wolf"], ["tuyet_lang", "frost_wolf"], ["băng nguyên", "frost_wolf"],
  ["water_dragon", "water_dragon_seal"], ["dragon", "water_dragon_seal"], ["serpent", "water_dragon_seal"],
  ["linh giao", "water_dragon_seal"], ["carp", "water_dragon_seal"], ["phoenix", "phoenix_luan"],
  ["luan", "phoenix_luan"], ["loan", "phoenix_luan"], ["eagle", "eagle_raptor"],
  ["hawk", "eagle_raptor"], ["roc", "eagle_raptor"], ["crane", "crane_raptor"],
  ["hạc", "crane_raptor"], ["jade_tiger", "jade_tiger"], ["tiger", "jade_tiger"],
  ["lynx", "lynx_tiger"], ["tortoise", "iron_tortoise"], ["turtle", "iron_tortoise"],
  ["cattle", "cattle_turtle"], ["ox", "cattle_turtle"], ["moth", "swarm_generic"],
  ["stormcloud", "stormcloud_spirit"], ["horse", "spirit_steed"], ["steed", "spirit_steed"],
  ["sable", "sable_marten"], ["marten", "sable_marten"], ["wolf", "wolf_hound"],
  ["hound", "wolf_hound"], ["seal", "seal_aquatic"], ["aquatic", "seal_aquatic"],
  ["warden", "stone_warden"], ["golem", "stone_warden"], ["swallow", "spirit_bird"],
  ["petrel", "spirit_bird"], ["bird", "spirit_bird"],
];

/** Strict decoded Float32 PCM byte ceiling for `collectFightPreloadStems` (`4.2 MiB`; RC07-P1-18). */
export const FIGHT_PRELOAD_MAX_BYTES = Math.floor(4.2 * 1024 * 1024);

/** Verified 48 kHz stereo Float32 decoded byte estimates for core/cinema/tribulation stems. */
export const KNOWN_STEM_BYTES_48K: Readonly<Record<string, number>> = {
  "sfx/combat_start": 414_720,
  "sfx/combat_hit": 160_896,
  "sfx/combat_crit": 173_568,
  "sfx/combat_win": 568_320,
  "sfx/combat_loss": 353_280,
  "sfx/tribulation_start": 675_840,
  "sfx/tribulation_wave": 522_240,
  "sfx/tribulation_pass": 675_840,
  "sfx/tribulation_fail": 614_400,
  "combat/cinema/cinema_t3_clash_boom": 844_800,
  "combat/cinema/cinema_ko_finisher_gong": 766_848,
  "combat/cinema/cinema_climax_tension_pulse": 433_152,
  "combat/cinema/ward_shatter_bell": 645_120,
  "combat/tribulation/trib_wave_reveal": 614_400,
  "combat/tribulation/trib_cloud_strike_impact": 392_064,
  "combat/tribulation/trib_phase2_manifest": 594_528,
  "combat/tribulation/trib_death_fall": 771_072,
  "combat/tribulation/trib_survived_ascend": 875_520,
};

/** Median decoded Float32 PCM estimate for occurring combat stems (RC507-P2-07). */
export const DEFAULT_RECIPE_STEM_BYTES_EST = 160 * 1024;
