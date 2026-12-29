/**
 * Injection point letting dev tooling hand a ready-made `FightPlaybackView` to `FightScreen`.
 *
 * `FightScreen` owns this seam and knows nothing about who fills it. The Debug Console
 * registers itself from its own lazy chunk; in retail builds nothing registers, so
 * `consumeFightInjection` always returns `null` (`RC-068`).
 */

import type { FightPlaybackView } from "@ttd/bridge-types";
import type { VfxRecipesBundle } from "../../../render/fight/vfx_recipes_loader.js";

export interface FightInjection {
  readonly playback: FightPlaybackView;
  /** Returns the recipes this fight needs, without mutating the shared bundle. */
  readonly extendVfxRecipes: (base: VfxRecipesBundle) => VfxRecipesBundle;
}

export type FightInjectionProvider = (expectedFightId: string) => FightInjection | null;

let provider: FightInjectionProvider | null = null;
const listeners = new Set<(injection: FightInjection) => void>();

/** Registers the source that `consumeFightInjection` reads queued fights from. */
export function registerFightInjectionProvider(next: FightInjectionProvider | null): void {
  provider = next;
}

/** Takes the queued fight for a `section === "debug"` navigation, or `null` when none is queued. */
export function consumeFightInjection(expectedFightId: string): FightInjection | null {
  return provider?.(expectedFightId) ?? null;
}

/** Hot-swaps the fight in any mounted `FightScreen`. */
export function emitFightInjection(injection: FightInjection): void {
  for (const listener of listeners) listener(injection);
}

/** Subscribes a mounted `FightScreen` to live hot-swaps; returns the unsubscribe callback. */
export function subscribeFightInjection(listener: (injection: FightInjection) => void): () => void {
  listeners.add(listener);
  return () => { listeners.delete(listener); };
}
