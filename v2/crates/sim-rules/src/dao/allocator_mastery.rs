//! Deterministic scored NPC Cluster Mastery selection (`build_generator.gd:2055-2142`).

use sim_core::{OrdMap, fnv1a_32_str};
use sim_data::GameData;

use crate::dao::mastery::{self, MasteryAllocState, MasteryIndex};
use crate::dao::tree::DaoDoGraph;

/// Build context for deterministic scored NPC Cluster Mastery allocation (`build_generator.gd:2055-2142`).
#[derive(Debug, Default, Clone, Copy)]
pub struct NpcMasteryContext<'a> {
    /// Person identifier feeding the deterministic `npc_mastery:{id}:{cid}:{mid}` tie-break hash.
    pub person_id: &'a str,
    /// Character archetype slug (e.g. `"kiem_tu"`, `"ngu_thu"`).
    pub archetype: &'a str,
    /// Build focus element tokens (e.g. `["hoa", "kim"]`).
    pub focus: &'a [String],
    /// Whether the character commands beasts or insect colonies.
    pub has_companions: bool,
    /// Bonus mastery points earned outside realm progression.
    pub bonus_mastery_points: u32,
    /// Already-allocated masteries (`cluster_id -> mastery_id`).
    pub existing_masteries: Option<&'a OrdMap<u32, String>>,
}

const COMBAT_MASTERY_STATS: [&str; 27] = [
    "khi_huyet_pct",
    "defense_pct",
    "linh_luc_pct",
    "health_regen_pct",
    "health_regen_inc_pct",
    "linh_luc_regen_pct",
    "linh_luc_regen_inc_pct",
    "attack_pct",
    "crit_damage_pct",
    "crit_chance_pct",
    "art_speed_pct",
    "basic_speed_pct",
    "art_cost_pct",
    "resist_pct",
    "resist_pen_pct",
    "pierce_pct",
    "body_shield_pct",
    "ward_efficiency_pct",
    "artifact_power_pct",
    "artifact_defense_pct",
    "artifact_slots",
    "leech_health_pct",
    "leech_linh_luc_pct",
    "stack_grant",
    "stack_effect_pct",
    "than_thuc_pct",
    "soul_res_pct",
];

fn focus_group_of(token: &str) -> &'static str {
    match token {
        "hoa" => "fire_offense",
        "thuy" | "bang" => "water_ice",
        "moc" | "phong" => "wood_wind",
        "tho" => "earth_weight",
        "kim" => "metal_blade",
        "loi" | "quang" | "am" | "hon_don" => "variant_chaos",
        _ => "",
    }
}

fn mastery_group_priority(
    gid: &str,
    focus_groups: &[&str],
    arch_id: &str,
    has_companions: bool,
) -> f64 {
    if focus_groups.contains(&gid) {
        return 3.0;
    }
    match gid {
        "metal_blade" => {
            if arch_id == "kiem_tu" || arch_id == "luyen_khi" {
                2.6
            } else {
                2.0
            }
        }
        "vitality_regen" | "guard_ward" | "linh_luc_flow" | "crit_precision" | "art_tempo"
        | "penetration" | "soul_mind" | "ailment_curse" => 2.2,
        "companion" => {
            if has_companions || arch_id == "ngu_thu" {
                2.5
            } else {
                0.3
            }
        }
        "formation_alchemy" | "evasion_shadow" => 1.2,
        "fire_offense" | "water_ice" | "wood_wind" | "earth_weight" | "variant_chaos" => 1.4,
        _ => 0.4,
    }
}

/// Deterministically allocates NPC Cluster Masteries using v1's exact scored candidate ranking
/// (`build_generator.gd:2055-2142`). Returns only the newly picked `(cluster_id -> mastery_id)`.
#[must_use]
pub fn allocate_npc_masteries_scored(
    graph: &DaoDoGraph,
    mastery_idx: &MasteryIndex,
    gd: &GameData,
    open_ids: &[u32],
    realm_index: u32,
    mctx: &NpcMasteryContext<'_>,
) -> OrdMap<u32, String> {
    let mut picks = OrdMap::new();
    let npc_cap = mastery::npc_points_total(realm_index, gd);
    if npc_cap == 0 {
        return picks;
    }
    let pts_total = mastery::points_total(realm_index, mctx.bonus_mastery_points, gd);
    let existing_len = mctx.existing_masteries.map_or(0, OrdMap::len);
    let slots_left = (npc_cap.min(pts_total) as usize).saturating_sub(existing_len);
    if slots_left == 0 {
        return picks;
    }
    let unlocked = mastery_idx.unlocked_clusters(graph, open_ids);
    if unlocked.is_empty() {
        return picks;
    }
    let mut opened_in_cluster: OrdMap<u32, u32> = OrdMap::new();
    for &nid in open_ids {
        if let Some(cid) = graph.node(nid).and_then(|nd| nd.cluster) {
            let next = opened_in_cluster.get(&cid).copied().unwrap_or(0) + 1;
            opened_in_cluster.insert(cid, next);
        }
    }
    let mut focus_groups: Vec<&str> = Vec::new();
    for f in mctx.focus {
        let fg = focus_group_of(f);
        if !fg.is_empty() && !focus_groups.contains(&fg) {
            focus_groups.push(fg);
        }
    }
    let mut sim = mctx.existing_masteries.cloned().unwrap_or_default();
    let mut cands: Vec<(f64, u32, u32, String)> = Vec::new();
    for cid in unlocked {
        if sim.contains_key(&cid) {
            continue;
        }
        let Some(gid) = mastery_idx.cluster_group(cid) else {
            continue;
        };
        let Some(opts) = mastery_idx.option_ids_by_group.get(gid) else {
            continue;
        };
        let g_score =
            mastery_group_priority(gid, &focus_groups, mctx.archetype, mctx.has_companions);
        let inv_n = opened_in_cluster.get(&cid).copied().unwrap_or(1);
        for oid in opts {
            let mid = oid.trim();
            if mid.is_empty() {
                continue;
            }
            let Some((_, opt)) = mastery_idx.option(mid) else {
                continue;
            };
            let mut score = g_score
                + if opt.cluster_amp_pct > 0.0 {
                    (inv_n as f64 * 0.45).min(2.5)
                } else {
                    0.0
                };
            for m in &opt.mods {
                if COMBAT_MASTERY_STATS.contains(&m.stat.as_str()) {
                    score += 0.8;
                }
            }
            let tie = fnv1a_32_str(&format!("npc_mastery:{}:{cid}:{mid}", mctx.person_id));
            cands.push((score, tie, cid, mid.to_owned()));
        }
    }
    cands.sort_by(|a, b| {
        if (a.0 - b.0).abs() > 1e-6 {
            b.0.total_cmp(&a.0)
        } else if a.1 != b.1 {
            a.1.cmp(&b.1)
        } else if a.2 != b.2 {
            a.2.cmp(&b.2)
        } else {
            a.3.cmp(&b.3)
        }
    });
    for (_, _, cid, mid) in cands {
        if picks.len() >= slots_left {
            break;
        }
        if sim.contains_key(&cid) {
            continue;
        }
        let state = MasteryAllocState {
            open_ids,
            active_masteries: &sim,
            points_total: pts_total.max(npc_cap),
        };
        if mastery_idx
            .can_allocate(graph, &state, gd, cid, &mid)
            .is_ok()
        {
            sim.insert(cid, mid.clone());
            picks.insert(cid, mid);
        }
    }
    picks
}
