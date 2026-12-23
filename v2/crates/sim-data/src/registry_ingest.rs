//! Static JSON ingestion helpers for [`crate::GameData`].
//!
//! Each helper consumes a single parsed [`serde_json::Value`] tree and extracts
//! compact typed structs so the caller can drop the raw JSON immediately.

use serde_json::Value;
use sim_core::{OrdMap, SimError, SimResult};

use crate::def_id::Interner;
use crate::defs::{
    ClanTemplateDef, CombatArtDef, CombatBaseDef, CombatEffectDef, CombatItemDef, DaoDoEdge,
    DaoDoMapDef, DaoDoNodeDef, DaoNodeDef, DaoWayDef, ObserverModeDef, PlaceDef, RealmDef,
    RegionDef, SectTemplateDef, StaticProvinceDef, StoryDef, StoryEventDef, TraitDef, VfxRecipeDef,
};
use crate::registry::GameData;

/// Parses `world_provinces.json` (`705` provinces).
pub fn ingest_world_provinces(data: &mut GameData, value: &Value) -> SimResult<()> {
    let arr = req_array(value, "provinces", "world_provinces")?;
    data.provinces = Interner::with_capacity(arr.len());
    for item in arr {
        let id = item
            .get("id")
            .and_then(Value::as_u64)
            .and_then(|v| u32::try_from(v).ok())
            .ok_or_else(|| SimError::Invariant {
                reason: "world_provinces entry missing numeric id".to_owned(),
            })?;
        let key = opt_str(item, "key");
        let intern_key = if key.is_empty() {
            format!("v{id}")
        } else {
            key.clone()
        };
        data.provinces.intern(
            intern_key,
            StaticProvinceDef {
                id,
                key,
                region_id: opt_u32(item, "region"),
                kind: opt_str(item, "kind"),
                seat_kind: opt_str(item, "seat_kind"),
                seat_place: item
                    .get("seat_place")
                    .and_then(Value::as_u64)
                    .and_then(|v| u32::try_from(v).ok()),
                name: opt_str(item, "name"),
                name_han: opt_str(item, "name_han"),
                gloss: opt_str(item, "gloss"),
            },
        );
    }
    Ok(())
}

/// Parses `combat_effects.json` (`6,051` effects).
pub fn ingest_combat_effects(data: &mut GameData, value: &Value) -> SimResult<()> {
    let obj = req_object(value, "effects", "combat_effects")?;
    data.combat_effects = Interner::with_capacity(obj.len());
    for (k, v) in obj {
        data.combat_effects.intern(
            k.clone(),
            CombatEffectDef {
                key: k.clone(),
                rule: opt_str(v, "rule"),
                source: opt_str(v, "source"),
                hosts: opt_str_vec(v, "hosts"),
                counter_count: opt_arr_len_u16(v, "counters"),
                record_count: opt_arr_len_u16(v, "records"),
            },
        );
    }
    Ok(())
}

/// Parses `combat_library.json` (`668` arts, `754` items, `32` bases).
pub fn ingest_combat_library(data: &mut GameData, value: &Value) -> SimResult<()> {
    if let Some(arts) = value.get("arts").and_then(Value::as_object) {
        data.combat_arts = Interner::with_capacity(arts.len());
        for (k, v) in arts {
            data.combat_arts.intern(
                k.clone(),
                CombatArtDef {
                    id: k.clone(),
                    name: opt_str(v, "name"),
                    element: opt_str(v, "element"),
                    kind: opt_str(v, "kind"),
                    group: opt_str(v, "group"),
                    cooldown: opt_f64(v, "cooldown") as f32,
                    cost_share: opt_f64(v, "cost_share") as f32,
                    tags: opt_str_vec(v, "tags"),
                },
            );
        }
    }
    if let Some(items) = value.get("items").and_then(Value::as_object) {
        data.combat_items = Interner::with_capacity(items.len());
        for (k, v) in items {
            data.combat_items.intern(
                k.clone(),
                CombatItemDef {
                    id: k.clone(),
                    name: opt_str(v, "name"),
                    role: opt_str(v, "role"),
                    modifier_count: opt_arr_len_u16(v, "modifiers"),
                    art_count: opt_arr_len_u16(v, "arts"),
                    ward_count: opt_arr_len_u16(v, "wards"),
                },
            );
        }
    }
    if let Some(bases) = value.get("bases").and_then(Value::as_object) {
        data.combat_bases = Interner::with_capacity(bases.len());
        for (k, v) in bases {
            data.combat_bases.intern(
                k.clone(),
                CombatBaseDef {
                    id: k.clone(),
                    roles: opt_str_vec(v, "roles"),
                    common_art: v
                        .get("common_art")
                        .and_then(Value::as_str)
                        .map(str::to_owned),
                    common_ward: v
                        .get("common_ward")
                        .and_then(Value::as_str)
                        .map(str::to_owned),
                },
            );
        }
    }
    Ok(())
}

/// Parses `dao_do_map.json` (`8,066` nodes / `8,933` edges).
pub fn parse_dao_do_map(value: &Value) -> SimResult<DaoDoMapDef> {
    let nodes_arr = req_array(value, "nodes", "dao_do_map")?;
    let edges_arr = req_array(value, "edges", "dao_do_map")?;
    let mut nodes = Vec::with_capacity(nodes_arr.len());
    for n in nodes_arr {
        nodes.push(DaoDoNodeDef {
            id: opt_u32(n, "id"),
            x: opt_f64(n, "x") as f32,
            y: opt_f64(n, "y") as f32,
            kind: opt_str(n, "kind"),
            name: opt_str(n, "name"),
            area: opt_str(n, "area"),
            gate: opt_str(n, "gate"),
        });
    }
    let mut edges = Vec::with_capacity(edges_arr.len());
    for e in edges_arr {
        if let Some(pair) = e.as_array()
            && pair.len() >= 2
            && let (Some(a), Some(b)) = (pair[0].as_u64(), pair[1].as_u64())
            && let (Ok(from), Ok(to)) = (u32::try_from(a), u32::try_from(b))
        {
            edges.push(DaoDoEdge { from, to });
        }
    }
    let mut starts = OrdMap::new();
    if let Some(obj) = value.get("starts").and_then(Value::as_object) {
        for (k, v) in obj {
            if let Some(idx) = v.as_u64().and_then(|n| u32::try_from(n).ok()) {
                starts.insert(k.clone(), idx);
            }
        }
    }
    Ok(DaoDoMapDef {
        baseline: opt_str(value, "baseline"),
        map_sha256: opt_str(value, "map_sha256"),
        layout_sha256: opt_str(value, "layout_sha256"),
        content_sha256: opt_str(value, "content_sha256"),
        starts,
        nodes,
        edges,
    })
}

/// Parses `dao.json` (`301` Ways / `44,599` nodes / `60,251` edges).
pub fn ingest_dao(data: &mut GameData, value: &Value) -> SimResult<()> {
    let ways = req_array(value, "ways", "dao")?;
    data.dao_ways = Interner::with_capacity(ways.len());
    for w in ways {
        let id = req_str(w, "id", "dao.ways")?;
        let nodes = parse_dao_nodes_pack(opt_str_ref(w, "nodes_pack"));
        let edges = parse_dao_edges_pack(opt_str_ref(w, "edges_pack"));
        let mods_pack = opt_str_ref(w, "mods_pack");
        let mod_row_count = if mods_pack.is_empty() {
            0
        } else {
            u16::try_from(mods_pack.lines().count()).unwrap_or(u16::MAX)
        };
        data.dao_ways.intern(
            id.clone(),
            DaoWayDef {
                id,
                name: opt_str(w, "name"),
                title: opt_str(w, "title"),
                category: opt_str(w, "category"),
                accent: opt_str(w, "accent"),
                start_id: opt_u32(w, "start_id"),
                node_count: opt_u32(w, "node_count"),
                edge_count: opt_u32(w, "edge_count"),
                nodes,
                edges,
                mod_row_count,
            },
        );
    }
    Ok(())
}

fn parse_dao_nodes_pack(pack: &str) -> Vec<DaoNodeDef> {
    if pack.is_empty() {
        return Vec::new();
    }
    let mut nodes = Vec::new();
    for (idx, line) in pack.lines().enumerate() {
        let Ok(local_id) = u32::try_from(idx) else {
            break;
        };
        let mut tabs = line.split('\t');
        let head = tabs.next().unwrap_or("");
        let label = tabs.next().unwrap_or("").to_owned();
        let mut cols = head.split(',');
        let x = cols
            .next()
            .and_then(|s| s.parse::<f32>().ok())
            .unwrap_or(0.0);
        let y = cols
            .next()
            .and_then(|s| s.parse::<f32>().ok())
            .unwrap_or(0.0);
        let kind = cols.next().unwrap_or("").to_owned();
        let facet = cols.next().and_then(|s| s.parse::<u8>().ok());
        let mod_row = cols.next().and_then(|s| s.parse::<u16>().ok());
        nodes.push(DaoNodeDef {
            local_id,
            x,
            y,
            kind,
            facet,
            mod_row,
            label,
        });
    }
    nodes
}

fn parse_dao_edges_pack(pack: &str) -> Vec<DaoDoEdge> {
    if pack.is_empty() {
        return Vec::new();
    }
    let mut edges = Vec::new();
    for (src_idx, group) in pack.split(';').enumerate() {
        if group.is_empty() {
            continue;
        }
        let Ok(from) = u32::try_from(src_idx) else {
            break;
        };
        for tok in group.split(',') {
            if let Ok(to) = tok.parse::<u32>() {
                edges.push(DaoDoEdge { from, to });
            }
        }
    }
    edges
}

/// Parses `world_history.json` (`50` sects, `9` clans, `2,014` people count).
pub fn ingest_world_history(data: &mut GameData, value: &Value) {
    if let Some(sects) = value.get("sects").and_then(Value::as_array) {
        data.sects = Interner::with_capacity(sects.len());
        for s in sects {
            let key = opt_str(s, "key");
            if key.is_empty() {
                continue;
            }
            data.sects.intern(
                key.clone(),
                SectTemplateDef {
                    key,
                    name: opt_str(s, "name"),
                    name_han: opt_str(s, "name_han"),
                    kind: opt_str(s, "kind"),
                    alignment: opt_str(s, "alignment"),
                    specialty: opt_str(s, "specialty"),
                    initial_treasury: opt_f64(s, "treasury"),
                    founded_year: s
                        .get("founded")
                        .and_then(Value::as_i64)
                        .and_then(|v| i32::try_from(v).ok())
                        .unwrap_or(0),
                    leans: opt_str_vec(s, "leans"),
                },
            );
        }
    }
    if let Some(clans) = value.get("clans").and_then(Value::as_array) {
        data.clans = Interner::with_capacity(clans.len());
        for c in clans {
            let id = opt_str(c, "id");
            if id.is_empty() {
                continue;
            }
            data.clans.intern(
                id.clone(),
                ClanTemplateDef {
                    id,
                    name: opt_str(c, "name"),
                },
            );
        }
    }
    if let Some(people) = value.get("people").and_then(Value::as_array) {
        data.history_people_count = people.len();
    }
}

/// Parses `world_continent.json` (`20` regions, `1,494` places).
pub fn ingest_world_continent(data: &mut GameData, value: &Value) {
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
                    kind: opt_str(p, "kind"),
                    region_id: opt_u32(p, "region"),
                },
            );
        }
    }
}

/// Parses `events_stories.json` (`342` stories, `1,112` events).
pub fn ingest_events_stories(data: &mut GameData, value: &Value) -> SimResult<()> {
    let stories = req_array(value, "stories", "events_stories")?;
    data.stories = Interner::with_capacity(stories.len());
    for s in stories {
        let id = opt_str(s, "id");
        if id.is_empty() {
            continue;
        }
        data.stories.intern(
            id.clone(),
            StoryDef {
                id,
                name: opt_str(s, "name"),
                priority: s.get("priority").and_then(Value::as_bool).unwrap_or(false),
                once_per_world: s
                    .get("once_per_world")
                    .and_then(Value::as_bool)
                    .unwrap_or(false),
                npc_capable: s
                    .get("npc_capable")
                    .and_then(Value::as_bool)
                    .unwrap_or(false),
                timeout_seasons: s
                    .get("timeout_seasons")
                    .and_then(Value::as_i64)
                    .and_then(|v| i32::try_from(v).ok())
                    .unwrap_or(0),
                stage_count: opt_arr_len_u16(s, "stages"),
            },
        );
    }
    let events = req_array(value, "events", "events_stories")?;
    data.story_events = Interner::with_capacity(events.len());
    for e in events {
        let id = opt_str(e, "id");
        if id.is_empty() {
            continue;
        }
        data.story_events.intern(
            id.clone(),
            StoryEventDef {
                id,
                kind: opt_str(e, "kind"),
                story_id: opt_str(e, "story_id"),
                weight: opt_f64(e, "weight") as f32,
                choice_count: e
                    .get("choices")
                    .and_then(Value::as_array)
                    .and_then(|a| u8::try_from(a.len()).ok())
                    .unwrap_or(0),
            },
        );
    }
    Ok(())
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

/// Parses `traits.json` across all list trait categories.
pub fn ingest_traits(data: &mut GameData, value: &Value) {
    const CATEGORIES: &[&str] = &[
        "personality",
        "callings",
        "fate",
        "gained",
        "upbringing",
        "talent",
        "path",
        "lifestyle",
        "health",
        "coping",
    ];
    for cat in CATEGORIES {
        if let Some(arr) = value.get(*cat).and_then(Value::as_array) {
            for t in arr {
                let id = opt_str(t, "id");
                if id.is_empty() {
                    continue;
                }
                let key = format!("{cat}:{id}");
                data.traits.intern(
                    key,
                    TraitDef {
                        id,
                        category: (*cat).to_owned(),
                        name: opt_str(t, "name"),
                        name_vi: opt_str(t, "name_vi"),
                        weight: opt_f64(t, "weight") as f32,
                    },
                );
            }
        }
    }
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

/// Parses `observer_mode.json`.
#[must_use]
pub fn parse_observer_mode(value: &Value) -> ObserverModeDef {
    let ids_of = |key: &str| -> Vec<String> {
        value
            .get(key)
            .and_then(Value::as_array)
            .map(|a| {
                a.iter()
                    .filter_map(|item| item.get("id").and_then(Value::as_str).map(str::to_owned))
                    .collect()
            })
            .unwrap_or_default()
    };
    let preset_ids = value
        .get("presets")
        .and_then(Value::as_object)
        .map(|m| m.keys().cloned().collect())
        .unwrap_or_default();
    let auto_pause_catalog_count = value
        .get("auto_pause_catalog")
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    ObserverModeDef {
        era_boundary_ids: ids_of("era_boundaries"),
        god_mode_op_ids: ids_of("god_mode_ops"),
        preset_ids,
        journal_milestone_ids: ids_of("journal_milestones"),
        story_seed_ids: ids_of("story_seeds"),
        auto_pause_catalog_count,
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
