/**
 * Pure zero-JSX Talisman Hall logic
 * (`RC608-P1-25`, `RC608-P2-25`, `RC608-P2-26`, `RC8B-P1-02`, `RC8B-P3-03`, `RC8B-P3-10`, `IC-W14-M4-03`).
 */

import type { Command, TalismanItemDto } from "@ttd/bridge-types";

/** All 13 canonical talisman guard rules matching Rust `VALID_TALISMAN_GUARDS` (`RC608-P2-25`). */
export const GUARD_OPTIONS = [
  "auto",
  "always",
  "hp_le_50",
  "hp_le_30",
  "hp_lt_50",
  "hp_lt_25",
  "qi_ge_25",
  "qi_ge_40",
  "qi_ge_65",
  "foe_hp_le_35",
  "cleanse_any",
  "after_6s",
  "manual",
] as const;

/** Exact valid utility talisman contexts matching Rust `actions/refining.rs` (`IC-X05`, `RC608-P2-25`). */
export const VALID_UTILITY_CONTEXTS = [
  "breakthrough",
  "event",
  "travel",
  "evade",
  "conceal",
] as const;

const GUARD_OPTION_SET: ReadonlySet<string> = new Set(GUARD_OPTIONS);

/** Normalizes legacy guard expressions (e.g. `"own_health_pct <= 50"` -> `"hp_le_50"`; `RC8B-P3-03`, `IC-W14-M4-03`). */
export function normalizeTalismanGuardRule(raw: string | null | undefined): string {
  const clean = (raw ?? "").trim().toLowerCase().replace(/\s+/g, " ");
  if (clean.length === 0) return "auto";
  if (clean === "own_health_pct <= 50" || clean === "own_health_pct<=50") return "hp_le_50";
  if (clean === "own_health_pct <= 30" || clean === "own_health_pct<=30") return "hp_le_30";
  if (clean === "own_health_pct < 50" || clean === "own_health_pct<50") return "hp_lt_50";
  if (clean === "own_health_pct < 25" || clean === "own_health_pct<25") return "hp_lt_25";
  return GUARD_OPTION_SET.has(clean) ? clean : "auto";
}

/** True only when the player has a live, charged, unreserved, unconsigned slotted Phù Bảo (`RC8B-P1-02`, `RC8B-P1-12`). */
export function hasActiveSlottedPhuBao(
  talismans: readonly Pick<TalismanItemDto, "is_phu_bao" | "slotted" | "charges" | "reserved" | "consigned">[],
): boolean {
  return talismans.some(
    (t) => t.is_phu_bao && t.slotted && t.charges > 0 && !t.reserved && !t.consigned,
  );
}

/** Sums total talisman charges accounting for stack `qty` (`RC8B-P3-10`). */
export function sumTalismanTotalCharges(
  talismans: readonly Pick<TalismanItemDto, "charges" | "qty">[],
): number {
  return talismans.reduce(
    (acc, t) => acc + Math.max(0, t.charges) * Math.max(1, Math.trunc(t.qty)),
    0,
  );
}

/** Formats 0-based `TalismanPatternDto.tier` / `TalismanItemDto.tier` (`0..=4`) into 1-based `T1..T5` (`IC-X05`, `RC608-P2-26`). */
export function formatTalismanTierLabel(zeroBasedTier: number): string {
  return `T${Math.max(1, Math.min(5, Math.trunc(zeroBasedTier) + 1))}`;
}

/** Builds the `set_talisman_guard` command preserving the real `slot_index` (`RC608-P1-25`). */
export function buildTalismanGuardCommand(
  tal: Pick<TalismanItemDto, "item_id" | "slot_index">,
  guardRule: string,
): Command {
  return {
    kind: "talisman_op",
    op: "set_talisman_guard",
    pattern_id: normalizeTalismanGuardRule(guardRule),
    item_id: tal.item_id,
    slot_index: tal.slot_index,
    flag: null,
  };
}

/** Builds the canonical `unslot_talisman` command (`IC-X05`, `RC608-P1-25`). */
export function buildUnslotTalismanCommand(
  tal: Pick<TalismanItemDto, "item_id" | "slot_index">,
): Command {
  return {
    kind: "talisman_op",
    op: "unslot_talisman",
    pattern_id: null,
    item_id: tal.item_id,
    slot_index: tal.slot_index,
    flag: null,
  };
}
