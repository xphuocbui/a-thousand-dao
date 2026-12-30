//! Lightweight folded gameplay advisor summary eliminating 6 per-tick HUD RPCs (`T-109`).
//!
//! Aligned strictly to canonical `WorldDb`, `SessionState`, `GameData`, and `sim-rules`
//! schemas (`RC-W5AR6-01`, `RC-W5AR6-04`) with zero full-view DTO allocations.

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::AdvisorSummaryDto;
use sim_core::{PersonId, PlaceId};
use sim_data::{GameData, PersonRecord};
use sim_rules::items::slots::EquipConfig;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use super::{
    beast_loyalty, equipped_slot_map, is_item_not_lost_or_destroyed, is_place_visible,
    item_template_id, json_f64,
};
use crate::host_graph_cache::BeastsByOwnerIndex;

/// Computes [`AdvisorSummaryDto`] for the active living mortal player, or `None` in observer mode
/// or when no living player exists.
#[must_use]
pub fn build_advisor_summary(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    observer_mode: bool,
    abs_season: i64,
    beasts_by_owner: Option<&BeastsByOwnerIndex>,
) -> Option<AdvisorSummaryDto> {
    if observer_mode || session.life_over || session.player_id.is_empty() {
        return None;
    }
    let pid = session.player_id.parse::<PersonId>().ok()?;
    let person = db.people.get(pid)?;
    if !person.alive {
        return None;
    }
    let p_str = person.id.as_str();

    let ripe_herb_count = count_ripe_herbs(person, p_str, db, gd);
    let alchemy_ready = is_alchemy_ready(person, p_str, db);
    let abode_upkeep_shortfall = person.abode_unpaid.unwrap_or(0) > 0;
    let unspent_dao_points = person.tree_points.unwrap_or(0).max(0) as u32;
    let active_auction_count = count_visible_open_auctions(session, db, observer_mode);
    let claim_box_count = db
        .claim_box_items_for(p_str)
        .into_iter()
        .filter(|&iid| db.items.get(iid).is_some_and(is_item_not_lost_or_destroyed))
        .count() as u32;
    let (sect_duty_available, urgent_quest_count) =
        compute_quest_signals(person, p_str, db, gd, abs_season);
    let beast_ready_count = compute_beast_signals(person, p_str, db, beasts_by_owner);
    let great_project_pending = person
        .location_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .is_some_and(|loc| db.great_projects.contains_key(loc));

    let injured = person.vitality.clamp(0.0, 1.0) < 0.7;
    let unequipped_gear_slot = has_unequipped_gear_slot(person, gd);
    let formation_issue = gd.is_some_and(|data| {
        let rep = sim_world::build_gen::preflight::analyze_person(person, data, Some(db), None);
        rep.warning_count > 0 || rep.error_count > 0
    });
    let tribulation_ready = is_tribulation_ready(person, session, gd);

    Some(AdvisorSummaryDto {
        ripe_herb_count,
        alchemy_ready,
        unspent_dao_points,
        claim_box_count,
        active_auction_count,
        sect_duty_available,
        urgent_quest_count,
        injured,
        beast_ready_count,
        formation_issue,
        abode_upkeep_shortfall,
        unequipped_gear_slot,
        great_project_pending,
        tribulation_ready,
    })
}

/// Counts ripe planted spirit herbs using typed `ItemRecord.plot` (`herb_growth::parse_plot_index`)
/// and legacy `person.extras["herb_plots"]` fallback (`RC-W5AR6-01`).
#[must_use]
pub(crate) fn count_ripe_herbs(
    person: &PersonRecord,
    p_str: &str,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> u32 {
    let mut ripe_herb_count = 0_u32;
    let mut item_plot_seen = BTreeSet::new();
    for &iid in db.items_by_owner(p_str) {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if !is_item_not_lost_or_destroyed(it)
            || it.kind.as_deref() != Some("herb")
            || it.qty.unwrap_or(1.0) <= 0.0
        {
            continue;
        }
        let Some(idx) = crate::ticker::helpers::herb_growth::parse_plot_index(it.plot.as_ref())
        else {
            continue;
        };
        item_plot_seen.insert(idx);
        let hid = item_template_id(it);
        let mature_y = hid
            .and_then(|k| gd.and_then(|d| d.items_herbs.herbs.get_by_key(k)))
            .map_or(1.0, |h| h.mature_years.max(0.25));
        if it.age.unwrap_or(0.0) + 1e-9 >= mature_y {
            ripe_herb_count = ripe_herb_count.saturating_add(1);
        }
    }
    if let Some(saved_plots) = person.extras.get("herb_plots").and_then(Value::as_array) {
        for (i, entry) in saved_plots.iter().enumerate() {
            if item_plot_seen.contains(&i) {
                continue;
            }
            let age = json_f64(Some(entry), "age", 0.0);
            let mature = json_f64(Some(entry), "mature_age", 4.0).max(0.01);
            if age >= mature {
                ripe_herb_count = ripe_herb_count.saturating_add(1);
            }
        }
    }
    ripe_herb_count
}

fn dormant_contains(val: Option<&Value>, wid: &str) -> bool {
    let base = sim_world::provinces::abode_land::work_base_id(wid);
    let matches = |s: &str| {
        let bare = s
            .strip_prefix("w:")
            .or_else(|| s.strip_prefix("f:"))
            .unwrap_or(s);
        s == wid || bare == wid || sim_world::provinces::abode_land::work_base_id(bare) == base
    };
    match val {
        Some(Value::Array(arr)) => arr.iter().filter_map(Value::as_str).any(matches),
        Some(Value::Object(m)) => m
            .iter()
            .any(|(k, v)| v.as_bool() == Some(true) && matches(k)),
        _ => false,
    }
}

fn has_valid_abode_slot(person: &PersonRecord) -> bool {
    match person.abode_slot.as_ref() {
        Some(Value::String(s)) => !s.trim().is_empty(),
        Some(Value::Number(_)) => true,
        Some(Value::Object(m)) => ["id", "slot", "label", "place_id"].iter().any(|k| {
            m.get(*k).is_some_and(|v| {
                v.as_str().is_some_and(|s| !s.trim().is_empty()) || v.as_i64().is_some()
            })
        }),
        _ => false,
    }
}

fn is_alchemy_work_key(wid: &str) -> bool {
    let low = wid.to_ascii_lowercase();
    low.contains("alchemy") || low.contains("furnace") || low.contains("dan")
}

fn is_alchemy_ready(person: &PersonRecord, p_str: &str, db: &WorldDb) -> bool {
    let owned_grade = person.abode_grade.unwrap_or(0);
    let rented_grade = person
        .extras
        .get("residence_grade")
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let has_abode = owned_grade.max(rented_grade) > 0 || has_valid_abode_slot(person);
    if !has_abode {
        return false;
    }
    if sim_rules::dao::person_capabilities(person).contains(&10) {
        return true;
    }
    let place = person
        .home_id
        .as_deref()
        .or(person.location_id.as_deref())
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        .and_then(|lid| db.places.get(lid));
    let abode_dormant = place
        .and_then(|pl| pl.qi.as_ref())
        .and_then(|q| q.get("abode"))
        .and_then(|a| a.get("dormant"));
    let res_dormant = place
        .and_then(|pl| pl.qi.as_ref())
        .and_then(|q| q.get("residences"))
        .and_then(|r| r.get(p_str))
        .and_then(|r| r.get("dormant"));
    let extra_dormant = person.extras.get("dormant_works");
    let layer1_rec = place
        .and_then(|pl| pl.qi.as_ref())
        .and_then(|q| q.get("layer1"))
        .and_then(|l1| l1.get(p_str))
        .and_then(|rec| rec.get("works").or(Some(rec)))
        .and_then(Value::as_object);
    let is_dormant = |wid: &str| {
        dormant_contains(abode_dormant, wid)
            || dormant_contains(res_dormant, wid)
            || dormant_contains(extra_dormant, wid)
            || layer1_rec
                .and_then(|m| m.get(wid))
                .and_then(|v| v.get("dormant"))
                .and_then(Value::as_bool)
                == Some(true)
    };
    let built_extra = person
        .extras
        .get("abode_works")
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .any(|w| is_alchemy_work_key(w) && !is_dormant(w))
        });
    let built_level = person
        .extras
        .get("abode_work_levels")
        .and_then(Value::as_object)
        .is_some_and(|m| {
            m.iter().any(|(k, v)| {
                is_alchemy_work_key(k) && v.as_i64().unwrap_or(0) > 0 && !is_dormant(k)
            })
        });
    let built_formation = person
        .formations
        .as_ref()
        .and_then(Value::as_object)
        .is_some_and(|m| {
            m.iter().any(|(k, v)| {
                is_alchemy_work_key(k)
                    && (v.as_i64().unwrap_or(0) > 0
                        || v.get("level").and_then(Value::as_i64).unwrap_or(0) > 0)
                    && !is_dormant(k)
            })
        });
    let built_layer1 = layer1_rec.is_some_and(|m| {
        m.iter().any(|(k, v)| {
            is_alchemy_work_key(k)
                && (v.as_i64().unwrap_or(0) > 0
                    || v.get("level").and_then(Value::as_i64).unwrap_or(0) > 0
                    || v.as_bool() == Some(true))
                && !is_dormant(k)
        })
    });
    built_extra || built_level || built_formation || built_layer1
}

/// Counts `"open"` / `"live"` auctions at places visible to the player (`RC-W5AR6-04`).
#[must_use]
pub(crate) fn count_visible_open_auctions(
    session: &SessionState,
    db: &WorldDb,
    observer_mode: bool,
) -> u32 {
    let mut active = 0_u32;
    for (_, auc) in db.auctions.iter() {
        if !matches!(auc.status.as_str(), "open" | "live") {
            continue;
        }
        let visible = parse_prefixed_id::<PlaceId>("l", &auc.place_id)
            .and_then(|lid| db.places.get(lid))
            .is_some_and(|pl| is_place_visible(pl, Some(session), db, observer_mode));
        if visible {
            active = active.saturating_add(1);
        }
    }
    active
}

fn is_sect_offer_obj(
    map: Option<&serde_json::Map<String, Value>>,
    fields: Option<&sim_core::OrdMap<String, Value>>,
    gd: Option<&GameData>,
) -> bool {
    let get_val = |k: &str| -> Option<&Value> {
        map.and_then(|m| m.get(k))
            .or_else(|| fields.and_then(|f| f.get(k)))
    };
    let contrib = get_val("sect_contrib_bonus")
        .or_else(|| get_val("contrib_bonus"))
        .or_else(|| get_val("contribution"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    if contrib > 0.0 {
        return true;
    }
    let tpl = get_val("template_id")
        .and_then(Value::as_str)
        .and_then(|tid| gd.and_then(|d| d.quest_templates.get_by_key(tid)));
    let kind = get_val("offer_kind")
        .or_else(|| get_val("kind"))
        .and_then(Value::as_str)
        .or_else(|| tpl.and_then(|t| t.offer_kinds.first().map(String::as_str)))
        .unwrap_or("")
        .to_ascii_lowercase();
    kind.contains("sect") || kind.contains("tong")
}

fn compute_quest_signals(
    person: &PersonRecord,
    p_str: &str,
    db: &WorldDb,
    gd: Option<&GameData>,
    abs_season: i64,
) -> (bool, u32) {
    let declined: BTreeSet<&str> = person
        .extras
        .get("declined_quest_offers")
        .and_then(Value::as_array)
        .map(|arr| arr.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default();
    let mut urgent_quest_count = 0_u32;
    let mut has_sect_offer = false;

    for (qid, rec) in db.quests.iter() {
        let owner = rec
            .fields
            .get("person_id")
            .or_else(|| rec.fields.get("player_id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty());
        if owner.is_some_and(|o| o != p_str) {
            continue;
        }
        let status = rec
            .fields
            .get("status")
            .and_then(Value::as_str)
            .unwrap_or("active");
        if status == "offered" {
            if !declined.contains(qid.as_str()) && is_sect_offer_obj(None, Some(&rec.fields), gd) {
                has_sect_offer = true;
            }
            continue;
        }
        if !matches!(status, "active" | "accepted" | "open") {
            continue;
        }
        let urgent = if let Some(rem) = rec.fields.get("timeout_left").and_then(Value::as_i64) {
            rem <= 4
        } else if let Some(dl) = rec
            .fields
            .get("deadline_season")
            .or_else(|| rec.fields.get("deadline"))
            .and_then(Value::as_i64)
        {
            dl - abs_season <= 4
        } else {
            false
        };
        if urgent {
            urgent_quest_count = urgent_quest_count.saturating_add(1);
        }
    }

    if !has_sect_offer {
        'boards: for (bid, board) in db.quest_boards.iter() {
            for (idx, slot) in board.slots.iter().enumerate() {
                let oid = slot
                    .get("id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map_or_else(|| format!("{bid}:{idx}"), str::to_owned);
                if declined.contains(oid.as_str()) {
                    continue;
                }
                if is_sect_offer_obj(slot.as_object(), None, gd) {
                    has_sect_offer = true;
                    break 'boards;
                }
            }
        }
    }

    let has_sect = person
        .sect_id
        .as_deref()
        .is_some_and(|s| !s.trim().is_empty());
    (has_sect && has_sect_offer, urgent_quest_count)
}

fn compute_beast_signals(
    person: &PersonRecord,
    p_str: &str,
    db: &WorldDb,
    beasts_by_owner: Option<&BeastsByOwnerIndex>,
) -> u32 {
    let mut ready = 0_u32;
    let candidates: &[PersonId] = match beasts_by_owner {
        Some(idx) if !p_str.is_empty() => idx.get(p_str),
        Some(_) => &[],
        None => db.living(),
    };
    for &bid in candidates {
        let Some(b) = db.people.get(bid) else {
            continue;
        };
        if !b.alive || !b.is_beast || b.owner_id.as_deref() != Some(p_str) {
            continue;
        }
        // Living beasts are always hatched in live `BeastsDetailView` (`RC15-5C-01`).
        if beast_loyalty(b) < 40.0 {
            ready = ready.saturating_add(1);
        }
    }
    if let Some(arr) = person.insect_colonies.as_ref().and_then(Value::as_array) {
        for c in arr {
            if c.get("reserved").and_then(Value::as_bool) == Some(true)
                || c.get("consigned").and_then(Value::as_bool) == Some(true)
            {
                continue;
            }
            let pop = c
                .get("population")
                .or_else(|| c.get("count"))
                .and_then(Value::as_i64)
                .unwrap_or(10);
            let breed_target = c.get("breed_target").and_then(Value::as_i64);
            if pop == 0 || breed_target.is_some_and(|bt| pop >= bt) {
                ready = ready.saturating_add(1);
            }
        }
    }
    ready
}

fn slot_key_matches_base(key: &str, base: &str) -> bool {
    if key == base {
        return true;
    }
    let Some(rest) = key.strip_prefix(base) else {
        return false;
    };
    let rest = rest
        .strip_prefix(':')
        .or_else(|| rest.strip_prefix('_'))
        .unwrap_or(rest);
    !rest.is_empty() && rest.bytes().all(|b| b.is_ascii_digit())
}

fn has_unequipped_gear_slot(person: &PersonRecord, gd: Option<&GameData>) -> bool {
    let slot_map = equipped_slot_map(person);
    let cfg = gd.map_or_else(EquipConfig::default, EquipConfig::from_game_data);
    for (base_name, count) in &cfg.base_slots {
        let required = (*count).max(1) as usize;
        let filled = slot_map
            .iter()
            .filter(|(k, v)| !v.trim().is_empty() && slot_key_matches_base(k, base_name))
            .count();
        if filled < required {
            return true;
        }
    }
    false
}

/// Checks whether `person` is ready for a Heavenly Tribulation (`RC-W5AR6-01`, `RC-W5AR6-08`).
#[must_use]
pub(crate) fn is_tribulation_ready(
    person: &PersonRecord,
    session: &SessionState,
    gd: Option<&GameData>,
) -> bool {
    if !session.tribulation_enabled || person.realm_index < 2 {
        return false;
    }
    let Some(data) = gd else {
        return false;
    };
    sim_combat::tribulation_rules::is_tribulation_enabled(data)
        && sim_rules::cultivation::ladder::at_bottleneck(person, data)
}
