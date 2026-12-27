/**
 * Pure zero-JSX Combat Belt Pill, Advisor Prep Preset, and wire-error helpers
 * extracted from `FormationBoard.tsx` (`RC15-8B-P1-08`, `RC15-8B-P2-02`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, strictly typed.
 */

import type { Command, ItemCardDto } from "@ttd/bridge-types";
import type { UiLang } from "../../components/panel_styles.js";
import { formatUserCommandError } from "../../components/window_runtime_helpers.js";

/** Canonical advisor prep preset slots accepted by Rust `world_misc_op("apply_advisor_prep_preset")`. */
export const ADVISOR_PREP_PRESETS = ["default", "foreseen", "ambush"] as const;

export type AdvisorPrepPreset = (typeof ADVISOR_PREP_PRESETS)[number];

/** Builds `world_misc_op("set_combat_belt_pill")` targeting an owned pill ID or `""` to clear (`RC15-8B-P1-08`). */
export function buildSetCombatBeltPillCommand(
  pillId: string,
): Extract<Command, { readonly kind: "world_misc_op" }> {
  return {
    kind: "world_misc_op",
    op: "set_combat_belt_pill",
    target_id: pillId.trim(),
    aux_id: null,
    flag: null,
  };
}

/** Builds `world_misc_op("apply_advisor_prep_preset")` targeting a canonical preset slot (`RC15-8B-P1-08`). */
export function buildApplyAdvisorPrepPresetCommand(
  preset: string,
): Extract<Command, { readonly kind: "world_misc_op" }> {
  const clean = preset.trim();
  return {
    kind: "world_misc_op",
    op: "apply_advisor_prep_preset",
    target_id: clean.length > 0 ? clean : "foreseen",
    aux_id: null,
    flag: null,
  };
}

/** Builds `world_misc_op("set_prep_choice_preset")` for an effect prep choice (`IC-W16-M1-03`). */
export function buildSetPrepChoicePresetCommand(
  effectId: string,
  value: string,
): Extract<Command, { readonly kind: "world_misc_op" }> {
  return {
    kind: "world_misc_op",
    op: "set_prep_choice_preset",
    target_id: effectId.trim(),
    aux_id: value.trim(),
    flag: null,
  };
}

/** Builds `world_misc_op("set_si_chosen_tag")` for Situational Insight (`IC-W16-M1-03`). */
export function buildSetSiChosenTagCommand(
  tag: string,
): Extract<Command, { readonly kind: "world_misc_op" }> {
  return {
    kind: "world_misc_op",
    op: "set_si_chosen_tag",
    target_id: tag.trim(),
    aux_id: null,
    flag: null,
  };
}

/**
 * Filters inventory items down to usable combat-belt pills matching Rust `world_misc.rs:171-189`
 * and `IC-W16-M1-03` (`is_combat_pill === true`).
 */
export function filterCombatBeltPills<
  T extends Pick<ItemCardDto, "id" | "name" | "kind" | "qty" | "reserved" | "consigned"> & {
    readonly lost?: boolean;
    readonly is_combat_pill?: boolean;
  },
>(items: readonly T[]): readonly T[] {
  return items.filter(
    (it) =>
      it.kind.trim().toLowerCase() === "pill" &&
      it.qty > 0 &&
      !it.reserved &&
      !it.consigned &&
      it.lost !== true &&
      it.is_combat_pill === true,
  );
}

/** Error subclass preserving Rust `reply.error.code` for localized `formatUserCommandError` formatting (`RC15-8B-P2-02`). */
export interface FightWireError extends Error {
  readonly errorCode: string | null;
}

/** Wraps a Rust wire error message and domain code into an `Error` preserving `errorCode`. */
export function createFightWireError(message: string, errorCode: string | null): FightWireError {
  const err = new Error(message) as Error & { errorCode: string | null };
  err.errorCode = errorCode !== null && errorCode.trim().length > 0 ? errorCode.trim() : null;
  return err;
}

/** Formats any Fight / Formation wire error through shared `formatUserCommandError` (`RC15-8B-P2-02`). */
export function formatFightError(err: unknown, lang: UiLang): string {
  const errorCode =
    typeof err === "object" && err !== null && typeof (err as { errorCode?: unknown }).errorCode === "string"
      ? (err as { errorCode: string }).errorCode
      : null;
  const message = err instanceof Error ? err.message : String(err);
  return formatUserCommandError({ ok: false, message, errorCode }, lang);
}
