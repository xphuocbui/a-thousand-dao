//! Live read-only view builders for Abode, Auction, Refining, Talismans, Beasts, Barter, Economy, and Place.

#[path = "craft_abode_auction.rs"]
mod craft_abode_auction;
#[path = "craft_abode_beasts.rs"]
mod craft_abode_beasts;
#[cfg(test)]
#[path = "craft_char_w13_tests.rs"]
mod craft_char_w13_tests;
#[path = "craft_abode_extra.rs"]
mod extra;
#[path = "craft_abode_upkeep.rs"]
mod upkeep;
#[path = "craft_abode_works.rs"]
mod works_catalog;
#[path = "craft_abode_workshop.rs"]
mod workshop;

pub use craft_abode_auction::*;
pub(crate) use craft_abode_beasts::compute_beast_and_colony_caps;
pub use craft_abode_beasts::{
    build_beasts_detail, build_beasts_detail_indexed, build_beasts_detail_with_data,
    build_beasts_detail_with_graphs, build_beasts_detail_with_locale,
};
pub use extra::{
    build_barter_detail, build_barter_detail_for, build_economy_detail, build_economy_detail_for,
    build_economy_detail_for_host, build_place_detail, build_place_detail_for,
    build_place_detail_with_data,
};
pub use workshop::{
    build_refining_detail, build_refining_detail_with_graphs, build_talisman_detail,
    build_talisman_detail_with_graphs,
};

use serde_json::Value;
use sim_api::{AbodeDetailView, AbodePlotDto};
use sim_core::PlaceId;
use sim_data::{DataVal, GameData, ItemRecord};
use sim_rules::character::{field_plots, linh_can::LinhCan};
use sim_state::{Holder, SessionState, WorldDb, parse_prefixed_id};

use super::character::build_full_character_sheet_with_graphs;
use super::fight::fight_compile::CompileGraphs;
use super::{item_template_id, json_f64, json_str, resolve_person_id};

/// Float-tolerant herb plot index parser (`0.0` -> `Some(0)`, `-1` -> `None`, `RC16-5C-15`).
fn parse_plot_index(raw: Option<&Value>) -> Option<usize> {
    let v = raw?;
    let idx = v.as_i64().or_else(|| {
        v.as_f64()
            .filter(|f| f.is_finite() && *f >= 0.0 && (*f - f.trunc()).abs() < 1e-9)
            .map(|f| f as i64)
    })?;
    usize::try_from(idx).ok()
}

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
    let real_home_id = person.and_then(|p| {
        p.home_id
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    });
    let place_id = real_home_id
        .clone()
        .or_else(|| slot_place_id.clone())
        .or_else(|| {
            person.and_then(|p| {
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
    let home_place = real_home_id
        .as_deref()
        .and_then(|raw| parse_prefixed_id::<PlaceId>("l", raw))
        .and_then(|lid| db.places.get(lid));
    // RC-W5AR5-08: unify grade resolution with `place.qi["abode"|"residences"]`, keeping
    // `owned_grade` strictly separate from `rented_grade` so `is_rented` / monument gates stay exact.
    let place_abode_grade = home_place
        .and_then(|pl| pl.qi.as_ref())
        .and_then(|q| q.get("abode"))
        .and_then(|a| a.get("grade"))
        .and_then(Value::as_i64);
    let place_res_grade = person.and_then(|p| {
        home_place
            .and_then(|pl| pl.qi.as_ref())
            .and_then(|q| q.get("residences"))
            .and_then(|r| r.get(&p.id))
            .and_then(|r| r.get("grade"))
            .and_then(Value::as_i64)
    });
    let owned_grade = place_abode_grade
        .unwrap_or(0)
        .max(person.and_then(|p| p.abode_grade).unwrap_or(0));
    let rented_grade = place_res_grade.unwrap_or(0).max(
        person
            .and_then(|p| p.extras.get("residence_grade"))
            .and_then(Value::as_i64)
            .unwrap_or(0),
    );
    let grade = owned_grade.max(rented_grade);
    let owned_items: Vec<ItemRecord> = person.map_or_else(Vec::new, |p| {
        db.items_by_owner(&p.id)
            .iter()
            .filter_map(|&i| db.items.get(i))
            .filter(|it| crate::views::is_item_not_lost_or_destroyed(it))
            .cloned()
            .collect()
    });
    let sheet_opt = match (person, gd) {
        (Some(p), Some(d)) => Some(build_full_character_sheet_with_graphs(
            p,
            db,
            d,
            &owned_items,
            graphs,
        )),
        _ => None,
    };
    let qi_density = match (person, gd, sheet_opt.as_ref()) {
        (Some(p), Some(d), Some(sh)) => {
            crate::actions::land_density::stacked_density_at(db, d, p, sh, place_id.as_deref())
        }
        _ => place
            .and_then(|pl| {
                pl.qi
                    .as_ref()
                    .and_then(|q| q.get("land_density"))
                    .and_then(Value::as_f64)
                    .or(pl.density)
            })
            .unwrap_or(1.0),
    };
    let plot_count = match (person, gd, sheet_opt.as_ref()) {
        (Some(p), Some(d), Some(sh)) => {
            let base = d
                .session_actions
                .sections
                .get("field")
                .and_then(|f| f.get("base_plots"))
                .and_then(DataVal::as_i64)
                .unwrap_or(3);
            field_plots(&LinhCan::from_person(p), d, sh, base)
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
            parse_plot_index(it.plot.as_ref()).map(|i| (i, it))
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
                let hid = item_template_id(it).map(str::to_owned);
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

    let eff_grade = grade.max(1);
    let works_summary =
        works_catalog::build_abode_works_and_formations(person, place, gd, eff_grade);
    let highest_next_lv = works_summary.highest_next_lv;
    let works = works_summary.works;
    let array_level = person
        .and_then(|p| p.formations.as_ref())
        .and_then(|v| v.get("tu_linh"))
        .and_then(|v| {
            v.as_i64()
                .or_else(|| v.get("level").and_then(Value::as_i64))
        })
        .unwrap_or(0) as i32;

    // RC18-5C-10 (`IC-W18-M3-03`): gate `known_herbs` by v1 `seed_rarity_by_realm` catalog.
    let known_herbs: Vec<String> = if let Some(data) = gd
        && !data.items_herbs.herbs.is_empty()
    {
        let seed_rarities: Vec<i64> = data
            .session_actions
            .sections
            .get("field")
            .and_then(|f| f.get("seed_rarity_by_realm"))
            .and_then(DataVal::as_list)
            .map(|l| l.iter().filter_map(DataVal::as_i64).collect())
            .unwrap_or_default();
        if let Some(p) = person
            && !seed_rarities.is_empty()
        {
            data.items_herbs
                .herbs
                .iter()
                .filter(|(_, key, _)| {
                    sim_rules::crafting::herbs::herb_def_from_gd(data, key).is_some_and(|hdef| {
                        sim_rules::crafting::herbs::is_seed_allowed_at_realm(
                            &hdef,
                            p.realm_index,
                            &seed_rarities,
                        )
                    })
                })
                .map(|(_, key, _)| key.to_owned())
                .collect()
        } else {
            data.items_herbs
                .herbs
                .iter()
                .map(|(_, key, _)| key.to_owned())
                .collect()
        }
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
    let here = person.is_some_and(|p| place_id.is_some() && p.location_id == place_id);
    let at_real_home =
        person.is_some_and(|p| real_home_id.is_some() && p.location_id == real_home_id);
    // RC-W5AR5-07: scope active personal monument ownership to `real_home_id` and exclude
    // decayed unbuilt idle shells (`stage <= 0 && standing_state == "unbuilt" && work_phase == "idle"`).
    let own_monument = person.and_then(|p| {
        let hid = real_home_id.as_deref()?;
        db.great_projects
            .get(hid)
            .filter(|rec| {
                sim_world::provinces::great_projects::rec_owner_player_id(rec)
                    == Some(p.id.as_str())
                    && !sim_world::provinces::great_projects::is_decayed_unbuilt_idle(rec)
            })
            .map(|rec| (hid, rec))
    });
    let own_monument_id = own_monument.map(|(k, _)| k.to_owned());
    let own_monument_kind = own_monument.map(|(_, r)| r.kind.clone());
    let own_monument_stage = own_monument.map_or(0, |(_, r)| r.stage as i32);
    let own_monument_pool_lt = own_monument.map_or(0.0, |(_, r)| r.pool_lt);
    let own_monument_target_lt = own_monument.map_or(0.0, |(_, r)| {
        (r.target_cost > 0.0)
            .then_some(r.target_cost)
            .or_else(|| r.extras.get("target_lt").and_then(Value::as_f64))
            .or_else(|| {
                gd.map(|d| {
                    sim_world::provinces::great_projects::stage_upgrade_cost(
                        d,
                        &r.kind,
                        r.stage + 1,
                    )
                })
            })
            .unwrap_or(0.0)
    });
    let abode_prov = place.and_then(|pl| pl.province_id.as_deref());
    let abode_reg = place.and_then(|pl| pl.region_id.as_deref());
    let mut nearby_ruins: Vec<String> = db
        .places
        .iter()
        .filter_map(|(_, pl)| {
            if pl.kind.as_deref() != Some("ruin") {
                return None;
            }
            if !super::is_place_visible(pl, Some(session), db, false) {
                return None;
            }
            let same_area = (abode_prov.is_some() && pl.province_id.as_deref() == abode_prov)
                || (abode_prov.is_none()
                    && abode_reg.is_some()
                    && pl.region_id.as_deref() == abode_reg);
            same_area.then(|| pl.id.clone())
        })
        .collect();
    nearby_ruins.sort();
    nearby_ruins.truncate(12);
    let dual_furnace_unlocked =
        person.is_some_and(|p| sim_rules::dao::person_capabilities(p).contains(&10));
    // T-046: align slot_cap strictly to `cave_abode::slots(eff_grade)` (`grade + 1`),
    // matching mutation guards in `abode_works.rs` and `abode_formations.rs`.
    let slot_cap = if has_abode {
        sim_world::provinces::cave_abode::slots(eff_grade).max(1) as u32
    } else {
        0
    };
    let slots_used = pid.map_or(0, |id| {
        crate::actions::abode_beasts::active_home_slot_count(db, id, None).max(0) as u32
    });
    let free_work_level = if has_abode {
        sim_world::provinces::cave_abode::free_level(eff_grade) as i32
    } else {
        0
    };
    let grade_surcharge = sim_world::provinces::cave_abode::cave_abode_config().grade_surcharge;
    let has_own_monument = own_monument_id.is_some();
    let (min_gp_grade, min_gp_density) = gd.map_or((4_i64, 1.5_f64), |data| {
        (
            data.great_projects
                .constants
                .get("abode_min_grade")
                .and_then(DataVal::as_i64)
                .unwrap_or(4),
            data.great_projects
                .constants
                .get("abode_min_density")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.5),
        )
    });
    let home_site_density = home_place.map_or(0.0, |pl| {
        pl.qi
            .as_ref()
            .and_then(|q| q.get("land_density"))
            .and_then(Value::as_f64)
            .or(pl.density)
            .unwrap_or(0.0)
            + sim_world::provinces::cave_abode::home_array_density(pl)
    });
    let site_occupied = real_home_id.as_deref().is_some_and(|hid| {
        db.great_projects
            .get(hid)
            .is_some_and(|r| !sim_world::provinces::great_projects::is_decayed_unbuilt_idle(r))
    });
    let can_commission_monument = has_abode
        && !is_rented
        && is_cave_place
        && !has_own_monument
        && real_home_id.is_some()
        && at_real_home
        && !site_occupied
        && owned_grade >= min_gp_grade
        && home_site_density + 1e-9 >= min_gp_density;
    let active_plant_plan = person
        .and_then(|p| p.extras.get("plant_plan"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let auto_harvest_replant =
        crate::actions::abode_beasts::auto_harvest_replant_enabled(session, person);
    let last_batch = person.and_then(|p| p.extras.get("last_retreat_herb_batch"));
    let last_auto_harvested = last_batch
        .and_then(|b| b.get("harvested"))
        .and_then(Value::as_u64)
        .unwrap_or(0) as u32;
    let last_auto_replanted = last_batch
        .and_then(|b| b.get("replanted"))
        .and_then(Value::as_u64)
        .unwrap_or(0) as u32;
    let upkeep_lt = person
        .and_then(|p| p.extras.get("abode_upkeep_lt").and_then(Value::as_f64))
        .or_else(|| {
            place
                .and_then(|pl| pl.qi.as_ref())
                .and_then(|q| q.get("abode"))
                .and_then(|a| a.get("upkeep_lt"))
                .and_then(Value::as_f64)
        })
        .unwrap_or_else(|| {
            upkeep::compute_real_abode_upkeep_lt(
                db, gd, person, place, eff_grade, has_abode, is_rented,
            )
        });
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
        here,
        own_monument_id,
        own_monument_kind,
        own_monument_stage,
        own_monument_pool_lt,
        own_monument_target_lt,
        nearby_ruins,
        dual_furnace_unlocked,
        dual_furnace_available: Some(dual_furnace_unlocked),
        max_brews: Some(if dual_furnace_unlocked { 2 } else { 1 }),
        slot_cap,
        upkeep_lt,
        slots_used,
        free_work_level,
        grade_surcharge,
        has_own_monument,
        can_commission_monument,
        active_plant_plan,
        auto_harvest_replant,
        last_auto_harvested,
        last_auto_replanted,
    }
}
