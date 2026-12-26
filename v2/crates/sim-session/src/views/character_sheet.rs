//! Thin delegation layer to `fight_compile_sheet` so character views, combat compile,
//! and workshops share ONE cached 8-phase `StatSheet` builder (`RC505-P1-27`, `RC505-P2-13`).

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::{CongPhapSlotDto, SetBonusDto};
use sim_core::{OrdMap, PlaceId};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::{LinhCan, StatSheet};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::views::fight::fight_compile::fight_compile_extra::{
    resolve_tech_template, tpl_elements,
};
use crate::views::fight::fight_compile::{CompileGraphs, build_full_sheet_with_items};
use crate::views::humanize_stat_or_art_label;

/// Builds a full 8-phase [`StatSheet`] reusing caller-collected `owned_items` and cached graphs.
#[must_use]
pub(crate) fn build_full_character_sheet_with_graphs(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    owned_items: &[ItemRecord],
    graphs: CompileGraphs<'_>,
) -> StatSheet {
    build_full_sheet_with_items(person, db, gd, owned_items, graphs)
}

/// Builds the full list of learned Cong Phap manuals (slotted + unslotted) for `CharacterView`
/// (`IC-05`, `RC5C-P1-01`).
#[must_use]
pub(super) fn build_known_manuals(person: &PersonRecord, gd: &GameData) -> Vec<CongPhapSlotDto> {
    let mut keys: Vec<&String> = person.techniques.keys().collect();
    keys.sort();
    let mut out = Vec::with_capacity(keys.len());
    for key in keys {
        let Some(tech) = person.techniques.get(key) else {
            continue;
        };
        let slot = if person.main_tech.as_deref() == Some(key.as_str()) {
            "main".to_owned()
        } else if person.second_tech.as_deref() == Some(key.as_str()) {
            "second".to_owned()
        } else if let Some(idx) = person.aux_tech.iter().position(|t| t == key) {
            format!("aux:{idx}")
        } else {
            "unslotted".to_owned()
        };
        let tpl = if tech.def.is_none() {
            resolve_tech_template(gd, key, tech)
        } else {
            None
        };
        let name = tech
            .def
            .as_deref()
            .map(|d| d.name.as_str())
            .filter(|s| !s.is_empty())
            .or_else(|| tpl.map(|d| d.name.as_str()).filter(|s| !s.is_empty()))
            .map(str::to_owned)
            .unwrap_or_else(|| humanize_stat_or_art_label(key));
        let layer = tech.layer.or(tech.level).unwrap_or(1).max(0) as u32;
        let elements = tech
            .def
            .as_deref()
            .map(|d| d.names.clone())
            .or_else(|| tpl.map(tpl_elements))
            .unwrap_or_default();
        let tech_kind = tech
            .def
            .as_deref()
            .map(|d| d.tech_kind.as_str())
            .filter(|s| !s.is_empty())
            .or_else(|| tpl.map(|d| d.tech_kind.as_str()).filter(|s| !s.is_empty()))
            .unwrap_or("main")
            .to_owned();
        out.push(CongPhapSlotDto {
            slot,
            tech_id: Some(key.clone()),
            name,
            layer,
            elements,
            tech_kind: Some(tech_kind),
        });
    }
    out
}

/// Computes `(abode_work_density_bonus, land_match_mult)` matching seasonal cultivation rules
/// (`RC5C-P2-01`) without double-counting `tu_linh` formation density already in `StatSheet`.
#[must_use]
pub(super) fn compute_cultivation_land_factors(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    linh_can: &LinhCan,
    at_home: bool,
) -> (f64, f64) {
    let mut abode_work_density = 0.0_f64;
    let cur_place = person
        .location_id
        .as_deref()
        .filter(|s| !s.trim().is_empty())
        .or_else(|| person.home_id.as_deref().filter(|s| !s.trim().is_empty()))
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        .and_then(|lid| db.places.get(lid));

    if at_home {
        let levels = person
            .extras
            .get("abode_work_levels")
            .and_then(Value::as_object);
        let layer1_rec = cur_place
            .and_then(|pl| pl.qi.as_ref())
            .and_then(|q| q.get("layer1"))
            .and_then(|l1| l1.get(&person.id))
            .and_then(Value::as_object);
        let mut work_ids: BTreeSet<String> = BTreeSet::new();
        if let Some(Value::Array(arr)) = person.extras.get("abode_works") {
            for wid in arr.iter().filter_map(Value::as_str) {
                work_ids.insert(wid.to_owned());
            }
        }
        if let Some(lmap) = levels {
            for (wid, lv) in lmap {
                if lv.as_f64().unwrap_or(0.0) > 0.0 {
                    work_ids.insert(wid.clone());
                }
            }
        }
        if let Some(l1) = layer1_rec {
            let src = l1.get("works").and_then(Value::as_object).unwrap_or(l1);
            for (wid, val) in src {
                let lv = val
                    .as_i64()
                    .or_else(|| val.get("level").and_then(Value::as_i64))
                    .unwrap_or(0);
                if lv > 0 {
                    work_ids.insert(wid.clone());
                }
            }
        }
        for wid in work_ids {
            let lv_extra = levels
                .and_then(|m| m.get(&wid))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let lv_l1 = layer1_rec
                .and_then(|r| {
                    r.get("works")
                        .and_then(|w| w.get(&wid))
                        .or_else(|| r.get(&wid))
                })
                .and_then(|v| {
                    v.as_f64()
                        .or_else(|| v.get("level").and_then(Value::as_f64))
                })
                .unwrap_or(0.0);
            let lv = lv_extra.max(lv_l1).max(1.0);
            if let Some(def) = sim_world::provinces::cave_abode::work_def(gd, &wid) {
                if def.get("stat").and_then(DataVal::as_str) == Some("density") {
                    abode_work_density += def
                        .get("per_level")
                        .and_then(DataVal::as_f64)
                        .unwrap_or(0.02)
                        * lv;
                }
            } else if matches!(wid.as_str(), "tended_abode" | "spirit_grove" | "qi_channel") {
                abode_work_density += 0.02 * lv;
            }
        }
    }

    let land_match_mult = cur_place
        .and_then(|pl| pl.qi.as_ref())
        .and_then(|q| {
            q.get("elements")
                .or_else(|| q.get("shares"))
                .and_then(Value::as_object)
        })
        .map_or(1.0, |shares| {
            let total_share: f64 = shares
                .values()
                .filter_map(Value::as_f64)
                .filter(|&v| v > 0.0)
                .sum();
            if total_share <= 1e-9 {
                return 1.0;
            }
            let matched_share: f64 = shares
                .iter()
                .filter_map(|(el, v)| {
                    let s = v.as_f64().filter(|&x| x > 0.0)?;
                    (linh_can.purity(el) > 0.0).then_some(s)
                })
                .sum();
            let ratio = (matched_share / total_share).clamp(0.0, 1.0);
            1.0 + (ratio * 0.15)
        });

    (abode_work_density, land_match_mult)
}

/// Builds active and partial artifact set bonuses over controlled equipped items,
/// deduplicating duplicate copies of the same named piece and honoring `set_bonus_min_pieces`
/// (`RC5C-P2-02`).
pub(super) fn build_set_bonuses(
    gd: &GameData,
    slot_map: &OrdMap<String, String>,
    ctrl_used: Option<&[String]>,
    item_by_id: &OrdMap<String, ItemRecord>,
) -> Vec<SetBonusDto> {
    let mut counts: OrdMap<String, u32> = OrdMap::new();
    let mut seen_iids: BTreeSet<String> = BTreeSet::new();
    let mut seen_named: BTreeSet<String> = BTreeSet::new();
    for (_, iid) in slot_map.iter() {
        if ctrl_used.is_some_and(|used| !used.iter().any(|u| u == iid)) {
            continue;
        }
        if !seen_iids.insert(iid.clone()) {
            continue;
        }
        if let Some(it) = item_by_id.get(iid)
            && crate::views::is_item_not_lost_or_destroyed(it)
            && !it.reserved.unwrap_or(false)
            && !it.consigned.unwrap_or(false)
            && let Some(named) = it.named.as_deref().filter(|s| !s.is_empty())
            && seen_named.insert(named.to_owned())
        {
            for (_, set_key, set_def) in gd.items_sets.sets.iter() {
                if set_def.pieces.iter().any(|p| p == named) {
                    let prev = counts.get(set_key).copied().unwrap_or(0);
                    counts.insert(set_key.to_owned(), prev.saturating_add(1));
                }
            }
        }
    }
    let min_pieces = gd.items_sets.set_bonus_min_pieces.max(1);
    let mut out = Vec::new();
    for (set_id, worn) in counts.iter() {
        let Some(def) = gd.items_sets.sets.get_by_key(set_id) else {
            continue;
        };
        for bonus in &def.bonuses {
            let required_pieces = bonus.pieces.max(min_pieces);
            let summary = bonus
                .mods
                .iter()
                .map(|m| format!("{}: {:+.2}", m.stat, m.value))
                .collect();
            out.push(SetBonusDto {
                set_id: set_id.clone(),
                set_name: def.name.clone(),
                worn_pieces: *worn,
                required_pieces,
                active: *worn >= required_pieces,
                summary,
            });
        }
    }
    out
}
