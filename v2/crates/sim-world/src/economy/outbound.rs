//! One shared gate for every item that leaves a person's hands (market sale, pawn, barter,
//! auction consignment).
//!
//! Mirrors `market.gd:validate_outbound_item` and `is_forbidden_manual_here`.

use serde_json::Value;
use sim_core::{IdKey, ItemId, PersonId, PlaceId, RegionId};
use sim_data::{ItemRecord, PersonRecord};
use sim_rules::items::slots::extract_equipped_ids;
use sim_state::{WorldDb, parse_prefixed_id};

use super::market_ops::{market_access_check, market_for_place};

/// True when `item` was destroyed or routed out of the world.
#[must_use]
pub fn is_destroyed(item: &ItemRecord) -> bool {
    item.extras
        .get("destroyed_year")
        .is_some_and(|v| !v.is_null())
}

/// True for a *Phù Bảo* with no charges left.
#[must_use]
pub fn is_spent_phu_bao(item: &ItemRecord) -> bool {
    item.is_phu_bao == Some(true) && item.charges.unwrap_or(0.0) <= 0.0
}

/// True for a herb still growing in a plot.
#[must_use]
pub fn is_planted_herb(item: &ItemRecord) -> bool {
    item.kind.as_deref() == Some("herb")
        && item
            .plot
            .as_ref()
            .or_else(|| item.extras.get("plot"))
            .and_then(Value::as_f64)
            .is_some_and(|p| p >= 0.0)
}

/// True when `item` is a sect manual and `place_id` lies in its owner sect's territory.
#[must_use]
pub fn is_forbidden_manual_here(db: &WorldDb, item: &ItemRecord, place_id: &str) -> bool {
    let owner = item
        .extras
        .get("sect_owner_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    if owner.is_empty() {
        return false;
    }
    let Some(place) = parse_prefixed_id::<PlaceId>("l", place_id).and_then(|pl| db.places.get(pl))
    else {
        return false;
    };
    if place.holder.as_ref().and_then(Value::as_str) == Some(owner)
        || place.sect_id.as_deref() == Some(owner)
    {
        return true;
    }
    let region_holder = place
        .region_id
        .as_deref()
        .and_then(|r| r.parse::<RegionId>().ok())
        .and_then(|r| db.regions.get(r))
        .and_then(|r| r.holder.as_ref())
        .and_then(Value::as_str);
    region_holder == Some(owner)
        || market_for_place(db, place_id).is_some_and(|(_, msid)| msid == owner)
}

fn slotted_ids(v: Option<&Value>, out: &mut Vec<String>) {
    let mut push = |e: &Value| {
        let id = e
            .as_str()
            .or_else(|| e.get("item_id").and_then(Value::as_str))
            .or_else(|| e.get("id").and_then(Value::as_str));
        if let Some(s) = id.filter(|s| !s.is_empty()) {
            out.push(s.to_owned());
        }
    };
    match v {
        Some(Value::Array(arr)) => arr.iter().for_each(&mut push),
        Some(Value::Object(map)) => map.values().for_each(&mut push),
        Some(other) => push(other),
        None => {}
    }
}

fn entry_matches_item(entry: &Value, key: &str) -> bool {
    entry.as_str() == Some(key)
        || entry.get("item_id").and_then(Value::as_str) == Some(key)
        || entry.get("id").and_then(Value::as_str) == Some(key)
}

fn strip_item_ref(slot: &mut Option<Value>, key: &str) {
    match slot {
        Some(Value::Array(arr)) => arr.retain(|v| !entry_matches_item(v, key)),
        Some(Value::Object(map)) => map.retain(|_, v| !entry_matches_item(v, key)),
        Some(other) if entry_matches_item(other, key) => *slot = None,
        _ => {}
    }
}

/// Item IDs in use on `p`: equipped gear, slotted *Phù Bảo*, slotted talismans, and talisman pouch.
#[must_use]
pub fn protected_item_ids(p: &PersonRecord) -> Vec<String> {
    let mut out = extract_equipped_ids(p);
    slotted_ids(p.slotted_phu_bao.as_ref(), &mut out);
    slotted_ids(p.slotted_talismans.as_ref(), &mut out);
    slotted_ids(p.talisman_pouch.as_ref(), &mut out);
    out
}

fn manual_template_id(it: &ItemRecord) -> Option<&str> {
    it.template_id
        .as_deref()
        .or_else(|| it.template.as_ref().and_then(Value::as_str))
        .or_else(|| it.extras.get("template_id").and_then(Value::as_str))
        .or_else(|| it.extras.get("template").and_then(Value::as_str))
        .map(str::trim)
        .filter(|s| !s.is_empty())
}

/// Resolves equipped `cong_phap` / manual item IDs matching `p`'s active `main_tech` /
/// `second_tech` / `aux_tech` slots, claiming at most one owned item per active tech slot
/// (pass 1: explicit `item.tech_id`; pass 2: `template_id` fallback for starting manuals)
/// so duplicate copies remain sellable (`RC-W4R4-05`).
#[must_use]
pub fn equipped_manual_item_ids(db: &WorldDb, p: &PersonRecord) -> Vec<String> {
    let mut active_techs: Vec<&str> = Vec::new();
    for t in [p.main_tech.as_deref(), p.second_tech.as_deref()]
        .into_iter()
        .flatten()
        .chain(p.aux_tech.iter().map(String::as_str))
    {
        let clean = t.trim();
        if !clean.is_empty() && !active_techs.contains(&clean) {
            active_techs.push(clean);
        }
    }
    if active_techs.is_empty() {
        return Vec::new();
    }
    let mut owned: Vec<(ItemId, &ItemRecord)> = db
        .items_by_owner(&p.id)
        .iter()
        .filter_map(|&iid| {
            let it = db.items.get(iid)?;
            if it.lost == Some(true) || is_destroyed(it) {
                return None;
            }
            Some((iid, it))
        })
        .collect();
    owned.sort_by_key(|(iid, _)| iid.get());
    let mut out: Vec<String> = Vec::new();
    for tech in active_techs {
        let pass1 = owned.iter().find(|(_, it)| {
            !out.contains(&it.id) && it.tech_id.as_deref().map(str::trim) == Some(tech)
        });
        let picked = pass1.or_else(|| {
            owned.iter().find(|(_, it)| {
                !out.contains(&it.id)
                    && matches!(it.kind.as_deref(), Some("cong_phap" | "manual"))
                    && manual_template_id(it) == Some(tech)
            })
        });
        if let Some((_, it)) = picked {
            out.push(it.id.clone());
        }
    }
    out
}

/// Full protected item ID set including equipped gear, slotted talismans/Phù Bảo, talisman pouch,
/// and equipped starting/active `cong_phap` manuals (`RC-W4R4-05`).
#[must_use]
pub fn protected_item_ids_in_db(db: &WorldDb, p: &PersonRecord) -> Vec<String> {
    let mut out = protected_item_ids(p);
    for id in equipped_manual_item_ids(db, p) {
        if !out.contains(&id) {
            out.push(id);
        }
    }
    out
}

/// Checks that `person_id` may hand over `item_id`, returning v1's reason code when not.
///
/// `require_market` adds the market access and forbidden-manual checks for sales made at
/// `place_id`; barter passes `false` and checks the manual itself. A natal treasure is allowed
/// (v1 only warns): the caller must run [`release_outbound_refs`] once it moves.
///
/// # Errors
/// Returns the reason code of the first failed check.
pub fn validate_outbound_item(
    db: &WorldDb,
    person_id: PersonId,
    place_id: &str,
    item_id: ItemId,
    require_market: bool,
) -> Result<(), String> {
    let person = db.people.get(person_id).ok_or("no_player")?;
    if !person.alive {
        return Err("dead".to_owned());
    }
    if require_market {
        if person.location_id.as_deref() != Some(place_id) {
            return Err("wrong_place".to_owned());
        }
        let access = market_access_check(db, place_id, person.sect_id.as_deref());
        if !access.ok {
            return Err(access.reason);
        }
    }
    let item = db.items.get(item_id).ok_or("not_owned")?;
    if matches!(
        item.kind.as_deref(),
        Some("beast" | "spirit_beast" | "beast_companion" | "insect_colony" | "colony")
    ) || item.extras.get("is_beast").and_then(Value::as_bool) == Some(true)
    {
        return Err("living_companion".to_owned());
    }
    if item.consigned == Some(true)
        || item
            .owner_id
            .as_deref()
            .is_some_and(|o| o.starts_with("auction:"))
    {
        return Err("consigned_item".to_owned());
    }
    if !person.is_player && item.shelf_protected == Some(true) {
        return Err("npc_trade_banned".to_owned());
    }
    if item.owner_id.as_deref() != Some(person_id.to_string().as_str()) || is_destroyed(item) {
        return Err("not_owned".to_owned());
    }
    outbound_block(
        db,
        item,
        &protected_item_ids_in_db(db, person),
        place_id,
        require_market,
        person.is_player,
    )
    .map_or(Ok(()), |r| Err(r.to_owned()))
}

/// The per-item half of [`validate_outbound_item`], for callers that scan a whole inventory.
#[must_use]
pub(super) fn outbound_block(
    db: &WorldDb,
    item: &ItemRecord,
    protected: &[String],
    place_id: &str,
    require_market: bool,
    is_player: bool,
) -> Option<&'static str> {
    if is_destroyed(item) {
        Some("not_owned")
    } else if matches!(
        item.kind.as_deref(),
        Some("beast" | "spirit_beast" | "beast_companion" | "insect_colony" | "colony")
    ) || item.extras.get("is_beast").and_then(Value::as_bool) == Some(true)
    {
        Some("living_companion")
    } else if item.consigned == Some(true)
        || item
            .owner_id
            .as_deref()
            .is_some_and(|o| o.starts_with("auction:"))
    {
        Some("consigned_item")
    } else if !is_player && item.shelf_protected == Some(true) {
        Some("npc_trade_banned")
    } else if protected.contains(&item.id) {
        Some("equipped_item")
    } else if is_planted_herb(item) {
        Some("planted_herb")
    } else if item.bound == Some(true) {
        Some("bound_item")
    } else if item.reserved == Some(true) {
        Some("reserved_item")
    } else if is_spent_phu_bao(item) {
        Some("spent_phu_bao")
    } else if require_market && is_forbidden_manual_here(db, item, place_id) {
        Some("forbidden_sect_manual")
    } else {
        None
    }
}

/// Clears every reference `person_id` still holds to an item that just left their hands.
pub fn release_outbound_refs(db: &mut WorldDb, person_id: PersonId, item_id: ItemId) {
    let key = item_id.to_string();
    let Some(p) = db.people.get_mut(person_id) else {
        return;
    };
    if p.natal_item_id.as_deref() == Some(key.as_str()) {
        sim_rules::dao::revoke_natal_side_tree_subsidy_on_person(p, &key, None, None);
        p.natal_item_id = None;
        p.natal_paused = None;
        p.natal_anchor_season = None;
    }
    strip_item_ref(&mut p.equipped, &key);
    strip_item_ref(&mut p.slotted_phu_bao, &key);
    strip_item_ref(&mut p.talisman_pouch, &key);
    strip_item_ref(&mut p.slotted_talismans, &key);
    if let Some(slots) = p.equip_slots.as_mut() {
        slots.shift_remove(&key);
    }
}

/// Refunds any shared Dao Do points spent in `"item:<item_id>"` when a non-split item departs
/// `owner_id`'s possession (`IC-M2-12` / `RC6-03-P1-14`, delegating to `sim_rules::dao::side_tree::refund_item_tree`).
pub fn refund_departed_item_tree(db: &mut WorldDb, owner_id: PersonId, item_id: ItemId) {
    let Some(p) = db.people.get_mut(owner_id) else {
        return;
    };
    let Some(Value::Object(raw_all)) = p.side_tree_ranks.as_ref() else {
        return;
    };
    let tree_key = format!("item:{item_id}");
    if !raw_all.contains_key(&tree_key) {
        return;
    }
    let mut parsed: sim_core::OrdMap<String, sim_core::OrdMap<String, u32>> =
        sim_core::OrdMap::new();
    for (tk, tv) in raw_all {
        if let Some(inner) = tv.as_object() {
            let mut m = sim_core::OrdMap::new();
            for (nk, nv) in inner {
                if let Some(u) = nv.as_u64() {
                    m.insert(nk.clone(), u.min(u64::from(u32::MAX)) as u32);
                }
            }
            parsed.insert(tk.clone(), m);
        }
    }
    let mut tp = p.tree_points.unwrap_or(0).max(0) as u32;
    let res =
        sim_rules::dao::side_tree::refund_item_tree(&mut parsed, &mut tp, &item_id.to_string());
    if res.removed {
        if let Some(Value::Object(obj)) = p.side_tree_ranks.as_mut() {
            obj.remove(&tree_key);
        }
        p.tree_points = Some(i64::from(tp));
    }
}
