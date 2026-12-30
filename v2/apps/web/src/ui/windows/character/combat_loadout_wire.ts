/**
 * Wire helpers for the Combat tab: the compiled `combat_sustain` profile, the combat talisman cap,
 * formation lay tokens and the Sample Spar command.
 *
 * Strictly zero JSX, zero `as any`.
 */

import type { CharacterView, Command } from "@ttd/bridge-types";
import { findStatTotal } from "./character_helpers.js";

/** `CombatDamageLayerDto`: one compiled damage layer. `soft_cap` is only set for `L1`. */
export interface WireCombatDamageLayer {
  readonly layer: string;
  readonly value: number;
  readonly soft_cap?: number | null | undefined;
  readonly cap: number;
  readonly past_soft_cap: boolean;
  readonly capped: boolean;
}

/** `CombatSustainDto`: every `*_pct` is in percentage points, and `dry_at_s` is null when Qi never runs out. */
export interface WireCombatSustain {
  readonly passive_qi_regen_per_s: number;
  readonly art_qi_restore_per_s: number;
  readonly qi_regen_per_s: number;
  readonly art_qi_burn_per_s: number;
  readonly ward_qi_burn_per_s: number;
  readonly qi_burn_per_s: number;
  readonly net_qi_per_s: number;
  readonly dry_at_s?: number | null | undefined;
  readonly sustainable: boolean;
  readonly art_speed_eff_pct: number;
  readonly cost_red_pct: number;
  readonly cost_red_cap_pct: number;
  readonly evade_pct: number;
  readonly evade_cap_pct: number;
  readonly crit_pct: number;
  readonly crit_cap_pct: number;
  readonly pierce_pct: number;
  readonly pierce_cap_pct: number;
  readonly reserved_pct: number;
  readonly reserve_cap_pct: number;
  readonly layers: readonly WireCombatDamageLayer[];
}

/** `CharacterView` plus the compiled combat fields; optional, so hosts that do not send them still typecheck. */
export type CharacterViewWithCombatWire = CharacterView & {
  readonly combat_sustain?: WireCombatSustain | null | undefined;
  readonly combat_talisman_cap?: number | null | undefined;
};

const isFiniteNum = (v: unknown): v is number => typeof v === "number" && Number.isFinite(v);
/** Zero is a real value here: `CritCapTo` can lower a cap to 0, and a pool can be dry at 0 s. */
const isNonNegNum = (v: unknown): v is number => isFiniteNum(v) && v >= 0;

/** `combat_sustain` when the server sends a well-formed one, else `null`. Layers are checked one by one. */
export function readCombatSustain(data: CharacterViewWithCombatWire): WireCombatSustain | null {
  const raw = data.combat_sustain;
  if (raw == null || typeof raw !== "object") return null;
  const numbers = [
    raw.qi_regen_per_s, raw.qi_burn_per_s, raw.net_qi_per_s, raw.art_speed_eff_pct,
    raw.cost_red_pct, raw.evade_pct, raw.crit_pct, raw.pierce_pct, raw.reserved_pct,
  ];
  const ceilings = [raw.cost_red_cap_pct, raw.evade_cap_pct, raw.crit_cap_pct, raw.pierce_cap_pct, raw.reserve_cap_pct];
  const valid =
    numbers.every(isFiniteNum) &&
    ceilings.every(isNonNegNum) &&
    typeof raw.sustainable === "boolean" &&
    (raw.dry_at_s == null || isNonNegNum(raw.dry_at_s)) &&
    Array.isArray(raw.layers);
  return valid ? raw : null;
}

/** The compiled layer named `id` (`L1`..`L5`), or `null` when it is missing or malformed. */
export function findCombatDamageLayer(sustain: WireCombatSustain, id: string): WireCombatDamageLayer | null {
  const layer = sustain.layers.find((l) => typeof l?.layer === "string" && l.layer.trim().toUpperCase() === id);
  if (layer === undefined) return null;
  const valid =
    isFiniteNum(layer.value) &&
    isNonNegNum(layer.cap) &&
    (layer.soft_cap == null || isFiniteNum(layer.soft_cap)) &&
    typeof layer.past_soft_cap === "boolean" &&
    typeof layer.capped === "boolean";
  return valid ? layer : null;
}

/** `crafting_talismans.json` `base_stock`, the base of `fight_stock_cap` in `sim-rules`. */
const BASE_TALISMAN_STOCK = 3;

/** Combat talisman cap. `authoritative` is false while it is estimated from the `talisman_stock` stat. */
export function resolveCombatTalismanCap(data: CharacterViewWithCombatWire): { readonly cap: number; readonly authoritative: boolean } {
  const field = data.combat_talisman_cap;
  const compiled = isFiniteNum(field) ? field : findStatTotal(data, "combat_talisman_cap");
  if (compiled !== null) return { cap: Math.max(0, Math.floor(compiled)), authoritative: true };
  const bonus = Math.max(0, Math.floor(findStatTotal(data, "talisman_stock") ?? 0));
  return { cap: BASE_TALISMAN_STOCK + bonus, authoritative: false };
}

/** Lay tokens that keep the formation carried at 70%: `is_lay_off` in `observer_diagrams.rs`, plus `save`. */
const CARRIED_LAY_MODES: ReadonlySet<string> = new Set(["off", "none", "unlaid", "disabled", "save", "plain"]);

/** True when a foreseen fight lays the formation at full strength. */
export function isFormationLaid(layMode: string | null | undefined): boolean {
  return !CARRIED_LAY_MODES.has((layMode ?? "auto").trim().toLowerCase());
}

/**
 * Token sent by the "Lay When Foreseen" toggle. Every host version accepts `unlaid` (older ones reject
 * `save`), and it carries the formation without `off`'s side effect of showing the board as a plain row.
 */
export function nextLayMode(currentlyLaid: boolean): "always" | "unlaid" {
  return currentlyLaid ? "unlaid" : "always";
}

export type SparTier = "typical" | "top_end";

type PracticeFightCommand = Extract<Command, { readonly kind: "run_practice_fight" }>;

/** `run_practice_fight` with the Sample Spar controls; hosts without these fields ignore them. */
export type SampleSparCommand = PracticeFightCommand & {
  readonly opponent_tier: SparTier;
  readonly exclude_consumables: boolean;
};

/** Builds the Sample Spar command. Prep mode is the only case that brings the belt and talismans. */
export function buildSampleSparCommand(tier: SparTier, practicePrep: boolean, seed: number): SampleSparCommand {
  return {
    kind: "run_practice_fight",
    opponent_id: null,
    seed: String(seed === 0 ? 1 : seed),
    opponent_tier: tier,
    exclude_consumables: !practicePrep,
  };
}
