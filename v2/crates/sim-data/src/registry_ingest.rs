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
pub fn ingest_world_continent(data: &mut GameData, value: &Value) -> SimResult<()> {
    let grid_arr = req_array(value, "grid", "world_continent")?;
    if grid_arr.len() != 2 {
        return Err(SimError::Invariant {
            reason: "'world_continent' field 'grid' must have exactly 2 positive integers"
                .to_owned(),
        });
    }
    let gx = grid_arr[0]
        .as_u64()
        .and_then(|v| u32::try_from(v).ok())
        .filter(|&v| v > 0)
        .ok_or_else(|| SimError::Invariant {
            reason: "'world_continent' field 'grid[0]' must be a positive u32".to_owned(),
        })?;
    let gy = grid_arr[1]
        .as_u64()
        .and_then(|v| u32::try_from(v).ok())
        .filter(|&v| v > 0)
        .ok_or_else(|| SimError::Invariant {
            reason: "'world_continent' field 'grid[1]' must be a positive u32".to_owned(),
        })?;
    let grid = [gx, gy];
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
                    tile: crate::ingest_util::parse_tile_pair(f.get("tile")),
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

    let regions = req_array(value, "regions", "world_continent")?;
    data.regions = Interner::with_capacity(regions.len());
    for r in regions {
        let id = req_u32(r, "id", "world_continent.regions")?;
        data.regions.try_intern_unique(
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
                centre_tile: crate::ingest_util::parse_tile_pair(r.get("centre_tile")),
                mean_rain_mm: opt_f64(r, "mean_rain_mm"),
                mean_temp_c: opt_f64(r, "mean_temp_c"),
                neighbours: opt_dataval_vec(r, "neighbours"),
            },
            "world_continent.regions",
        )?;
    }
    let places = req_array(value, "places", "world_continent")?;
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
        let id = req_u32(p, "id", "world_continent.places")?;
        data.places.try_intern_unique(
            format!("l{id}"),
            PlaceDef {
                id,
                name: opt_str(p, "name"),
                gloss: opt_str(p, "gloss"),
                former_name: opt_str(p, "former_name"),
                kind: opt_str(p, "kind"),
                region_id: opt_u32(p, "region"),
                tile: crate::ingest_util::parse_tile_pair(p.get("tile")),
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
            "world_continent.places",
        )?;
    }
    Ok(())
}

/// Parses `cultivation_realms.json` (`5` realms).
pub fn ingest_realms(data: &mut GameData, value: &Value) -> SimResult<()> {
    let realms = req_array(value, "realms", "cultivation_realms")?;
    data.realms = Interner::with_capacity(realms.len());
    for r in realms {
        let id = req_non_empty_str(r, "id", "cultivation_realms.realms")?;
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
        data.realms.try_intern_unique(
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
            "cultivation_realms.realms",
        )?;
    }
    Ok(())
}

/// Parses `vfx_recipes.json` (`28` archetypes and bucketed recipes).
pub fn ingest_vfx_recipes(data: &mut GameData, value: &Value) -> SimResult<()> {
    let archs = req_array(value, "archetypes", "vfx_recipes")?;
    data.vfx_archetypes = archs
        .iter()
        .filter_map(Value::as_str)
        .map(str::to_owned)
        .collect();
    const BUCKETS: &[&str] = &[
        "arts",
        "wards",
        "special",
        "talismans",
        "tribulation_bosses",
    ];
    for bucket in BUCKETS {
        let obj = req_object(value, bucket, "vfx_recipes")?;
        for (k, v) in obj {
            if !v.is_object() {
                return Err(SimError::Invariant {
                    reason: format!("vfx_recipes.{bucket}['{k}'] must be a JSON object"),
                });
            }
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
            let def_id = data
                .vfx_recipes
                .try_intern_unique(key.clone(), recipe, "vfx_recipes")?;
            if !data.vfx_recipes.alias(k.clone(), def_id) {
                return Err(SimError::Invariant {
                    reason: format!("duplicate bare vfx_recipes alias '{k}' (qualified '{key}')"),
                });
            }
        }
    }
    Ok(())
}

/// Requires `field` on `value` to be a JSON array.
pub(crate) fn req_array<'a>(value: &'a Value, field: &str, stem: &str) -> SimResult<&'a [Value]> {
    value
        .get(field)
        .and_then(Value::as_array)
        .map(Vec::as_slice)
        .ok_or_else(|| SimError::Invariant {
            reason: format!("'{stem}' missing required array field '{field}'"),
        })
}

/// Requires `field` on `value` to be a JSON object.
pub(crate) fn req_object<'a>(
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

/// Requires `field` on `value` to be a JSON string.
pub(crate) fn req_str(value: &Value, field: &str, stem: &str) -> SimResult<String> {
    value
        .get(field)
        .and_then(Value::as_str)
        .map(str::to_owned)
        .ok_or_else(|| SimError::Invariant {
            reason: format!("'{stem}' missing required string field '{field}'"),
        })
}

/// Requires `field` on `value` to be a non-empty (after trimming) JSON string.
pub(crate) fn req_non_empty_str(value: &Value, field: &str, stem: &str) -> SimResult<String> {
    let s = req_str(value, field, stem)?;
    if s.trim().is_empty() {
        return Err(SimError::Invariant {
            reason: format!("'{stem}' has empty required string field '{field}'"),
        });
    }
    Ok(s)
}

/// Requires `field` on `value` to be a strict JSON integer fitting in `u32` (rejects floats like `1.0`).
pub(crate) fn req_strict_u32(value: &Value, field: &str, stem: &str) -> SimResult<u32> {
    let raw = value.get(field).ok_or_else(|| SimError::Invariant {
        reason: format!("'{stem}' missing required integer u32 field '{field}'"),
    })?;
    let u = raw.as_u64().ok_or_else(|| SimError::Invariant {
        reason: format!("'{stem}' field '{field}' must be an exact integer u32"),
    })?;
    u32::try_from(u).map_err(|_| SimError::Invariant {
        reason: format!("'{stem}' field '{field}' overflows u32: {u}"),
    })
}

/// Requires `field` on `value` to be a finite JSON number.
pub(crate) fn req_f64(value: &Value, field: &str, stem: &str) -> SimResult<f64> {
    value
        .get(field)
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite())
        .ok_or_else(|| SimError::Invariant {
            reason: format!("'{stem}' missing required finite numeric field '{field}'"),
        })
}

/// Reads an optional non-negative finite `f64` field, failing closed on negative or non-numeric values.
pub(crate) fn opt_nonneg_f64(
    value: &Value,
    field: &str,
    default: f64,
    ctx: &str,
) -> SimResult<f64> {
    match value.get(field) {
        None | Some(Value::Null) => Ok(default),
        Some(raw) => raw
            .as_f64()
            .filter(|v| v.is_finite() && *v >= 0.0)
            .ok_or_else(|| SimError::Invariant {
                reason: format!("'{ctx}' field '{field}' must be a finite number >= 0"),
            }),
    }
}

/// Reads an optional `Option<f64>` non-negative finite field, failing closed on negative or non-numeric values.
pub(crate) fn opt_opt_nonneg_f64(value: &Value, field: &str, ctx: &str) -> SimResult<Option<f64>> {
    match value.get(field) {
        None | Some(Value::Null) => Ok(None),
        Some(raw) => raw
            .as_f64()
            .filter(|v| v.is_finite() && *v >= 0.0)
            .map(Some)
            .ok_or_else(|| SimError::Invariant {
                reason: format!("'{ctx}' field '{field}' must be a finite number >= 0"),
            }),
    }
}

/// Requires `field` on `value` to be a non-negative integer fitting in `u32`
/// (accepting exact integral float-encoded integers such as `1.0`).
pub(crate) fn req_u32(value: &Value, field: &str, stem: &str) -> SimResult<u32> {
    let raw = value.get(field).ok_or_else(|| SimError::Invariant {
        reason: format!("'{stem}' missing required u32 field '{field}'"),
    })?;
    if let Some(u) = raw.as_u64() {
        return u32::try_from(u).map_err(|_| SimError::Invariant {
            reason: format!("'{stem}' field '{field}' overflows u32: {u}"),
        });
    }
    if let Some(f) = raw.as_f64()
        && f.is_finite()
        && f.fract() == 0.0
        && f >= 0.0
        && f <= f64::from(u32::MAX)
    {
        return Ok(f as u32);
    }
    Err(SimError::Invariant {
        reason: format!("'{stem}' field '{field}' must be an integer u32"),
    })
}

/// Returns `field` as `&str`, or `""` when absent/non-string.
pub(crate) fn opt_str_ref<'a>(value: &'a Value, field: &str) -> &'a str {
    value.get(field).and_then(Value::as_str).unwrap_or("")
}

/// Returns `field` as owned `String`, or `""` when absent/non-string.
pub(crate) fn opt_str(value: &Value, field: &str) -> String {
    opt_str_ref(value, field).to_owned()
}

/// Returns `field` as a `Vec<String>` of string elements (empty when absent).
pub(crate) fn opt_str_vec(value: &Value, field: &str) -> Vec<String> {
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

/// Returns `field` as `u32`, or `0` when absent/invalid (accepting exact integral floats).
pub(crate) fn opt_u32(value: &Value, field: &str) -> u32 {
    let Some(raw) = value.get(field) else {
        return 0;
    };
    if let Some(u) = raw.as_u64() {
        return u32::try_from(u).unwrap_or(0);
    }
    if let Some(f) = raw.as_f64()
        && f.is_finite()
        && f.fract() == 0.0
        && f >= 0.0
        && f <= f64::from(u32::MAX)
    {
        return f as u32;
    }
    0
}

/// Returns `field` as `f64`, or `0.0` when absent/invalid.
pub(crate) fn opt_f64(value: &Value, field: &str) -> f64 {
    value.get(field).and_then(Value::as_f64).unwrap_or(0.0)
}
