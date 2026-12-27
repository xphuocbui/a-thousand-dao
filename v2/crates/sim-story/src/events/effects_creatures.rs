//! Schema-complete `beast_egg` and `insect_brood` event item builders (`RC16-4A-P1-01`),
//! extracted from `events::effects_items` so every production file stays `<= 780` LOC.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, IdKey, ItemId, PersonId};
use sim_data::{DataVal, GameData, ItemRecord};
use sim_state::WorldDb;

use crate::events::effects_artifact::collect_catalogue_entries;

const DEF_EGG_VALS: [f64; 5] = [120.0, 450.0, 2_200.0, 12_000.0, 45_000.0];
const DEF_EGG_REALMS: [i64; 5] = [0, 0, 1, 2, 3];
const DEF_BROOD_VALS: [f64; 5] = [120.0, 500.0, 2_600.0, 15_000.0, 60_000.0];

fn lookup_cfg_map<'a>(cfg: Option<&'a DataVal>, key: &str) -> Option<&'a DataVal> {
    match cfg? {
        DataVal::Map(m) => m.get(key),
        DataVal::List(l) => l
            .iter()
            .find(|v| v.get("id").and_then(DataVal::as_str) == Some(key)),
        _ => None,
    }
}

fn arr_f64(raw: Option<&DataVal>, idx: usize, defaults: &[f64]) -> f64 {
    if let Some(DataVal::List(l)) = raw
        && !l.is_empty()
    {
        let i = idx.min(l.len() - 1);
        if let Some(v) = l.get(i).and_then(DataVal::as_f64) {
            return v;
        }
    }
    defaults[idx.min(defaults.len() - 1)]
}

fn arr_i64(raw: Option<&DataVal>, idx: usize, defaults: &[i64]) -> i64 {
    if let Some(DataVal::List(l)) = raw
        && !l.is_empty()
    {
        let i = idx.min(l.len() - 1);
        if let Some(v) = l.get(i).and_then(DataVal::as_i64) {
            return v;
        }
    }
    defaults[idx.min(defaults.len() - 1)]
}

/// Grants a schema-complete `beast_egg` or `insect_brood` item matching oracle `item_factory.gd:2197-2284`.
pub(super) fn grant_creature_event_item(
    db: &mut WorldDb,
    data: Option<&GameData>,
    rng: &mut GodotPcg32,
    owner: PersonId,
    kind: &str,
    payload: &Value,
    caps: (i64, i64),
) -> Option<ItemId> {
    let (egg_rar_cap, brood_tier_cap) = caps;
    let element_override = payload
        .get("element")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty());
    if kind == "beast_egg" {
        let cap = egg_rar_cap.max(1);
        let rarity = payload
            .get("rarity")
            .or_else(|| payload.get("rarity_max"))
            .and_then(Value::as_i64)
            .unwrap_or(1)
            .clamp(1, cap);
        let explicit = payload
            .get("family_id")
            .or_else(|| payload.get("family"))
            .or_else(|| payload.get("item"))
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let fam_cfg = data.and_then(|d| d.creatures_linh_thu.config.get("beast_families"));
        let family_id = if let Some(fid) = explicit {
            fid
        } else {
            let pool = collect_catalogue_entries(fam_cfg, "rarity", rarity);
            if pool.is_empty() {
                return None;
            }
            pool[rng.rand_bounded(pool.len() as u32) as usize].clone()
        };
        let fdef = lookup_cfg_map(fam_cfg, &family_id);
        let r_idx = (rarity - 1).max(0) as usize;
        let realm_idx = arr_i64(
            data.and_then(|d| d.creatures_linh_thu.config.get("egg_realm_by_rarity")),
            r_idx,
            &DEF_EGG_REALMS,
        )
        .clamp(0, 4);
        let val = arr_f64(
            data.and_then(|d| d.creatures_linh_thu.config.get("egg_value_by_rarity")),
            r_idx,
            &DEF_EGG_VALS,
        )
        .max(1.0);
        let sp_display = fdef
            .and_then(|f| {
                f.get("name_vi")
                    .or_else(|| f.get("name"))
                    .and_then(DataVal::as_str)
            })
            .filter(|s| !s.is_empty())
            .unwrap_or(&family_id);
        let elem = element_override
            .or_else(|| {
                fdef.and_then(|f| f.get("default_element").and_then(DataVal::as_str))
                    .filter(|s| !s.is_empty())
            })
            .unwrap_or("phong")
            .to_owned();
        let mut tags = vec![
            Value::String("companion".to_owned()),
            Value::String("beast".to_owned()),
        ];
        if let Some(DataVal::List(ftags)) = fdef.and_then(|f| f.get("tags")) {
            for tg in ftags.iter().filter_map(DataVal::as_str) {
                let tv = Value::String(tg.to_owned());
                if !tg.is_empty() && !tags.contains(&tv) {
                    tags.push(tv);
                }
            }
        }
        let egg_name = format!("Trứng {sp_display}");
        let iid = ItemId::from_raw(db.alloc_id("items"))?;
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some(owner.to_string()),
                kind: Some("beast_egg".to_owned()),
                template_id: Some(family_id.clone()),
                template: Some(Value::String(format!("egg_{family_id}_r{rarity}"))),
                family_id: Some(family_id.clone()),
                species: Some(family_id),
                name: Some(egg_name),
                element: Some(elem),
                realm_index: Some(realm_idx),
                tier: Some(realm_idx),
                rarity: Some(rarity),
                qty: Some(1.0),
                value: Some(val),
                tags: Some(Value::Array(tags)),
                ..ItemRecord::default()
            },
        );
        return Some(iid);
    }

    // `insect_brood`: Tier 0 is valid at Luyện Khí (`brood_tier_cap == 0`, only `< 0` rejects).
    if brood_tier_cap < 0 {
        return None;
    }
    let tier = payload
        .get("tier")
        .and_then(Value::as_i64)
        .unwrap_or(brood_tier_cap)
        .clamp(0, brood_tier_cap.clamp(0, 4));
    let explicit = payload
        .get("species_id")
        .or_else(|| payload.get("species"))
        .or_else(|| payload.get("item"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let sp_cfg = data.and_then(|d| d.creatures_linh_trung.config.get("species"));
    let species_id = if let Some(sid) = explicit {
        sid
    } else {
        let pool = collect_catalogue_entries(sp_cfg, "tier", tier);
        if pool.is_empty() {
            return None;
        }
        pool[rng.rand_bounded(pool.len() as u32) as usize].clone()
    };
    let sdef = lookup_cfg_map(sp_cfg, &species_id);
    let val = arr_f64(
        data.and_then(|d| d.creatures_linh_trung.config.get("brood_value_by_tier")),
        tier as usize,
        &DEF_BROOD_VALS,
    )
    .max(1.0);
    let start_count = data
        .and_then(|d| d.creatures_linh_trung.config.get("hatch_start_count"))
        .and_then(DataVal::as_i64)
        .unwrap_or(20)
        .max(1);
    let sp_display = sdef
        .and_then(|s| {
            s.get("name_vi")
                .or_else(|| s.get("name"))
                .and_then(DataVal::as_str)
        })
        .filter(|s| !s.is_empty())
        .unwrap_or(&species_id);
    let elem = element_override
        .or_else(|| {
            sdef.and_then(|s| s.get("element").and_then(DataVal::as_str))
                .filter(|s| !s.is_empty())
        })
        .map(str::to_owned);
    let mut tags = vec![
        Value::String("companion".to_owned()),
        Value::String("insect".to_owned()),
        Value::String("swarm".to_owned()),
    ];
    let sp_tag = Value::String(species_id.clone());
    if !species_id.is_empty() && !tags.contains(&sp_tag) {
        tags.push(sp_tag);
    }
    let mut extras = sim_core::OrdMap::new();
    extras.insert("start_count".to_owned(), json!(start_count));
    let brood_name = format!("Trùng Noãn {sp_display} (T{tier})");
    let iid = ItemId::from_raw(db.alloc_id("items"))?;
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(owner.to_string()),
            kind: Some("insect_brood".to_owned()),
            template_id: Some(species_id.clone()),
            template: Some(Value::String(format!("brood_{species_id}_t{tier}"))),
            species_id: Some(species_id.clone()),
            species: Some(species_id),
            name: Some(brood_name),
            element: elem,
            realm_index: Some(tier),
            tier: Some(tier),
            start_count: Some(start_count),
            qty: Some(1.0),
            value: Some(val),
            tags: Some(Value::Array(tags)),
            extras,
            ..ItemRecord::default()
        },
    );
    Some(iid)
}

/// Resolves the allowed treasure IDs for `realm` from `events_budgets.json` (falling back to
/// empty at Luyện Khí or all catalogue treasures at higher realms when `treasures` is absent).
pub(super) fn allowed_treasures_for_realm(
    budgets: &sim_data::EventsBudgetsDef,
    data: Option<&GameData>,
    realm: i64,
) -> Vec<String> {
    let slug = crate::data_cache::realm_index_to_slug(realm);
    let r_num = realm.clamp(0, 4).to_string();
    if let Some(list) = budgets
        .per_realm
        .get(&slug.to_owned())
        .or_else(|| budgets.per_realm.get(&r_num))
        .and_then(|m| m.get("treasures"))
        .and_then(DataVal::as_list)
    {
        return list
            .iter()
            .filter_map(DataVal::as_str)
            .map(str::to_owned)
            .collect();
    }
    if realm <= 0 {
        return Vec::new();
    }
    data.map(|d| {
        d.items_treasures
            .iter()
            .map(|(_, k, _)| k.to_owned())
            .collect()
    })
    .unwrap_or_default()
}
