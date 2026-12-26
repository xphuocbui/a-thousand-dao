/**
 * Heavenly Tribulation strike recipe builder matching v1 oracle
 * `src/ui/audio/combat_sfx_mixer.gd:750-802` (`RC607-P2-13`).
 *
 * Extracted from `sfx_mixer.ts` so `sfx_mixer.ts` stays well under 600 LOC.
 * When a `bossId` is provided, cleanly pairs `trib_cloud_strike_impact` (0 ms) with
 * the boss's bespoke `boss_<bossId>` cue (+75 ms) at `-5.0 dB` duck, replacing the
 * overlapping generic 4-layer + swell `tribulation_strike` burst so voice/duck budgets
 * never saturate.
 */

import type { ArtSfxLayer, ArtSfxRecipe, SfxRecipes } from "./audio_types.js";

export const TRIB_CLOUD_STRIKE_IMPACT_STEM = "combat/tribulation/trib_cloud_strike_impact";

const BOSS_STRIKE_DUCK_DB = -5.0;
const BOSS_STRIKE_DUCK_MS = 1150;

/** Resolves a boss-specific tribulation strike recipe (`<= 2` layers, `-5.0 dB` duck) or `null` when generic. */
export function buildTribulationBossStrikeRecipe(
  bossId: string,
  recipes: SfxRecipes,
): ArtSfxRecipe | null {
  const cleanBoss = bossId.trim();
  if (cleanBoss.length === 0) {
    return null;
  }
  const bossDef = recipes.tribulationBosses[cleanBoss];
  const bossStem =
    (bossDef?.heroClip ?? "").trim() ||
    (bossDef?.layers[0]?.stem ?? "").trim() ||
    `combat/tribulation/boss_${cleanBoss}`;

  const layers: ArtSfxLayer[] = [
    {
      role: "impact",
      stem: TRIB_CLOUD_STRIKE_IMPACT_STEM,
      delayMs: 0,
      pitchScale: 1.0,
      gainDb: 0.0,
      lowpassHz: 0,
    },
    {
      role: "hero",
      stem: bossStem,
      delayMs: 75,
      pitchScale: 1.0,
      gainDb: bossDef?.heroGainDb ?? 0.5,
      lowpassHz: 0,
    },
  ];

  return {
    tier: 3,
    group: "tribulation_boss",
    element: "lightning",
    heroClip: "",
    heroGainDb: 0,
    musicDuckDb: BOSS_STRIKE_DUCK_DB,
    musicDuckMs: BOSS_STRIKE_DUCK_MS,
    layers,
  };
}
