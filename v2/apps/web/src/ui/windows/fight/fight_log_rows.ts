/**
 * Pure Fight Log row rules (`T-014`): which rows each filter tab lists, who took a damage row,
 * and the step-by-step numbers the Hit Breakdown shows.
 */

import type { LogRowDto } from "@ttd/bridge-types";
import { postMitigationDamage } from "../../../audio/combat_row_state.js";

export type LogCategory = "all" | "hits" | "arts" | "wards" | "status";

export interface LogArtFilter {
  readonly side: "A" | "B";
  readonly artId: string;
}

const DAMAGE_ROW_KINDS = new Set(["hit", "soul", "tick", "reflect", "return", "fatigue"]);
const SUMMARY_ROW_KINDS = new Set(["hit", "soul", "down", "cull", "tal_ward", "fatigue"]);
// v1 `FightLog.GROUPS`: "arts", and "status" plus "stacks" (this log has one tab for both).
const ART_ROW_KINDS = new Set(["art", "empower", "step", "miss"]);
const STATUS_ROW_KINDS = new Set([
  "status", "stacks", "cleanse", "evade", "heal", "effect", "bank", "rhythm", "escape", "cull",
]);

/** True when a row carries Health damage and so can open the Hit Breakdown. */
export function isDamageLogRow(row: LogRowDto): boolean {
  return DAMAGE_ROW_KINDS.has(row.kind);
}

function isWardRow(row: LogRowDto): boolean {
  return row.kind === "tal_ward" || (row.kind === "effect" && row.name.toLowerCase().startsWith("ward_raise"));
}

/** True when `row` belongs to filter tab `cat`. */
export function matchesLogCategory(row: LogRowDto, cat: LogCategory): boolean {
  switch (cat) {
    case "all":
      return true;
    case "hits":
      return isDamageLogRow(row) || row.kind === "down";
    case "arts":
      return ART_ROW_KINDS.has(row.kind);
    case "wards":
      return isWardRow(row);
    case "status":
      return STATUS_ROW_KINDS.has(row.kind) && !isWardRow(row);
  }
}

/**
 * Lists the rows the Fight Log shows.
 *
 * Summary mode only thins `All` and `Hits`. The other tabs already name one kind of event, and thinning
 * them by the summary kinds would leave them all but empty.
 */
export function filterFightLogRows(
  rows: readonly LogRowDto[],
  category: LogCategory,
  summaryMode: boolean,
  artFilter: LogArtFilter | null = null,
): readonly LogRowDto[] {
  const thin = summaryMode && (category === "all" || category === "hits");
  const art = artFilter?.artId.trim().toLowerCase();
  return rows.filter((r) => {
    if (r.kind === "pulse" || !matchesLogCategory(r, category)) return false;
    if (artFilter !== null) return r.side === artFilter.side && r.name.trim().toLowerCase() === art;
    return !thin || SUMMARY_ROW_KINDS.has(r.kind);
  });
}

/** Sides behind a damage row. Fatigue has no attacker: its `side` is the fighter who suffers it. */
export function resolveDamageParties(row: LogRowDto): { readonly attacker: "A" | "B" | null; readonly defender: "A" | "B" } {
  const side: "A" | "B" = row.side === "B" ? "B" : "A";
  if (row.kind === "fatigue") return { attacker: null, defender: side };
  const defender = row.other === "A" || row.other === "B" ? row.other : side === "A" ? "B" : "A";
  return { attacker: side, defender };
}

export interface HitBreakdownNumbers {
  readonly rawIn: number;
  readonly stoppedByResBlock: number;
  readonly wardSoak: number;
  readonly bodySoak: number;
  readonly hpLost: number;
  readonly wardQiDrain: number;
  readonly defenderHpAfter: number | null;
}

/**
 * Derives the mitigation steps of a damage row. `values` differ per kind: `hit` is
 * `[in, dealt, hp, .., ward soak, body soak, ward Qi]`, `tick`/`reflect`/`return` are `[in, dealt, hp, qi]`,
 * `soul` is `[hp lost, qi lost, hp, qi]` and `fatigue` is `[hp lost, hp, fatigue so far]`.
 */
export function computeHitBreakdownNumbers(row: LogRowDto): HitBreakdownNumbers {
  const v = row.values;
  const isHit = row.kind === "hit";
  const rawIn = Math.max(0, v[0] ?? 0);
  const hpLost = postMitigationDamage(row);
  const wardSoak = isHit ? Math.max(0, v[7] ?? 0) : 0;
  const bodySoak = isHit ? Math.max(0, v[8] ?? 0) : 0;
  const hpAfter = row.kind === "fatigue" ? v[1] : v[2];
  return {
    rawIn,
    stoppedByResBlock: Math.max(0, rawIn - wardSoak - bodySoak - hpLost),
    wardSoak,
    bodySoak,
    hpLost,
    wardQiDrain: isHit ? Math.max(0, v[9] ?? 0) : 0,
    defenderHpAfter: hpAfter !== undefined && Number.isFinite(hpAfter) ? Math.max(0, hpAfter) : null,
  };
}
