/**
 * Elemental fallback combat SFX recipe tables extracted from `sfx_mixer.ts`
 * so `sfx_mixer.ts` stays well under the 600 LOC ceiling.
 */

import { clampNum, type ArtSfxRecipe } from "./audio_types.js";

export const TIER3_DUCK_DB_NORMAL = -9.0;
export const DEFAULT_TIER3_DUCK_MS = 1350;

const ELEM_STEM_MAP: Readonly<Record<string, string>> = {
  fire: "fire_whoosh",
  hoa: "fire_whoosh",
  water: "water_surge",
  thuy: "water_surge",
  ice: "ice_chime",
  bang: "ice_chime",
  earth: "earth_rumble",
  tho: "earth_rumble",
  metal: "metal_ring",
  kim: "metal_ring",
  wood: "wood_bloom",
  moc: "wood_bloom",
  wind: "wind_gust",
  phong: "wind_gust",
  lightning: "lightning_crackle",
  thunder: "lightning_crackle",
  loi: "lightning_crackle",
  chaos: "chaos_warp",
  soul: "soul_wail",
  phys: "phys_whoosh",
};

const IMPACT_STEM_MAP: Readonly<Record<string, string>> = {
  fire: "fire_burst",
  hoa: "fire_burst",
  water: "water_splash",
  thuy: "water_splash",
  ice: "ice_shatter",
  bang: "ice_shatter",
  earth: "stone_crush",
  tho: "stone_crush",
  metal: "heavy_cleave",
  kim: "heavy_cleave",
  wood: "palm_thud",
  moc: "palm_thud",
  wind: "slash_cut",
  phong: "slash_cut",
  lightning: "lightning_crack",
  thunder: "lightning_crack",
  loi: "lightning_crack",
  soul: "soul_rend",
  phys: "palm_thud",
};

const RESONANCE_STEM_MAP: Readonly<Record<string, string>> = {
  fire: "phoenix_cry",
  hoa: "phoenix_cry",
  water: "frost_echo",
  thuy: "frost_echo",
  ice: "frost_echo",
  bang: "frost_echo",
  earth: "earth_tremor",
  tho: "earth_tremor",
  metal: "sword_hum",
  kim: "sword_hum",
  wind: "wind_howl",
  phong: "wind_howl",
  lightning: "thunder_roll",
  thunder: "thunder_roll",
  loi: "thunder_roll",
  chaos: "void_drone",
  void: "void_drone",
};

/** Builds a deterministic 4-layer elemental fallback recipe when an art ID is absent from `sfx_recipes.json`. */
export function buildFallbackCombatRecipe(_artId: string, tier: number, element: string): ArtSfxRecipe {
  const el = element.trim().toLowerCase() || "phys";
  const elemStem = ELEM_STEM_MAP[el] ?? "phys_whoosh";
  const impactStem = IMPACT_STEM_MAP[el] ?? "palm_thud";
  const resStem = RESONANCE_STEM_MAP[el] ?? "jade_chime";
  return {
    tier: Math.floor(clampNum(tier, 0, 3)),
    group: "fallback",
    element: el,
    heroClip: "",
    heroGainDb: 0,
    musicDuckDb: tier >= 3 ? TIER3_DUCK_DB_NORMAL : 0,
    musicDuckMs: tier >= 3 ? DEFAULT_TIER3_DUCK_MS : 0,
    layers: [
      { role: "cast", stem: "combat/cast/qi_channel", delayMs: 0, pitchScale: 1, gainDb: -2, lowpassHz: 15000 },
      { role: "elem", stem: `combat/elem/${elemStem}`, delayMs: 60, pitchScale: 1, gainDb: -2, lowpassHz: 16000 },
      { role: "impact", stem: `combat/impact/${impactStem}`, delayMs: 160, pitchScale: 1, gainDb: 0, lowpassHz: 16500 },
      { role: "resonance", stem: `combat/resonance/${resStem}`, delayMs: 210, pitchScale: 1, gainDb: -3, lowpassHz: 12000 },
    ],
  };
}
