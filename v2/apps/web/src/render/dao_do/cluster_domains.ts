/**
 * Derives the mastery domain (`MASTERY_GROUP_RGB` index) of each Dao Do cluster from its member marks.
 *
 * Rust (`DaoMasterySlotDto.group_id`) is authoritative for clusters the character has opened; this fills in
 * the colour of the clusters no DTO describes yet, mirroring `sim-rules/src/dao/mastery.rs` over the shipped
 * `dao_do_map.json` mods (stat, scope, weight) and land slugs. Presentation only, never a rules decision.
 */

import type { ClusterHull, GraphScenePayload } from "./types.js";
import { NODE_KIND_NOTABLE } from "./types.js";

/** Mastery group ids in `MASTERY_GROUP_RGB` / `dao_do_masteries.json` order. */
export const MASTERY_GROUP_IDS: readonly string[] = [
  "fire_offense", "water_ice", "wood_wind", "earth_weight", "metal_blade",
  "variant_chaos", "crit_precision", "art_tempo", "penetration", "ailment_curse",
  "vitality_regen", "linh_luc_flow", "guard_ward", "evasion_shadow", "soul_mind",
  "companion", "formation_alchemy", "cult_breakthrough", "cult_talents",
];

/** Palette slot of a cluster with no known domain, drawn in plain antique gold. */
export const NEUTRAL_GROUP_INDEX = MASTERY_GROUP_IDS.length;

/** Non-offence stats per group index, from `dao_do_masteries.json` `classification.stat_groups`. */
const GROUP_STATS: readonly (readonly [number, string])[] = [
  [4, "artifact_power_pct artifact_attack_pct artifact_defense_pct refining_success refine_grade_chance artifact_slots"],
  [6, "crit_chance_pct crit_damage_pct accuracy_pct"],
  [7, "art_speed_pct basic_speed_pct art_cost_pct art_cost_health_pct reserve_eff_pct"],
  [8, "resist_pen_pct pierce_pct"],
  [9, "stack_effect_pct stack_duration_pct stack_grant status_duration_pct curse_effect_pct"],
  [10, "khi_huyet_pct health_regen_pct health_regen_inc_pct healing_pct healing_taken_pct leech_health_pct"],
  [11, "linh_luc_pct linh_luc_regen_pct linh_luc_regen_inc_pct linh_luc_on_hit_pct linh_luc_on_crit_pct leech_linh_luc_pct"],
  [12, "block_rating defense_pct ward_efficiency_pct body_shield_pct resist_pct ward_bill_pct cast_ward_duration_pct"],
  [13, "evade_pct stealth escape_pct travel_speed_pct"],
  [14, "soul_res_pct x_soul than_thuc_pct tam_ma_resist_pct status_resist_pct timer_resist_pct"],
  [15, "companion_power_pct companion_health_pct companion_speed_pct beast_slots swarm_control_pct taming_chance"],
  [16, "formation_power_pct pill_effect_pct alchemy_success alchemy_yield dan_doc_resist_pct dan_doc_decay herb_growth_pct field_plots talisman_power_pct talisman_success talisman_keep_pct talisman_stock free_slots"],
  [17, "cultivation_speed_pct breakthrough_chance lifespan_pct lifespan_years co_duyen_pct mission_income_pct density_bonus qi_deviation_pct"],
  [18, "than_hon can_cot ngo_tinh dao_tam khi_van mi_luc"],
];

/** Domain index by primary stat key. */
export const GROUP_INDEX_BY_STAT: ReadonlyMap<string, number> = new Map(
  GROUP_STATS.flatMap(([index, stats]) => stats.split(" ").map((stat) => [stat, index] as const)),
);

const VARIANT_CHAOS_INDEX = 5;
/** Follows Rust `area_fallback_group`, which overrides three drifted entries of the JSON `area_fallback_groups`. */
const GROUP_INDEX_BY_AREA: ReadonlyMap<string, number> = new Map([
  ["el:hoa", 0], ["border:moc:hoa", 0],
  ["el:thuy", 1], ["border:kim:thuy", 1],
  ["el:moc", 2], ["border:thuy:moc", 2], ["var:phong", 2],
  ["el:tho", 3], ["border:hoa:tho", 3],
  ["el:kim", 4], ["border:tho:kim", 4],
]);

/** One modifier of a mark, as `dao_do_map.json` authors it. */
export interface ClusterModInput {
  readonly stat: string;
  readonly scope?: readonly string[];
  /** Authored budget weight; a missing one counts as `1`, as in Rust. */
  readonly w?: number;
}

export interface ClusterNodeInput {
  readonly rawId?: number;
  readonly area: string;
  readonly mods: readonly ClusterModInput[];
}

/** Reads one raw `dao_do_map.json` mod; `null` when it names no stat. Shared by the data client and the tests. */
export function parseClusterModEntry(raw: unknown): ClusterModInput | null {
  if (typeof raw !== "object" || raw === null) return null;
  const rec = raw as Readonly<Record<string, unknown>>;
  const stat = rec["stat"], w = rec["w"];
  if (typeof stat !== "string" || stat === "") return null;
  const scope = Array.isArray(rec["scope"])
    ? rec["scope"].filter((s): s is string => typeof s === "string" && s.length > 0)
    : [];
  return {
    stat,
    ...(scope.length > 0 ? { scope } : {}),
    ...(typeof w === "number" && Number.isFinite(w) ? { w } : {}),
  };
}

/**
 * Attack scope tags per group, in the tier order of Rust `offense_group_from_scope`. The tier decides, not the
 * position in `scope`: `["moc", "hoa"]` is fire. Tags Rust gives no tier (`curse`, `pill`, ...) stay unlisted.
 */
const ATTACK_SCOPE_TIERS: readonly (readonly [number, readonly string[]])[] = [
  [9, ["over_time", "poison", "burn"]],
  [15, ["companion"]],
  [16, ["formation", "talisman"]],
  [0, ["hoa", "fire", "physical>fire"]],
  [1, ["thuy", "bang", "cold"]],
  [2, ["moc", "phong"]],
  [3, ["tho", "slow"]],
  [4, ["kim", "sword", "physical"]],
  [5, ["loi", "lightning", "light", "chaos"]],
];

function offenseGroupFromScope(scope: readonly string[]): number | undefined {
  return ATTACK_SCOPE_TIERS.find(([, tags]) => scope.some((tag) => tags.includes(tag)))?.[0];
}

const isOffenseStat = (stat: string): boolean => stat === "attack_pct" || stat === "convert_pct";

function addWeight<K>(sums: Map<K, number>, key: K, weight: number): void {
  sums.set(key, (sums.get(key) ?? 0) + weight);
}

/** Heaviest key; ties, including float noise from summing weights, go to the key seen first. */
function heaviestKey<K>(sums: ReadonlyMap<K, number>): K | undefined {
  let best: K | undefined, bestWeight = -1;
  for (const [key, weight] of sums) if (weight > bestWeight + 1e-9) { best = key; bestWeight = weight; }
  return best;
}

/** Domain index of a cluster from its member marks: the same steps, order and ties as Rust `classify_cluster_nodes`. */
export function classifyClusterNodes(members: readonly ClusterNodeInput[]): number {
  const statWeights = new Map<string, number>(), areaCounts = new Map<string, number>();
  const offenseWeights = new Map<number, number>();
  for (const node of [...members].sort((a, b) => (a.rawId ?? 0) - (b.rawId ?? 0))) {
    addWeight(areaCounts, node.area, 1);
    for (const mod of node.mods) {
      if (mod.stat === "") continue;
      const weight = mod.w !== undefined && Number.isFinite(mod.w) ? mod.w : 1;
      addWeight(statWeights, mod.stat, weight);
      const group = isOffenseStat(mod.stat) ? offenseGroupFromScope(mod.scope ?? []) : undefined;
      if (group !== undefined) addWeight(offenseWeights, group, weight);
    }
  }
  const stat = heaviestKey(statWeights);
  if (stat === undefined) return NEUTRAL_GROUP_INDEX;
  const mapped = isOffenseStat(stat) ? heaviestKey(offenseWeights) : GROUP_INDEX_BY_STAT.get(stat);
  return mapped ?? GROUP_INDEX_BY_AREA.get(heaviestKey(areaCounts) ?? "exact") ?? VARIANT_CHAOS_INDEX;
}

/** Palette index to draw for `hull`: the authoritative Rust group when known, else the derived one. */
export function resolveClusterGroupIndex(hull: ClusterHull, groups: ReadonlyMap<number, string> | undefined): number {
  const known = MASTERY_GROUP_IDS.indexOf(groups?.get(hull.clusterId) ?? "");
  return known >= 0 ? known : Math.min(Math.max(hull.groupIndex, 0), NEUTRAL_GROUP_INDEX);
}

/** Non-keystone clusters holding an open notable: the Rust `is_cluster_unlocked` rule for Cluster Mastery. */
export function collectUnlockedClusterIds(payload: GraphScenePayload, openIds: Iterable<number>): Set<number> {
  const out = new Set<number>();
  for (const rawId of openIds) {
    const dense = payload.denseByRaw.get(rawId);
    if (dense === undefined || payload.kindCodes[dense] !== NODE_KIND_NOTABLE) continue;
    const clusterId = payload.clusterIds[dense] ?? 0;
    const hull = payload.clusters[payload.clusterIndexById.get(clusterId) ?? -1];
    if (hull !== undefined && !hull.isKeystone) out.add(clusterId);
  }
  return out;
}
