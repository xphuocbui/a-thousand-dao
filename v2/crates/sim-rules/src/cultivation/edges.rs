//! Pure progression edges (destiny perks, protagonist breakthrough bonus, NPC edge score).

use sim_core::{Breakdown, gmath};
use sim_data::{DataVal, GameData, PersonRecord};

use crate::character::linh_can::LinhCan;
use crate::character::stat_sheet::{ModKind, ModSource};

/// Returns all perk modifiers granted by `person.perks` from `character_edges.json`.
#[must_use]
pub fn perk_mods(person: &PersonRecord, gd: &GameData) -> Vec<ModSource> {
    if person.perks.is_empty() {
        return Vec::new();
    }
    let Some(perks_list) = gd
        .character_edges
        .sections
        .get("perks")
        .and_then(DataVal::as_list)
    else {
        return Vec::new();
    };
    let mut out = Vec::new();
    for raw_id in &person.perks {
        let val = DataVal::from_json(raw_id);
        let Some(pid) = val.as_str() else {
            continue;
        };
        let Some(pdef) = perks_list
            .iter()
            .find(|p| p.get("id").and_then(DataVal::as_str) == Some(pid))
        else {
            continue;
        };
        let pname = pdef.get("name").and_then(DataVal::as_str).unwrap_or(pid);
        let source = format!("Thiên mệnh: {pname}");
        if let Some(effects) = pdef.get("effects").and_then(DataVal::as_list) {
            for fx in effects {
                if let (Some(stat), Some(v)) = (
                    fx.get("stat").and_then(DataVal::as_str),
                    fx.get("value").and_then(DataVal::as_f64),
                ) {
                    out.push(ModSource::with_kind(source.clone(), stat, v, ModKind::Perk));
                }
            }
        }
    }
    out
}

/// Protagonist gate breakthrough bonus (percentage points) for `realm_index`.
#[must_use]
pub fn protagonist_gate_bonus(gd: &GameData, realm_index: i64) -> f64 {
    if realm_index < 0 {
        return 0.0;
    }
    gd.character_edges
        .sections
        .get("player")
        .and_then(|p| p.get("breakthrough_bonus_by_gate"))
        .and_then(DataVal::as_list)
        .and_then(|list| list.get(realm_index as usize))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0)
}

/// Protagonist edge modifier vector (empty when `protagonist_gate_bonus == 0`).
#[must_use]
pub fn protagonist_mods(person: &PersonRecord, gd: &GameData) -> Vec<ModSource> {
    let bonus = protagonist_gate_bonus(gd, person.realm_index);
    if bonus == 0.0 {
        Vec::new()
    } else {
        vec![ModSource::with_kind(
            "Thiên mệnh: nhân vật chính",
            "breakthrough_chance",
            bonus,
            ModKind::Perk,
        )]
    }
}

/// Fortuitous encounter (`co_duyen`) cap for `realm_index`.
#[must_use]
pub fn co_duyen_limit(gd: &GameData, realm_index: i64) -> i64 {
    if realm_index < 0 {
        return 0;
    }
    gd.character_edges
        .sections
        .get("player")
        .and_then(|p| p.get("co_duyen_per_realm"))
        .and_then(DataVal::as_list)
        .and_then(|list| list.get(realm_index as usize))
        .and_then(DataVal::as_i64)
        .unwrap_or(0)
}

/// Computes an NPC's innate edge score (`0..`) as a [`Breakdown`].
#[must_use]
pub fn npc_edge_score(person: &PersonRecord, gd: &GameData) -> Breakdown {
    let mut b = Breakdown::new("edge_score");
    b.base("no_edge", 0.0);
    let Some(npc_cfg) = gd.character_edges.sections.get("npc") else {
        return b;
    };
    let lc = LinhCan::from_person(person);
    if !lc.elements.is_empty() {
        let sum: f64 = lc.elements.values().copied().sum();
        let avg = sum / (lc.elements.len() as f64);
        if let Some(sr) = npc_cfg.get("strong_root") {
            let p_from = sr
                .get("purity_from")
                .and_then(DataVal::as_f64)
                .unwrap_or(50.0);
            let p_to = sr
                .get("purity_to")
                .and_then(DataVal::as_f64)
                .unwrap_or(100.0);
            let weight = sr.get("weight").and_then(DataVal::as_f64).unwrap_or(0.0);
            let span = p_to - p_from;
            if span > 0.0 {
                let frac = gmath::clamp_f64((avg - p_from) / span, 0.0, 1.0);
                if frac > 0.0 {
                    b.add("strong_root", frac * weight);
                }
            }
            let var_count = lc.variants.len() as f64;
            if var_count > 0.0 {
                let per_v = sr
                    .get("per_variant")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.0);
                let max_v = sr
                    .get("variant_max")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.0);
                b.add("variants", (var_count * per_v).min(max_v));
            }
        }
    }
    if let Some(rank) = person.sect_rank.as_deref()
        && let Some(val) = npc_cfg
            .get("sect_rank")
            .and_then(|sr| sr.get(rank))
            .and_then(DataVal::as_f64)
    {
        b.add("sect_rank", val);
    }
    if let Some(bg) = person.background.as_ref().map(DataVal::from_json)
        && bg.as_str() == Some("rich_family")
        && let Some(w) = npc_cfg
            .get("rich_family")
            .and_then(|rf| rf.get("weight"))
            .and_then(DataVal::as_f64)
    {
        b.add("rich_family", w);
    }
    let blessing_w = npc_cfg
        .get("blessing")
        .and_then(|bl| bl.get("weight"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0);
    if blessing_w != 0.0 {
        let known_perks = gd
            .character_edges
            .sections
            .get("perks")
            .and_then(DataVal::as_list);
        for raw_id in &person.perks {
            let val = DataVal::from_json(raw_id);
            if let Some(pid) = val.as_str() {
                let exists = known_perks.is_none_or(|list| {
                    list.iter()
                        .any(|p| p.get("id").and_then(DataVal::as_str) == Some(pid))
                });
                if exists {
                    b.add("blessing", blessing_w);
                }
            }
        }
    }
    b
}
