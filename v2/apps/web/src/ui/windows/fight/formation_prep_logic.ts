/**
 * Pure zero-JSX pre-fight talisman preparation logic (`RC608-P1-20`, `RC8B-P1-08`, `IC-W14-M3-04`).
 */

import type { Command, TalismanItemDto } from "@ttd/bridge-types";

/**
 * Hydrates a saved `offense_talisman` or `defense_talisman` value against owned talismans (`RC608-P1-20`).
 *
 * Matches BOTH `t.item_id === hyd` and `t.template_id === hyd` so server template-ID or
 * item-ID hydration selects the exact owned talisman cleanly across reloads and preset switches.
 */
export function hydratePrepTalismanId(
  hydratedValue: string | null | undefined,
  talismans: readonly Pick<TalismanItemDto, "item_id" | "template_id">[],
): string {
  const clean = (hydratedValue ?? "").trim();
  if (clean.length === 0) return "";
  const match = talismans.find(
    (t) => t.item_id === clean || (t.template_id !== null && t.template_id === clean),
  );
  return match?.item_id ?? "";
}

/**
 * Builds the canonical `set_fight_prep` command (`RC8B-P1-08`, `IC-W14-M3-04`).
 *
 * Under `IC-W14-M3-04`, Rust `SetFightPrep` treats `""` (`Some("")`) as `SlotOp::Clear`
 * and `null` (`None`) as `SlotOp::Keep`. Passing an empty string for either slot emits `""`
 * so single-slot clears AND both-slot clears persist deterministically; passing `null`
 * explicitly emits `null` (`Keep`).
 */
export function buildSetFightPrepCommand(
  presetSlot: string,
  offensePrep: string | null,
  defensePrep: string | null,
): Extract<Command, { readonly kind: "set_fight_prep" }> {
  const off = offensePrep === null ? null : offensePrep.trim();
  const def = defensePrep === null ? null : defensePrep.trim();
  return {
    kind: "set_fight_prep",
    preset_slot: presetSlot,
    offense_talisman: off,
    defense_talisman: def,
  };
}
