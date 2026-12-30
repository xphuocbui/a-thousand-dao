//! Pure diet, pen, upkeep, pack-resonance, and StatSheet helpers split from `craft_abode_beasts.rs` (`<= 780` LOC).

use std::collections::BTreeSet;

use serde_json::Value;
use sim_core::{OrdMap, PlaceId};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::beasts::{
    BeastSlotInput, beast_slots_total_with_closes, colony_slots_total,
};
use sim_rules::character::linh_can::LinhCan;
use sim_rules::character::stat_sheet::StatSheet;
use sim_state::{WorldDb, parse_prefixed_id};

use super::super::super::item_template_id;
use crate::actions::abode_beasts::beasts_colonies::herb_elements_of;
use crate::actions::abode_beasts::{herb_matches_beast_diet, is_beast_feed_material};

pub(super) fn collect_available_feed_items<'a>(
    db: &'a WorldDb,
    owner_key: &str,
) -> Vec<&'a ItemRecord> {
    if owner_key.is_empty() {
        return Vec::new();
    }
    let mut out = Vec::new();
    for iid in db.items_by_owner(owner_key) {
        let Some(it) = db.items.get(*iid) else {
            continue;
        };
        if sim_world::economy::outbound::is_destroyed(it)
            || sim_world::economy::outbound::is_planted_herb(it)
            || it.reserved.unwrap_or(false)
            || it.bound.unwrap_or(false)
            || it.consigned.unwrap_or(false)
            || it.lost.unwrap_or(false)
            || it.qty.unwrap_or(1.0) <= 0.0
            || item_template_id(it) == Some("linh_thach_khoang")
            || it.id == "linh_thach_khoang"
        {
            continue;
        }
        let kind = it.kind.as_deref().unwrap_or("");
        if kind.contains("egg") || kind.contains("brood") {
            continue;
        }
        out.push(it);
    }
    out
}

pub(super) fn beast_diet_feeds(
    gd: Option<&GameData>,
    items: &[&ItemRecord],
    allowed_els: &BTreeSet<String>,
) -> (Vec<String>, Vec<String>) {
    let mut cores = Vec::new();
    let mut herbs = Vec::new();
    for it in items {
        let kind = it.kind.as_deref().unwrap_or("");
        let tpl = item_template_id(it).unwrap_or("");
        if matches!(kind, "material" | "beast_material") {
            if is_beast_feed_material(gd, it, tpl) {
                cores.push(it.id.clone());
            }
        } else if kind == "herb" {
            let h_els = herb_elements_of(gd, tpl, it.element.as_deref());
            if herb_matches_beast_diet(&h_els, allowed_els) {
                herbs.push(it.id.clone());
            }
        }
    }
    (cores, herbs)
}

pub(super) fn colony_diet_feeds(
    gd: Option<&GameData>,
    items: &[&ItemRecord],
    sp_def: Option<&DataVal>,
) -> Vec<String> {
    let diet = sp_def.and_then(|s| s.get("diet"));
    let diet_mats: Vec<&str> = diet
        .and_then(|d| d.get("materials")?.as_list())
        .map(|l| l.iter().filter_map(DataVal::as_str).collect())
        .unwrap_or_default();
    let diet_herb_els: Vec<&str> = diet
        .and_then(|d| d.get("herb_elements")?.as_list())
        .map(|l| l.iter().filter_map(DataVal::as_str).collect())
        .unwrap_or_default();
    let mut mats = Vec::new();
    let mut herbs = Vec::new();
    for it in items {
        let kind = it.kind.as_deref().unwrap_or("");
        let tpl = item_template_id(it).unwrap_or("");
        if matches!(kind, "material" | "beast_material") {
            if !diet_mats.is_empty() && diet_mats.contains(&tpl) {
                mats.push(it.id.clone());
            }
        } else if kind == "herb" && !diet_herb_els.is_empty() {
            let h_els = herb_elements_of(gd, tpl, it.element.as_deref());
            if h_els
                .iter()
                .any(|e| diet_herb_els.iter().any(|d| d.eq_ignore_ascii_case(e)))
            {
                herbs.push(it.id.clone());
            }
        }
    }
    mats.extend(herbs);
    mats
}

pub(crate) fn active_pen_level(db: &WorldDb, person: &PersonRecord) -> i32 {
    if let Some(home_id) = person.home_id.as_deref().filter(|s| !s.is_empty())
        && let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", home_id)
        && let Some(qi) = db.places.get(pl_id).and_then(|p| p.qi.as_ref())
    {
        if sim_world::provinces::is_layer1_work_dormant(
            Some(qi),
            &person.id,
            person.extras.get("dormant_works"),
            "beast_pen",
        ) {
            return 0;
        }
        if let Some(mine) = qi
            .get("layer1")
            .and_then(|l1| l1.get(&person.id))
            .and_then(Value::as_object)
        {
            if let Some(ed) = mine.get("beast_pen") {
                if ed.get("left").and_then(Value::as_bool) == Some(true) {
                    return 0;
                }
                return ed.get("level").and_then(Value::as_i64).unwrap_or(0).max(0) as i32;
            }
            return 0;
        }
    }
    if sim_world::provinces::is_layer1_work_dormant(
        None,
        &person.id,
        person.extras.get("dormant_works"),
        "beast_pen",
    ) {
        return 0;
    }
    person
        .extras
        .get("abode_work_levels")
        .and_then(|w| w.get("beast_pen"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0) as i32
}

pub(super) fn owner_feed_cut(gd: Option<&GameData>, owner: &PersonRecord, pen_level: i32) -> f64 {
    let Some(gd) = gd else {
        return 0.0;
    };
    let cfg = Some(&gd.creatures_linh_thu.config);
    let moc = LinhCan::from_person(owner).purity("moc").max(0.0);
    let has_cb = sim_rules::character::traits::held_traits(owner)
        .iter()
        .any(|(tid, _)| {
            matches!(tid.as_str(), "beast_tamer" | "beast_bonded" | "wild_raised")
                || gd
                    .traits
                    .get_by_key(tid)
                    .and_then(|t| t.fields.get("opens")?.as_list())
                    .is_some_and(|l| l.iter().any(|v| v.as_str() == Some("craft:beasts")))
        });
    let cb = if has_cb {
        cfg_f(cfg, "feed_cut_craft_beasts", 0.20)
    } else {
        0.0
    };
    let raw = (moc * cfg_f(cfg, "feed_cut_moc_per_purity", 0.0025)
        + f64::from(pen_level.max(0)) * cfg_f(cfg, "feed_cut_pen_per_level", 0.03)
        + cb)
        .max(0.0);
    if raw <= 0.0 {
        0.0
    } else {
        cfg_f(cfg, "feed_cut_asym", 0.45) * raw
            / (raw + cfg_f(cfg, "feed_cut_half", 0.45).max(1e-9))
    }
}

pub(super) fn beast_upkeep_lt(
    b_cfg: Option<&OrdMap<String, DataVal>>,
    owner_realm: i64,
    beast_realm: i64,
    feed_cut: f64,
) -> f64 {
    let r = beast_realm.clamp(0, 4) as usize;
    let base = cfg_list_f(
        b_cfg,
        "feed_lt_by_season",
        r,
        [2.0, 10.0, 75.0, 500.0, 3750.0][r],
    );
    let cross = if beast_realm > owner_realm {
        cfg_f(b_cfg, "cross_realm_feed_mult", 2.0)
    } else {
        1.0
    };
    let raw = base * cross * (1.0 - feed_cut);
    let rnd = if beast_realm <= 1 {
        (raw + 0.5).floor()
    } else {
        (raw - 1e-9).ceil()
    };
    rnd.max(1.0)
}

pub(super) fn colony_upkeep_lt(
    i_cfg: Option<&OrdMap<String, DataVal>>,
    owner_realm: i64,
    tier: i64,
    pop: i32,
    mode: &str,
    stone_sub: bool,
    feed_cut: f64,
) -> f64 {
    if mode == "dormant" || pop <= 0 {
        return 0.0;
    }
    let idx = tier.clamp(0, 4) as usize;
    let per_ref = cfg_list_f(
        i_cfg,
        "feed_per_ref",
        idx,
        [3.0, 15.0, 110.0, 750.0, 5500.0][idx],
    );
    let n_ref = cfg_list_f(
        i_cfg,
        "n_ref",
        idx,
        [50.0, 120.0, 300.0, 750.0, 1800.0][idx],
    )
    .max(1.0);
    let cross = if tier > owner_realm {
        cfg_f(i_cfg, "cross_realm_feed_mult", 2.0)
    } else {
        1.0
    };
    let mode_m = if mode == "maintain" {
        cfg_f(i_cfg, "maintain_feed_frac", 0.35)
    } else {
        1.0
    };
    let stone_m = if stone_sub {
        cfg_f(i_cfg, "stone_substitute_mult", 3.5)
    } else {
        1.0
    };
    let raw = per_ref * (f64::from(pop) / n_ref) * cross * mode_m * stone_m * (1.0 - feed_cut);
    (raw - 1e-9).ceil().max(1.0)
}

pub(super) fn has_pack_resonance(
    gd: &GameData,
    col_tier: i64,
    sp_el: &str,
    active_beasts: &[(i64, String)],
) -> bool {
    if sp_el.is_empty() || active_beasts.is_empty() {
        return false;
    }
    let expand = |elem: &str| -> Vec<String> {
        let mut out = vec![elem.to_owned()];
        if let Some(list) = gd
            .creatures_linh_thu
            .config
            .get("variant_constituents")
            .and_then(DataVal::as_map)
            .and_then(|m| m.get(elem))
            .and_then(DataVal::as_list)
        {
            for v in list {
                if let Some(s) = v.as_str().filter(|s| !s.is_empty())
                    && !out.iter().any(|x| x == s)
                {
                    out.push(s.to_owned());
                }
            }
        }
        out
    };
    let sp_set = expand(sp_el);
    let min_r = (col_tier - 1).max(0);
    active_beasts.iter().any(|(b_r, b_el)| {
        *b_r >= min_r
            && !b_el.is_empty()
            && expand(b_el).iter().any(|k| sp_set.iter().any(|s| s == k))
    })
}

/// Computes canonical `(beast_cap, colony_cap)` from the full 8-phase `StatSheet`
/// including Way capstone `max_beasts` closes, `Spirit Garden`, and structural active pen (`RC-W6AR5-01`).
pub(crate) fn compute_beast_and_colony_caps(
    db: &WorldDb,
    p: &PersonRecord,
    gd: &GameData,
    sheet: &StatSheet,
    has_cap16: bool,
) -> (u32, u32) {
    let mastery_level = p
        .skills
        .as_ref()
        .and_then(|m| m.get("ngu_thu"))
        .map_or(0, |s| s.level.max(0));
    let bonus_slots = p
        .extras
        .get("bonus_beast_slots")
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0) as f64;
    let close_max_beasts =
        sim_rules::dao::way_closes::collect_way_close_restrictions(gd, sheet.held_effects())
            .max_beasts;
    let b_cap = beast_slots_total_with_closes(
        gd,
        &BeastSlotInput {
            than_hon_eff: sheet.effective("than_hon", p),
            beast_slots_stat: sheet.total("beast_slots") + bonus_slots,
            has_cap16,
            has_spirit_garden: has_spirit_garden(p, gd, sheet),
        },
        close_max_beasts,
    )
    .max(1) as u32;
    let c_cap =
        colony_slots_total(gd, mastery_level, active_pen_level(db, p) > 0, has_cap16).max(1) as u32;
    (b_cap, c_cap)
}

pub(super) fn has_spirit_garden(p: &PersonRecord, gd: &GameData, sheet: &StatSheet) -> bool {
    if sheet.has_held_effect("Spirit Garden")
        || sheet.has_flag("spirit_garden")
        || p.extras
            .get("has_spirit_garden")
            .and_then(Value::as_bool)
            .unwrap_or(false)
    {
        return true;
    }
    !p.tree_nodes.is_empty()
        && gd.dao_do_map.nodes.iter().any(|nd| {
            p.tree_nodes.contains(&nd.id)
                && nd
                    .effect
                    .as_deref()
                    .is_some_and(|e| e.split(" (").next().unwrap_or(e).trim() == "Spirit Garden")
        })
}

pub(super) fn cfg_f(cfg: Option<&OrdMap<String, DataVal>>, key: &str, fb: f64) -> f64 {
    cfg.and_then(|c| c.get(key)?.as_f64()).unwrap_or(fb)
}

pub(super) fn cfg_list_f(
    cfg: Option<&OrdMap<String, DataVal>>,
    key: &str,
    idx: usize,
    fb: f64,
) -> f64 {
    cfg.and_then(|c| c.get(key)?.as_list()?.get(idx)?.as_f64())
        .unwrap_or(fb)
}

pub(super) fn cfg_list_i(
    cfg: Option<&OrdMap<String, DataVal>>,
    key: &str,
    idx: usize,
    fb: i64,
) -> i64 {
    cfg.and_then(|c| c.get(key)?.as_list()?.get(idx)?.as_i64())
        .unwrap_or(fb)
}

pub(super) fn cfg_f_vec(cfg: Option<&OrdMap<String, DataVal>>, key: &str, fb: &[f64]) -> Vec<f64> {
    cfg.and_then(|c| c.get(key)?.as_list())
        .map(|l| l.iter().filter_map(DataVal::as_f64).collect::<Vec<_>>())
        .filter(|v| !v.is_empty())
        .unwrap_or_else(|| fb.to_vec())
}
