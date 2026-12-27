//! Live `ProvinceDetail` builder split from `views/world.rs` (`<= 780` LOC, `RC15-5C-10`,
//! `RC15-5C-15`, `IC-W15-M4-05`).

use serde_json::Value;
use sim_api::{
    GreatProjectSummaryDto, ProvinceBuildableDto, ProvinceBuildingDto, ProvinceDetailView,
    ProvincePlaceDto,
};
use sim_core::{Breakdown, PlaceId, ProvinceId};
use sim_data::{DataVal, GameData};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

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

    let buildings: Vec<ProvinceBuildingDto> = parse_province_buildings(prov)
        .into_iter()
        .map(|b| ProvinceBuildingDto {
            name: b.kind.replace('_', " "),
            id: b.kind,
            level: b.level,
        })
        .collect();

    let great_projects: Vec<GreatProjectSummaryDto> = db
        .great_projects
        .values()
        .filter(|gp| gp.province_id == prov.id)
        .filter(|gp| {
            parse_prefixed_id::<PlaceId>("l", &gp.place_id)
                .and_then(|lid| db.places.get(lid))
                .is_some_and(visible)
        })
        .map(|gp| GreatProjectSummaryDto {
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
                .and_then(Value::as_bool)
                .unwrap_or(true),
            place_id: gp.place_id.clone(),
            owner_player_id: gp.owner_player_id.clone().filter(|s| !s.is_empty()),
            founder_sect_id: gp.founder_sect_id.clone().filter(|s| !s.is_empty()),
            needs_repair: gp.damaged_stage > 0
                || gp.work_phase == "repair"
                || (!gp.standing_state.is_empty() && gp.standing_state != "intact"),
        })
        .collect();

    let slots_used = sim_world::provinces::buildings::building_slots_used(prov).max(0) as u32;
    let slots_cap = sim_world::provinces::buildings::building_slots_cap(prov).max(0) as u32;
    let built_kinds: std::collections::BTreeSet<&str> = buildings
        .iter()
        .filter(|b| b.level > 0)
        .map(|b| b.id.as_str())
        .collect();
    let has_water = prov.river_tiles.unwrap_or(0) > 0
        || prov.extras.get("coastal").and_then(Value::as_bool) == Some(true)
        || prov
            .extras
            .get("coast_tiles")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            > 0;
    let buildable_kinds: Vec<ProvinceBuildableDto> = gd
        .map(|data| {
            data.province_buildings
                .kinds
                .iter()
                .filter(|(kind_id, _)| !built_kinds.contains(kind_id.as_str()))
                .map(|(kind_id, kval)| {
                    let name = kval
                        .get("name")
                        .and_then(DataVal::as_str)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                        .unwrap_or_else(|| kind_id.replace('_', " "));
                    let cost_lt = kval
                        .get("cost")
                        .or_else(|| kval.get("base_cost"))
                        .or_else(|| kval.get("cost_lt"))
                        .and_then(DataVal::as_f64)
                        .unwrap_or(200.0);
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
                        Some(req_kind) => built_kinds.contains(req_kind),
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

    // RC15-5C-15: capacity and infra are separate quantities, never summed into the headline totals.
    let mut bd_pop = Breakdown::new("province.population");
    bd_pop.base("population", prov.population.unwrap_or(0.0));
    let mut bd_tax = Breakdown::new("province.tax_base");
    bd_tax.base("production_total", prov.production_total.unwrap_or(0.0));
    let mut bd_cap = Breakdown::new("province.capacity");
    bd_cap.base("capacity", prov.capacity.unwrap_or(0.0));
    let mut bd_infra = Breakdown::new("province.infra");
    bd_infra.base("infra", prov.infra.unwrap_or(0.0));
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
        infra: prov.infra.unwrap_or(0.0),
        places,
        buildings,
        great_projects,
        breakdowns: vec![bd_pop, bd_tax, bd_cap, bd_infra],
        region_name,
        buildable_kinds,
        slots_used,
        slots_cap,
    })
}
