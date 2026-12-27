//! Great Project site eligibility predicates (`RC16-3A-P2-05`) and catalog query/seeding helpers
//! (`RC16-3A-P1-05`, `RC16-3A-P3-01`).
//!
//! Extracted from `great_projects.rs` and `great_projects_sim.rs` to keep every module well below
//! the 780 LOC cap.

use std::sync::OnceLock;

use serde_json::Value;
use sim_core::{IdKey, OrdMap, PlaceId, ProvinceId, SectId, gmath};
use sim_data::{DataVal, GameData, GreatProjectRecord, PlaceRecord, ProvinceRecord};
use sim_state::{WorldDb, parse_prefixed_id};

use super::great_projects::{
    STANDING_INTACT, effective_stage, great_project_config, max_stages_for_kind, project_kind_def,
    stage_upgrade_cost,
};

#[derive(Debug, Clone)]
struct StaticPlaceGeo {
    biome: String,
    elevation_km: f64,
    port: bool,
    coast: bool,
    river: bool,
    density: f64,
}

#[derive(Debug, Clone)]
struct StaticProvGeo {
    land: OrdMap<String, f64>,
    elev_max: f64,
    river_tiles: i64,
    coast: bool,
}

#[derive(Debug, Default)]
struct StaticGeoIndex {
    places_by_cid: OrdMap<i64, StaticPlaceGeo>,
    provs_by_id: OrdMap<u32, StaticProvGeo>,
    provs_by_key: OrdMap<String, StaticProvGeo>,
}

static STATIC_GEO_CACHE: OnceLock<StaticGeoIndex> = OnceLock::new();

/// Seeds cached static continent/province geography from [`GameData`] (`gd.places` & `gd.provinces`),
/// mirroring v1 `great_projects_catalog.gd:475-535`.
pub(crate) fn init_static_geo_from_gd(gd: &GameData) {
    if gd.places.is_empty() && gd.provinces.is_empty() {
        return;
    }
    let _ = STATIC_GEO_CACHE.get_or_init(|| {
        let mut idx = StaticGeoIndex::default();
        for (_, _, pdef) in gd.places.iter() {
            idx.places_by_cid.insert(
                i64::from(pdef.id),
                StaticPlaceGeo {
                    biome: norm_biome(&pdef.biome),
                    elevation_km: f64::from(pdef.elevation_km),
                    port: pdef.port,
                    coast: pdef.coast,
                    river: pdef.river,
                    density: f64::from(pdef.density),
                },
            );
        }
        for (_, _, vdef) in gd.provinces.iter() {
            let mut land = OrdMap::new();
            for (k, &v) in vdef.land.iter() {
                let nk = norm_biome(k);
                let prev = land.get(&nk).copied().unwrap_or(0.0);
                land.insert(nk, prev + v);
            }
            let geo = StaticProvGeo {
                land,
                elev_max: f64::from(vdef.elev_max),
                river_tiles: i64::from(vdef.river_tiles),
                coast: vdef.coast,
            };
            idx.provs_by_id.insert(vdef.id, geo.clone());
            if !vdef.key.is_empty() {
                idx.provs_by_key.insert(vdef.key.clone(), geo);
            }
        }
        idx
    });
}

fn static_place_geo(place: &PlaceRecord) -> Option<&'static StaticPlaceGeo> {
    let cid = place.continent_id.filter(|&c| c >= 0)?;
    STATIC_GEO_CACHE.get()?.places_by_cid.get(&cid)
}

fn static_prov_geo(prov: &ProvinceRecord) -> Option<&'static StaticProvGeo> {
    let cache = STATIC_GEO_CACHE.get()?;
    if !prov.key.is_empty() {
        return cache.provs_by_key.get(&prov.key);
    }
    let vid = parse_prefixed_id::<ProvinceId>("v", &prov.id)?;
    cache.provs_by_id.get(&vid.get())
}

fn norm_biome(s: &str) -> String {
    s.trim().to_ascii_lowercase().replace(' ', "_")
}

fn tile_coords(tile: Option<&Value>) -> Option<(f64, f64)> {
    match tile {
        Some(Value::Array(a)) if a.len() >= 2 => Some((a[0].as_f64()?, a[1].as_f64()?)),
        Some(Value::Object(m)) => Some((m.get("x")?.as_f64()?, m.get("y")?.as_f64()?)),
        _ => None,
    }
}

/// Site rules of `great_projects.json` including `place_overrides`, river/coast, foreign great-sect
/// borders, tile distances, and biome/elevation clauses (`RC16-3A-P2-05`).
#[must_use]
pub fn is_place_eligible_for_kind(
    db: &WorldDb,
    place: &PlaceRecord,
    project_kind: &str,
    rule: Option<&DataVal>,
    specialty: &str,
) -> bool {
    let overrides = &great_project_config().place_overrides;
    if !overrides.is_empty() {
        let ov_hit = place
            .continent_id
            .and_then(|cid| overrides.get(&cid.to_string()))
            .or_else(|| overrides.get(&place.id));
        if let Some(allowed) = ov_hit
            && allowed.iter().any(|k| k == project_kind)
        {
            return true;
        }
    }
    let Some(rule) = rule else {
        return false;
    };
    let kind = place.kind.as_deref().unwrap_or("");
    let has = |v: Option<&DataVal>, want: &str| match v {
        Some(DataVal::List(items)) => items.iter().any(|i| i.as_str() == Some(want)),
        _ => false,
    };
    if has(rule.get("always_place_kinds"), kind) {
        return true;
    }
    let pk_restricted =
        matches!(rule.get("place_kinds"), Some(DataVal::List(items)) if !items.is_empty());
    if pk_restricted && !has(rule.get("place_kinds"), kind) {
        return false;
    }
    if rule.get("require_market").and_then(DataVal::as_bool) == Some(true)
        && place.market != Some(true)
    {
        return false;
    }
    let Some(DataVal::List(clauses)) = rule.get("any_of") else {
        return true;
    };
    let truthy = |v: &Option<Value>| match v {
        Some(Value::Bool(b)) => *b,
        Some(Value::Number(n)) => n.as_f64().unwrap_or(0.0) > 0.0,
        Some(Value::String(s)) => !s.is_empty() && s != "0" && s != "false",
        Some(Value::Null) | None => false,
        Some(_) => true,
    };
    let prov = place
        .province_id
        .as_deref()
        .and_then(|v| parse_prefixed_id::<ProvinceId>("v", v))
        .and_then(|v| db.provinces.get(v));
    let pgeo = static_place_geo(place);
    let vgeo = prov.and_then(static_prov_geo);
    let my_holder: Option<&str> = place
        .holder
        .as_ref()
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            place
                .region_id
                .as_deref()
                .and_then(|r| r.parse::<sim_core::RegionId>().ok())
                .and_then(|rid| db.regions.get(rid))
                .and_then(|r| r.holder.as_ref())
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        });
    clauses.iter().any(|cl| {
        if let Some(DataVal::List(kinds)) = cl.get("province_has_place_kind") {
            return prov.is_some_and(|p| {
                p.places.iter().any(|pid| {
                    parse_prefixed_id::<PlaceId>("l", pid)
                        .and_then(|l| db.places.get(l))
                        .and_then(|l| l.kind.as_deref())
                        .is_some_and(|k| kinds.iter().any(|want| want.as_str() == Some(k)))
                })
            });
        }
        if let Some(flag) = cl.get("place_flag").and_then(DataVal::as_str) {
            return match flag {
                "port" => place
                    .port
                    .as_ref()
                    .map_or_else(|| pgeo.is_some_and(|g| g.port), |_| truthy(&place.port)),
                "coast" => place
                    .coast
                    .as_ref()
                    .map_or_else(|| pgeo.is_some_and(|g| g.coast), |_| truthy(&place.coast)),
                "famous" => place.famous == Some(true),
                _ => false,
            };
        }
        if cl
            .get("place_river_and_province_coast")
            .and_then(DataVal::as_bool)
            == Some(true)
        {
            let has_river = place
                .river
                .as_ref()
                .map_or_else(|| pgeo.is_some_and(|g| g.river), |_| truthy(&place.river));
            let prov_coast = prov.is_some_and(|p| {
                p.coast
                    .as_ref()
                    .map_or_else(|| vgeo.is_some_and(|g| g.coast), |_| truthy(&p.coast))
            });
            return has_river && prov_coast;
        }
        if cl
            .get("province_borders_foreign_great_sect")
            .and_then(DataVal::as_bool)
            == Some(true)
        {
            return prov.is_some_and(|p| {
                p.neighbours.iter().any(|nb| {
                    parse_prefixed_id::<sim_core::ProvinceId>("v", &nb.province)
                        .and_then(|vid| db.provinces.get(vid))
                        .and_then(|np| np.region_id.parse::<sim_core::RegionId>().ok())
                        .and_then(|rid| db.regions.get(rid))
                        .and_then(|r| r.holder.as_ref())
                        .and_then(Value::as_str)
                        .filter(|h| !h.is_empty() && Some(*h) != my_holder)
                        .and_then(|h| h.parse::<SectId>().ok())
                        .and_then(|sid| db.sects.get(sid))
                        .is_some_and(|s| {
                            s.status.as_deref() == Some("active")
                                && s.lord_id.as_deref().is_none_or(str::is_empty)
                        })
                })
            });
        }
        if let Some(DataVal::List(kinds)) = cl.get("max_tile_dist_to_kinds") {
            let max_d = cl
                .get("max_tile_dist")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            let Some((x0, y0)) = tile_coords(place.tile.as_ref()) else {
                return false;
            };
            let max_d2 = max_d * max_d + 1e-9;
            return db.places.iter().any(|(_, other)| {
                other.hidden != Some(true)
                    && other
                        .kind
                        .as_deref()
                        .is_some_and(|ok| kinds.iter().any(|w| w.as_str() == Some(ok)))
                    && tile_coords(other.tile.as_ref()).is_some_and(|(x1, y1)| {
                        let dx = x1 - x0;
                        let dy = y1 - y0;
                        dx * dx + dy * dy <= max_d2
                    })
            });
        }
        if let Some(DataVal::List(biomes)) = cl.get("place_biome_in") {
            let pb = place
                .extras
                .get("biome")
                .and_then(Value::as_str)
                .map(norm_biome)
                .filter(|s| !s.is_empty())
                .or_else(|| pgeo.map(|g| g.biome.clone()).filter(|s| !s.is_empty()))
                .unwrap_or_default();
            return !pb.is_empty()
                && biomes
                    .iter()
                    .filter_map(DataVal::as_str)
                    .any(|b| norm_biome(b) == pb);
        }
        if let Some(min_sh) = cl.get("province_land_share_min").and_then(DataVal::as_f64)
            && let Some(DataVal::List(biomes)) = cl.get("province_land_biomes")
        {
            let wanted: Vec<String> = biomes
                .iter()
                .filter_map(DataVal::as_str)
                .map(norm_biome)
                .collect();
            let extra_obj = prov.and_then(|p| {
                p.extras
                    .get("land")
                    .or_else(|| p.extras.get("land_biomes"))
                    .or_else(|| p.extras.get("biome_shares"))
                    .and_then(Value::as_object)
                    .filter(|m| !m.is_empty())
            });
            let share: f64 = if let Some(obj) = extra_obj {
                obj.iter()
                    .filter(|(k, _)| wanted.iter().any(|w| w == &norm_biome(k)))
                    .filter_map(|(_, v)| v.as_f64())
                    .sum()
            } else if let Some(sg) = vgeo {
                sg.land
                    .iter()
                    .filter(|(k, _)| wanted.iter().any(|w| w == *k))
                    .map(|(_, &v)| v)
                    .sum()
            } else {
                return false;
            };
            return share + 1e-9 >= min_sh;
        }
        if let Some(min_el) = cl.get("province_elev_max_min").and_then(DataVal::as_f64) {
            let elev = prov
                .and_then(|p| {
                    p.extras
                        .get("elev_max")
                        .or_else(|| p.extras.get("elevation"))
                        .and_then(Value::as_f64)
                })
                .or_else(|| vgeo.map(|g| g.elev_max));
            return elev.is_some_and(|e| e + 1e-9 >= min_el);
        }
        if let Some(min_km) = cl.get("place_elevation_km_min").and_then(DataVal::as_f64) {
            let km = place
                .extras
                .get("elevation_km")
                .and_then(Value::as_f64)
                .or_else(|| pgeo.map(|g| g.elevation_km));
            return km.is_some_and(|e| e + 1e-9 >= min_km);
        }
        if let Some(min) = cl.get("place_density_min").and_then(DataVal::as_f64) {
            let dens = place
                .density
                .or_else(|| pgeo.map(|g| g.density))
                .unwrap_or(0.0);
            return dens + 1e-9 >= min;
        }
        if let Some(min) = cl.get("province_river_tiles_gt").and_then(DataVal::as_f64) {
            let rt = prov
                .and_then(|p| p.river_tiles)
                .or_else(|| vgeo.map(|g| g.river_tiles))
                .unwrap_or(0);
            return (rt as f64) > min;
        }
        has(cl.get("place_kind_in"), kind) || has(cl.get("holder_specialty_in"), specialty)
    })
}

/// Evaluates a named `per_stage` multiplier or perk bonus for `rec` from `gd.great_projects`,
/// including `ln(1 + R_eff)` refinement scaling when intact and complete (`RC16-3A-P1-05`).
#[must_use]
pub fn project_per_stage_bonus(gd: &GameData, rec: &GreatProjectRecord, stat: &str) -> f64 {
    let eff_s = effective_stage(rec);
    if eff_s <= 0 {
        return 0.0;
    }
    let Some(def) = project_kind_def(gd, &rec.kind) else {
        return 0.0;
    };
    let max_s = max_stages_for_kind(gd, &rec.kind);
    let r_eff = if rec.standing_state == STANDING_INTACT && rec.damaged_stage == 0 && eff_s >= max_s
    {
        rec.refinement.max(0) as f64
    } else {
        0.0
    };
    def.fields
        .get("per_stage")
        .and_then(|ps| ps.get(stat))
        .and_then(DataVal::as_f64)
        .map_or(0.0, |per| per * ((eff_s as f64) + gmath::ln(1.0 + r_eff)))
}

/// Returns the authored perk payload value for `field` strictly when `rec` is intact, undamaged,
/// and has reached all authored stages (`RC16-3A-P1-05`, oracle `great_projects_catalog.gd:1049-1056`).
#[must_use]
pub fn project_perk_value(gd: &GameData, rec: &GreatProjectRecord, field: &str) -> Option<f64> {
    let max_s = max_stages_for_kind(gd, &rec.kind);
    if max_s <= 0
        || rec.standing_state != STANDING_INTACT
        || rec.damaged_stage != 0
        || effective_stage(rec) < max_s
    {
        return None;
    }
    project_kind_def(gd, &rec.kind)?
        .perk
        .get(field)
        .and_then(DataVal::as_f64)
}

/// Returns the authored stage description text (`stages[stage-1].what`) for `kind`.
#[must_use]
pub fn stage_description(gd: &GameData, kind: &str, stage: i64) -> Option<String> {
    let def = project_kind_def(gd, kind)?;
    let idx = stage.max(1) as usize - 1;
    def.stages
        .get(idx)?
        .get("what")
        .and_then(DataVal::as_str)
        .map(str::to_owned)
}

/// Seeds all authored `gd.great_projects.starting_projects` into `db.great_projects`.
pub fn init_starting_projects(
    gd: &GameData,
    db: &mut WorldDb,
    place_by_continent_id: &sim_core::OrdMap<u32, String>,
    sect_by_key: &sim_core::OrdMap<String, sim_core::SectId>,
) -> usize {
    init_static_geo_from_gd(gd);
    let mut inserted = 0usize;
    for sp in &gd.great_projects.starting_projects {
        let Some(place_id) = place_by_continent_id.get(&sp.continent_id) else {
            continue;
        };
        let founder_sect_id = sect_by_key
            .get(&sp.founder_sect_key)
            .map(|sid| sid.to_string());
        let stage = i64::from(sp.stage.max(1));
        let max_s = max_stages_for_kind(gd, &sp.kind);
        let next_cost = if stage < max_s {
            stage_upgrade_cost(gd, &sp.kind, stage + 1)
        } else {
            0.0
        };
        let mut extras = sim_core::OrdMap::new();
        if !sp.custom_name_en.is_empty() {
            extras.insert(
                "custom_name_en".to_owned(),
                Value::String(sp.custom_name_en.clone()),
            );
        }
        if !sp.custom_name_vi.is_empty() {
            extras.insert(
                "custom_name_vi".to_owned(),
                Value::String(sp.custom_name_vi.clone()),
            );
        }
        if !sp.lore_en.is_empty() {
            extras.insert("lore_en".to_owned(), Value::String(sp.lore_en.clone()));
        }
        if !sp.lore_vi.is_empty() {
            extras.insert("lore_vi".to_owned(), Value::String(sp.lore_vi.clone()));
        }
        if let Some(def) = project_kind_def(gd, &sp.kind) {
            if let Some(fee) = def.fields.get("fee_base").and_then(DataVal::as_f64) {
                extras.insert("use_fee".to_owned(), serde_json::json!(fee.round() as i64));
            }
            if let Some(perk_id) = def.perk.get("id").and_then(DataVal::as_str) {
                extras.insert("perk_id".to_owned(), Value::String(perk_id.to_owned()));
            }
        }
        let province_id = parse_prefixed_id::<PlaceId>("l", place_id)
            .and_then(|pl| db.places.get(pl))
            .and_then(|p| p.province_id.clone())
            .unwrap_or_default();
        let standing_state = STANDING_INTACT.to_owned();
        let damaged_stage = 0;
        let work_phase =
            if standing_state == STANDING_INTACT && damaged_stage <= 0 && stage >= max_s {
                "completed".to_owned()
            } else {
                "idle".to_owned()
            };
        let rec = GreatProjectRecord {
            id: place_id.clone(),
            place_id: place_id.clone(),
            province_id,
            continent_id: i64::from(sp.continent_id),
            kind: sp.kind.clone(),
            stage,
            damaged_stage,
            refinement: 0,
            standing_state,
            work_phase,
            founder_sect_id,
            target_cost: next_cost,
            pool_lt: 0.0,
            extras,
            ..GreatProjectRecord::default()
        };
        db.great_projects.insert(place_id.clone(), rec);
        inserted += 1;
    }
    inserted
}
