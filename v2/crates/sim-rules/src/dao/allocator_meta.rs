//! Pre-classified node allocation metadata, filter guards, and scoring helpers.

use sim_core::GodotPcg32;

use crate::dao::allocator::{AllocProfile, AllocatorConfig, NodeAllocMeta};
use crate::dao::allocator_tables::{
    DEFENSIVE_SCOPED_STATS, KS_NEVER_GREEDY, KeystoneRule, MECH_COMPANION, MECH_CURSE, MECH_HEAL,
    MECH_RESERVE, MECH_STATUS, MECH_WARD, NSTAT_ART_SPEED, NSTAT_BLOCK, NSTAT_CRIT,
    NSTAT_EMPTY_NOTABLE, NSTAT_EVADE, NSTAT_HEAL, NSTAT_WARD, OUT_OF_FIGHT_STATS, TAG_BURN,
    TAG_POISON, WARD_BONUS_STATS, classify_keystone, tag_bit_of,
};
use crate::dao::tree::{AreaKind, DaoDoGraph, NodeKind};
use crate::dao::{CHAOS_ELEMENT, base_effect_name};

pub(crate) struct DynState {
    pub(crate) opened_keystones: u32,
    pub(crate) held_caps_mask: u64,
    pub(crate) held_caps_high: Vec<u32>,
    pub(crate) new_caps: Vec<u32>,
}

pub(crate) struct FilterCtx<'a> {
    pub(crate) cfg: &'a AllocatorConfig,
    pub(crate) prof: &'a AllocProfile,
    pub(crate) focus: &'a [String],
    pub(crate) prof_active: bool,
    pub(crate) forbid_ks: bool,
    pub(crate) limit_one_ks: bool,
    pub(crate) boost_synergy_ks: bool,
    pub(crate) multi_comp: bool,
    pub(crate) has_build_arts: bool,
    pub(crate) owned_mech: u8,
    pub(crate) closed_nstat: u8,
    pub(crate) realm_index: u32,
}

pub(crate) fn is_node_blocked(
    graph: &DaoDoGraph,
    meta: &NodeAllocMeta,
    idx: usize,
    ctx: &FilterCtx<'_>,
    check_realm: bool,
    dyn_state: &DynState,
) -> bool {
    let nd = &graph.nodes[idx];
    if let Some(cap_id) = nd.cap
        && cap_id > 0
    {
        if check_realm && ctx.realm_index < ctx.cfg.cap_realm_min {
            return true;
        }
        if cap_id == 17 && ctx.multi_comp {
            return true;
        }
        if ctx.cfg.cap_incompat.is_incompatible(
            cap_id,
            dyn_state.held_caps_mask,
            &dyn_state.held_caps_high,
        ) {
            return true;
        }
    }
    if let Some(eff) = nd.effect.as_deref()
        && ctx.cfg.is_effect_forbidden(eff)
    {
        return true;
    }
    if ctx.prof_active {
        if nd.kind == NodeKind::Keystone {
            if ctx.forbid_ks || (ctx.limit_one_ks && dyn_state.opened_keystones >= 1) {
                return true;
            }
            if ctx.has_build_arts {
                if (meta.ks_flags & KS_NEVER_GREEDY) != 0 {
                    return true;
                }
                if (ctx.prof.flags & meta.ks_forbid_prof) != 0 {
                    return true;
                }
                if (ctx.prof.flags & meta.ks_req_prof) != meta.ks_req_prof {
                    return true;
                }
                if (ctx.prof.art_els & meta.ks_forbid_el) != 0 {
                    return true;
                }
                if (ctx.prof.dmg_tags & meta.ks_req_el) != meta.ks_req_el {
                    return true;
                }
                if (ctx.prof.active_tags & meta.ks_req_tag) != meta.ks_req_tag {
                    return true;
                }
            }
        } else if nd.kind == NodeKind::Notable {
            if (meta.stat_flags & ctx.closed_nstat) != 0 {
                return true;
            }
            if ctx.has_build_arts {
                if (meta.stat_flags & NSTAT_EMPTY_NOTABLE) != 0 {
                    return true;
                }
                if meta.mech_req != 0
                    && (meta.mech_req & !ctx.owned_mech) != 0
                    && nd.cap != Some(16)
                    && nd.cap != Some(17)
                {
                    return true;
                }
            }
        }
    }
    false
}

pub(crate) fn score_node(
    graph: &DaoDoGraph,
    meta: &NodeAllocMeta,
    idx: usize,
    ctx: &FilterCtx<'_>,
    area_scales: &[f64],
    opened_keystones: u32,
    rng: &mut GodotPcg32,
) -> f64 {
    let nd = &graph.nodes[idx];
    let cfg = ctx.cfg;
    let mut s = match nd.kind {
        NodeKind::Start => cfg.kind_scores[0],
        NodeKind::Road => cfg.kind_scores[1],
        NodeKind::Small => cfg.kind_scores[2],
        NodeKind::Notable => cfg.kind_scores[3],
        NodeKind::Keystone => cfg.kind_scores[4],
        NodeKind::Other => 1.0,
    };
    if meta.focus_tags.iter().any(|ft| ctx.focus.contains(ft)) {
        s *= cfg.focus_weight;
    }
    s *= area_scales
        .get(nd.area_idx as usize)
        .copied()
        .unwrap_or(1.0);
    if ctx.prof_active {
        let missing_mech = meta.mech_req != 0 && (meta.mech_req & !ctx.owned_mech) != 0;
        if nd.kind == NodeKind::Keystone {
            if ctx.boost_synergy_ks && opened_keystones == 0 {
                let boost = cfg.kind_scores[3] * cfg.focus_weight * 1.25;
                if s < boost {
                    s = boost;
                }
            }
        } else if nd.kind == NodeKind::Notable {
            if missing_mech {
                s = if nd.cap == Some(16) || nd.cap == Some(17) {
                    s * 0.02 - 2.0
                } else {
                    s * 0.02 - 20.0
                };
            } else if ctx.has_build_arts && !meta.smods.is_empty() {
                let (matched, dead) = count_smods(&meta.smods, ctx.prof);
                if dead > 0 && matched == 0 {
                    s = s * 0.02 - 20.0;
                } else if dead > 0 {
                    s = s * 0.10 - 12.0;
                } else if matched > 0 {
                    s *= 1.5;
                }
            }
        } else if nd.kind == NodeKind::Small {
            if (meta.stat_flags & ctx.closed_nstat) != 0 {
                s = s * 0.01 - 25.0;
            } else if missing_mech {
                s = s * 0.01 - 20.0;
            } else if ctx.has_build_arts && !meta.smods.is_empty() {
                let (matched, dead) = count_smods(&meta.smods, ctx.prof);
                if dead > 0 && matched == 0 {
                    s = s * 0.10 - 6.0;
                } else if dead > 0 {
                    s = s * 0.25 - 2.0;
                } else if matched > 0 {
                    s *= 1.25;
                }
            }
        }
    }
    // Unconditional jitter draw per pushed node preserves RNG parity even at jitter == 0.0.
    s + f64::from(rng.randf()) * cfg.score_jitter
}

fn count_smods(smods: &[(u32, bool)], prof: &AllocProfile) -> (u32, u32) {
    let mut matched = 0_u32;
    let mut dead = 0_u32;
    for &(req, is_atk) in smods {
        if prof.smod_matches(req, is_atk) {
            matched += 1;
        } else {
            dead += 1;
        }
    }
    (matched, dead)
}

pub(crate) fn grant_cap_local(
    cap_id: u32,
    held_mask: &mut u64,
    held_high: &mut Vec<u32>,
    record: bool,
    new_caps: &mut Vec<u32>,
) {
    if cap_id == 0 {
        return;
    }
    if cap_id < 64 {
        let bit = 1_u64 << cap_id;
        if (*held_mask & bit) == 0 {
            *held_mask |= bit;
            if record {
                new_caps.push(cap_id);
            }
        }
    } else if !held_high.contains(&cap_id) {
        held_high.push(cap_id);
        if record {
            new_caps.push(cap_id);
        }
    }
}

pub(crate) fn build_node_alloc_meta(graph: &DaoDoGraph) -> Vec<NodeAllocMeta> {
    let mut out = Vec::with_capacity(graph.nodes.len());
    for nd in &graph.nodes {
        let mut focus_tags = Vec::new();
        if let Some(area) = graph.areas.get(nd.area_idx as usize) {
            if !area.id0.is_empty() && !focus_tags.contains(&area.id0) {
                focus_tags.push(area.id0.clone());
            }
            if !area.id1.is_empty() && !focus_tags.contains(&area.id1) {
                focus_tags.push(area.id1.clone());
            }
            if area.kind == AreaKind::Chaos && !focus_tags.iter().any(|t| t == CHAOS_ELEMENT) {
                focus_tags.push(CHAOS_ELEMENT.to_owned());
            }
        }
        for (gel, _) in &nd.grants {
            if !focus_tags.contains(gel) {
                focus_tags.push(gel.clone());
            }
        }
        let mut mech_req = 0_u8;
        let mut stat_flags = 0_u8;
        let mut smods = Vec::new();
        for m in &nd.mods {
            if m.stat.is_empty() {
                continue;
            }
            if m.value > 0.0 {
                if m.stat == "block_rating" || m.stat == "block_pct" {
                    stat_flags |= NSTAT_BLOCK;
                } else if m.stat == "evade_pct" {
                    stat_flags |= NSTAT_EVADE;
                } else if m.stat == "crit_chance_pct" || m.stat == "crit_damage_pct" {
                    stat_flags |= NSTAT_CRIT;
                } else if WARD_BONUS_STATS.contains(&m.stat.as_str())
                    || m.stat == "ward_efficiency_pct"
                    || m.stat == "ward_resist_pct"
                {
                    stat_flags |= NSTAT_WARD;
                } else if m.stat == "healing_pct" || m.stat == "healing_taken_pct" {
                    stat_flags |= NSTAT_HEAL;
                } else if m.stat == "art_speed_pct" {
                    stat_flags |= NSTAT_ART_SPEED;
                }
            }
            if m.stat.starts_with("companion_") {
                mech_req |= MECH_COMPANION;
            } else if m.stat == "healing_pct" {
                mech_req |= MECH_HEAL;
            } else if m.stat == "curse_effect_pct" {
                mech_req |= MECH_CURSE;
            } else if m.stat == "status_duration_pct" {
                mech_req |= MECH_STATUS;
            } else if WARD_BONUS_STATS.contains(&m.stat.as_str()) {
                mech_req |= MECH_WARD;
            } else if m.stat == "reserve_eff_pct" {
                mech_req |= MECH_RESERVE;
            }
            for sc in &m.scope {
                let low = sc.trim().to_ascii_lowercase();
                if low == "companion" || low == "summon" || low == "creature" {
                    mech_req |= MECH_COMPANION;
                } else if low == "curse" {
                    mech_req |= MECH_CURSE;
                }
            }
            if !m.scope.is_empty()
                && !DEFENSIVE_SCOPED_STATS.contains(&m.stat.as_str())
                && !OUT_OF_FIGHT_STATS.contains(&m.stat.as_str())
            {
                let req_mask = compute_smod_req_mask(&m.stat, &m.scope);
                if req_mask != 0 {
                    smods.push((req_mask, m.stat == "attack_pct" && m.value > 0.0));
                }
            }
        }
        if nd.kind == NodeKind::Notable && nd.mods.is_empty() && nd.effect.is_none() {
            let cap_v = nd.cap.unwrap_or(0);
            if cap_v == 0 || cap_v == 5 || cap_v == 22 {
                stat_flags |= NSTAT_EMPTY_NOTABLE;
            }
        }
        let ks = if nd.kind == NodeKind::Keystone {
            let short = base_effect_name(nd.effect.as_deref().unwrap_or(&nd.name));
            classify_keystone(short)
        } else {
            KeystoneRule::default()
        };
        out.push(NodeAllocMeta {
            focus_tags,
            mech_req,
            stat_flags,
            smods,
            ks_flags: ks.ks_flags,
            ks_forbid_prof: ks.ks_forbid_prof,
            ks_req_prof: ks.ks_req_prof,
            ks_forbid_el: ks.ks_forbid_el,
            ks_req_el: ks.ks_req_el,
            ks_req_tag: ks.ks_req_tag,
        });
    }
    out
}

fn compute_smod_req_mask(stat: &str, scope: &[String]) -> u32 {
    if stat == "convert_pct" {
        let mut mask = 0_u32;
        for sc in scope {
            let low = sc.trim().to_ascii_lowercase();
            if let Some(src) = low.split('>').next() {
                mask |= tag_bit_of(src);
            }
        }
        return mask;
    }
    if stat == "stack_effect_pct" || stat == "stack_duration_pct" {
        let mut has_deb = false;
        let mut has_hoa = false;
        let mut has_moc = false;
        let mut mask = 0_u32;
        for sc in scope {
            let low = sc.trim().to_ascii_lowercase();
            match low.as_str() {
                "debuff" => has_deb = true,
                "hoa" | "fire" => has_hoa = true,
                "moc" | "wood" => has_moc = true,
                _ => {}
            }
            mask |= tag_bit_of(&low);
        }
        if has_deb && has_hoa {
            return TAG_BURN;
        }
        if has_deb && has_moc {
            return TAG_POISON;
        }
        return mask;
    }
    scope.iter().fold(0_u32, |acc, sc| acc | tag_bit_of(sc))
}
