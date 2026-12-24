//! Legendary and unique named relic placement (no living fallback owners for lost relics).

use std::collections::BTreeSet;

use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, IdKey, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{DataVal, GameData, ItemRecord, NamedItemDef};
use sim_state::WorldDb;
use sim_world::economy::data_val_to_json;

use super::worldgen_history::{insert_extra_str, place_str};

struct NamedRelicSpec<'a> {
    tpl_id: String,
    named_key: String,
    name: String,
    owner_id: Option<String>,
    lost: bool,
    grade: i64,
    base_val: f64,
    extras: OrdMap<String, Value>,
    ndef: Option<&'a NamedItemDef>,
}

fn insert_named_relic(db: &mut WorldDb, spec: NamedRelicSpec<'_>) -> bool {
    let NamedRelicSpec {
        tpl_id,
        named_key,
        name,
        owner_id,
        lost,
        grade,
        base_val,
        mut extras,
        ndef,
    } = spec;
    let Some(iid) = ItemId::from_u32(db.alloc_id("items")) else {
        return false;
    };
    if let Some(n) = ndef {
        if !extras.contains_key("lore") {
            insert_extra_str(&mut extras, "lore", &n.lore);
        }
        if !extras.contains_key("element") {
            insert_extra_str(&mut extras, "element", &n.element);
        }
        if !n.modifiers.is_empty() {
            extras.insert(
                "modifiers".to_owned(),
                Value::Array(
                    n.modifiers
                        .iter()
                        .map(|m| json!({"key": m.key, "value": m.value, "scope": m.scope}))
                        .collect(),
                ),
            );
        }
        if !n.arts.is_empty() {
            extras.insert(
                "arts".to_owned(),
                Value::Array(n.arts.iter().map(data_val_to_json).collect()),
            );
        }
        if !n.wards.is_empty() {
            extras.insert(
                "wards".to_owned(),
                Value::Array(
                    n.wards
                        .iter()
                        .map(|w| {
                            let mut obj = Map::new();
                            obj.insert("id".to_owned(), Value::String(w.id.clone()));
                            obj.insert("name".to_owned(), Value::String(w.name.clone()));
                            for (k, v) in w.fields.iter() {
                                obj.insert(k.clone(), data_val_to_json(v));
                            }
                            Value::Object(obj)
                        })
                        .collect(),
                ),
            );
        }
    }
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            template_id: Some(tpl_id),
            owner_id,
            kind: Some("artifact".to_owned()),
            name: Some(name),
            named: Some(named_key),
            unique: Some(true),
            lost: lost.then_some(true),
            tier: Some((grade - 1).max(1)),
            grade: Some(grade),
            value: Some(base_val),
            v_q0: Some(base_val),
            qty: Some(1.0),
            extras,
            ..ItemRecord::default()
        },
    );
    true
}

fn resolve_lost_relic_place(
    db: &WorldDb,
    place_cid_to_id: &OrdMap<u32, PlaceId>,
    wild_pool: &[PlaceId],
    rng: &mut GodotPcg32,
    extra: &OrdMap<String, DataVal>,
) -> Option<String> {
    // 1. Explicit numeric place ID.
    if let Some(cid) = extra
        .get("place")
        .and_then(DataVal::as_i64)
        .and_then(|v| u32::try_from(v).ok())
        && let Some(p) = place_str(place_cid_to_id, cid)
    {
        return Some(p);
    }
    // 2. Authored `famous_site` name match.
    if let Some(fs_name) = extra
        .get("famous_site")
        .and_then(DataVal::as_str)
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty())
        && let Some((lid, _)) = db.places.iter().find(|(_, pl)| {
            pl.famous_site_key
                .as_deref()
                .is_some_and(|k| k.to_ascii_lowercase() == fs_name)
                || pl.name.to_ascii_lowercase() == fs_name
        })
    {
        return Some(format!("l{}", lid.get()));
    }
    // 3. Nearest place to authored `[x, y]` tile.
    if let Some(tile) = extra.get("tile").and_then(DataVal::as_list)
        && tile.len() >= 2
        && let (Some(tx), Some(ty)) = (tile[0].as_i64(), tile[1].as_i64())
        && let Some((lid, _)) = db.places.iter().min_by_key(|(_, pl)| {
            pl.tile
                .as_ref()
                .and_then(Value::as_array)
                .map_or(i64::MAX, |a| {
                    let px = a.first().and_then(Value::as_i64).unwrap_or(0);
                    let py = a.get(1).and_then(Value::as_i64).unwrap_or(0);
                    (px - tx).abs() + (py - ty).abs()
                })
        })
    {
        return Some(format!("l{}", lid.get()));
    }
    // 4. Fallback to a deterministic wild/ruin site (NEVER a living person!).
    (!wild_pool.is_empty()).then(|| {
        format!(
            "l{}",
            wild_pool[rng.rand_bounded(wild_pool.len() as u32) as usize].get()
        )
    })
}

fn resolve_living_holder(
    db: &WorldDb,
    cast_key_to_id: &OrdMap<String, PersonId>,
    sect_key_to_id: &OrdMap<String, SectId>,
    key: &str,
) -> Option<String> {
    if key.is_empty() {
        return None;
    }
    if let Some(&pid) = cast_key_to_id.get(&key.to_owned())
        && db.people.get(pid).is_some_and(|p| p.alive && !p.is_beast)
    {
        return Some(pid.to_string());
    }
    sect_key_to_id
        .get(&key.to_owned())
        .filter(|&&sid| {
            db.sects
                .get(sid)
                .is_some_and(|s| s.status.as_deref() == Some("active"))
        })
        .map(ToString::to_string)
}

/// Seeds all legendary and unique named relics matching `world_builder.gd`:
/// - Held relics go ONLY to living non-beast holders (or active sects).
/// - All `lost`, historical-holder, or unheld unique relics stay `lost = true` at their authored site.
pub(crate) fn seed_real_named_relics(
    gd: &GameData,
    db: &mut WorldDb,
    cast_key_to_id: &OrdMap<String, PersonId>,
    sect_key_to_id: &OrdMap<String, SectId>,
    place_cid_to_id: &OrdMap<u32, PlaceId>,
    all_place_ids: &[PlaceId],
    rng: &mut GodotPcg32,
) -> usize {
    let wild_pool: Vec<PlaceId> = db
        .places
        .iter()
        .filter(|(_, pl)| {
            matches!(
                pl.kind.as_deref(),
                Some("ruin" | "gorge" | "peak" | "forest" | "cave" | "lake")
            )
        })
        .map(|(id, _)| id)
        .collect();
    let site_pool = if wild_pool.is_empty() {
        all_place_ids
    } else {
        &wild_pool
    };
    let mut created = 0usize;
    let mut by_leg: OrdMap<String, &NamedItemDef> = OrdMap::new();
    for (_, _, ndef) in gd.named_items.iter() {
        if !ndef.legendary_key.is_empty() {
            by_leg.insert(ndef.legendary_key.clone(), ndef);
        }
    }
    let mut used = BTreeSet::new();
    for (_, _, leg) in gd.world_history.legendary_items.iter() {
        let is_held = leg.status.eq_ignore_ascii_case("held");
        let resolved_holder = is_held
            .then(|| resolve_living_holder(db, cast_key_to_id, sect_key_to_id, &leg.holder))
            .flatten();
        let (owner_str, is_lost) = if let Some(h) = resolved_holder {
            (Some(h), false)
        } else {
            (
                resolve_lost_relic_place(db, place_cid_to_id, site_pool, rng, &leg.extra),
                true,
            )
        };
        let ndef = by_leg
            .get(&leg.key)
            .copied()
            .or_else(|| gd.named_items.get_by_key(&leg.key));
        let tpl_id = if let Some(n) = ndef {
            used.insert(n.id.clone());
            n.id.clone()
        } else {
            leg.key.clone()
        };
        let grade = ndef.map_or(4, |n| i64::from(n.grade.max(3)));
        let mut extras = OrdMap::new();
        insert_extra_str(&mut extras, "lore", &leg.story);
        insert_extra_str(&mut extras, "element", &leg.element);
        insert_extra_str(&mut extras, "name_han", &leg.name_han);
        if is_lost && let Some(ref pl) = owner_str {
            extras.insert("place_id".to_owned(), Value::String(pl.clone()));
        }
        if insert_named_relic(
            db,
            NamedRelicSpec {
                tpl_id,
                named_key: leg.key.clone(),
                name: leg.name.clone(),
                owner_id: owner_str,
                lost: is_lost,
                grade,
                base_val: 4_000.0 + (grade as f64) * 1_500.0,
                extras,
                ndef,
            },
        ) {
            created += 1;
        }
    }
    for (_, _, ndef) in gd.named_items.iter() {
        if !ndef.unique || used.contains(&ndef.id) {
            continue;
        }
        let (owner_str, is_lost) = if let Some(h) =
            resolve_living_holder(db, cast_key_to_id, sect_key_to_id, &ndef.holder)
        {
            (Some(h), false)
        } else {
            let loc = (!site_pool.is_empty()).then(|| {
                format!(
                    "l{}",
                    site_pool[rng.rand_bounded(site_pool.len() as u32) as usize].get()
                )
            });
            (loc, true)
        };
        let mut extras = OrdMap::new();
        if is_lost && let Some(ref pl) = owner_str {
            extras.insert("place_id".to_owned(), Value::String(pl.clone()));
        }
        let grade = i64::from(ndef.grade.max(1));
        if insert_named_relic(
            db,
            NamedRelicSpec {
                tpl_id: ndef.id.clone(),
                named_key: ndef.id.clone(),
                name: ndef.name.clone(),
                owner_id: owner_str,
                lost: is_lost,
                grade,
                base_val: 600.0 + (grade as f64) * 550.0,
                extras,
                ndef: Some(ndef),
            },
        ) {
            created += 1;
        }
    }
    created
}
