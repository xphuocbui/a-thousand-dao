//! Live read-only view builders for Abode, Auction, Refining, Talismans, Beasts, Barter, Economy, and Place.

#[path = "craft_abode_auction.rs"]
mod craft_abode_auction;
#[cfg(test)]
#[path = "craft_char_w13_tests.rs"]
mod craft_char_w13_tests;
#[path = "craft_abode_extra.rs"]
mod extra;
#[path = "craft_abode_workshop.rs"]
mod workshop;

pub use craft_abode_auction::*;
pub use extra::{
    build_barter_detail, build_barter_detail_for, build_economy_detail, build_place_detail,
    build_place_detail_for,
};
pub use workshop::{
    build_refining_detail, build_refining_detail_with_graphs, build_talisman_detail,
};

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::{
    AbodeDetailView, AbodePlotDto, AbodeWorkDto, BeastDto, BeastsDetailView, InsectColonyDto,
};
use sim_core::{PlaceId, gmath};
use sim_data::{DataVal, GameData, ItemRecord};
use sim_rules::character::{field_plots, linh_can::LinhCan};
use sim_state::{Holder, SessionState, WorldDb, parse_prefixed_id};

use super::character::build_full_character_sheet_with_graphs;
use super::fight::fight_compile::CompileGraphs;
use super::{beast_loyalty, item_template_id, json_f64, json_str, resolve_person_id};

/// Canonical `items_materials.json` material IDs with `resource_kind == "beast"`.
const BEAST_RESOURCE_MATERIAL_IDS: [&str; 7] = [
    "yeu_dan",
    "yeu_cot",
    "yeu_thu_bi",
    "yeu_vuong_cot",
    "hoa_hinh_yeu_dan",
    "yeu_dan_kim",
    "yeu_hon_tinh",
];

/// Builds live [`AbodeDetailView`] from player abode state and hosting place.
#[must_use]
pub fn build_abode_detail(session: &SessionState, db: &WorldDb) -> AbodeDetailView {
    build_abode_detail_with_graphs(session, db, None, CompileGraphs::default())
}

/// Builds live [`AbodeDetailView`] populated with real `gd.map_works`, `gd.cave_abode`,
/// and all 28 `gd.items_herbs` definitions.
#[must_use]
pub fn build_abode_detail_with_data(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> AbodeDetailView {
    build_abode_detail_with_graphs(session, db, gd, CompileGraphs::default())
}

/// Builds live [`AbodeDetailView`] reusing caller-provided cached Dao/Mastery/Way graphs (`RC505-P2-13`).
#[must_use]
pub fn build_abode_detail_with_graphs(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    graphs: CompileGraphs<'_>,
) -> AbodeDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    // Honor rented `extras["residence_grade"]` alongside owned `abode_grade` (`RC505-P1-38`).
    let owned_grade = person.and_then(|p| p.abode_grade).unwrap_or(0);
    let rented_grade = person
        .and_then(|p| p.extras.get("residence_grade"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let grade = owned_grade.max(rented_grade);
    let slot_label = person.and_then(|p| match p.abode_slot.as_ref()? {
        Value::String(s) if !s.trim().is_empty() => Some(s.trim().to_owned()),
        Value::Number(n) => Some(n.to_string()),
        Value::Object(m) => m
            .get("id")
            .or_else(|| m.get("slot"))
            .or_else(|| m.get("label"))
            .or_else(|| m.get("place_id"))
            .and_then(|v| {
                v.as_str()
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
                    .or_else(|| v.as_i64().map(|n| n.to_string()))
            }),
        _ => None,
    });
    let slot_place_id = person.and_then(|p| {
        p.abode_slot
            .as_ref()
            .and_then(Value::as_object)
            .and_then(|m| m.get("place_id").or_else(|| m.get("place")))
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    });
    let place_id = person.and_then(|p| {
        p.home_id
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .or_else(|| slot_place_id.clone())
            .or_else(|| {
                p.location_id
                    .as_deref()
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
            })
    });
    let place = place_id
        .as_deref()
        .and_then(|raw| parse_prefixed_id::<PlaceId>("l", raw))
        .and_then(|lid| db.places.get(lid));
    let qi_density = place
        .and_then(|pl| {
            pl.qi
                .as_ref()
                .and_then(|q| q.get("land_density"))
                .and_then(Value::as_f64)
                .or(pl.density)
        })
        .unwrap_or(1.0);

    let owned_items: Vec<ItemRecord> = person.map_or_else(Vec::new, |p| {
        db.items_by_owner(&p.id)
            .iter()
            .filter_map(|&i| db.items.get(i))
            .filter(|it| crate::views::is_item_not_lost_or_destroyed(it))
            .cloned()
            .collect()
    });
    let plot_count = match (person, gd) {
        (Some(p), Some(d)) => {
            let base = d
                .session_actions
                .sections
                .get("field")
                .and_then(|f| f.get("base_plots"))
                .and_then(DataVal::as_i64)
                .unwrap_or(3);
            let sh = build_full_character_sheet_with_graphs(p, db, d, &owned_items, graphs);
            field_plots(&LinhCan::from_person(p), d, &sh, base)
                .total
                .max(1.0) as usize
        }
        _ => grade.max(0) as usize,
    };
    let item_plots: Vec<(usize, &ItemRecord)> = owned_items
        .iter()
        .filter_map(|it| {
            if it.kind.as_deref() != Some("herb") {
                return None;
            }
            let idx = it.plot.as_ref().and_then(Value::as_i64)?;
            usize::try_from(idx).ok().map(|i| (i, it))
        })
        .collect();
    let saved_plots = person
        .and_then(|p| p.extras.get("herb_plots"))
        .and_then(Value::as_array);
    let max_item_idx = item_plots.iter().map(|(i, _)| i + 1).max().unwrap_or(0);
    let total_plots = plot_count
        .max(max_item_idx)
        .max(saved_plots.map_or(0, Vec::len));
    let plots = (0..total_plots)
        .map(|i| {
            if let Some((_, it)) = item_plots.iter().find(|(pi, _)| *pi == i) {
                let hid = it.template_id.clone().or_else(|| {
                    it.template
                        .as_ref()
                        .and_then(Value::as_str)
                        .map(str::to_owned)
                });
                let hdef = hid
                    .as_deref()
                    .and_then(|k| gd.and_then(|d| d.items_herbs.herbs.get_by_key(k)));
                let age_y = it.age.unwrap_or(0.0);
                let mature_y = hdef.map_or(1.0, |h| h.mature_years.max(0.25));
                AbodePlotDto {
                    plot_index: i as u32,
                    herb_name: hdef.map_or_else(
                        || {
                            it.name
                                .clone()
                                .or_else(|| hid.clone())
                                .unwrap_or_else(|| "Planted Herb".to_owned())
                        },
                        |h| h.name.clone(),
                    ),
                    herb_id: hid,
                    progress: (age_y / mature_y).clamp(0.0, 1.0),
                    seasons_left: ((mature_y - age_y).max(0.0) * 4.0).ceil() as u32,
                    ripe: age_y + 1e-9 >= mature_y,
                }
            } else if let Some(entry) = saved_plots.and_then(|arr| arr.get(i)) {
                let hid = json_str(Some(entry), "herb_id");
                let age = json_f64(Some(entry), "age", 0.0);
                let mature = json_f64(Some(entry), "mature_age", 4.0).max(0.01);
                let hname = hid.as_deref().and_then(|k| {
                    gd.and_then(|d| d.items_herbs.herbs.get_by_key(k))
                        .map(|h| h.name.clone())
                });
                AbodePlotDto {
                    plot_index: i as u32,
                    herb_name: hname
                        .or_else(|| hid.clone())
                        .unwrap_or_else(|| "Planted Herb".to_owned()),
                    herb_id: hid,
                    progress: (age / mature).clamp(0.0, 1.0),
                    // `herb_plots` stores `age` and `mature_age` in seasons already (`S13-06`).
                    seasons_left: (mature - age).max(0.0).ceil() as u32,
                    ripe: age >= mature,
                }
            } else {
                AbodePlotDto {
                    plot_index: i as u32,
                    herb_id: None,
                    herb_name: String::new(),
                    progress: 0.0,
                    seasons_left: 0,
                    ripe: false,
                }
            }
        })
        .collect();

    let built_works = person
        .and_then(|p| p.extras.get("abode_works"))
        .and_then(Value::as_array);
    let work_levels = person
        .and_then(|p| p.extras.get("abode_work_levels"))
        .and_then(Value::as_object);
    // Read v1 `place.qi["layer1"][person_id]` built work levels (`RC05-P2-20`).
    let layer1_rec = person.and_then(|p| {
        place
            .and_then(|pl| pl.qi.as_ref())
            .and_then(|q| q.get("layer1"))
            .and_then(|l1| l1.get(&p.id))
            .and_then(Value::as_object)
    });
    let layer1_level_of = |wid: &str| -> i64 {
        let Some(rec) = layer1_rec else {
            return 0;
        };
        rec.get("works")
            .and_then(|w| w.get(wid))
            .or_else(|| rec.get(wid))
            .and_then(|v| {
                v.as_i64()
                    .or_else(|| v.get("level").and_then(Value::as_i64))
                    .or_else(|| v.as_bool().map(i64::from))
            })
            .unwrap_or(0)
    };
    let has_work = |id: &str| {
        layer1_level_of(id) > 0
            || built_works.is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(id)))
    };
    let work_savings = person
        .and_then(|p| {
            p.extras
                .get("abode_work_savings")
                .or_else(|| p.extras.get("works_saving"))
        })
        .and_then(Value::as_object);
    let saved_lt_of = |wid: &str| -> f64 {
        let from_extra = work_savings
            .and_then(|m| m.get(wid))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let from_l1 = layer1_rec
            .and_then(|rec| {
                rec.get("works")
                    .and_then(|w| w.get(wid))
                    .or_else(|| rec.get(wid))
            })
            .and_then(|v| {
                v.get("saved_lt")
                    .or_else(|| v.get("saving"))
                    .and_then(Value::as_f64)
            })
            .unwrap_or(0.0);
        from_extra.max(from_l1).max(0.0)
    };
    let eff_grade = grade.max(1);
    let mut highest_next_lv = 1_i64;
    let mut works: Vec<AbodeWorkDto> = if let Some(data) = gd
        && !data.map_works.works.is_empty()
    {
        data.map_works
            .works
            .iter()
            .filter(|(_, wval)| wval.get("layer").and_then(DataVal::as_i64) == Some(1))
            .map(|(wid, wval)| {
                let name = wval
                    .get("name")
                    .and_then(DataVal::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or(wid)
                    .to_owned();
                let category = wval
                    .get("category")
                    .or_else(|| wval.get("kind"))
                    .and_then(DataVal::as_str)
                    .unwrap_or("work")
                    .to_owned();
                let cur_lv = work_levels
                    .and_then(|m| m.get(wid))
                    .and_then(Value::as_i64)
                    .unwrap_or(0)
                    .max(layer1_level_of(wid));
                let next_lv = cur_lv + 1;
                highest_next_lv = highest_next_lv.max(next_lv);
                let base_cost = sim_world::provinces::cave_abode::work_cost_lt(data, wid, next_lv)
                    .unwrap_or(300.0 * (eff_grade as f64));
                let mult = sim_world::provinces::cave_abode::price_mult(eff_grade, next_lv);
                let cost_lt = gmath::round(base_cost * mult);
                AbodeWorkDto {
                    work_id: wid.clone(),
                    name,
                    category,
                    built: cur_lv > 0 || has_work(wid),
                    cost_lt,
                    saved_lt: saved_lt_of(wid),
                    level: cur_lv as i32,
                    max_level: 0,
                }
            })
            .collect()
    } else {
        // Valid `map_works.json` layer-1 work IDs when `GameData` is unloaded (`RC5C-P1-04`).
        let fallbacks: [(&str, &str, &str, f64); 6] = [
            ("tended_abode", "Dưỡng động phủ", "permanent", 300.0),
            ("private_spring", "Linh tuyền", "permanent", 300.0),
            ("focus_array", "Tụ nguyên trận", "upkept", 200.0),
            ("earth_fire_furnace", "Địa Hỏa Lò", "upkept", 1000.0),
            ("talisman_altar", "Phù Án", "upkept", 800.0),
            ("beast_pen", "Linh Thú Viên", "upkept", 250.0),
        ];
        fallbacks
            .into_iter()
            .map(|(wid, name, category, base_cost)| {
                let cur_lv = work_levels
                    .and_then(|m| m.get(wid))
                    .and_then(Value::as_i64)
                    .unwrap_or(0)
                    .max(layer1_level_of(wid));
                let next_lv = cur_lv + 1;
                highest_next_lv = highest_next_lv.max(next_lv);
                let mult = sim_world::provinces::cave_abode::price_mult(eff_grade, next_lv);
                AbodeWorkDto {
                    work_id: wid.to_owned(),
                    name: name.to_owned(),
                    category: category.to_owned(),
                    built: cur_lv > 0 || has_work(wid),
                    cost_lt: gmath::round(base_cost * mult),
                    saved_lt: saved_lt_of(wid),
                    level: cur_lv as i32,
                    max_level: 0,
                }
            })
            .collect()
    };
    if let Some(data) = gd {
        let form_map = person
            .and_then(|p| p.formations.as_ref())
            .and_then(Value::as_object);
        // IC-W15-M4-06: exact v1 cap `skill + 1 + cap15.extra_levels` (mirrors `abode_formations.rs`).
        let form_skill_key = data
            .crafting_formations
            .config
            .get("skill")
            .and_then(DataVal::as_str)
            .unwrap_or("tran_phap");
        let form_skill_lv = person
            .and_then(|p| p.skills.as_ref())
            .and_then(|m| m.get(form_skill_key))
            .map_or(0, |s| s.level);
        let form_cap15 =
            if person.is_some_and(|p| sim_rules::dao::person_capabilities(p).contains(&15)) {
                (sim_rules::dao::capability_param_f64(data, 15, "extra_levels", 2.0).round() as i64)
                    .max(1)
            } else {
                0
            };
        let formation_max_level =
            sim_rules::crafting::formations::max_level(form_skill_lv, form_cap15);
        for (_, fid, fdef) in data.crafting_formations.formations.iter() {
            let cur_lv = form_map
                .and_then(|m| m.get(fid))
                .and_then(|v| {
                    v.as_i64()
                        .or_else(|| v.get("level").and_then(Value::as_i64))
                })
                .unwrap_or(0);
            let next_lv = cur_lv + 1;
            highest_next_lv = highest_next_lv.max(next_lv);
            let base = fdef
                .fields
                .get("cost_lt")
                .and_then(DataVal::as_f64)
                .unwrap_or(100.0);
            let growth = fdef
                .fields
                .get("cost_growth")
                .and_then(DataVal::as_f64)
                .unwrap_or(2.5);
            let def_mult = fdef
                .fields
                .get("price_mult")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0)
                .max(0.0);
            let abode_mult = sim_world::provinces::cave_abode::price_mult(eff_grade, next_lv);
            let cost_lt = gmath::round(
                base * def_mult * abode_mult * gmath::pow(growth, cur_lv.max(0) as f64),
            );
            works.push(AbodeWorkDto {
                work_id: fid.to_owned(),
                name: fdef.name.clone(),
                category: "formation".to_owned(),
                built: cur_lv > 0,
                cost_lt,
                saved_lt: saved_lt_of(fid),
                level: cur_lv as i32,
                max_level: formation_max_level as i32,
            });
        }
    }
    let array_level = person
        .and_then(|p| p.formations.as_ref())
        .and_then(|v| v.get("tu_linh"))
        .and_then(|v| {
            v.as_i64()
                .or_else(|| v.get("level").and_then(Value::as_i64))
        })
        .unwrap_or(0) as i32;

    let known_herbs: Vec<String> = if let Some(data) = gd
        && !data.items_herbs.herbs.is_empty()
    {
        data.items_herbs
            .herbs
            .iter()
            .map(|(_, key, _)| key.to_owned())
            .collect()
    } else {
        Vec::new()
    };

    let has_abode = grade > 0 || slot_label.is_some();
    let is_rented = owned_grade <= 0 && (rented_grade > 0 || slot_label.is_some());
    let is_cave_place = place.is_none_or(|pl| {
        pl.kind.is_none()
            || pl
                .kind
                .as_deref()
                .is_some_and(|k| k.is_empty() || k == "abode")
    });
    let can_leave_abode = has_abode
        && !is_rented
        && is_cave_place
        && person
            .is_some_and(|p| p.alive && p.home_id.as_deref().is_some_and(|s| !s.trim().is_empty()));
    let price_mult = if has_abode {
        sim_world::provinces::cave_abode::price_mult(eff_grade, highest_next_lv)
    } else {
        1.0
    };
    let place_name_out = place.map_or_else(
        || {
            if is_rented {
                format!("Rented Residence (Grade {})", rented_grade.max(1))
            } else {
                "Unclaimed Cavern".to_owned()
            }
        },
        |p| p.name.clone(),
    );
    AbodeDetailView {
        has_abode,
        abode_grade: grade as i32,
        abode_slot: slot_label,
        place_id: place_id.clone(),
        place_name: place_name_out,
        qi_density,
        array_level,
        unpaid_seasons: person.and_then(|p| p.abode_unpaid).unwrap_or(0) as i32,
        player_balance: db.ledger.balance(&Holder::Player),
        plots,
        works,
        known_herbs,
        price_mult,
        is_rented,
        can_leave_abode,
    }
}

/// Builds live [`BeastsDetailView`] from owned spirit beasts and insect colonies,
/// filtering locked eggs/broods and restricting `feed_item_ids` to beast cores & matching herbs
/// (`RC5C-P1-12`).
#[must_use]
pub fn build_beasts_detail(session: &SessionState, db: &WorldDb) -> BeastsDetailView {
    build_beasts_detail_with_data(session, db, None)
}

/// Builds live [`BeastsDetailView`] resolving localized insect species names & `tier` (`RC14-5C-38`)
/// and shared canonical beast loyalty (`RC14-5C-39`).
#[must_use]
pub fn build_beasts_detail_with_data(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> BeastsDetailView {
    build_beasts_detail_with_locale(session, db, gd, "")
}

/// Builds live [`BeastsDetailView`] honoring `locale` for localized insect species names
/// (`RC15-5C-33`).
#[must_use]
pub fn build_beasts_detail_with_locale(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> BeastsDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let owner_key = pid.map(|id| id.to_string()).unwrap_or_default();

    let mut beasts = Vec::new();
    let mut beast_elements: BTreeSet<String> = BTreeSet::new();
    for &bid in db.living() {
        let Some(b) = db.people.get(bid) else {
            continue;
        };
        if !b.is_beast || b.owner_id.as_deref() != Some(owner_key.as_str()) {
            continue;
        }
        let is_locked = b.extras.get("reserved").and_then(Value::as_bool) == Some(true)
            || b.extras.get("consigned").and_then(Value::as_bool) == Some(true);
        if is_locked && b.hatched == Some(false) {
            continue;
        }
        if let Some(el) = b
            .extras
            .get("element")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            beast_elements.insert(el.to_ascii_lowercase());
        }
        if let Some(lc) = b
            .linh_can
            .as_ref()
            .and_then(|v| v.get("elements"))
            .and_then(Value::as_object)
        {
            for (el, val) in lc {
                if val.as_f64().unwrap_or(0.0) > 0.0 {
                    beast_elements.insert(el.to_ascii_lowercase());
                }
            }
        }
        beasts.push(BeastDto {
            entity_id: bid.to_string(),
            name: b.name.clone(),
            // Prefer typed `family_id` when `species` is absent (`RC505-P1-38`, `RC505-P1-40`).
            species: b
                .species
                .clone()
                .filter(|s| !s.is_empty())
                .or_else(|| b.family_id.clone().filter(|s| !s.is_empty()))
                .or_else(|| {
                    b.extras
                        .get("family_id")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                })
                .unwrap_or_else(|| "spirit_beast".to_owned()),
            realm_index: b.realm_index as i32,
            hatched: true,
            // Align default `active_in_combat` to `true` matching `fight_companions.rs` (`RC505-P3-08`).
            active_in_combat: b.active_in_combat.unwrap_or(true),
            is_natal: b.is_natal.unwrap_or(false),
            loyalty: beast_loyalty(b),
        });
    }

    let insect_species_map = gd.and_then(|data| {
        data.creatures_linh_trung
            .config
            .get("species")
            .and_then(DataVal::as_map)
    });
    let mut colonies = Vec::new();
    if let Some(arr) = person
        .and_then(|p| p.insect_colonies.as_ref())
        .and_then(Value::as_array)
    {
        for (idx, c) in arr.iter().enumerate() {
            if c.get("reserved").and_then(Value::as_bool) == Some(true)
                || c.get("consigned").and_then(Value::as_bool) == Some(true)
            {
                continue;
            }
            let mode = json_str(Some(c), "mode").unwrap_or_else(|| {
                if c.get("dormant").and_then(Value::as_bool) == Some(true) {
                    "dormant".to_owned()
                } else {
                    "breed".to_owned()
                }
            });
            let deployed =
                if mode == "dormant" || c.get("dormant").and_then(Value::as_bool) == Some(true) {
                    false
                } else if let Some(d) = c.get("deploy_count").and_then(Value::as_i64) {
                    d > 0
                } else {
                    c.get("deployed")
                        .or_else(|| c.get("active"))
                        .and_then(Value::as_bool)
                        .unwrap_or(false)
                };
            let species = json_str(Some(c), "species_id")
                .or_else(|| json_str(Some(c), "species"))
                .or_else(|| json_str(Some(c), "family_id"))
                .unwrap_or_else(|| "spirit_insect".to_owned());
            let catalog_name = insect_species_map
                .and_then(|m| m.get(&species))
                .and_then(|s| {
                    // RC15-5C-33: locale-aware `name_vi` / `name_en` before the generic `name`.
                    let pick =
                        |k: &str| s.get(k).and_then(DataVal::as_str).filter(|v| !v.is_empty());
                    if locale.starts_with("vi") {
                        pick("name_vi").or_else(|| pick("name"))
                    } else {
                        pick("name_en").or_else(|| pick("name"))
                    }
                })
                .map(str::to_owned);
            let name = json_str(Some(c), "name")
                .or(catalog_name)
                .unwrap_or_else(|| format!("Swarm #{}", idx + 1));
            colonies.push(InsectColonyDto {
                colony_id: json_str(Some(c), "id").unwrap_or_else(|| format!("col_{idx}")),
                name,
                species,
                population: c
                    .get("population")
                    .or_else(|| c.get("count"))
                    .and_then(Value::as_i64)
                    .unwrap_or(10) as i32,
                mode,
                deployed,
                stone_substitute: c
                    .get("stone_substitute")
                    .and_then(Value::as_bool)
                    .unwrap_or(false),
                breed_target: c
                    .get("breed_target")
                    .and_then(Value::as_u64)
                    .map(|n| n as u32),
                realm_index: c
                    .get("tier")
                    .or_else(|| c.get("realm_index"))
                    .and_then(Value::as_i64)
                    .map(|n| n as i32),
            });
        }
    }

    let feed_item_ids = if owner_key.is_empty() {
        Vec::new()
    } else {
        // Strictly allow ONLY `resource_kind == "beast"` cores/materials and unplanted
        // matching-element herbs (NEVER non-core ore/pill fallbacks or locked/egg/brood items, `RC5C-P1-12`).
        let mut cores: Vec<String> = Vec::new();
        let mut herbs: Vec<String> = Vec::new();
        for iid in db.items_by_owner(&owner_key) {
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
            let is_beast_resource = it.extras.get("resource_kind").and_then(Value::as_str)
                == Some("beast")
                || item_template_id(it)
                    .is_some_and(|tid| BEAST_RESOURCE_MATERIAL_IDS.contains(&tid));
            if is_beast_resource {
                cores.push(it.id.clone());
            } else if kind == "herb" {
                let herb_el = it
                    .element
                    .as_deref()
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_ascii_lowercase);
                let element_matches = match (beast_elements.is_empty(), herb_el.as_deref()) {
                    (false, Some(el)) => beast_elements.contains(el),
                    (false, None) => false,
                    (true, Some(_)) => true,
                    (true, None) => false,
                };
                if element_matches {
                    herbs.push(it.id.clone());
                }
            }
        }
        cores.extend(herbs);
        cores
    };

    BeastsDetailView {
        beasts,
        colonies,
        feed_item_ids,
    }
}
