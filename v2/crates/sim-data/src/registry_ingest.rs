//! Static JSON ingestion helpers for [`crate::GameData`].
//!
//! Each helper consumes a single parsed [`serde_json::Value`] tree and extracts
//! compact typed structs so the caller can drop the raw JSON immediately.

use serde_json::Value;
use sim_core::{OrdMap, SimError, SimResult};

use crate::def_id::Interner;
use crate::defs::{MapFeatureDef, PlaceDef, RealmDef, RegionDef, VfxRecipeDef, WorldMapMetaDef};
use crate::ingest_util::{
    opt_bool, opt_dataval_map, opt_dataval_map_vec, opt_dataval_vec, opt_opt_dataval, opt_opt_f64,
    opt_u32_vec, parse_u32_map, strip_doc_omit_map,
};
use crate::registry::GameData;

/// Parses `world_continent.json` (`20` regions, `1,494` places, map grid, biomes, features).
pub fn ingest_world_continent(data: &mut GameData, value: &Value) {
    let grid = value
        .get("grid")
        .and_then(Value::as_array)
        .and_then(|a| {
            if a.len() >= 2 {
                Some([
                    u32::try_from(a[0].as_u64()?).ok()?,
                    u32::try_from(a[1].as_u64()?).ok()?,
                ])
            } else {
                None
            }
        })
        .unwrap_or([0, 0]);
    let mut mu = OrdMap::new();
    if let Some(obj) = value.get("mu").and_then(Value::as_object) {
        for (k, v) in obj {
            if let Some(num) = v.as_f64() {
                mu.insert(k.clone(), num);
            }
        }
    }
    let mut biome_ids = OrdMap::new();
    let mut feature_bits = OrdMap::new();
    let mut feature_bits_by_name = OrdMap::new();
    if let Some(legend) = value.get("legend") {
        if let Some(obj) = legend.get("biome_ids").and_then(Value::as_object) {
            for (k, v) in obj {
                if let (Ok(id), Some(name)) = (k.parse::<u32>(), v.as_str()) {
                    biome_ids.insert(id, name.to_owned());
                }
            }
        }
        feature_bits_by_name = parse_u32_map(legend.get("feature_bits"));
        for (name, &bit) in feature_bits_by_name.iter() {
            feature_bits.insert(bit, name.clone());
        }
    }
    let great_sects = opt_dataval_map_vec(value, "great_sects");
    let great_sect_keys = value
        .get("great_sects")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|s| s.get("key").and_then(Value::as_str).map(str::to_owned))
                .collect()
        })
        .unwrap_or_default();
    let minor_sects = opt_dataval_map_vec(value, "minor_sects");
    let routes = opt_dataval_map_vec(value, "routes");
    let arrays = opt_u32_vec(value, "arrays");
    let origins = opt_dataval_map(value, "origins");
    let mut origin_homes = OrdMap::new();
    if let Some(obj) = value.get("origin_homes").and_then(Value::as_object) {
        for (k, v) in obj {
            let ids = v
                .as_array()
                .map(|a| {
                    a.iter()
                        .filter_map(|n| n.as_u64().and_then(|x| u32::try_from(x).ok()))
                        .collect()
                })
                .unwrap_or_default();
            origin_homes.insert(k.clone(), ids);
        }
    }
    let features = value
        .get("features")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .map(|f| MapFeatureDef {
                    id: opt_str(f, "id"),
                    kind: opt_str(f, "kind"),
                    name: opt_str(f, "name"),
                    name_han: opt_str(f, "name_han"),
                    gloss: opt_str(f, "gloss"),
                    tile: parse_tile_i32_pair(f.get("tile")),
                    region_id: opt_u32(f, "region"),
                    holder: opt_str(f, "holder"),
                    place_id: f
                        .get("place_id")
                        .and_then(Value::as_u64)
                        .and_then(|v| u32::try_from(v).ok()),
                    lore: opt_str(f, "lore"),
                })
                .collect()
        })
        .unwrap_or_default();
    data.world_map_meta = WorldMapMetaDef {
        grid,
        km_per_tile: opt_f64(value, "km_per_tile"),
        map_version: opt_str(value, "map_version"),
        mu,
        biome_ids,
        feature_bits,
        feature_bits_by_name,
        great_sect_keys,
        great_sects,
        minor_sects,
        routes,
        arrays,
        origins,
        origin_homes,
        grid_file: opt_str(value, "grid_file"),
        qi_file: opt_str(value, "qi_file"),
        source: opt_str(value, "source"),
        features,
    };

    if let Some(regions) = value.get("regions").and_then(Value::as_array) {
        data.regions = Interner::with_capacity(regions.len());
        for r in regions {
            let id = opt_u32(r, "id");
            data.regions.intern(
                format!("r{id}"),
                RegionDef {
                    id,
                    name: opt_str(r, "name"),
                    name_han: opt_str(r, "name_han"),
                    gloss: opt_str(r, "gloss"),
                    holder: opt_str(r, "holder"),
                    tiles: opt_u32(r, "tiles"),
                    landmass: opt_str(r, "landmass"),
                    biomes: opt_dataval_vec(r, "biomes"),
                    centre_tile: parse_tile_i32_pair(r.get("centre_tile")),
                    mean_rain_mm: opt_f64(r, "mean_rain_mm"),
                    mean_temp_c: opt_f64(r, "mean_temp_c"),
                    neighbours: opt_dataval_vec(r, "neighbours"),
                },
            );
        }
    }
    if let Some(places) = value.get("places").and_then(Value::as_array) {
        const PLACE_OMIT: &[&str] = &[
            "id",
            "name",
            "gloss",
            "former_name",
            "kind",
            "region",
            "tile",
            "biome",
            "elevation_km",
            "port",
            "river",
            "coast",
            "livability",
            "holder",
            "territory",
            "hall_of",
            "on_road",
            "array",
            "density",
            "danger",
            "key",
            "name_han",
            "province",
            "resource",
            "qi",
            "black_market",
            "black_market_patron",
            "black_market_name",
            "black_market_name_han",
            "black_market_gloss",
            "black_market_lore",
        ];
        data.places = Interner::with_capacity(places.len());
        for p in places {
            let id = opt_u32(p, "id");
            data.places.intern(
                format!("l{id}"),
                PlaceDef {
                    id,
                    name: opt_str(p, "name"),
                    gloss: opt_str(p, "gloss"),
                    former_name: opt_str(p, "former_name"),
                    kind: opt_str(p, "kind"),
                    region_id: opt_u32(p, "region"),
                    tile: parse_tile_i32_pair(p.get("tile")),
                    biome: opt_str(p, "biome"),
                    elevation_km: opt_f64(p, "elevation_km") as f32,
                    port: opt_bool(p, "port"),
                    river: opt_bool(p, "river"),
                    coast: opt_bool(p, "coast"),
                    livability: opt_f64(p, "livability") as f32,
                    holder: opt_str(p, "holder"),
                    territory: opt_str(p, "territory"),
                    hall_of: opt_str(p, "hall_of"),
                    on_road: opt_bool(p, "on_road"),
                    array: opt_bool(p, "array"),
                    density: opt_f64(p, "density") as f32,
                    danger: opt_f64(p, "danger") as f32,
                    key: opt_str(p, "key"),
                    name_han: opt_str(p, "name_han"),
                    province: opt_str(p, "province"),
                    resource: opt_str(p, "resource"),
                    qi: opt_dataval_map(p, "qi"),
                    black_market: opt_bool(p, "black_market"),
                    black_market_patron: opt_str(p, "black_market_patron"),
                    black_market_name: opt_str(p, "black_market_name"),
                    black_market_name_han: opt_str(p, "black_market_name_han"),
                    black_market_gloss: opt_str(p, "black_market_gloss"),
                    black_market_lore: opt_str(p, "black_market_lore"),
                    extra: strip_doc_omit_map(p, PLACE_OMIT),
                },
            );
        }
    }
}

fn parse_tile_i32_pair(value: Option<&Value>) -> [i32; 2] {
    let Some(arr) = value.and_then(Value::as_array) else {
        return [0, 0];
    };
    if arr.len() < 2 {
        return [0, 0];
    }
    let to_i32 = |v: &Value| -> i32 {
        v.as_i64()
            .and_then(|n| i32::try_from(n).ok())
            .or_else(|| v.as_f64().map(|f| f as i32))
            .unwrap_or(0)
    };
    [to_i32(&arr[0]), to_i32(&arr[1])]
}

/// Parses `cultivation_realms.json` (`5` realms).
pub fn ingest_realms(data: &mut GameData, value: &Value) -> SimResult<()> {
    let realms = req_array(value, "realms", "cultivation_realms")?;
    data.realms = Interner::with_capacity(realms.len());
    for r in realms {
        let id = opt_str(r, "id");
        let levels = r
            .get("levels")
            .and_then(Value::as_array)
            .and_then(|a| {
                if a.len() == 2 {
                    Some([
                        u32::try_from(a[0].as_u64()?).ok()?,
                        u32::try_from(a[1].as_u64()?).ok()?,
                    ])
                } else {
                    None
                }
            })
            .unwrap_or([0, 0]);
        data.realms.intern(
            id.clone(),
            RealmDef {
                id,
                name: opt_str(r, "name"),
                stage_names: opt_str_vec(r, "stage_names"),
                levels,
                lifespan: opt_u32(r, "lifespan"),
                base_rate: opt_f64(r, "base_rate"),
                power_base: opt_f64(r, "power_base"),
                bottleneck_bar: opt_opt_f64(r, "bottleneck_bar"),
                climb_growth: opt_f64(r, "climb_growth"),
                climb_total: opt_f64(r, "climb_total"),
                entry_requirement: opt_opt_dataval(r, "entry_requirement"),
                khi_huyet_mult: opt_f64(r, "khi_huyet_mult"),
                linh_luc_base: opt_f64(r, "linh_luc_base"),
                stage_curve_groups: opt_str_vec(r, "stage_curve_groups"),
                than_thuc_mult: opt_f64(r, "than_thuc_mult"),
            },
        );
    }
    Ok(())
}

/// Parses `vfx_recipes.json` (`28` archetypes and bucketed recipes).
pub fn ingest_vfx_recipes(data: &mut GameData, value: &Value) {
    if let Some(archs) = value.get("archetypes").and_then(Value::as_array) {
        data.vfx_archetypes = archs
            .iter()
            .filter_map(Value::as_str)
            .map(str::to_owned)
            .collect();
    }
    const BUCKETS: &[&str] = &[
        "arts",
        "wards",
        "special",
        "talismans",
        "tribulation_bosses",
    ];
    for bucket in BUCKETS {
        if let Some(obj) = value.get(*bucket).and_then(Value::as_object) {
            for (k, v) in obj {
                let key = format!("{bucket}:{k}");
                let beats = opt_dataval_vec(v, "beats");
                let beat_count = u16::try_from(beats.len()).unwrap_or(u16::MAX);
                let recipe = VfxRecipeDef {
                    id: k.clone(),
                    bucket: (*bucket).to_owned(),
                    archetype: opt_str(v, "archetype"),
                    element: opt_str(v, "element"),
                    duration_ms: opt_u32(v, "duration_ms"),
                    beat_count,
                    beats,
                    fields: strip_doc_omit_map(v, &[]),
                };
                if let Some(def_id) = data.vfx_recipes.intern(key, recipe) {
                    data.vfx_recipes.alias(k.clone(), def_id);
                }
            }
        }
    }
}

pub fn req_array<'a>(value: &'a Value, field: &str, stem: &str) -> SimResult<&'a [Value]> {
    value
        .get(field)
        .and_then(Value::as_array)
        .map(Vec::as_slice)
        .ok_or_else(|| SimError::Invariant {
            reason: format!("'{stem}' missing required array field '{field}'"),
        })
}

pub fn req_object<'a>(
    value: &'a Value,
    field: &str,
    stem: &str,
) -> SimResult<&'a serde_json::Map<String, Value>> {
    value
        .get(field)
        .and_then(Value::as_object)
        .ok_or_else(|| SimError::Invariant {
            reason: format!("'{stem}' missing required object field '{field}'"),
        })
}

pub fn req_str(value: &Value, field: &str, stem: &str) -> SimResult<String> {
    value
        .get(field)
        .and_then(Value::as_str)
        .map(str::to_owned)
        .ok_or_else(|| SimError::Invariant {
            reason: format!("'{stem}' missing required string field '{field}'"),
        })
}

pub fn req_u32(value: &Value, field: &str, stem: &str) -> SimResult<u32> {
    value
        .get(field)
        .and_then(Value::as_u64)
        .and_then(|v| u32::try_from(v).ok())
        .ok_or_else(|| SimError::Invariant {
            reason: format!("'{stem}' missing required u32 field '{field}'"),
        })
}

pub fn opt_str_ref<'a>(value: &'a Value, field: &str) -> &'a str {
    value.get(field).and_then(Value::as_str).unwrap_or("")
}

pub fn opt_str(value: &Value, field: &str) -> String {
    opt_str_ref(value, field).to_owned()
}

pub fn opt_str_vec(value: &Value, field: &str) -> Vec<String> {
    value
        .get(field)
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

pub fn opt_u32(value: &Value, field: &str) -> u32 {
    value
        .get(field)
        .and_then(Value::as_u64)
        .and_then(|v| u32::try_from(v).ok())
        .unwrap_or(0)
}

pub fn opt_f64(value: &Value, field: &str) -> f64 {
    value.get(field).and_then(Value::as_f64).unwrap_or(0.0)
}
