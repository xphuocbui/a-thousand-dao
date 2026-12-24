//! Full ingestion helpers for `world_provinces`, `world_history`, `world_names`,
//! `world_generation`, `world_place_lore`, `world_map`, and `provinces`.

use serde_json::Value;
use sim_core::{OrdMap, SimError, SimResult};

use crate::def_id::Interner;
use crate::defs::{ClanTemplateDef, SectTemplateDef, StaticProvinceDef};
use crate::defs_world::{
    CastBuildDef, DataValPair, FallenSectDef, FamousSiteDef, HiddenSlotDef, HistoryBeastDef,
    HistoryEventDef, HistoryPersonDef, HistoryTieDef, LegendaryItemDef, PlaceLoreDef,
    ProvinceBuildingEntryDef, ProvinceNeighbourDef, ProvincePassDef, ProvincePlaceDef,
    ProvinceStatsDef, ProvincesRulesDef, TerritoryHistoryDef, TileSecretDef, WorldGenerationDef,
    WorldHistoryDef, WorldMapConfigDef, WorldNamesDef,
};
use crate::ingest_util::{
    opt_bool, opt_dataval, opt_dataval_map, opt_dataval_vec, opt_i32, opt_opt_i32, opt_opt_u32,
    opt_u32_vec, parse_f64_map_clean, parse_tile_list, parse_tile_pair, parse_u32_map,
    strip_doc_omit_map,
};
use crate::registry::GameData;
use crate::registry_ingest::{opt_f64, opt_str, opt_str_vec, opt_u32, req_array};

/// Parses `world_provinces.json` (`705` provinces) WITH full adjacency neighbours,
/// passes, terrain, land qi shares, nested places, buildings, and stats.
pub fn ingest_world_provinces_full(data: &mut GameData, value: &Value) -> SimResult<()> {
    data.land_element_means = parse_f64_map_clean(value.get("land_element_means"));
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
        let neighbours = item
            .get("neighbours")
            .and_then(Value::as_array)
            .map(|a| {
                a.iter()
                    .map(|n| ProvinceNeighbourDef {
                        province: opt_str(n, "province"),
                        border_tiles: opt_u32(n, "border_tiles"),
                        name: opt_str(n, "name"),
                    })
                    .collect()
            })
            .unwrap_or_default();
        let passes_to = item
            .get("passes_to")
            .and_then(Value::as_array)
            .map(|a| {
                a.iter()
                    .map(|p| ProvincePassDef {
                        province: opt_str(p, "province"),
                        share: opt_f64(p, "share"),
                        name: opt_str(p, "name"),
                    })
                    .collect()
            })
            .unwrap_or_default();
        let places = item
            .get("places")
            .and_then(Value::as_array)
            .map(|a| {
                const P_OMIT: &[&str] = &[
                    "id", "name", "name_han", "kind", "tile", "new", "gloss", "look",
                ];
                a.iter()
                    .map(|p| ProvincePlaceDef {
                        id: opt_u32(p, "id"),
                        name: opt_str(p, "name"),
                        name_han: opt_str(p, "name_han"),
                        kind: opt_str(p, "kind"),
                        tile: parse_tile_pair(p.get("tile")),
                        is_new: opt_bool(p, "new"),
                        gloss: opt_str(p, "gloss"),
                        look: opt_str(p, "look"),
                        extra: strip_doc_omit_map(p, P_OMIT),
                    })
                    .collect()
            })
            .unwrap_or_default();
        let stats = item
            .get("stats")
            .map(|st| {
                let buildings = st
                    .get("buildings")
                    .and_then(Value::as_array)
                    .map(|a| {
                        a.iter()
                            .map(|b| ProvinceBuildingEntryDef {
                                kind: opt_str(b, "kind"),
                                name: opt_str(b, "name"),
                                level: opt_u32(b, "level"),
                            })
                            .collect()
                    })
                    .unwrap_or_default();
                ProvinceStatsDef {
                    population: opt_f64(st, "population"),
                    capacity: opt_f64(st, "capacity"),
                    production: parse_f64_map_clean(st.get("production")),
                    own_output: parse_f64_map_clean(st.get("own_output")),
                    main_good: opt_str(st, "main_good"),
                    secondary_goods: opt_str_vec(st, "secondary_goods"),
                    buildings,
                    slots: opt_u32(st, "slots"),
                    infrastructure: opt_f64(st, "infrastructure"),
                    infra_old: opt_f64(st, "infra_old"),
                    usage: opt_f64(st, "usage"),
                    access: opt_f64(st, "access"),
                    development: opt_u32(st, "development"),
                }
            })
            .unwrap_or_default();
        data.provinces.intern(
            intern_key,
            StaticProvinceDef {
                id,
                key,
                region_id: opt_u32(item, "region"),
                kind: opt_str(item, "kind"),
                seat_kind: opt_str(item, "seat_kind"),
                seat_place: opt_opt_u32(item, "seat_place"),
                name: opt_str(item, "name"),
                name_han: opt_str(item, "name_han"),
                gloss: opt_str(item, "gloss"),
                lore: opt_str(item, "lore"),
                tiles: opt_u32(item, "tiles"),
                centre: parse_tile_pair(item.get("centre")),
                land: parse_f64_map_clean(item.get("land")),
                land_qi: parse_f64_map_clean(item.get("land_qi")),
                variant_max: parse_f64_map_clean(item.get("variant_max")),
                river_tiles: opt_u32(item, "river_tiles"),
                road_tiles: opt_u32(item, "road_tiles"),
                coast: opt_bool(item, "coast"),
                elev_mean: opt_f64(item, "elev_mean") as f32,
                elev_max: opt_f64(item, "elev_max") as f32,
                places,
                stats,
                passes_to,
                neighbours,
            },
        );
    }
    Ok(())
}

/// Parses `world_history.json` completely: sects, clans, fallen sects, 2,014 people,
/// 1,011 events, 34 legendary items, territory anchors, 28 hidden slots, 80+14 tile
/// secrets, 14 famous sites, 1,851 cast builds, 2,517 ties, and 44 beasts.
pub fn ingest_world_history_full(data: &mut GameData, value: &Value) {
    ingest_history_sects_and_clans(data, value);
    let mut wh = WorldHistoryDef {
        start_year: opt_i32(value, "start_year"),
        living_cast_by_realm: parse_u32_map(value.get("living_cast_by_realm")),
        depth_sects: opt_str_vec(value, "depth_sects"),
        ..WorldHistoryDef::default()
    };
    if let Some(arr) = value.get("fallen_sects").and_then(Value::as_array) {
        wh.fallen_sects = Interner::with_capacity(arr.len());
        for s in arr {
            let key = opt_str(s, "key");
            if key.is_empty() {
                continue;
            }
            wh.fallen_sects.intern(
                key.clone(),
                FallenSectDef {
                    key,
                    name: opt_str(s, "name"),
                    name_han: opt_str(s, "name_han"),
                    gloss: opt_str(s, "gloss"),
                    founded: opt_i32(s, "founded"),
                    fell: opt_i32(s, "fell"),
                    cause: opt_str(s, "cause"),
                    land: opt_u32_vec(s, "land"),
                    ruin: opt_opt_u32(s, "ruin"),
                    ruin_slot: opt_str(s, "ruin_slot"),
                    last_head: opt_str(s, "last_head"),
                    etymology_note: opt_str(s, "etymology_note"),
                },
            );
        }
    }
    if let Some(arr) = value.get("people").and_then(Value::as_array) {
        data.history_people_count = arr.len();
        wh.people = Interner::with_capacity(arr.len());
        const P_OMIT: &[&str] = &[
            "key",
            "name",
            "name_han",
            "gloss",
            "sex",
            "born",
            "died",
            "alive",
            "sect",
            "rank",
            "role",
            "realm",
            "peak_realm",
            "stage",
            "home",
            "birthplace",
            "clan_id",
            "master",
            "vassal_of",
            "marital_status",
            "tier",
            "traits",
        ];
        for p in arr {
            let key = opt_str(p, "key");
            if key.is_empty() {
                continue;
            }
            let (tier, tier_str) = parse_person_tier(p.get("tier"));
            wh.people.intern(
                key.clone(),
                HistoryPersonDef {
                    key,
                    name: opt_str(p, "name"),
                    name_han: opt_str(p, "name_han"),
                    gloss: opt_str(p, "gloss"),
                    sex: opt_str(p, "sex"),
                    born: opt_i32(p, "born"),
                    died: opt_opt_i32(p, "died"),
                    alive: opt_bool(p, "alive"),
                    sect: opt_str(p, "sect"),
                    rank: opt_str(p, "rank"),
                    role: opt_str(p, "role"),
                    realm: opt_str(p, "realm"),
                    peak_realm: opt_str(p, "peak_realm"),
                    stage: opt_u32(p, "stage"),
                    home: opt_opt_u32(p, "home"),
                    birthplace: opt_dataval(p, "birthplace"),
                    clan_id: opt_str(p, "clan_id"),
                    master: opt_str(p, "master"),
                    vassal_of: opt_str(p, "vassal_of"),
                    marital_status: opt_str(p, "marital_status"),
                    tier,
                    tier_str,
                    traits: opt_dataval_map(p, "traits"),
                    extra: strip_doc_omit_map(p, P_OMIT),
                },
            );
        }
    }
    ingest_history_world_records(&mut wh, value);
    data.world_history = wh;
}

fn ingest_history_sects_and_clans(data: &mut GameData, value: &Value) {
    if let Some(sects) = value.get("sects").and_then(Value::as_array) {
        data.sects = Interner::with_capacity(sects.len());
        const S_OMIT: &[&str] = &[
            "key",
            "name",
            "name_han",
            "kind",
            "alignment",
            "specialty",
            "treasury",
            "founded",
            "leans",
        ];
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
                    founded_year: opt_i32(s, "founded"),
                    leans: opt_str_vec(s, "leans"),
                    extra: strip_doc_omit_map(s, S_OMIT),
                },
            );
        }
    }
    if let Some(clans) = value.get("clans").and_then(Value::as_array) {
        data.clans = Interner::with_capacity(clans.len());
        const C_OMIT: &[&str] = &["id", "name"];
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
                    extra: strip_doc_omit_map(c, C_OMIT),
                },
            );
        }
    }
}

fn ingest_history_world_records(wh: &mut WorldHistoryDef, value: &Value) {
    if let Some(arr) = value.get("events").and_then(Value::as_array) {
        const E_OMIT: &[&str] = &[
            "id", "tier", "year", "kind", "people", "sects", "text_vi", "text_en", "place",
            "famous",
        ];
        wh.events = arr
            .iter()
            .map(|e| {
                let (tier, tier_str) = parse_event_tier(e.get("tier"));
                let (famous, famous_label) = parse_event_famous(e.get("famous"));
                HistoryEventDef {
                    id: opt_str(e, "id"),
                    tier,
                    tier_str,
                    year: opt_i32(e, "year"),
                    kind: opt_str(e, "kind"),
                    people: opt_str_vec(e, "people"),
                    sects: opt_str_vec(e, "sects"),
                    text_vi: opt_str(e, "text_vi"),
                    text_en: opt_str(e, "text_en"),
                    place: opt_opt_u32(e, "place"),
                    famous,
                    famous_label,
                    extra: strip_doc_omit_map(e, E_OMIT),
                }
            })
            .collect();
    }
    if let Some(arr) = value.get("legendary_items").and_then(Value::as_array) {
        wh.legendary_items = Interner::with_capacity(arr.len());
        const L_OMIT: &[&str] = &[
            "key",
            "kind",
            "role",
            "made_by",
            "made_year",
            "status",
            "name",
            "name_han",
            "gloss",
            "element",
            "holder",
            "story",
        ];
        for it in arr {
            let key = opt_str(it, "key");
            if key.is_empty() {
                continue;
            }
            wh.legendary_items.intern(
                key.clone(),
                LegendaryItemDef {
                    key,
                    kind: opt_str(it, "kind"),
                    role: opt_str(it, "role"),
                    made_by: opt_str(it, "made_by"),
                    made_year: opt_opt_i32(it, "made_year"),
                    status: opt_str(it, "status"),
                    name: opt_str(it, "name"),
                    name_han: opt_str(it, "name_han"),
                    gloss: opt_str(it, "gloss"),
                    element: opt_str(it, "element"),
                    holder: opt_str(it, "holder"),
                    story: opt_str(it, "story"),
                    extra: strip_doc_omit_map(it, L_OMIT),
                },
            );
        }
    }
    if let Some(t) = value.get("territory") {
        wh.territory = TerritoryHistoryDef {
            eras: opt_dataval_vec(t, "eras"),
            land_changes: opt_dataval_vec(t, "land_changes"),
            wars: opt_dataval_vec(t, "wars"),
            vassal_lord_changes: opt_dataval_vec(t, "vassal_lord_changes"),
            grudges: opt_dataval_vec(t, "grudges"),
            other_events: opt_dataval_vec(t, "other_events"),
        };
    }
    if let Some(arr) = value.get("hidden_slots").and_then(Value::as_array) {
        wh.hidden_slots = Interner::with_capacity(arr.len());
        const H_OMIT: &[&str] = &[
            "slot",
            "kind",
            "candidates",
            "origin",
            "hidden_h",
            "owner",
            "regions",
            "name",
            "name_han",
            "lore",
        ];
        for h in arr {
            let slot = opt_str(h, "slot");
            if slot.is_empty() {
                continue;
            }
            wh.hidden_slots.intern(
                slot.clone(),
                HiddenSlotDef {
                    slot,
                    kind: opt_str(h, "kind"),
                    candidates: parse_tile_list(h.get("candidates")),
                    origin: opt_str(h, "origin"),
                    hidden_h: opt_f64(h, "hidden_h"),
                    owner: opt_str(h, "owner"),
                    regions: opt_u32_vec(h, "regions"),
                    name: opt_str(h, "name"),
                    name_han: opt_str(h, "name_han"),
                    lore: opt_str(h, "lore"),
                    extra: strip_doc_omit_map(h, H_OMIT),
                },
            );
        }
    }
    if let Some(arr) = value.get("tile_secrets").and_then(Value::as_array) {
        wh.tile_secrets = Interner::with_capacity(arr.len());
        for s in arr {
            let def = parse_tile_secret(s);
            if !def.slot.is_empty() {
                wh.tile_secrets.intern(def.slot.clone(), def);
            }
        }
    }
    if let Some(obj) = value.get("legacy_tile_secrets").and_then(Value::as_object) {
        for (k, v) in obj {
            wh.legacy_tile_secrets
                .insert(k.clone(), parse_tile_secret(v));
        }
    }
    if let Some(arr) = value.get("famous_sites").and_then(Value::as_array) {
        const F_OMIT: &[&str] = &[
            "name", "name_han", "gloss", "kind", "tile", "region", "holder", "element", "density",
            "danger", "lore",
        ];
        wh.famous_sites = arr
            .iter()
            .map(|f| FamousSiteDef {
                name: opt_str(f, "name"),
                name_han: opt_str(f, "name_han"),
                gloss: opt_str(f, "gloss"),
                kind: opt_str(f, "kind"),
                tile: parse_tile_pair(f.get("tile")),
                region: opt_u32(f, "region"),
                holder: opt_str(f, "holder"),
                element: opt_str(f, "element"),
                density: opt_f64(f, "density"),
                danger: opt_f64(f, "danger"),
                lore: opt_str(f, "lore"),
                extra: strip_doc_omit_map(f, F_OMIT),
            })
            .collect();
    }
    if let Some(obj) = value.get("cast_builds").and_then(Value::as_object) {
        for (k, v) in obj {
            wh.cast_builds.insert(
                k.clone(),
                CastBuildDef {
                    key: k.clone(),
                    archetype: opt_str(v, "archetype"),
                    stage: opt_u32(v, "stage"),
                    fields: strip_doc_omit_map(v, &["archetype", "stage"]),
                },
            );
        }
    }
    if let Some(arr) = value.get("ties").and_then(Value::as_array) {
        wh.ties = arr
            .iter()
            .map(|t| HistoryTieDef {
                a: opt_str(t, "a"),
                b: opt_str(t, "b"),
                kind: opt_str(t, "kind"),
                relation: opt_str(t, "relation"),
                s: opt_i32(t, "s"),
            })
            .collect();
    }
    if let Some(arr) = value.get("beasts").and_then(Value::as_array) {
        wh.beasts = Interner::with_capacity(arr.len());
        const B_OMIT: &[&str] = &[
            "key", "name_hv", "name_han", "species", "owner_id", "realm", "stage", "alive",
        ];
        for b in arr {
            let key = opt_str(b, "key");
            if key.is_empty() {
                continue;
            }
            wh.beasts.intern(
                key.clone(),
                HistoryBeastDef {
                    key,
                    name_hv: opt_str(b, "name_hv"),
                    name_han: opt_str(b, "name_han"),
                    species: opt_str(b, "species"),
                    owner_id: opt_str(b, "owner_id"),
                    realm: opt_str(b, "realm"),
                    stage: opt_u32(b, "stage"),
                    alive: opt_bool(b, "alive"),
                    extra: strip_doc_omit_map(b, B_OMIT),
                },
            );
        }
    }
}

fn parse_tile_secret(v: &Value) -> TileSecretDef {
    const TS_OMIT: &[&str] = &[
        "slot",
        "kind",
        "region",
        "candidates",
        "hidden_h",
        "name",
        "name_han",
        "lore",
    ];
    TileSecretDef {
        slot: opt_str(v, "slot"),
        kind: opt_str(v, "kind"),
        region: opt_u32(v, "region"),
        candidates: parse_tile_list(v.get("candidates")),
        hidden_h: opt_f64(v, "hidden_h"),
        name: opt_str(v, "name"),
        name_han: opt_str(v, "name_han"),
        lore: opt_str(v, "lore"),
        extra: strip_doc_omit_map(v, TS_OMIT),
    }
}

/// Parses `world_names.json`.
#[must_use]
pub fn parse_world_names(value: &Value) -> WorldNamesDef {
    let traits = value
        .get("traits")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .map(|t| DataValPair {
                    id: opt_str(t, "id"),
                    name: opt_str(t, "name"),
                })
                .collect()
        })
        .unwrap_or_default();
    WorldNamesDef {
        surnames: opt_str_vec(value, "surnames"),
        given_male: opt_str_vec(value, "given_male"),
        given_female: opt_str_vec(value, "given_female"),
        sect_first: opt_str_vec(value, "sect_first"),
        sect_suffix: opt_str_vec(value, "sect_suffix"),
        regions: opt_str_vec(value, "regions"),
        place_words: opt_str_vec(value, "place_words"),
        traits,
    }
}

/// Parses `world_generation.json`.
#[must_use]
pub fn parse_world_generation(value: &Value) -> WorldGenerationDef {
    const OMIT: &[&str] = &[
        "schema_version",
        "calendar_name",
        "season_names",
        "place_types",
        "realm_distribution",
        "archetypes",
    ];
    WorldGenerationDef {
        calendar_name: opt_str(value, "calendar_name"),
        season_names: opt_str_vec(value, "season_names"),
        place_types: opt_dataval_vec(value, "place_types"),
        realm_distribution: opt_dataval_vec(value, "realm_distribution"),
        archetypes: opt_dataval_vec(value, "archetypes"),
        sections: strip_doc_omit_map(value, OMIT),
    }
}

/// Parses `world_place_lore.json` (`1,494` entries).
pub fn ingest_world_place_lore(data: &mut GameData, value: &Value) {
    let mut out = OrdMap::new();
    if let Some(obj) = value.get("places").and_then(Value::as_object) {
        for (k, v) in obj {
            out.insert(
                k.clone(),
                PlaceLoreDef {
                    id: k.clone(),
                    name: opt_str(v, "name"),
                    look: opt_str(v, "look"),
                    lore: opt_str(v, "lore"),
                    history: opt_str(v, "history"),
                    special: opt_bool(v, "special"),
                    levels: opt_dataval_vec(v, "levels"),
                    projects: opt_dataval_vec(v, "projects"),
                },
            );
        }
    }
    data.place_lore = out;
}

/// Parses `world_map.json`.
#[must_use]
pub fn parse_world_map(value: &Value) -> WorldMapConfigDef {
    WorldMapConfigDef {
        land: opt_dataval_map(value, "land"),
        match_rules: opt_dataval_map(value, "match"),
        climate_index: opt_dataval_map(value, "climate_index"),
    }
}

/// Parses `provinces.json` (replaces `include_str!` in `sim-world`).
#[must_use]
pub fn parse_provinces_rules(value: &Value) -> ProvincesRulesDef {
    ProvincesRulesDef {
        provinces_version: opt_u32(value, "provinces_version"),
        config: strip_doc_omit_map(value, &["schema_version", "provinces_version"]),
    }
}

fn parse_person_tier(value: Option<&Value>) -> (u32, String) {
    match value {
        Some(Value::String(s)) => {
            let rank = match s.as_str() {
                "A" => 3,
                "B" => 2,
                "C" => 1,
                _ => 0,
            };
            (rank, s.clone())
        }
        Some(Value::Number(n)) => {
            let rank = n.as_u64().and_then(|v| u32::try_from(v).ok()).unwrap_or(0);
            (rank, String::new())
        }
        _ => (0, String::new()),
    }
}

fn parse_event_tier(value: Option<&Value>) -> (u32, String) {
    match value {
        Some(Value::String(s)) => {
            let rank = match s.as_str() {
                "landmark" => 3,
                "annal" => 2,
                "hidden" => 1,
                _ => 0,
            };
            (rank, s.clone())
        }
        Some(Value::Number(n)) => {
            let rank = n.as_u64().and_then(|v| u32::try_from(v).ok()).unwrap_or(0);
            (rank, String::new())
        }
        _ => (0, String::new()),
    }
}

fn parse_event_famous(value: Option<&Value>) -> (bool, Option<String>) {
    match value {
        Some(Value::Bool(b)) => (*b, None),
        Some(Value::String(s)) if !s.is_empty() => (true, Some(s.clone())),
        _ => (false, None),
    }
}
