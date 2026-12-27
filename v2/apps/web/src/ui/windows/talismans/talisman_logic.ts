/**
 * Pure zero-JSX Talisman Hall logic
 * (`RC608-P1-25`, `RC608-P2-25`, `RC608-P2-26`, `RC8B-P1-02`, `RC8B-P3-03`, `RC8B-P3-10`, `IC-W14-M4-03`).
 */

import type { Command, ItemCardDto, TalismanItemDto } from "@ttd/bridge-types";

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

/** Formats scaled/fixed talisman tier range, collapsing `T1..T1` cleanly to `T1` (`W21-09-10`). */
export function formatTalismanRangeLabel(
  isScaled: boolean,
  tier: number,
  maxTier: number,
  playerRealmIndex: number,
): string {
  if (!isScaled) return formatTalismanTierLabel(tier);
  const top = Math.max(1, Math.min(maxTier, Math.trunc(playerRealmIndex)) + 1);
  return top <= 1 ? "T1" : `T1..T${top}`;
}

export interface TalismanDrawPreviewStats {
  readonly inkCostLt: number;
  readonly yieldMin: number;
  readonly yieldMax: number;
  readonly minSkillLevel: number;
  readonly xpGain: number;
  readonly estSuccessPct: number;
  readonly requiredMatValueLt: number;
  readonly minMatRarity: number;
}

const DEFAULT_V_MAT_TALISMAN: readonly number[] = [10, 55, 300, 1600, 9000];
const DEFAULT_MIN_RARITY: readonly number[] = [1, 2, 3, 4, 4];
const DEFAULT_XP_BASE: readonly number[] = [25, 50, 100, 180, 280];

/**
 * Computes quantitative `DRAW PREVIEW` metrics (`W21-09-06`, `W22-WEB-P1-12`) from pattern metadata and
 * `crafting_talismans.json` config constants matching `sim-rules/src/crafting/talismans.rs`.
 */
export function estimateTalismanDrawPreview(params: {
  readonly isPhuBao: boolean;
  readonly minLevel: number;
  readonly zeroBasedTier: number;
  readonly yieldBase: number;
  readonly inkFrac?: number;
  readonly phuBaoInkFrac?: number;
  readonly vMatTable?: readonly number[];
  readonly minRarityTable?: readonly number[];
  readonly xpBaseTable?: readonly number[];
  readonly skillLevel?: number | null;
}): TalismanDrawPreviewStats {
  const tierIdx = Math.max(0, Math.min(4, Math.trunc(params.zeroBasedTier)));
  const vMat = params.vMatTable?.[tierIdx] ?? DEFAULT_V_MAT_TALISMAN[tierIdx] ?? 10;
  const minMatRarity = params.minRarityTable?.[tierIdx] ?? DEFAULT_MIN_RARITY[tierIdx] ?? 1;
  const frac = params.isPhuBao ? (params.phuBaoInkFrac ?? 1.25) : (params.inkFrac ?? 0.44);
  const inkCostLt = Math.max(1, Math.ceil(vMat * frac));
  const yieldMin = Math.max(1, Math.trunc(params.yieldBase || 1));
  const yieldMax = params.isPhuBao ? 1 : yieldMin + 1;
  const baseXp = params.xpBaseTable?.[tierIdx] ?? DEFAULT_XP_BASE[tierIdx] ?? 25;
  const xpGain = params.isPhuBao ? Math.round(baseXp * 1.5) : baseXp;
  const skill = params.skillLevel ?? params.minLevel;
  const diff = 40 + tierIdx * 10;
  const rawPct = Math.round(50 + (skill - params.minLevel) * 6 - (diff - 40) * 0.6);
  const estSuccessPct = Math.max(5, Math.min(95, rawPct));
  return {
    inkCostLt,
    yieldMin: params.isPhuBao ? 1 : yieldMin,
    yieldMax,
    minSkillLevel: Math.max(0, Math.trunc(params.minLevel)),
    xpGain,
    estSuccessPct,
    requiredMatValueLt: vMat,
    minMatRarity,
  };
}

/**
 * Sums total LT value of qualifying crafting materials meeting `minRarity`, matching
 * Rust `smart_pick_talisman_inputs` (`talisman_inputs.rs:216-258`, `W22-WEB-P1-12`, `R23-WEB-P1-02`).
 *
 * `ItemCardDto.rarity <= 0` encodes Rust `ItemRecord.rarity == None` (`character_inventory.rs:438`),
 * resolving via `materialRarityById` (`items_materials.json`) or falling back to `1`.
 */
export function sumQualifyingTalismanMaterialsLt(
  items: readonly Pick<
    ItemCardDto,
    "kind" | "template_id" | "rarity" | "qty" | "value_lt" | "bound" | "reserved" | "consigned" | "lost"
  >[],
  minRarity: number,
  materialRarityById?: ReadonlyMap<string, number>,
): number {
  let total = 0;
  for (const it of items) {
    if (it.bound || it.reserved || it.consigned || it.lost) continue;
    if (it.kind.trim().toLowerCase() !== "material") continue;
    const tplKey = (it.template_id ?? "").trim();
    if (tplKey === "linh_thach_khoang") continue;
    if (!Number.isFinite(it.qty) || it.qty <= 0) continue;
    const rawRarity = Number.isFinite(it.rarity) ? it.rarity : 0;
    const defRarity = tplKey.length > 0 ? materialRarityById?.get(tplKey) : undefined;
    const effectiveRarity =
      rawRarity > 0
        ? rawRarity
        : defRarity !== undefined && Number.isFinite(defRarity) && defRarity > 0
          ? defRarity
          : 1;
    if (effectiveRarity < minRarity) continue;
    if (!Number.isFinite(it.value_lt) || it.value_lt <= 0) continue;
    total += it.value_lt * it.qty;
  }
  return Math.floor(total);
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
    slot_index: tal.slot_index ?? null,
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
    slot_index: tal.slot_index ?? null,
    flag: null,
  };
}
