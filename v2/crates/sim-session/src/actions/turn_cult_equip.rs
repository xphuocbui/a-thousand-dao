//! Equipment slot assignment, unequip, and fight-prep talisman resolution helpers for `turn_cult`.

use serde_json::Value;
use sim_combat::tribulation::PrepTalismanUse;
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, GameData, ItemRecord, PersonDiagramRecord, PersonRecord};
use sim_rules::items::{EquipConfig, can_equip_in_slot};
use sim_state::WorldDb;

use super::is_item_available;
use crate::actions::parse_item_id;

/// Input bundle for [`equip_item_array_with_sheet`] (keeps argument count compact).
pub(crate) struct EquipArrayArgs<'a> {
    pub item_id: &'a str,
    pub item: &'a ItemRecord,
    pub slot: Option<&'a str>,
    pub replace_item_id: Option<&'a str>,
    pub eq_cfg: Option<&'a EquipConfig>,
    pub all_items: &'a [ItemRecord],
    pub gd: Option<&'a GameData>,
    pub sheet: Option<&'a sim_rules::character::stat_sheet::StatSheet>,
}

/// Outcome of [`equip_item_array_with_sheet`] carrying target slot and optional displaced item ID.
pub(crate) struct EquipSwapOutcome {
    pub target_slot: String,
    pub displaced: Option<String>,
}

fn parse_slot_target(raw: &str) -> (&str, Option<usize>) {
    let s = raw.trim();
    if let Some((base, idx_s)) = s.split_once(':')
        && let Ok(idx) = idx_s.trim().parse::<usize>()
    {
        return (base.trim(), Some(idx));
    }
    match s {
        "ring1" | "ring_1" => ("ring", Some(0)),
        "ring2" | "ring_2" => ("ring", Some(1)),
        _ => (s, None),
    }
}

/// Extracts canonical ordered equipped IDs and per-item base slot assignments from either
/// `Value::Array` or `Value::Object` (including `Value::Array` multi-slot entries such as
/// `"extra": [...]` or `"ring": [...]`), resolving unpinned items via the 2-pass base-slot
/// assignment rule matching `sim_rules::items::slots::controlled_linear` (`RC-W6AR5-04`).
fn extract_equipped_list_and_slots(
    person: &PersonRecord,
    all_items: &[ItemRecord],
    eq_cfg: Option<&EquipConfig>,
) -> (Vec<String>, sim_core::OrdMap<String, String>) {
    let mut list: Vec<String> = Vec::new();
    let mut raw_pins = person.equip_slots.clone().unwrap_or_default();
    let mut push_unique = |id: &str| {
        if !id.is_empty() && !list.iter().any(|s| s == id) {
            list.push(id.to_owned());
        }
    };
    match person.equipped.as_ref() {
        Some(Value::Array(arr)) => {
            for v in arr {
                if let Some(s) = v.as_str() {
                    push_unique(s);
                }
            }
        }
        Some(Value::Object(map)) => {
            for (k, v) in map {
                let norm_slot = parse_slot_target(k).0.to_owned();
                if let Some(s) = v.as_str() {
                    if !s.is_empty() {
                        raw_pins.insert(s.to_owned(), norm_slot);
                        push_unique(s);
                    }
                } else if let Some(arr) = v.as_array() {
                    for elem in arr {
                        if let Some(s) = elem.as_str()
                            && !s.is_empty()
                        {
                            raw_pins.insert(s.to_owned(), norm_slot.clone());
                            push_unique(s);
                        }
                    }
                }
            }
        }
        _ => {}
    }

    let mut resolved = raw_pins;
    let base_slots = ["weapon", "body", "ward", "ring", "necklace", "utility"];
    let cap_of = |slot: &str| -> usize {
        eq_cfg
            .and_then(|c| {
                c.base_slots
                    .iter()
                    .find(|(s, _)| s == slot)
                    .map(|(_, n)| *n as usize)
            })
            .unwrap_or(if slot == "ring" { 2 } else { 1 })
    };
    let mut used_caps: sim_core::OrdMap<&str, usize> = sim_core::OrdMap::new();
    // Pass 1: count valid explicit pins in base slots.
    for id in &list {
        if let Some(pin) = resolved.get(id).map(String::as_str)
            && let Some(&bs) = base_slots.iter().find(|&&s| s == pin)
        {
            let cur = used_caps.get(&bs).copied().unwrap_or(0);
            used_caps.insert(bs, cur + 1);
        }
    }
    // Pass 2: assign unpinned items to first fitting free base slot, else `extras["slot"]`, else `"extra"`.
    for id in &list {
        if resolved.get(id).is_some_and(|s| !s.is_empty()) {
            continue;
        }
        let assigned = if let Some(cfg) = eq_cfg
            && let Some(rec) = all_items.iter().find(|x| x.id == *id)
        {
            base_slots
                .iter()
                .copied()
                .find(|&bs| {
                    used_caps.get(&bs).copied().unwrap_or(0) < cap_of(bs)
                        && can_equip_in_slot(rec, bs, cfg)
                })
                .map(|bs| {
                    let cur = used_caps.get(&bs).copied().unwrap_or(0);
                    used_caps.insert(bs, cur + 1);
                    bs.to_owned()
                })
                .unwrap_or_else(|| "extra".to_owned())
        } else {
            all_items
                .iter()
                .find(|x| x.id == *id)
                .and_then(|x| x.extras.get("slot").and_then(Value::as_str))
                .filter(|s| !s.is_empty())
                .unwrap_or("extra")
                .to_owned()
        };
        resolved.insert(id.clone(), assigned);
    }
    (list, resolved)
}

/// Equips `args.item` using v1's ordered `equipped` list + `equip_slots` map, supporting atomic
/// slot/item swap (including Ring 1 vs Ring 2 targeting and DAG-safe Natal subsidy revocation,
/// `T-051`), enforcing slot capacities via SSOT `sim_rules::items::slots::controlled_linear`
/// (`RC14-5A-20`), and falling through to free extra slots when unnamed base slots are full
/// (`RC14-5A-60`).
pub(crate) fn equip_item_array_with_sheet(
    person: &mut PersonRecord,
    args: &EquipArrayArgs<'_>,
) -> Result<EquipSwapOutcome, (&'static str, String)> {
    let EquipArrayArgs {
        item_id,
        item: it,
        slot,
        replace_item_id,
        eq_cfg,
        all_items,
        gd,
        sheet,
    } = *args;
    let (mut list, mut slots_map) = extract_equipped_list_and_slots(person, all_items, eq_cfg);
    if list.iter().any(|s| s == item_id) {
        return Err((
            "already_equipped",
            format!("{item_id} is already equipped."),
        ));
    }
    let slot_of_id = |id: &str| -> String {
        slots_map
            .get(id)
            .cloned()
            .unwrap_or_else(|| "extra".to_owned())
    };
    let positions_in_slot = |slot_name: &str| -> Vec<usize> {
        list.iter()
            .enumerate()
            .filter(|(_, id)| slot_of_id(id) == slot_name)
            .map(|(i, _)| i)
            .collect()
    };
    let compute_slot_cap = |slot_name: &str| -> usize {
        if slot_name == "extra" {
            if let (Some(cfg), Some(data), Some(sh)) = (eq_cfg, gd, sheet) {
                let raw_tt = sim_rules::character::rules::than_thuc_unscaled(person, data, sh);
                let non_item_tt_pct = sh.total_except_kind(
                    "than_thuc_pct",
                    sim_rules::character::stat_sheet::ModKind::Item,
                );
                let extra_artifact_slots = sh.total_except_kind(
                    "artifact_slots",
                    sim_rules::character::stat_sheet::ModKind::Item,
                ) as i64;
                let ctrl = sim_rules::items::controlled_linear(
                    person,
                    data,
                    all_items,
                    &list,
                    &sim_rules::items::LinearControlOptions {
                        raw_than_thuc: raw_tt,
                        non_item_than_thuc_pct: non_item_tt_pct,
                        extra_artifact_slots,
                        single_artifact: sh.has_flag("single_artifact"),
                        cfg,
                    },
                );
                let lim = if sh.has_flag("single_artifact") {
                    ctrl.limit.min(1)
                } else {
                    ctrl.limit
                };
                lim.max(1) as usize
            } else if let Some(cfg) = eq_cfg {
                let r_idx = person.realm_index.max(0) as usize;
                let realm_extra = cfg
                    .extra_slots_by_realm
                    .get(r_idx.min(cfg.extra_slots_by_realm.len().saturating_sub(1)))
                    .copied()
                    .unwrap_or(2);
                let caps = sim_rules::dao::person_capabilities(person);
                let has_natal = person
                    .natal_item_id
                    .as_deref()
                    .is_some_and(|s| !s.is_empty());
                let bonus = (if caps.contains(&2) { cfg.cap2_slots } else { 0 })
                    + (if caps.contains(&3) && has_natal {
                        cfg.cap3_slots
                    } else {
                        0
                    });
                (realm_extra + bonus).max(1) as usize
            } else {
                3
            }
        } else {
            eq_cfg
                .and_then(|c| {
                    c.base_slots
                        .iter()
                        .find(|(s, _)| s == slot_name)
                        .map(|(_, n)| *n as usize)
                })
                .unwrap_or(if slot_name == "ring" { 2 } else { 1 })
        }
    };

    let requested = slot.map(str::trim).filter(|s| !s.is_empty());
    let explicit_replace = replace_item_id.map(str::trim).filter(|s| !s.is_empty());
    let (target_slot, replace_pos) = if let Some(rep_id) = explicit_replace {
        let Some(pos) = list.iter().position(|id| id == rep_id) else {
            return Err((
                "replace_target_not_equipped",
                format!("{rep_id} is not currently equipped."),
            ));
        };
        let rep_slot = slot_of_id(&list[pos]);
        if let Some(req_raw) = requested {
            let (req_base, _) = parse_slot_target(req_raw);
            if req_base != rep_slot {
                return Err((
                    "invalid_slot",
                    format!("Item {rep_id} occupies '{rep_slot}', not '{req_base}'."),
                ));
            }
        }
        if let Some(cfg) = eq_cfg
            && !can_equip_in_slot(it, &rep_slot, cfg)
        {
            return Err((
                "invalid_slot",
                format!("Item {item_id} cannot be equipped in slot '{rep_slot}'."),
            ));
        }
        (rep_slot, Some(pos))
    } else if let Some(req_raw) = requested {
        let (req_base, req_idx) = parse_slot_target(req_raw);
        if let Some(cfg) = eq_cfg
            && !can_equip_in_slot(it, req_base, cfg)
        {
            return Err((
                "invalid_slot",
                format!("Item {item_id} cannot be equipped in slot '{req_base}'."),
            ));
        }
        let cap = compute_slot_cap(req_base);
        let in_slot = positions_in_slot(req_base);
        if let Some(idx) = req_idx {
            if idx >= cap {
                return Err((
                    "invalid_slot_index",
                    format!("Slot '{req_base}' index {idx} exceeds capacity {cap}."),
                ));
            }
            if idx < in_slot.len() {
                (req_base.to_owned(), Some(in_slot[idx]))
            } else {
                (req_base.to_owned(), None)
            }
        } else if in_slot.len() < cap {
            (req_base.to_owned(), None)
        } else if let Some(&first_pos) = in_slot.first() {
            (req_base.to_owned(), Some(first_pos))
        } else {
            return Err((
                "slot_full",
                format!("Slot '{req_base}' is full ({}/{cap}).", in_slot.len()),
            ));
        }
    } else {
        let auto_slot = if let Some(cfg) = eq_cfg {
            // RC14-5A-60: Unnamed equip chooses first fitting base slot with free capacity,
            // falling through to `"extra"` when matching base slots are full (`equip_slots.gd`).
            cfg.base_slots
                .iter()
                .find(|(s, cap)| {
                    can_equip_in_slot(it, s, cfg) && positions_in_slot(s).len() < *cap as usize
                })
                .map_or_else(|| "extra".to_owned(), |(s, _)| s.clone())
        } else {
            let base_s = it
                .extras
                .get("slot")
                .and_then(Value::as_str)
                .unwrap_or("extra");
            let base_cap = if base_s == "ring" { 2 } else { 1 };
            if base_s != "extra" && positions_in_slot(base_s).len() < base_cap {
                base_s.to_owned()
            } else {
                "extra".to_owned()
            }
        };
        let cap = compute_slot_cap(&auto_slot);
        let used_in_slot = positions_in_slot(&auto_slot).len();
        if used_in_slot >= cap {
            return Err((
                "slot_full",
                format!("Slot '{auto_slot}' is full ({used_in_slot}/{cap})."),
            ));
        }
        (auto_slot, None)
    };
    crate::actions::dao::check_artifact_equip_closes(
        person,
        it,
        &target_slot,
        replace_pos.is_some(),
        list.len(),
        eq_cfg,
        gd,
    )?;

    let displaced = if let Some(pos) = replace_pos {
        let old_id = std::mem::replace(&mut list[pos], item_id.to_owned());
        slots_map.shift_remove(&old_id);
        slots_map.insert(item_id.to_owned(), target_slot.clone());
        if person.natal_item_id.as_deref() == Some(old_id.as_str()) {
            let old_rec = all_items.iter().find(|x| x.id == old_id);
            sim_rules::dao::revoke_natal_side_tree_subsidy_on_person(person, &old_id, old_rec, gd);
            person.natal_item_id = None;
            person.natal_seasons = Some(0.0);
            person.natal_base_seasons = Some(0);
            person.natal_paused = Some(false);
            person.natal_anchor_season = None;
        }
        Some(old_id)
    } else {
        list.push(item_id.to_owned());
        slots_map.insert(item_id.to_owned(), target_slot.clone());
        None
    };
    person.equip_slots = Some(slots_map);
    person.equipped = Some(Value::Array(list.into_iter().map(Value::String).collect()));
    Ok(EquipSwapOutcome {
        target_slot,
        displaced,
    })
}

/// Unequips a slot name (including indexed `"ring:1"`, `"ring2"`, `"extra:1"`) or item ID for
/// the active player, peeling Natal free ranks DAG-safely (`RC-W6AR5-04`).
pub(crate) fn unequip_item_cmd(
    slot_or_item: &str,
    ctx: &mut crate::actions::ActionCtx<'_>,
) -> sim_api::Reply {
    let Some(pid) = crate::views::resolve_person_id(None, ctx.session, ctx.db) else {
        return crate::actions::err("no_player", "no active character");
    };
    let owner_key = pid.to_string();
    let owned_items: Vec<ItemRecord> = ctx
        .db
        .items_by_owner(&owner_key)
        .iter()
        .filter_map(|&id| ctx.db.items.get(id).cloned())
        .collect();
    let eq_cfg = ctx.game_data.map(EquipConfig::from_game_data);
    let nit = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.natal_item_id.as_deref())
        .and_then(crate::actions::parse_item_id)
        .and_then(|id| ctx.db.items.get(id).cloned());
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return crate::actions::err("no_player", "character missing");
    };
    match unequip_item_array_full(
        person,
        slot_or_item,
        nit.as_ref(),
        ctx.game_data,
        &owned_items,
        eq_cfg.as_ref(),
    ) {
        Some(removed) => crate::actions::ack(
            "unequip_item",
            format!("unequipped {removed} ({slot_or_item})"),
        ),
        None => crate::actions::err("not_equipped", format!("{slot_or_item} is not equipped.")),
    }
}

/// Unequips a slot name or item ID from v1's array or legacy map, resetting natal tenure if matching.
pub(crate) fn unequip_item_array(person: &mut PersonRecord, slot_or_item: &str) -> Option<String> {
    unequip_item_array_with_context(person, slot_or_item, None, None)
}

/// Unequips a slot name or item ID with full item/data context so Natal free ranks peel DAG-safely.
pub(crate) fn unequip_item_array_with_context(
    person: &mut PersonRecord,
    slot_or_item: &str,
    natal_item: Option<&ItemRecord>,
    gd: Option<&GameData>,
) -> Option<String> {
    let eq_cfg = gd.map(EquipConfig::from_game_data);
    unequip_item_array_full(person, slot_or_item, natal_item, gd, &[], eq_cfg.as_ref())
}

fn unequip_item_array_full(
    person: &mut PersonRecord,
    slot_or_item: &str,
    natal_item: Option<&ItemRecord>,
    gd: Option<&GameData>,
    all_items: &[ItemRecord],
    eq_cfg: Option<&EquipConfig>,
) -> Option<String> {
    let (mut list, mut temp_slots) = extract_equipped_list_and_slots(person, all_items, eq_cfg);
    if list.is_empty() {
        return None;
    }
    let clean = slot_or_item.trim();
    let pos = list.iter().position(|id| id == clean).or_else(|| {
        let (base_slot, slot_idx) = parse_slot_target(clean);
        let matches: Vec<usize> = list
            .iter()
            .enumerate()
            .filter(|(_, id)| {
                temp_slots
                    .get(id.as_str())
                    .map(String::as_str)
                    .unwrap_or("extra")
                    == base_slot
            })
            .map(|(i, _)| i)
            .collect();
        slot_idx.map_or_else(|| matches.first().copied(), |idx| matches.get(idx).copied())
    })?;
    let removed = list.remove(pos);
    temp_slots.shift_remove(&removed);
    if person.natal_item_id.as_deref() == Some(removed.as_str()) {
        sim_rules::dao::revoke_natal_side_tree_subsidy_on_person(person, &removed, natal_item, gd);
        person.natal_item_id = None;
        person.natal_seasons = Some(0.0);
        person.natal_base_seasons = Some(0);
        person.natal_paused = Some(false);
        person.natal_anchor_season = None;
    }
    person.equip_slots = Some(temp_slots);
    person.equipped = Some(Value::Array(list.into_iter().map(Value::String).collect()));
    Some(removed)
}

fn active_diagram_record<'a>(
    person: &'a PersonRecord,
    active_preset: &str,
) -> Option<&'a PersonDiagramRecord> {
    match active_preset {
        "foreseen" => person
            .diagram_preset_foreseen
            .as_ref()
            .or(person.diagram.as_ref()),
        "ambush" => person
            .diagram_preset_ambush
            .as_ref()
            .or(person.diagram.as_ref()),
        _ => person
            .diagram
            .as_ref()
            .or(person.diagram_preset_foreseen.as_ref()),
    }
}

fn resolve_prep_talisman_from_raw(
    raw: &str,
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    is_offense: bool,
    has_ward_gear: bool,
) -> Option<(PrepTalismanUse, ItemId)> {
    let expected_use = if is_offense {
        "prep_offense"
    } else {
        "prep_defense"
    };
    let p_str = person.id.as_str();
    let check_item = |iid: ItemId, it: &ItemRecord| -> Option<(PrepTalismanUse, ItemId)> {
        if !is_item_available(it, p_str)
            || it.kind.as_deref() != Some("talisman")
            || it.is_phu_bao == Some(true)
        {
            return None;
        }
        let tpl = it
            .template_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| it.template.as_ref().and_then(Value::as_str))?;
        let tdef = gd.crafting_talismans.talismans.get_by_key(tpl)?;
        let cat = if !tdef.category.is_empty() {
            tdef.category.as_str()
        } else {
            tdef.fields
                .get("category")
                .and_then(DataVal::as_str)
                .unwrap_or("")
        };
        let use_k = if !tdef.use_kind.is_empty() {
            tdef.use_kind.as_str()
        } else {
            tdef.fields
                .get("use")
                .and_then(DataVal::as_str)
                .unwrap_or("")
        };
        let tier = it.tier.or(it.grade).unwrap_or(0);
        if cat != "fight_prep" || use_k != expected_use || tier > person.realm_index {
            return None;
        }
        if tpl == "huyen_thuan_phu" && !has_ward_gear {
            return None;
        }
        Some((
            PrepTalismanUse {
                template: tpl.to_owned(),
                tier: tier as i32,
            },
            iid,
        ))
    };
    if let Some(iid) = parse_item_id(raw)
        && let Some(it) = db.items.get(iid)
    {
        return check_item(iid, it);
    }
    for &iid in db.items_by_owner(p_str) {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        let matches = it.id == raw
            || it.template_id.as_deref() == Some(raw)
            || it.template.as_ref().and_then(Value::as_str) == Some(raw);
        if matches && let Some(found) = check_item(iid, it) {
            return Some(found);
        }
    }
    None
}

/// Reads fight-prep talismans from active preset `PersonDiagramRecord.{offense,defense}_talisman`
/// with legacy fallback `extras["offense_prep"|"defense_prep"]` only (`IC-01`, `RC5A-P0-05`).
pub(super) fn resolve_fight_prep_slot(
    person: &PersonRecord,
    active_preset: &str,
    db: &WorldDb,
    gd: &GameData,
    is_offense: bool,
    has_ward_gear: bool,
) -> Option<(PrepTalismanUse, Option<ItemId>)> {
    let diag_raw = active_diagram_record(person, active_preset).and_then(|d| {
        if is_offense {
            d.offense_talisman.as_deref()
        } else {
            d.defense_talisman.as_deref()
        }
    });
    if let Some(raw) = diag_raw.map(str::trim).filter(|s| !s.is_empty()) {
        return resolve_prep_talisman_from_raw(raw, person, db, gd, is_offense, has_ward_gear)
            .map(|(u, iid)| (u, Some(iid)));
    }
    let leg_key = if is_offense {
        "offense_prep"
    } else {
        "defense_prep"
    };
    let leg_val = person.extras.get(leg_key)?;
    if let Some(raw) = leg_val.as_str().map(str::trim).filter(|s| !s.is_empty()) {
        return resolve_prep_talisman_from_raw(raw, person, db, gd, is_offense, has_ward_gear)
            .map(|(u, iid)| (u, Some(iid)));
    }
    if let Some(obj) = leg_val.as_object() {
        let tpl = obj
            .get("template")
            .or_else(|| obj.get("template_id"))
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())?;
        return resolve_prep_talisman_from_raw(tpl, person, db, gd, is_offense, has_ward_gear)
            .map(|(u, iid)| (u, Some(iid)));
    }
    None
}

/// Clears consumed/exhausted fight-prep slots from active preset `PersonDiagramRecord` (`IC-01`).
pub(super) fn clear_exhausted_prep_slot(
    db: &mut WorldDb,
    pid: PersonId,
    active_preset: &str,
    is_offense: bool,
) {
    let p_str = pid.to_string();
    let has_stock = |db: &WorldDb, raw: &str| -> bool {
        if let Some(iid) = parse_item_id(raw) {
            return db
                .items
                .get(iid)
                .is_some_and(|it| is_item_available(it, &p_str));
        }
        db.items_by_owner(&p_str).iter().any(|&iid| {
            db.items.get(iid).is_some_and(|it| {
                is_item_available(it, &p_str)
                    && it.kind.as_deref() == Some("talisman")
                    && it.is_phu_bao != Some(true)
                    && (it.template_id.as_deref() == Some(raw)
                        || it.template.as_ref().and_then(Value::as_str) == Some(raw))
            })
        })
    };
    let (clear_diag, clear_foreseen, clear_ambush, clear_legacy) = {
        let Some(p) = db.people.get(pid) else {
            return;
        };
        fn prep_slot_of(d: Option<&PersonDiagramRecord>, is_offense: bool) -> Option<&str> {
            let r = d?;
            if is_offense {
                r.offense_talisman.as_deref()
            } else {
                r.defense_talisman.as_deref()
            }
        }
        let cd = prep_slot_of(p.diagram.as_ref(), is_offense).is_some_and(|r| !has_stock(db, r));
        let cf = (active_preset == "foreseen" || p.diagram_preset_foreseen.is_some())
            && prep_slot_of(p.diagram_preset_foreseen.as_ref(), is_offense)
                .is_some_and(|r| !has_stock(db, r));
        let ca = active_preset == "ambush"
            && prep_slot_of(p.diagram_preset_ambush.as_ref(), is_offense)
                .is_some_and(|r| !has_stock(db, r));
        let leg_k = if is_offense {
            "offense_prep"
        } else {
            "defense_prep"
        };
        let cl = p.extras.get(leg_k).is_some_and(|v| {
            let raw = v
                .as_str()
                .or_else(|| {
                    v.get("template")
                        .or_else(|| v.get("template_id"))
                        .and_then(Value::as_str)
                })
                .unwrap_or("");
            raw.is_empty() || !has_stock(db, raw)
        });
        (cd, cf, ca, cl)
    };
    if let Some(p) = db.people.get_mut(pid) {
        let clear_in = |opt: &mut Option<PersonDiagramRecord>| {
            if let Some(d) = opt.as_mut() {
                if is_offense {
                    d.offense_talisman = None;
                } else {
                    d.defense_talisman = None;
                }
            }
        };
        if clear_diag {
            clear_in(&mut p.diagram);
        }
        if clear_foreseen {
            clear_in(&mut p.diagram_preset_foreseen);
        }
        if clear_ambush {
            clear_in(&mut p.diagram_preset_ambush);
        }
        if clear_legacy {
            p.extras.shift_remove(if is_offense {
                "offense_prep"
            } else {
                "defense_prep"
            });
        }
    }
}
