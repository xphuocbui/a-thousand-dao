//! Stage-2A barter appraisal clone-state & slot-target helpers split from `barter_appraisal.rs`.

use serde_json::Value;
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, ProvinceId};
use sim_data::{GameData, ItemRecord, PersonRecord};
use sim_rules::items::slots::{EXTRA_SLOT, EquipConfig, can_equip_in_slot};
use sim_state::{Holder, WorldDb, parse_prefixed_id};
use sim_world::economy::market_eval::{evaluate_npc_item_fit, is_item_unique, v_appraised};

use crate::views::fight::fight_compile::{CompileGraphs, build_full_sheet};
use crate::views::{equipped_slot_map, extract_root_state};

fn set_id_of_named<'a>(gd: &'a GameData, named: &str) -> Option<&'a str> {
    if named.is_empty() {
        return None;
    }
    gd.items_sets
        .sets
        .iter()
        .find(|(_, _, s)| s.pieces.iter().any(|p| p == named))
        .map(|(_, _, s)| s.id.as_str())
}

pub(super) fn artifact_stage1_fit_raw(
    db: &WorldDb,
    gd: Option<&GameData>,
    npc: &PersonRecord,
    item: &ItemRecord,
) -> f64 {
    let root = extract_root_state(npc);
    let el = item.element.as_deref().unwrap_or("").trim();
    let em: f64 = if el.is_empty() {
        0.5
    } else if root.elements.get(el).copied().unwrap_or(0.0) > 0.0 {
        1.0
    } else {
        0.0
    };
    let set_gain: f64 = gd
        .and_then(|d| {
            let named = item.named.as_deref()?;
            let sid = set_id_of_named(d, named)?;
            let worn = equipped_slot_map(npc).values().any(|eid| {
                parse_prefixed_id::<ItemId>("i", eid)
                    .and_then(|iid| db.items.get(iid))
                    .and_then(|it| it.named.as_deref())
                    .is_some_and(|wn| wn != named && set_id_of_named(d, wn) == Some(sid))
            });
            Some(if worn { 1.0 } else { 0.0 })
        })
        .unwrap_or(0.0);
    let (_, base_fit) = evaluate_npc_item_fit(db, npc, item);
    (0.50 * em + 0.40 * set_gain)
        .max(base_fit.max(0.0))
        .clamp(0.0, 1.40)
}

pub(super) fn pick_artifact_slot_target(
    db: &WorldDb,
    gd: &GameData,
    npc: &PersonRecord,
    item: &ItemRecord,
    graphs: CompileGraphs<'_>,
) -> Option<(String, Option<String>)> {
    if item.tier.unwrap_or(0).max(0) > npc.realm_index.max(0) {
        return None;
    }
    let eq_cfg = EquipConfig::from_game_data(gd);
    let sheet = build_full_sheet(npc, db, gd, graphs);
    let ctrl = sheet.cached_control()?;
    let mut base_counts: OrdMap<String, u32> = OrdMap::new();
    for eid in &ctrl.base_used {
        if let Some(sl) = ctrl.slot_of.get(eid) {
            base_counts.insert(sl.clone(), base_counts.get(sl).copied().unwrap_or(0) + 1);
        }
    }
    for (slot_name, cap) in &eq_cfg.base_slots {
        if base_counts.get(slot_name).copied().unwrap_or(0) < *cap
            && can_equip_in_slot(item, slot_name, &eq_cfg)
        {
            return Some((slot_name.clone(), None));
        }
    }
    let usable_extra = if sheet.has_flag("single_artifact") {
        ctrl.limit.min(1)
    } else {
        ctrl.limit
    };
    if (ctrl.extra.len() as i64) < usable_extra {
        return Some((EXTRA_SLOT.to_owned(), None));
    }

    let mut set_pieces: OrdMap<String, Vec<String>> = OrdMap::new();
    for eid in &ctrl.used {
        if let Some(it) = parse_prefixed_id::<ItemId>("i", eid).and_then(|id| db.items.get(id))
            && let Some(n) = it.named.as_deref().filter(|s| !s.is_empty())
            && let Some(sid) = set_id_of_named(gd, n)
        {
            let mut list = set_pieces.get(sid).cloned().unwrap_or_default();
            if !list.iter().any(|x| x == n) {
                list.push(n.to_owned());
                set_pieces.insert(sid.to_owned(), list);
            }
        }
    }
    let nat_id = npc.natal_item_id.as_deref().unwrap_or("");
    let (mut unprot, mut prot) = (Vec::new(), Vec::new());
    for eid in &ctrl.used {
        let Some(eq_it) = parse_prefixed_id::<ItemId>("i", eid).and_then(|id| db.items.get(id))
        else {
            continue;
        };
        let sl = ctrl
            .slot_of
            .get(eid)
            .map(String::as_str)
            .unwrap_or(EXTRA_SLOT);
        if !can_equip_in_slot(item, sl, &eq_cfg) {
            continue;
        }
        let is_set = eq_it
            .named
            .as_deref()
            .and_then(|n| set_id_of_named(gd, n))
            .and_then(|sid| set_pieces.get(sid))
            .is_some_and(|v| v.len() >= 2);
        let row = (v_appraised(eq_it), eid.clone(), sl.to_owned(), eq_it);
        if (!nat_id.is_empty() && eid == nat_id) || is_item_unique(eq_it) || is_set {
            prot.push(row);
        } else {
            unprot.push(row);
        }
    }
    let cmp = |a: &(i64, String, String, &ItemRecord), b: &(i64, String, String, &ItemRecord)| {
        a.0.cmp(&b.0).then_with(|| a.1.cmp(&b.1))
    };
    unprot.sort_by(cmp);
    prot.sort_by(cmp);
    let chosen = unprot.first().or_else(|| {
        prot.first()
            .filter(|w| item.tier.unwrap_or(0) > w.3.tier.unwrap_or(0) || is_item_unique(item))
    })?;
    if chosen.3.tier.unwrap_or(0) > item.tier.unwrap_or(0)
        && chosen.3.grade.unwrap_or(0) >= item.grade.unwrap_or(0)
    {
        return None;
    }
    Some((chosen.2.clone(), Some(chosen.1.clone())))
}

pub(super) fn build_clone_b_state(
    db: &WorldDb,
    npc_pid: PersonId,
    npc: &PersonRecord,
    cand_iid: ItemId,
    cand_item: &ItemRecord,
    slot_swap: (&str, Option<&str>),
    beasts_by_owner: Option<&crate::host_graph_cache::BeastsByOwnerIndex>,
) -> (PersonRecord, WorldDb) {
    let (target_slot, displaced_id) = slot_swap;
    let mut npc_b = npc.clone();
    if let Some(disp) = displaced_id
        && npc_b.natal_item_id.as_deref() == Some(disp)
    {
        npc_b.natal_item_id = None;
        npc_b.natal_seasons = None;
        npc_b.natal_base_seasons = None;
        npc_b.natal_anchor_season = None;
        npc_b.natal_paused = None;
    }
    let mut eq_ids: Vec<String> = Vec::new();
    let mut pins: OrdMap<String, String> = npc.equip_slots.clone().unwrap_or_default();
    for (slot_key, iid) in equipped_slot_map(npc).iter() {
        if displaced_id == Some(iid.as_str()) {
            pins.shift_remove(iid);
            continue;
        }
        if !eq_ids.iter().any(|x| x == iid) {
            eq_ids.push(iid.clone());
        }
        if !pins.contains_key(iid) {
            let base = slot_key.split(':').next().unwrap_or(slot_key);
            if !base.is_empty() {
                pins.insert(iid.clone(), base.to_owned());
            }
        }
    }
    if !eq_ids.iter().any(|x| x == &cand_item.id) {
        eq_ids.push(cand_item.id.clone());
    }
    pins.insert(cand_item.id.clone(), target_slot.to_owned());
    npc_b.equipped = Some(Value::Array(
        eq_ids.into_iter().map(Value::String).collect(),
    ));
    npc_b.equip_slots = Some(pins);

    let mut db_b = WorldDb::new();
    db_b.world.w_clock = db.world.w_clock.clone();
    db_b.upsert_person(npc_pid, npc_b.clone());
    db_b.ledger
        .seed_balance(&Holder::Npc(npc_pid), db.ledger.person_balance(npc_pid));
    for &iid in db.items_by_owner(&npc.id) {
        if let Some(it) = db.items.get(iid) {
            db_b.upsert_item(iid, it.clone());
        }
    }
    let mut cand = cand_item.clone();
    cand.owner_id = Some(npc.id.clone());
    cand.bound = Some(false);
    cand.reserved = Some(false);
    cand.consigned = Some(false);
    cand.lost = Some(false);
    cand.qty = Some(1.0);
    db_b.upsert_item(cand_iid, cand);

    for bid in crate::host_graph_cache::owned_living_beasts(npc, db, beasts_by_owner) {
        if let Some(b) = db.people.get(bid) {
            db_b.upsert_person(bid, b.clone());
        }
    }
    if let Some(sid) = npc.parsed_sect_id()
        && let Some(sect) = db.sects.get(sid)
    {
        db_b.upsert_sect(sid, sect.clone());
        if let Some(hq_pid) = sect
            .hq_place_id
            .as_deref()
            .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
            && let Some(hq) = db.places.get(hq_pid)
        {
            db_b.upsert_place(hq_pid, hq.clone());
            if let Some(pid) = hq
                .province_id
                .as_deref()
                .and_then(|s| parse_prefixed_id::<ProvinceId>("v", s))
                && let Some(prov) = db.provinces.get(pid)
            {
                db_b.provinces.insert_with_id(pid, prov.clone());
            }
        }
    }
    if let Some(home_pid) = npc
        .home_id
        .as_deref()
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        && let Some(home) = db.places.get(home_pid)
    {
        db_b.upsert_place(home_pid, home.clone());
    }
    (npc_b, db_b)
}
