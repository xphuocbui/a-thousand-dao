//! Thin delegation layer to `fight_compile_sheet` so character views, combat compile,
//! and workshops share ONE cached 8-phase `StatSheet` builder (`RC505-P1-27`, `RC505-P2-13`).

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::{CongPhapSlotDto, SetBonusDto, TraitRowDto};
use sim_core::{OrdMap, PlaceId};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::{LinhCan, StatSheet};
use sim_state::{WorldDb, parse_prefixed_id};

use super::character_extra::build_cong_phap_slot_dto;
use crate::views::fight::fight_compile::{CompileGraphs, build_full_sheet_with_items};
use crate::views::humanize_stat_or_art_label;
use sim_rules::cultivation::cong_phap::CongPhapConfig;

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
    let lc = LinhCan::from_person(person);
    let cp_cfg = CongPhapConfig::from_game_data(gd);
    let mut keys: Vec<&String> = person.techniques.keys().collect();
    keys.sort();
    let mut out = Vec::with_capacity(keys.len());
    for key in keys {
        let Some(_) = person.techniques.get(key) else {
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
        out.push(build_cong_phap_slot_dto(
            &slot,
            Some(key.as_str()),
            person,
            gd,
            &lc,
            &cp_cfg,
        ));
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

    let _ = linh_can;
    // RC16-5C-15 & IC-W16-M3-INT-02: delegate land-match multiplier directly to canonical
    // Formula A (`ticker::helpers::compute_land_match_mult`).
    let land_match_mult = cur_place.map_or(1.0, |pl| {
        crate::ticker::helpers::compute_land_match_mult(person, gd, pl)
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
    item_by_id: &OrdMap<&str, &ItemRecord>,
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
        if let Some(it) = item_by_id.get(iid.as_str()).copied()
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

/// Builds character trait rows including `tier` and `summary` from `traits.json`.
#[must_use]
pub(super) fn build_traits(person: &PersonRecord, gd: &GameData) -> Vec<TraitRowDto> {
    let mut out = Vec::new();
    let push_trait =
        |dst: &mut Vec<TraitRowDto>, cat: &str, tid: &str, explicit_tier: Option<i32>| {
            if tid.is_empty() || dst.iter().any(|existing| existing.id == tid) {
                return;
            }
            let def_opt = gd
                .traits
                .get_by_key(&format!("{cat}:{tid}"))
                .or_else(|| gd.traits.get_by_key(tid))
                .or_else(|| {
                    gd.traits
                        .iter()
                        .find(|(_, _, d)| d.id == tid)
                        .map(|(_, _, d)| d)
                });
            if let Some(def) = def_opt {
                let tier = explicit_tier.or_else(|| {
                    def.fields
                        .get("grade")
                        .or_else(|| def.fields.get("tier"))
                        .and_then(DataVal::as_i64)
                        .map(|v| v as i32)
                });
                let summary = trait_summary_from_def(def);
                dst.push(TraitRowDto {
                    id: def.id.clone(),
                    category: def.category.clone(),
                    name: def.name.clone(),
                    tier,
                    summary,
                });
            } else {
                dst.push(TraitRowDto {
                    id: tid.to_owned(),
                    category: cat.to_owned(),
                    name: humanize_stat_or_art_label(tid),
                    tier: explicit_tier,
                    summary: None,
                });
            }
        };
    if let Some(nt) = person.npc_traits.as_ref() {
        for tid in &nt.personality {
            push_trait(&mut out, "personality", tid, None);
        }
        for (cat, opt) in [
            ("calling", nt.calling.as_deref()),
            ("upbringing", nt.upbringing.as_deref()),
            ("lifestyle", nt.lifestyle.as_deref()),
        ] {
            if let Some(tid) = opt {
                push_trait(&mut out, cat, tid, None);
            }
        }
        for tid in &nt.fate {
            push_trait(&mut out, "fate", tid, None);
        }
        for tid in &nt.path {
            push_trait(&mut out, "path", tid, None);
        }
        for tid in &nt.health {
            push_trait(&mut out, "health", tid, None);
        }
        for g in &nt.gained {
            push_trait(&mut out, "gained", &g.id, None);
        }
        for t in &nt.talent {
            push_trait(&mut out, "talent", &t.id, Some(t.tier as i32));
        }
        if let Some(c) = nt.coping.as_ref() {
            push_trait(&mut out, "coping", &c.id, None);
        }
    }
    for v in &person.traits {
        if let Some(tid) = v.as_str() {
            push_trait(&mut out, "trait", tid, None);
        }
    }
    out
}

fn trait_summary_from_def(def: &sim_data::TraitDef) -> Option<String> {
    if let Some(m) = def
        .fields
        .get("meaning")
        .or_else(|| def.fields.get("desc"))
        .and_then(DataVal::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        return Some(m.to_owned());
    }
    let mut parts = Vec::new();
    for entry in def.boon.iter().chain(&def.cost).chain(&def.rows) {
        if let Some(stat) = entry.get("stat").and_then(DataVal::as_str)
            && let Some(val) = entry.get("value").and_then(DataVal::as_f64)
        {
            let lbl = humanize_stat_or_art_label(stat);
            let unit = if stat.ends_with("_pct") || stat.ends_with("_chance") {
                "%"
            } else {
                ""
            };
            parts.push(format!("{lbl} {val:+.0}{unit}"));
        }
        if parts.len() >= 3 {
            break;
        }
    }
    (!parts.is_empty()).then(|| parts.join(" · "))
}
