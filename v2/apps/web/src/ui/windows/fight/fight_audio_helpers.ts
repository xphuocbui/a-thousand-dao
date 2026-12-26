/**
 * Pure single-budget combat SFX mixer builder (`IC-M4-05`).
 *
 * Computes `preloadStems` once via `collectFightPreloadStems` and hands the exact bounded list
 * to `createCombatSfxMixer` with zero duplicate `loader.preloadMany` passes.
 */

import type { FightPlaybackView } from "@ttd/bridge-types";
import { collectFightPreloadStems } from "../../../audio/combat_cues.js";
import type { CombatSfxMixer } from "../../../audio/sfx_mixer.js";
import { isTribulationPlayback } from "../../../render/fight/vfx_timeline.js";

export type FightSfxRecipesArg = Parameters<typeof collectFightPreloadStems>[1];

export type CombatMixerFactory = (
  recipes: FightSfxRecipesArg,
  options: { readonly isTribulation: boolean; readonly preloadStems: readonly string[] },
) => CombatSfxMixer;

/** Creates a single-budget combat SFX mixer with one `preloadStems` pass (`IC-M4-05`). */
export function buildSingleBudgetCombatMixer(
  sfxRecipes: FightSfxRecipesArg,
  pb: FightPlaybackView,
  opts: { readonly muted: boolean; readonly speed: number },
  createMixer: CombatMixerFactory,
): { readonly mixer: CombatSfxMixer; readonly isTribulation: boolean; readonly preloadStems: readonly string[] } {
  const isTribulation = isTribulationPlayback(pb);
  const preloadStems = collectFightPreloadStems(pb, sfxRecipes, { isTribulation });
  const mixer = createMixer(sfxRecipes, { isTribulation, preloadStems });
  mixer.setMuted(opts.muted);
  mixer.setSpeed(opts.speed);
  return { mixer, isTribulation, preloadStems };
}
