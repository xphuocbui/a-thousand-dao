/**
 * Pure launch rules for the Fight Preparation overlay (`T-014`): what `Begin Fight` / `Enter` sends to
 * `run_practice_fight`, and which prep talisman picks still have to be saved first.
 */

import type { Command } from "@ttd/bridge-types";
import type { PRESETS } from "./formation_board_helpers.js";
import { buildSetFightPrepCommand } from "./formation_prep_logic.js";

export type FightPresetSlot = (typeof PRESETS)[number];

/** Choices made in the prep overlay that a launch carries. */
export interface FightPrepLaunch {
  readonly preset: FightPresetSlot;
  readonly pureArena: boolean;
}

/**
 * Preset slots a practice duel looks through, in order. `run_practice_fight` has no preset field: the host
 * compiles every practice duel as `foreseen`, falling back when that slot lays no diagram.
 */
export const PRACTICE_PRESET_ORDER: readonly FightPresetSlot[] = ["foreseen", "ambush", "default"];

/** True when the picked preset is not the one the host lays first, so the overlay must say so. */
export function isPresetOverriddenByPractice(preset: FightPresetSlot): boolean {
  return preset !== PRACTICE_PRESET_ORDER[0];
}

/**
 * Builds the live `run_practice_fight` command. Without a `launch` the host keeps its own consumable rule;
 * with one, `pureArena` maps onto `exclude_consumables`.
 */
export function buildPracticeFightCommand(
  seed: string,
  opponentId: string | null,
  launch: FightPrepLaunch | null = null,
): Extract<Command, { readonly kind: "run_practice_fight" }> {
  return {
    kind: "run_practice_fight",
    opponent_id: opponentId,
    seed,
    ...(launch !== null ? { exclude_consumables: launch.pureArena } : {}),
  };
}

export interface PrepTalismanPicks {
  readonly offense: string;
  readonly defense: string;
}

/**
 * Returns the `set_fight_prep` command that saves unsaved talisman picks onto the chosen preset, or `null`
 * when nothing changed or a pure arena ignores talismans anyway.
 */
export function buildPendingPrepCommand(
  launch: FightPrepLaunch,
  picks: PrepTalismanPicks,
  saved: PrepTalismanPicks,
): Extract<Command, { readonly kind: "set_fight_prep" }> | null {
  if (launch.pureArena) return null;
  if (picks.offense === saved.offense && picks.defense === saved.defense) return null;
  return buildSetFightPrepCommand(launch.preset, picks.offense, picks.defense);
}
