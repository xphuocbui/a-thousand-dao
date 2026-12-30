//! Owned event check-talisman eligibility & application helpers (`T-109`).
//! Split from `actions/story_rebirth.rs` to keep every production module `<= 780` LOC.

use serde_json::Value;
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, GameData};
use sim_state::WorldDb;
use sim_story::events::{EventCheck, LiveEvent};

use crate::actions::{item_template_id, parse_item_id, parse_person_id};

/// Finds the player's preferred or first eligible owned event check talisman (`than_hanh`,
/// `an_than`, `an_khi`, or `utility_spec` evade/conceal/event talisman), returning
/// `(item_id, template_id, bonus_pts)` (`T-109` single source of truth shared with `PendingModal`).
#[must_use]
pub(crate) fn find_owned_event_check_talisman(
    db: &WorldDb,
    gd: Option<&GameData>,
    pid: PersonId,
) -> Option<(ItemId, String, f64)> {
    let p_str = pid.to_string();
    let is_event_talisman = |it: &sim_data::ItemRecord| -> bool {
        if it.owner_id.as_deref() != Some(p_str.as_str())
            || it.kind.as_deref() != Some("talisman")
            || it.is_phu_bao == Some(true)
            || it.qty.unwrap_or(0.0) <= 0.0
            || it.reserved.unwrap_or(false)
            || it.consigned.unwrap_or(false)
            || it.lost == Some(true)
            || it
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null())
        {
            return false;
        }
        let tpl = item_template_id(it);
        if matches!(tpl, "than_hanh" | "an_than" | "an_khi") {
            return true;
        }
        gd.and_then(|d| d.crafting_talismans.talismans.get_by_key(tpl))
            .is_some_and(|td| {
                let uk = td
                    .fields
                    .get("use")
                    .or_else(|| td.fields.get("use_kind"))
                    .and_then(DataVal::as_str)
                    .unwrap_or("");
                matches!(uk, "evade" | "conceal" | "event")
            })
    };
    let preferred_iid = db
        .people
        .get(pid)
        .and_then(|p| p.extras.get("utility_talisman_item:event"))
        .and_then(Value::as_str)
        .and_then(parse_item_id)
        .filter(|&iid| db.items.get(iid).is_some_and(is_event_talisman));
    let chosen_iid = preferred_iid.or_else(|| {
        db.items_by_owner(&p_str)
            .iter()
            .copied()
            .find(|&iid| db.items.get(iid).is_some_and(is_event_talisman))
    })?;
    let tpl = db
        .items
        .get(chosen_iid)
        .map(item_template_id)
        .unwrap_or("")
        .to_owned();
    let bonus_pts = gd
        .and_then(|d| {
            d.crafting_talismans
                .talismans
                .get_by_key(&tpl)
                .and_then(|td| td.fields.get("utility_spec")?.get("event_bonus")?.as_f64())
                .or_else(|| {
                    let key = if tpl == "an_than" || tpl == "an_khi" {
                        "an_than_stealth_bonus"
                    } else {
                        "than_hanh_event_bonus"
                    };
                    d.crafting_talismans
                        .config
                        .get(key)
                        .and_then(DataVal::as_f64)
                })
        })
        .unwrap_or(if tpl == "an_than" || tpl == "an_khi" {
            25.0
        } else {
            20.0
        })
        .clamp(5.0, 50.0);
    Some((chosen_iid, tpl, bonus_pts))
}

/// Applies an owned event check talisman to `live.choices[choice_idx]` when requested or armed.
pub(crate) fn apply_event_check_talisman(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    root_id: &str,
    live: &mut LiveEvent,
    choice_idx: usize,
    use_check_talisman: Option<bool>,
) -> Option<ItemId> {
    let pid = parse_person_id(root_id)?;
    if use_check_talisman == Some(false) {
        if let Some(p) = db.people.get_mut(pid) {
            p.extras.shift_remove("utility_talisman:event");
            p.extras.shift_remove("utility_talisman_item:event");
        }
        return None;
    }
    let armed_in_extras = db
        .people
        .get(pid)
        .and_then(|p| p.extras.get("utility_talisman:event"))
        .and_then(Value::as_bool)
        == Some(true);
    let want = use_check_talisman.unwrap_or(armed_in_extras);
    if !want {
        return None;
    }
    let has_check = live
        .choices
        .get(choice_idx)
        .is_some_and(|ch| !matches!(ch.check, EventCheck::None));
    if !has_check {
        return None;
    }
    let (chosen_iid, _tpl, bonus_pts) = find_owned_event_check_talisman(db, gd, pid)?;
    if let Some(ch) = live.choices.get_mut(choice_idx) {
        match &mut ch.check {
            EventCheck::Stat { difficulty, .. } => {
                *difficulty = (*difficulty - bonus_pts).max(0.0);
            }
            EventCheck::Chance { base_prob }
            | EventCheck::RealmCheck { base_prob, .. }
            | EventCheck::Combat { base_prob, .. } => {
                *base_prob = (*base_prob + bonus_pts * 0.01).clamp(0.0, 0.95);
            }
            EventCheck::None => {}
        }
    }
    Some(chosen_iid)
}
