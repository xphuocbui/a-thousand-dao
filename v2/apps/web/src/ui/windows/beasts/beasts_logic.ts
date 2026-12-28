/**
 * Pure zero-JSX Spirit Beasts & Insect Colonies logic
 * (`RC608-P1-21`, `P1-22`, `P1-31`, `P2-24`, `RC8B-P1-01`, `RC8B-P1-05`, Lane 2 #33–#37).
 */

import type { BeastDto, Command, InsectColonyDto, ItemCardDto } from "@ttd/bridge-types";
import { nfc } from "../../../l10n/text_norm.js";

/** Maximum character length for a renamed beast matching v1 `max_length = 24` (audit #37). */
export const BEAST_RENAME_MAX_CHARS = 24;

/** Canonical 4 insect colony modes matching Rust `VALID_COLONY_MODES` (`abode_beasts.rs`). */
export const COLONY_MODES = ["breed", "maintain", "dormant", "combat"] as const;

const FEEDABLE_ITEM_KINDS: ReadonlySet<string> = new Set(["material", "beast_material", "herb"]);
const FORBIDDEN_FEED_TEMPLATE = "linh_thach_khoang";

/** Minimum swarm population required to evolve a colony at each tier (`beasts_colonies_ops.rs:422-454`). */
export const COLONY_EVOLVE_MIN_COUNTS = [100, 250, 600, 1500] as const;

/** Maximum tier index (exclusive of final apex) eligible for `evolve_swarm`. */
export const COLONY_MAX_TIER = COLONY_EVOLVE_MIN_COUNTS.length;

/** Default v1 multi-beast combat share ladder multipliers and floor. */
export const DEFAULT_SHARE_MULTS = [1.0, 0.75, 0.55] as const;
export const DEFAULT_SHARE_FLOOR = 0.45;

/** Extended Beast DTO capturing optional v1 metadata fields without unsafe casts. */
export type ExtendedBeastDto = BeastDto & {
  readonly alive?: boolean;
  readonly is_authored?: boolean;
  readonly is_unique?: boolean;
  readonly is_cross_realm?: boolean;
  readonly stage?: number;
  readonly stage_label?: string | null;
  readonly tu_vi?: number;
  readonly tu_vi_req?: number;
  readonly tu_vi_gain?: number;
  readonly age?: number;
  readonly lifespan?: number;
  readonly beast_lifespan?: number;
  readonly lifespan_warn?: boolean;
  readonly loyalty_min?: number;
  readonly loyalty_floor?: number;
  readonly injured_seasons?: number;
  readonly injured_this_season?: boolean;
  readonly hatched_this_season?: boolean;
  readonly bond_years?: number;
  readonly natal_bond_pct?: number;
  readonly tend_cost?: number;
  readonly tend_enabled?: boolean;
  readonly upkeep_lt?: number;
  readonly upkeep_waived?: boolean;
  readonly art_synergy?: boolean;
  readonly excluded_slot?: boolean;
  readonly prepaid_lt?: number;
  readonly element?: string | null;
  readonly atk?: number;
  readonly def?: number;
  readonly hp?: number;
  readonly share_mult?: number;
  readonly p_sovereign?: number;
  readonly evolve_fuel_lt?: number;
  readonly evolve_value_req?: number;
};

/** Extended Colony DTO capturing optional v1 metadata fields without unsafe casts. */
export type ExtendedColonyDto = InsectColonyDto & {
  readonly element?: string | null;
  readonly tier_realm_name?: string | null;
  readonly deploy_count?: number;
  readonly n_deploy_min?: number;
  readonly sovereign?: boolean;
  readonly pack_resonance?: boolean;
  readonly heirloom_locked?: boolean;
  readonly heirloom_req_realm_name?: string | null;
  readonly prepaid_feed_lt?: number;
  readonly hatched_this_season?: boolean;
  readonly evolved_this_season?: boolean;
  readonly maintain_feed?: number;
  readonly feed_bill?: number;
  readonly v_diet_season?: number;
  readonly diet_credit?: number;
  readonly diet_credit_cap?: number;
  readonly coverage_state?: string | null;
  readonly rare_aged_skipped_count?: number;
  readonly swarm_share_pct?: number;
  readonly colony_split_mult?: number;
  readonly payload_scale?: number;
  readonly load?: number;
  readonly wake_fee_lt?: number;
  readonly dormant_grace_seasons?: number;
  readonly evolve_fuel_lt?: number;
  readonly evolve_value_req?: number;
  readonly p_sovereign?: number;
  readonly c_comp?: number;
  readonly cd_ms?: number;
};

/** Optional extra fields on `BeastsDetailView` matching v1 header & budget sections. */
export interface BeastsViewExtras {
  readonly mastery_level?: number;
  readonly mastery_max_level?: number;
  readonly mastery_xp?: number;
  readonly mastery_xp_req?: number;
  readonly pen_level?: number;
  readonly pen_state?: "none" | "home" | "away_active" | "dormant" | "fading";
  readonly mount_bonus_pct?: number;
  readonly mount_active_name?: string | null;
  readonly mount_fallback_name?: string | null;
  readonly mount_fallback_pct?: number;
  readonly beast_cap?: number;
  readonly colony_cap?: number;
  readonly seasonal_upkeep_lt?: number;
  readonly swarm_load?: number;
  readonly swarm_budget?: number;
  readonly swarm_overloaded?: boolean;
  readonly vitality_healthy?: number;
  readonly vitality_total?: number;
  readonly share_mults?: readonly number[];
  readonly share_floor?: number;
  readonly mode_banner?: "succession" | "ended" | "look_only" | "focus_low" | null;
}

/** Returns true when a beast may be renamed (blocks authored/unique beasts per v1). */
export function canRenameBeast(beast: Pick<ExtendedBeastDto, "is_authored" | "is_unique">): boolean {
  return beast.is_authored !== true && beast.is_unique !== true;
}

/** Returns minimum swarm population required to evolve from `tier`, or `null` if already at max tier. */
export function getColonyEvolveMinCount(tier: number): number | null {
  const t = Math.max(0, Math.trunc(tier));
  if (t >= COLONY_EVOLVE_MIN_COUNTS.length) return null;
  return COLONY_EVOLVE_MIN_COUNTS[t] ?? null;
}

export interface BeastShareRankEntry {
  readonly rank: number;
  readonly mult: number;
  readonly pct: number;
}

/** Ranks active hatched beasts (Natal first, then realm/loyalty) into v1's Combat Share ladder. */
export function computeMultiBeastShareRanks(
  beasts: readonly ExtendedBeastDto[],
  mults: readonly number[] = DEFAULT_SHARE_MULTS,
  floor: number = DEFAULT_SHARE_FLOOR,
): ReadonlyMap<string, BeastShareRankEntry> {
  const eligible = beasts.filter((b) => b.hatched && b.active_in_combat && b.alive !== false && b.excluded_slot !== true);
  eligible.sort((a, b) => Number(b.is_natal) - Number(a.is_natal) || b.realm_index - a.realm_index || b.loyalty - a.loyalty);
  const out = new Map<string, BeastShareRankEntry>();
  for (let i = 0; i < eligible.length; i += 1) {
    const b = eligible[i]!;
    const raw = typeof b.share_mult === "number" && Number.isFinite(b.share_mult)
      ? b.share_mult
      : (mults[i] ?? floor);
    const mult = Math.max(floor, raw);
    out.set(b.entity_id, { rank: i + 1, mult, pct: Math.round(mult * 100) });
  }
  return out;
}

/** Formats the share ladder string (`#1 · 100%, #2 · 75%, #3 · 55%`). */
export function formatShareLadder(mults: readonly number[] = DEFAULT_SHARE_MULTS): string {
  return mults.map((m, idx) => `#${idx + 1} · ${Math.round(m * 100)}%`).join(", ");
}

/** Resolves Swarm Control Load & Budget from DTO extras or honest colony population fallback. */
export function computeSwarmBudgetSummary(
  colonies: readonly ExtendedColonyDto[],
  extras: BeastsViewExtras = {},
): { readonly load: number; readonly budget: number; readonly overloaded: boolean; readonly pct: number } {
  const derivedLoad = colonies.reduce((sum, c) => {
    if (typeof c.load === "number" && Number.isFinite(c.load)) return sum + Math.max(0, Math.round(c.load));
    if (!c.deployed) return sum;
    return sum + Math.max(0, Math.round(c.deploy_count ?? c.population));
  }, 0);
  const load = typeof extras.swarm_load === "number" ? Math.max(0, Math.round(extras.swarm_load)) : derivedLoad;
  const budget = typeof extras.swarm_budget === "number" && extras.swarm_budget > 0
    ? Math.round(extras.swarm_budget)
    : Math.max(100, load > 0 ? Math.max(load, 250) : 250);
  const overloaded = extras.swarm_overloaded === true || load > budget;
  return { load, budget, overloaded, pct: Math.min(200, (load / Math.max(1, budget)) * 100) };
}

/** Computes the 5 canonical v1 deploy preset chip targets (`0`, `Min`, `50%`, `Max Fit`, `All`). */
export function computeDeployPresets(
  population: number,
  nDeployMin: number = 5,
  maxFit: number = population,
): readonly { readonly id: string; readonly label: string; readonly value: number }[] {
  const pop = Math.max(0, Math.floor(population));
  const minVal = Math.min(pop, Math.max(1, Math.floor(nDeployMin)));
  const halfVal = Math.floor(pop * 0.5);
  const fitVal = Math.min(pop, Math.max(0, Math.floor(maxFit)));
  return [
    { id: "zero", label: "0", value: 0 },
    { id: "min", label: `Min (${minVal})`, value: minVal },
    { id: "half", label: `50% (${halfVal})`, value: halfVal },
    { id: "max_fit", label: `Max Fit (${fitVal})`, value: fitVal },
    { id: "all", label: `All (${pop})`, value: pop },
  ];
}

/** Computes safe Cull preset targets clamped to `[1, max(1, pop - 1)]`. */
export function computeCullPresets(population: number): readonly { readonly label: string; readonly keep: number }[] {
  if (population <= 1) return [];
  const maxKeep = Math.max(1, population - 1);
  const seen = new Set<number>();
  const raw = [
    { label: "Keep 1", keep: 1 },
    { label: "Keep 5", keep: Math.min(5, maxKeep) },
    { label: "Keep 50%", keep: Math.max(1, Math.min(maxKeep, Math.floor(population * 0.5))) },
    { label: "Keep 10", keep: Math.min(10, maxKeep) },
  ];
  return raw.filter((p) => {
    if (seen.has(p.keep) || p.keep > maxKeep) return false;
    seen.add(p.keep);
    return true;
  });
}

/** Computes Advancement / Evolution modal credit, odds breakdown, `p_sovereign`, and ineligible reasons. */
export function computeAdvanceModalPreview(
  kind: "beast" | "colony",
  selectedCounts: Readonly<Record<string, number>>,
  materials: readonly ItemCardDto[],
  targetReqLt: number = 80,
  fuelLt: number = 20,
  dtoSovereignPct?: number | null,
): {
  readonly creditLt: number;
  readonly reqLt: number;
  readonly fuelLt: number;
  readonly totalQty: number;
  readonly oddsPct: number;
  readonly pSovereignPct: number;
  readonly ineligibleReasons: readonly string[];
  readonly steps: readonly { readonly label: string; readonly value: string }[];
} {
  const byId = new Map(materials.map((m) => [m.id, m]));
  let creditLt = 0;
  let totalQty = 0;
  let maxRarity = 0;
  for (const [id, rawQty] of Object.entries(selectedCounts)) {
    const qty = Math.max(0, Math.floor(rawQty));
    if (qty <= 0) continue;
    const item = byId.get(id);
    if (item === undefined) continue;
    creditLt += Math.max(1, item.value_lt || 10) * qty;
    totalQty += qty;
    if (item.rarity > maxRarity) maxRarity = item.rarity;
  }
  const reqLt = Math.max(1, targetReqLt);
  const ratio = Math.min(1.5, creditLt / reqLt);
  const baseOdds = kind === "colony" ? 35 : 42;
  const oddsPct = totalQty === 0 ? 0 : Math.min(98, Math.round(baseOdds + ratio * 38 + Math.min(12, maxRarity * 3)));
  const pSovereignPct = typeof dtoSovereignPct === "number"
    ? Math.max(0, Math.min(100, Math.round(dtoSovereignPct * 100)))
    : kind === "colony" && totalQty > 0
      ? Math.min(35, Math.round(ratio * 12 + Math.max(0, maxRarity - 2) * 5))
      : 0;
  const ineligibleReasons: string[] = [];
  if (totalQty === 0) ineligibleReasons.push("Select at least one material or herb.");
  if (creditLt > 0 && creditLt < reqLt) {
    ineligibleReasons.push(`Material credit below target (${Math.round(creditLt)} / ${reqLt} LT).`);
  }
  const steps = [
    { label: "Base odds", value: `${baseOdds}%` },
    { label: "Material credit", value: `${Math.round(creditLt)} / ${reqLt} LT` },
    { label: "Peak rarity bonus", value: maxRarity > 0 ? `R${maxRarity} (+${Math.min(12, maxRarity * 3)}%)` : "None" },
  ];
  return { creditLt, reqLt, fuelLt, totalQty, oddsPct, pSovereignPct, ineligibleReasons, steps };
}

/** Pure filter helper for hatchable beast eggs / insect broods (`RC608-P1-31`, `RC16-8B-P1-11`). */
export function filterHatchableItems(
  items: readonly ItemCardDto[],
  kindToken: "egg" | "brood",
): readonly ItemCardDto[] {
  return items.filter(
    (it) => it.qty > 0 && !it.bound && !it.reserved && !it.consigned && it.lost !== true && it.kind.toLowerCase().includes(kindToken),
  );
}

/** Pure filter helper for beast feed items matching Rust `beasts_colonies_ops.rs:204-229`. */
export function filterBeastFeedCoreIds(
  feedItemIds: readonly string[],
  itemKindById: ReadonlyMap<string, string>,
  items?: readonly (Pick<ItemCardDto, "id" | "kind" | "template_id" | "qty" | "reserved" | "consigned"> & {
    readonly bound?: boolean; readonly lost?: boolean; readonly planted?: boolean;
  })[],
): readonly string[] {
  if (feedItemIds.length === 0) return [];
  if (itemKindById.size === 0 && (items === undefined || items.length === 0)) return [...feedItemIds];
  const itemById = items !== undefined ? new Map(items.map((it) => [it.id, it])) : null;
  return feedItemIds.filter((fid) => {
    const rawKind = itemKindById.get(fid) ?? itemById?.get(fid)?.kind;
    if (rawKind === undefined) return false;
    if (!FEEDABLE_ITEM_KINDS.has(rawKind.trim().toLowerCase())) return false;
    const card = itemById?.get(fid);
    if (card !== undefined) {
      if (card.qty <= 0 || Boolean(card.bound) || card.reserved || card.consigned || card.lost === true || card.planted === true) return false;
      if ((card.template_id ?? "").trim().toLowerCase() === FORBIDDEN_FEED_TEMPLATE) return false;
    }
    return true;
  });
}

/** Resolves a live valid feed item ID against `feedItemIds` (`RC18-8B-07`). */
export function resolveValidBeastFeedId(
  preferred: string | undefined,
  fallback: string,
  feedItemIds: readonly string[],
): string {
  if (preferred !== undefined && preferred.length > 0 && feedItemIds.includes(preferred)) return preferred;
  if (fallback.length > 0 && feedItemIds.includes(fallback)) return fallback;
  return feedItemIds[0] ?? "";
}

/** Filters inventory items eligible as advancement/evolution materials (`RC8B-P1-05`). */
export function filterCompanionAdvanceMaterials<
  T extends Pick<ItemCardDto, "id" | "name" | "kind" | "template_id" | "qty" | "reserved" | "consigned"> & {
    readonly bound?: boolean; readonly lost?: boolean; readonly planted?: boolean;
  },
>(items: readonly T[]): readonly T[] {
  return items.filter((it) => {
    if (it.qty <= 0 || Boolean(it.bound) || it.reserved || it.consigned || it.lost === true || it.planted === true) return false;
    const kind = it.kind.trim().toLowerCase();
    if (kind !== "material" && kind !== "beast_material" && kind !== "herb") return false;
    return (it.template_id ?? "").trim().toLowerCase() !== FORBIDDEN_FEED_TEMPLATE;
  });
}

/** Expands per-item stack counts (`Record<id, qty>`) into repeated `material_ids` entries. */
export function expandMaterialCounts(counts: Readonly<Record<string, number>>): readonly string[] {
  const out: string[] = [];
  for (const [id, rawCount] of Object.entries(counts)) {
    const cleanId = id.trim();
    const qty = Math.max(0, Math.floor(rawCount));
    if (cleanId.length === 0 || qty <= 0) continue;
    for (let i = 0; i < qty; i += 1) out.push(cleanId);
  }
  return out;
}

/** Prunes stale IDs and clamps stack selection counts against current inventory quantities. */
export function reconcileMaterialCounts(
  prev: Readonly<Record<string, number>>,
  available: readonly Pick<ItemCardDto, "id" | "qty">[],
): Readonly<Record<string, number>> {
  const maxById = new Map(available.map((it) => [it.id, Math.max(0, Math.floor(it.qty))]));
  let changed = false;
  const next: Record<string, number> = {};
  for (const [id, count] of Object.entries(prev)) {
    const clamped = Math.max(0, Math.min(maxById.get(id) ?? 0, Math.floor(count)));
    if (clamped > 0) next[id] = clamped;
    if (clamped !== count) changed = true;
  }
  return changed ? next : prev;
}

/** Normalizes a beast rename input with NFC and 24-code-point cap matching v1. */
export function normalizeBeastRename(raw: string): string {
  const normalized = nfc(raw).trim();
  const chars = Array.from(normalized);
  return chars.length > BEAST_RENAME_MAX_CHARS ? chars.slice(0, BEAST_RENAME_MAX_CHARS).join("") : normalized;
}

/** Builds a validated `advance_beast` or `evolve_swarm` command carrying selected `material_ids`. */
export function buildCompanionAdvanceCommand(
  op: "advance_beast" | "evolve_swarm",
  entityId: string,
  materialIds: readonly string[],
): Extract<Command, { readonly kind: "beast_colony_op" }> | null {
  const cleanIds = materialIds.map((id) => id.trim()).filter((id) => id.length > 0);
  if (cleanIds.length === 0) return null;
  return { kind: "beast_colony_op", op, entity_id: entityId, target_id: null, value_i32: null, value_bool: null, material_ids: cleanIds };
}

/** Resolves the deploy/wake action payload for a colony (`RC608-P1-21`). */
export function buildColonyDeployAction(col: Pick<InsectColonyDto, "colony_id" | "mode" | "deployed" | "population">): {
  readonly op: string; readonly colonyId: string; readonly targetId: string | null; readonly valueI32: number | null; readonly valueBool: boolean | null;
} {
  if (col.mode.toLowerCase() === "dormant" && !col.deployed) {
    return { op: "set_colony_mode", colonyId: col.colony_id, targetId: "combat", valueI32: null, valueBool: null };
  }
  return { op: "set_colony_deploy", colonyId: col.colony_id, targetId: null, valueI32: col.deployed ? 0 : Math.max(1, col.population), valueBool: !col.deployed };
}

/** Formats optional colony realm suffix — strictly omits realm when `realm_index === null`. */
export function formatColonyRealmSuffix(realmIndex: number | null, formatRealmFn: (idx: number) => string): string {
  return realmIndex !== null ? ` · ${formatRealmFn(realmIndex)}` : "";
}

/** Verified painted spirit-insect icon slugs on disk under `/assets/icons/insects/`. */
export const VERIFIED_INSECT_SLUGS = ["bich_doc", "han_tam", "huyet_sat", "loi_cham", "thiet_khai", "thon_linh", "u_anh", "xich_diem"] as const;
const INSECT_SLUG_SET: ReadonlySet<string> = new Set(VERIFIED_INSECT_SLUGS);

function simpleStableHash(input: string): number {
  let h = 2166136261;
  for (let i = 0; i < input.length; i += 1) {
    h ^= input.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

/** Resolves a verified painted `/assets/icons/insects/*.png` URL from a species slug. */
export function resolveInsectIcon(species: string): string {
  const slug = species.normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[đĐ]/g, "d").toLowerCase().trim().replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "");
  if (INSECT_SLUG_SET.has(slug)) return `/assets/icons/insects/${slug}.png`;
  for (const key of VERIFIED_INSECT_SLUGS) if (slug.includes(key)) return `/assets/icons/insects/${key}.png`;
  return `/assets/icons/insects/${VERIFIED_INSECT_SLUGS[simpleStableHash(slug || "swarm") % VERIFIED_INSECT_SLUGS.length] ?? "thiet_khai"}.png`;
}

/** Diacritic-insensitive filter for spirit beast or insect colony roster search. */
export function filterBeastsByQuery<T extends { readonly name: string; readonly species: string }>(
  items: readonly T[],
  rawQuery: string,
): readonly T[] {
  const needle = rawQuery.normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[đĐ]/g, "d").toLowerCase().trim();
  if (needle.length === 0) return items;
  return items.filter((b) => `${b.name} ${b.species}`.normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[đĐ]/g, "d").toLowerCase().includes(needle));
}

export interface BeastsSummaryCounts {
  readonly beastCount: number;
  readonly activeBeastCount: number;
  readonly healthyBeastCount: number;
  readonly colonyCount: number;
  readonly deployedColonyCount: number;
  readonly feedCoreCount: number;
  readonly natalBeastName: string | null;
  readonly eggCount: number;
  readonly broodCount: number;
}

/** Sums total item quantities across eligible feed core IDs (falls back to ID count when items unloaded). */
export function sumFeedCoreQty(feedIds: readonly string[], items: readonly Pick<ItemCardDto, "id" | "qty">[]): number {
  if (feedIds.length === 0) return 0;
  if (items.length === 0) return feedIds.length;
  const qtyById = new Map(items.map((it) => [it.id, Math.max(1, Math.floor(it.qty))]));
  return feedIds.reduce((sum, fid) => sum + (qtyById.get(fid) ?? 1), 0);
}

/** Computes honest DTO-backed counts for the 4 v1 summary tiles. */
export function computeBeastsSummary(
  beasts: readonly (Pick<ExtendedBeastDto, "name" | "active_in_combat" | "is_natal"> & { readonly injured_seasons?: number; readonly alive?: boolean })[],
  colonies: readonly { readonly deployed: boolean }[],
  feedCoreCount: number,
  eggCount: number,
  broodCount: number,
): BeastsSummaryCounts {
  const natal = beasts.find((b) => b.is_natal) ?? null;
  return {
    beastCount: beasts.length,
    activeBeastCount: beasts.filter((b) => b.active_in_combat).length,
    healthyBeastCount: beasts.filter((b) => b.alive !== false && (b.injured_seasons ?? 0) === 0).length,
    colonyCount: colonies.length,
    deployedColonyCount: colonies.filter((c) => c.deployed).length,
    feedCoreCount,
    natalBeastName: natal !== null ? natal.name : null,
    eggCount,
    broodCount,
  };
}
