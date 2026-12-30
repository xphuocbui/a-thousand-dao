//! Live `ProvinceDetail` builder split from `views/world.rs` (`<= 780` LOC, `RC15-5C-10`,
//! `RC15-5C-15`, `IC-W15-M4-05`).

use serde_json::Value;
use sim_api::view_world::{ProvinceGoodOutputDto, ProvinceIncomingTravelerDto};
use sim_api::{
    GreatProjectSummaryDto, ProvinceBuildableDto, ProvinceBuildingDto, ProvinceDetailView,
    ProvincePlaceDto,
};
use sim_core::{Breakdown, PlaceId, ProvinceId};
use sim_data::{DataVal, GameData};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};
use sim_world::provinces::buildings::province_payer_sect;
use sim_world::provinces::great_projects::{compute_gp_use_fee, paying_sect, rec_owner_player_id};
use sim_world::provinces::{
    province_infra_surcharge_mult, province_infra_usage, province_is_coastal,
    province_is_infra_overloaded,
};

use super::super::{is_place_visible, len_u32, parse_tile, sect_name};

pub(super) struct ParsedProvBuilding {
    pub(super) kind: String,
    pub(super) level: i32,
    pub(super) ruined: bool,
    pub(super) state: Option<String>,
    pub(super) saved_lt: Option<f64>,
    pub(super) due_lt: Option<f64>,
}

fn parse_building_entry(key_hint: Option<&str>, v: &Value) -> Option<ParsedProvBuilding> {
    let kind = v
        .get("kind")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            key_hint
                .map(|k| k.split('#').next().unwrap_or(k).trim())
                .filter(|s| !s.is_empty())
        })?;
    let state = v.get("state").and_then(Value::as_str).map(str::to_owned);
    let ruined = v.get("ruined").and_then(Value::as_bool).unwrap_or(false)
        || matches!(state.as_deref(), Some("ruined" | "cancelled"));
    let raw_lv = v
        .as_i64()
        .or_else(|| v.get("level").and_then(Value::as_i64))
        .unwrap_or(i64::from(state.as_deref() != Some("building")));
    Some(ParsedProvBuilding {
        kind: kind.to_owned(),
        level: if ruined { 0 } else { raw_lv as i32 },
        ruined,
        state,
        saved_lt: v
            .get("saved")
            .or_else(|| v.get("saved_lt"))
            .and_then(Value::as_f64),
        due_lt: v
            .get("cost")
            .or_else(|| v.get("due_lt"))
            .and_then(Value::as_f64),
    })
}

pub(super) fn parse_province_buildings(prov: &sim_data::ProvinceRecord) -> Vec<ParsedProvBuilding> {
    match prov.buildings.as_ref() {
        Some(Value::Object(obj)) => obj
            .iter()
            .filter_map(|(k, v)| parse_building_entry(Some(k.as_str()), v))
            .collect(),
        Some(Value::Array(arr)) => arr
            .iter()
            .filter_map(|v| parse_building_entry(None, v))
            .collect(),
        _ => Vec::new(),
    }
}

pub(super) fn province_owner_sect_id(
    prov: &sim_data::ProvinceRecord,
    db: &WorldDb,
) -> Option<String> {
    if let Some(sid) = province_payer_sect(db, prov) {
        return Some(sid.to_string());
    }
    let seat = prov
        .seat_place
        .as_deref()
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        .and_then(|id| db.places.get(id));
    let reg = prov
        .region_id
        .parse()
        .ok()
        .and_then(|rid| db.regions.get(rid));
    let str_opt = |v: Option<&Value>| {
        v.and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    };
    seat.and_then(|p| str_opt(p.holder.as_ref()))
        .or_else(|| seat.and_then(|p| str_opt(p.territory.as_ref())))
        .or_else(|| seat.and_then(|p| p.sect_id.clone().filter(|s| !s.is_empty())))
        .or_else(|| reg.and_then(|r| str_opt(r.holder.as_ref())))
}

/// Builds a live [`ProvinceDetailView`] backed by `WorldDb::provinces`, `places`, and `great_projects`.
#[must_use]
pub fn build_province_detail(province_id: &str, db: &WorldDb) -> Option<ProvinceDetailView> {
    build_province_detail_for_data(province_id, None, true, db, None)
}

/// Builds a live [`ProvinceDetailView`] gating hidden & undiscovered places, Great Projects, and the
/// seat (`RC14-5C-01`, `RC15-5C-10`), reading `prov.buildings` by entry `.kind` + legacy array
/// fallback (`RC14-5C-26`), and emitting canonical building kinds as IDs (`IC-W15-M4-05`).
#[must_use]
pub fn build_province_detail_for(
    province_id: &str,
    session: Option<&SessionState>,
    is_observer: bool,
    db: &WorldDb,
) -> Option<ProvinceDetailView> {
    build_province_detail_for_data(province_id, session, is_observer, db, None)
}

/// Builds a live [`ProvinceDetailView`] enriched with `gd.province_buildings` Lv 0->1 buildable
/// options (`IC-W16-M1-10`, `RC16-5C-30`).
#[must_use]
pub fn build_province_detail_for_data(
    province_id: &str,
    session: Option<&SessionState>,
    is_observer: bool,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> Option<ProvinceDetailView> {
    let vid = parse_prefixed_id::<ProvinceId>("v", province_id.trim()).or_else(|| {
        province_id
            .trim()
            .parse::<u32>()
            .ok()
            .and_then(ProvinceId::from_u32)
    })?;
    let prov = db.provinces.get(vid)?;
    let visible = |p: &sim_data::PlaceRecord| is_place_visible(p, session, db, is_observer);
    let seat_place = prov
        .seat_place
        .as_deref()
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        .and_then(|id| db.places.get(id));
    let seat_visible = seat_place.is_some_and(visible);
    let region = prov
        .region_id
        .parse()
        .ok()
        .and_then(|rid| db.regions.get(rid));
    let owner_sect_id = province_owner_sect_id(prov, db);
    let owner_sect_name = sect_name(db, owner_sect_id.as_deref());
    let seat_tile = seat_place
        .filter(|_| seat_visible)
        .and_then(|p| parse_tile(p.tile.as_ref()));

    let places: Vec<ProvincePlaceDto> = prov
        .places
        .iter()
        .filter_map(|ps| parse_prefixed_id::<PlaceId>("l", ps))
        .filter_map(|lid| db.places.get(lid).map(|p| (lid, p)))
        .filter(|(_, p)| visible(p))
        .map(|(lid, p)| {
            let great_project_id = db.great_projects.contains_key(&p.id).then(|| p.id.clone());
            ProvincePlaceDto {
                id: p.id.clone(),
                name: p.name.clone(),
                kind: p.kind.clone().unwrap_or_default(),
                tile: parse_tile(p.tile.as_ref()).unwrap_or([0, 0]),
                density: p.density.unwrap_or(0.0),
                danger: p.danger.unwrap_or(0.0),
                has_market: p.market.unwrap_or(false),
                is_famous: p.famous.unwrap_or(false),
                resident_count: len_u32(db.by_place(lid).len()),
                great_project_id,
            }
        })
        .collect();

    let parsed_buildings = parse_province_buildings(prov);
    let buildings: Vec<ProvinceBuildingDto> = parsed_buildings
        .iter()
        .map(|b| ProvinceBuildingDto {
            name: b.kind.replace('_', " "),
            id: b.kind.clone(),
            level: b.level,
            state: b.state.clone(),
            saved_lt: b.saved_lt,
            due_lt: b.due_lt,
        })
        .collect();

    let active_player = (!is_observer)
        .then(|| {
            session
                .and_then(|s| s.player_id.parse::<sim_core::PersonId>().ok())
                .and_then(|pid| db.people.get(pid))
        })
        .flatten();
    let great_projects: Vec<GreatProjectSummaryDto> = db
        .great_projects
        .values()
        .filter(|gp| gp.province_id == prov.id)
        .filter(|gp| {
            parse_prefixed_id::<PlaceId>("l", &gp.place_id)
                .and_then(|lid| db.places.get(lid))
                .is_some_and(visible)
        })
        .map(|gp| {
            let max_stages = gd.map_or(3, |d| {
                sim_world::provinces::great_projects::max_stages_for_kind(d, &gp.kind)
            }) as i32;
            let player_pass_active = active_player.is_some_and(|p| {
                p.gp_access_toggles
                    .as_ref()
                    .or_else(|| p.extras.get("gp_access_toggles"))
                    .and_then(Value::as_object)
                    .and_then(|m| m.get(&gp.place_id))
                    .is_some_and(|v| !matches!(v, Value::Null | Value::Bool(false)))
            });
            let access_fee_lt = active_player
                .and_then(|p| p.id.parse::<sim_core::PersonId>().ok())
                .map(|pid| compute_gp_use_fee(db, gd, gp, pid) as f64);
            let default_public = if rec_owner_player_id(gp).is_some() {
                false
            } else if let Some(h_sid) = paying_sect(db, gp) {
                db.sects
                    .get(h_sid)
                    .and_then(|s| s.dials.as_ref()?.get("openness")?.as_i64())
                    .unwrap_or(2)
                    > 0
            } else {
                true
            };
            GreatProjectSummaryDto {
                id: gp.id.clone(),
                kind: gp.kind.clone(),
                name: gp
                    .custom_name_en
                    .clone()
                    .filter(|s| !s.is_empty())
                    .unwrap_or_else(|| gp.kind.replace('_', " ")),
                stage: gp.stage as i32,
                standing_state: gp.standing_state.clone(),
                pool_lt: gp.pool_lt,
                target_cost_lt: gp.target_cost,
                public_access: gp
                    .extras
                    .get("public_access")
                    .or_else(|| gp.extras.get("access_open"))
                    .and_then(Value::as_bool)
                    .unwrap_or(default_public),
                place_id: gp.place_id.clone(),
                owner_player_id: gp.owner_player_id.clone().filter(|s| !s.is_empty()),
                founder_sect_id: gp.founder_sect_id.clone().filter(|s| !s.is_empty()),
                needs_repair: gp.damaged_stage > 0
                    || gp.work_phase == "repair"
                    || (!gp.standing_state.is_empty() && gp.standing_state != "intact"),
                refinement: gp.refinement as i32,
                max_stages,
                seasons_left: gp.seasons_left.max(0) as i32,
                damaged_stage: gp.damaged_stage as i32,
                unpaid_seasons: gp.unpaid_seasons as i32,
                work_phase: (!gp.work_phase.is_empty()).then(|| gp.work_phase.clone()),
                work_mode: (!gp.work_mode.is_empty()).then(|| gp.work_mode.clone()),
                player_pass_active,
                access_fee_lt,
            }
        })
        .collect();

    let slots_used = sim_world::provinces::buildings::building_slots_used(prov).max(0) as u32;
    let slots_cap = sim_world::provinces::buildings::building_slots_cap(prov).max(0) as u32;
    let active_built_kinds: std::collections::BTreeSet<&str> = parsed_buildings
        .iter()
        .filter(|b| !b.ruined && b.state.as_deref() != Some("building") && b.level > 0)
        .map(|b| b.kind.as_str())
        .collect();
    let present_non_cancelled: std::collections::BTreeSet<&str> = parsed_buildings
        .iter()
        .filter(|b| b.state.as_deref() != Some("cancelled"))
        .map(|b| b.kind.as_str())
        .collect();
    let is_coastal = province_is_coastal(prov);
    let infra_val = prov.infra.unwrap_or(0.0);
    let infra_usage = province_infra_usage(prov);
    let infra_overloaded = province_is_infra_overloaded(prov);
    let infra_surcharge_mult = province_infra_surcharge_mult(prov);
    let has_water = prov.river_tiles.unwrap_or(0) > 0 || is_coastal;
    let owner_sid = province_payer_sect(db, prov);
    let sect_eco = sim_world::sects::economy::sect_economy_config_current();
    let buildable_kinds: Vec<ProvinceBuildableDto> = gd
        .map(|data| {
            sim_world::provinces::buildings::init_building_config_from_gd(data);
            data.province_buildings
                .kinds
                .iter()
                .filter(|(kind_id, kval)| {
                    kval.get("live").and_then(DataVal::as_bool) != Some(false)
                        && !present_non_cancelled.contains(kind_id.as_str())
                })
                .map(|(kind_id, kval)| {
                    let name = kval
                        .get("name")
                        .and_then(DataVal::as_str)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                        .unwrap_or_else(|| kind_id.replace('_', " "));
                    let track = kval.get("track").and_then(DataVal::as_str).unwrap_or("");
                    let base_cost_lt = if let Some(sid) = owner_sid {
                        let free = i64::from(sim_world::sects::works::free_level(
                            &sect_eco, db, sid, track,
                        ));
                        sim_world::provinces::buildings::building_cost_with_free(kind_id, 1, free)
                            .max(50.0)
                    } else {
                        kval.get("cost")
                            .or_else(|| kval.get("base_cost"))
                            .or_else(|| kval.get("cost_lt"))
                            .and_then(DataVal::as_f64)
                            .unwrap_or(200.0)
                    };
                    let cost_lt = (base_cost_lt * infra_surcharge_mult).round();
                    let prereq = kval
                        .get("needs")
                        .or_else(|| kval.get("prereq"))
                        .and_then(DataVal::as_str)
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned);
                    let prereq_met = match prereq.as_deref() {
                        None => true,
                        Some("water") => has_water,
                        Some(req_kind) => active_built_kinds.contains(req_kind),
                    };
                    ProvinceBuildableDto {
                        id: kind_id.clone(),
                        name,
                        cost_lt,
                        prereq,
                        prereq_met,
                        can_build: prereq_met && slots_used < slots_cap,
                    }
                })
                .collect()
        })
        .unwrap_or_default();

    let (qi_density, _) = crate::views::map_snapshot::province_qi_and_market(db, prov, seat_place);
    let dev = prov
        .extras
        .get("development")
        .or_else(|| prov.extras.get("dev"))
        .and_then(Value::as_f64)
        .unwrap_or_else(|| prov.infra.unwrap_or(0.0));
    let pop_cap = prov.capacity.unwrap_or(0.0);
    let access_pct = (prov.access.unwrap_or(1.0) * 100.0).clamp(0.0, 100.0);
    let upkeep_lt = prov
        .extras
        .get("upkeep")
        .or_else(|| prov.extras.get("upkeep_lt"))
        .and_then(Value::as_f64)
        .unwrap_or_else(|| {
            buildings
                .iter()
                .map(|b| (b.level.max(0) as f64) * 5.0)
                .sum()
        });
    let mut states = Vec::new();
    if let Some(st_map) = prov.states.as_ref().and_then(Value::as_object) {
        for (k, v) in st_map {
            if v.as_bool() == Some(true) || v.as_f64().is_some_and(|n| n > 0.0) {
                states.push(k.clone());
            }
        }
    }
    if access_pct < 50.0 && !states.iter().any(|s| s == "under_connected") {
        states.push("under_connected".to_owned());
    }
    let mut good_outputs = Vec::new();
    if let Some(pc) = prov.production_class.as_ref() {
        for (cls, &amt) in pc.iter() {
            if amt > 0.0 {
                let (_, nm) = super::lookup_good_meta(cls, cls, gd, "en");
                good_outputs.push(ProvinceGoodOutputDto {
                    good_id: cls.clone(),
                    name: nm,
                    class_id: cls.clone(),
                    output_units: amt,
                });
            }
        }
    } else if let Some(pv) = prov.production_value.as_ref().and_then(Value::as_object) {
        for (gid, v) in pv {
            let amt = v.as_f64().unwrap_or(0.0);
            if amt > 0.0 {
                let (_, nm) = super::lookup_good_meta(gid, gid, gd, "en");
                good_outputs.push(ProvinceGoodOutputDto {
                    good_id: gid.clone(),
                    name: nm,
                    class_id: gid.clone(),
                    output_units: amt,
                });
            }
        }
    }
    let prov_place_set: std::collections::BTreeSet<&str> =
        prov.places.iter().map(String::as_str).collect();
    let abs_s = session.map_or(0, |s| super::super::resolve_abs_season(s, db));
    let mut incoming_travelers = Vec::new();
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if p.is_beast {
            continue;
        }
        let Some(tr) = p
            .agent
            .as_ref()
            .and_then(|a| a.get("travel"))
            .and_then(Value::as_object)
        else {
            continue;
        };
        let dest = tr
            .get("dest")
            .or_else(|| tr.get("dest_id"))
            .or_else(|| tr.get("to"))
            .and_then(Value::as_str)
            .unwrap_or("");
        if dest.is_empty() || !prov_place_set.contains(dest) {
            continue;
        }
        let seen = is_observer
            || session.is_some_and(|s| {
                crate::views::map_snapshot::can_see_npc_agency(p, s, db, gd, abs_s)
            });
        if !seen {
            continue;
        }
        let eta = tr
            .get("eta")
            .or_else(|| tr.get("seasons_left"))
            .and_then(Value::as_u64)
            .map(|n| n as u32);
        incoming_travelers.push(ProvinceIncomingTravelerDto {
            person_id: p.id.clone(),
            name: p.name.clone(),
            realm_index: p.realm_index as i32,
            dest_place_id: Some(dest.to_owned()),
            eta_seasons: eta,
        });
        if incoming_travelers.len() >= 30 {
            break;
        }
    }
    let market_id = {
        let mk = sim_world::economy::world_economy::market_of_region(db, &prov.region_id);
        (!mk.is_empty()).then_some(mk)
    };

    // RC15-5C-15: capacity and infra are separate quantities, never summed into the headline totals.
    let mut bd_pop = Breakdown::new("province.population");
    bd_pop.base("population", prov.population.unwrap_or(0.0));
    let mut bd_tax = Breakdown::new("province.tax_base");
    bd_tax.base("production_total", prov.production_total.unwrap_or(0.0));
    let mut bd_cap = Breakdown::new("province.capacity");
    bd_cap.base("capacity", pop_cap);
    let mut bd_infra = Breakdown::new("province.infra");
    bd_infra.base("infra", prov.infra.unwrap_or(0.0));
    let mut bd_qi = Breakdown::new("province.qi");
    bd_qi.base("qi_density", qi_density);
    let region_name = region.map_or_else(|| prov.region_id.clone(), |r| r.name.clone());

    Some(ProvinceDetailView {
        province_id: prov.id.clone(),
        name: prov.name.clone(),
        region_id: prov.region_id.clone(),
        owner_sect_id,
        owner_sect_name,
        seat_place_id: prov.seat_place.clone().filter(|_| seat_visible),
        seat_tile,
        population: prov.population.unwrap_or(0.0),
        tax_base: prov.production_total.unwrap_or(0.0),
        infra: infra_val,
        infra_usage,
        infra_overloaded,
        infra_surcharge_mult,
        is_coastal,
        places,
        buildings,
        great_projects,
        breakdowns: vec![bd_pop, bd_tax, bd_cap, bd_infra, bd_qi],
        region_name,
        buildable_kinds,
        slots_used,
        slots_cap,
        dev,
        pop_cap,
        access_pct,
        qi_density,
        upkeep_lt,
        states,
        good_outputs,
        incoming_travelers,
        market_id,
    })
}
