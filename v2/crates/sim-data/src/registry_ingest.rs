//! Static JSON ingestion helpers for [`crate::GameData`].
//!
//! Each helper consumes a single parsed [`serde_json::Value`] tree and extracts
//! compact typed structs so the caller can drop the raw JSON immediately.

use serde_json::Value;
use sim_core::{OrdMap, SimError, SimResult};

use crate::def_id::Interner;
use crate::defs::{MapFeatureDef, PlaceDef, RealmDef, RegionDef, VfxRecipeDef, WorldMapMetaDef};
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
    if let Some(legend) = value.get("legend") {
        if let Some(obj) = legend.get("biome_ids").and_then(Value::as_object) {
            for (k, v) in obj {
                if let (Ok(id), Some(name)) = (k.parse::<u32>(), v.as_str()) {
                    biome_ids.insert(id, name.to_owned());
                }
            }
        }
        if let Some(obj) = legend.get("feature_bits").and_then(Value::as_object) {
            for (k, v) in obj {
                if let (Ok(id), Some(name)) = (k.parse::<u32>(), v.as_str()) {
                    feature_bits.insert(id, name.to_owned());
                }
            }
        }
    }
    let great_sect_keys = value
        .get("great_sects")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|s| s.get("key").and_then(Value::as_str).map(str::to_owned))
                .collect()
        })
        .unwrap_or_default();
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
        great_sect_keys,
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
                },
            );
        }
    }
    if let Some(places) = value.get("places").and_then(Value::as_array) {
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
                    port: p.get("port").and_then(Value::as_bool).unwrap_or(false),
                    river: p.get("river").and_then(Value::as_bool).unwrap_or(false),
                    coast: p.get("coast").and_then(Value::as_bool).unwrap_or(false),
                    livability: opt_f64(p, "livability") as f32,
                    holder: opt_str(p, "holder"),
                    territory: opt_str(p, "territory"),
                    hall_of: opt_str(p, "hall_of"),
                    on_road: p.get("on_road").and_then(Value::as_bool).unwrap_or(false),
                    array: p.get("array").and_then(Value::as_bool).unwrap_or(false),
                    density: opt_f64(p, "density") as f32,
                    danger: opt_f64(p, "danger") as f32,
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
                data.vfx_recipes.intern(
                    key,
                    VfxRecipeDef {
                        id: k.clone(),
                        bucket: (*bucket).to_owned(),
                        archetype: opt_str(v, "archetype"),
                        element: opt_str(v, "element"),
                        duration_ms: opt_u32(v, "duration_ms"),
                        beat_count: opt_arr_len_u16(v, "beats"),
                    },
                );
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

pub fn opt_arr_len_u16(value: &Value, field: &str) -> u16 {
    value
        .get(field)
        .and_then(Value::as_array)
        .and_then(|a| u16::try_from(a.len()).ok())
        .unwrap_or(0)
}
