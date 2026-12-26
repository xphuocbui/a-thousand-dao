//! Shared item eligibility / protection checks and active market resolution extracted
//! from `quests::stages` (`RC504-P0-15`, `RC504-P1-21`).

use serde_json::Value;
use sim_data::{ItemRecord, PersonRecord};
use sim_state::WorldDb;

/// Returns `true` when `item_id_str` is equipped on `person`.
pub(crate) fn is_item_equipped(person: &PersonRecord, item_id_str: &str) -> bool {
    let in_eq = match person.equipped.as_ref() {
        Some(Value::Array(arr)) => arr.iter().any(|v| v.as_str() == Some(item_id_str)),
        Some(Value::Object(map)) => map.values().any(|v| v.as_str() == Some(item_id_str)),
        _ => false,
    };
    in_eq
        || person
            .equip_slots
            .as_ref()
            .is_some_and(|m| m.values().any(|v| v == item_id_str))
}

/// Returns `true` when `item_id_str` is `person`'s natal artifact.
pub(crate) fn is_item_natal(person: &PersonRecord, item_id_str: &str) -> bool {
    person.natal_item_id.as_deref() == Some(item_id_str)
}

/// Returns `true` when `it` carries any non-empty planted/garden plot marker.
pub(crate) fn is_item_planted(it: &ItemRecord) -> bool {
    let plot_val = it.plot.as_ref().or_else(|| it.extras.get("plot"));
    match plot_val {
        Some(Value::Number(n)) => n.as_i64().is_some_and(|p| p >= 0),
        Some(Value::String(s)) => !s.trim().is_empty(),
        Some(Value::Object(m)) => !m.is_empty(),
        Some(Value::Bool(true)) => true,
        _ => false,
    }
}

/// Shared protection/bound guard reading typed `ItemRecord` fields (`reserved`,
/// `shelf_protected`, `charges: Option<f64>`, `bound`, `consigned`, `lost`) alongside
/// legacy `extras`, plot markers, equipped slots, and optional natal binding (`RC504-P1-21`).
pub(crate) fn is_item_protected_or_bound(
    actor: Option<&PersonRecord>,
    it: &ItemRecord,
    check_natal: bool,
) -> bool {
    let reserved = it.reserved.unwrap_or(false)
        || it
            .extras
            .get("reserved")
            .and_then(Value::as_bool)
            .unwrap_or(false)
        || it.shelf_protected.unwrap_or(false)
        || it
            .extras
            .get("shelf_protected")
            .and_then(Value::as_bool)
            .unwrap_or(false);
    let charges = it
        .charges
        .or_else(|| it.extras.get("charges").and_then(Value::as_f64));
    let depleted_pb = it.is_phu_bao.unwrap_or(false) && charges.is_some_and(|c| c <= 0.0);
    let equipped_or_natal = actor
        .is_some_and(|a| is_item_equipped(a, &it.id) || (check_natal && is_item_natal(a, &it.id)));
    it.lost.unwrap_or(false)
        || it.bound.unwrap_or(false)
        || it.consigned.unwrap_or(false)
        || reserved
        || depleted_pb
        || is_item_planted(it)
        || equipped_or_natal
        || it
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
        || it.qty.unwrap_or(1.0) < 1.0 - 1e-6
}

/// Resolves the canonical active market sect key (stripped of `"mk:"`) for `place_id`,
/// matching v1 `MoneyLedger.market_sect_of` (`RC04-P1-26`, `RC504-P0-15`).
pub(crate) fn resolve_market_sect_for_place(db: &WorldDb, place_id: &str) -> Option<String> {
    let is_active_mk = |s: &str| {
        !s.is_empty()
            && db
                .markets
                .get(&format!("mk:{s}"))
                .is_some_and(|m| m.fields.get("detached").and_then(Value::as_bool) != Some(true))
    };
    let pl = crate::data_cache::parse_place_id_any(place_id).and_then(|id| db.places.get(id))?;
    if let Some(h) = pl.holder.as_ref().and_then(Value::as_str) {
        let h_clean = h.strip_prefix("mk:").unwrap_or(h);
        if is_active_mk(h_clean) {
            return Some(h_clean.to_owned());
        }
        if let Ok(hsid) = h_clean.parse::<sim_core::SectId>()
            && let Some(lord_s) = db.sects.get(hsid).and_then(|s| s.lord_id.as_deref())
        {
            let lord_clean = lord_s.strip_prefix("mk:").unwrap_or(lord_s);
            if is_active_mk(lord_clean) {
                return Some(lord_clean.to_owned());
            }
        }
    }
    if let Some(rid) = pl.region_id.as_deref() {
        let reg_mk = sim_world::economy::world_economy::market_of_region(db, rid);
        let reg_clean = reg_mk.strip_prefix("mk:").unwrap_or(&reg_mk);
        if is_active_mk(reg_clean) {
            return Some(reg_clean.to_owned());
        }
    }
    None
}

/// Resolves an active non-detached market sect key for `place_id`, falling back to the
/// first active non-detached continental `mk:*` market in `db.markets` (`RC6-04-P1-32`).
pub(crate) fn resolve_active_market_fallback(
    db: &WorldDb,
    place_id: Option<&str>,
) -> Option<String> {
    if let Some(pid) = place_id.filter(|s| !s.is_empty())
        && let Some(mk) = resolve_market_sect_for_place(db, pid)
    {
        return Some(mk);
    }
    for (k, m) in db.markets.iter() {
        if m.fields.get("detached").and_then(Value::as_bool) == Some(true) {
            continue;
        }
        let clean = k.strip_prefix("mk:").unwrap_or(k.as_str());
        if !clean.is_empty() {
            return Some(clean.to_owned());
        }
    }
    None
}

/// Evaluates `"reach"` quest stage requirements matching oracle `quest_rules.gd:511-531`
/// (`target_realm` + `target_stage`, `target_stage`, `target_level`, `target_stat` + `target_value`)
/// (`RC504-P2-18`).
pub(super) fn is_reach_stage_met(
    actor: &PersonRecord,
    rec: &sim_data::QuestRecord,
    st: Option<&Value>,
) -> bool {
    let req_realm = st
        .and_then(|v| v.get("target_realm"))
        .and_then(Value::as_i64)
        .or_else(|| rec.fields.get("target_realm").and_then(Value::as_i64));
    let req_stage = st
        .and_then(|v| v.get("target_stage"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    if let Some(rr) = req_realm {
        return actor.realm_index > rr || (actor.realm_index == rr && actor.stage >= req_stage);
    }
    if req_stage > 0 {
        return actor.stage >= req_stage;
    }
    let st_level = st
        .and_then(|v| v.get("target_level"))
        .and_then(Value::as_i64)
        .filter(|n| *n > 0)
        .or_else(|| {
            rec.fields
                .get("target_level")
                .and_then(Value::as_i64)
                .filter(|n| *n > 0)
        });
    if let Some(lvl) = st_level {
        return actor.level >= lvl;
    }
    if let Some(stat_id) = st
        .and_then(|v| v.get("target_stat"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        let req_val = st
            .and_then(|v| v.get("target_value"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let cur_val = match stat_id {
            "tu_vi" => actor.tu_vi,
            "tam_ma" => actor.tam_ma,
            "dan_doc" => actor.dan_doc,
            "power" => actor.power.unwrap_or(0.0),
            "age" => actor.age,
            "realm_index" => actor.realm_index as f64,
            "stage" => actor.stage as f64,
            "level" => actor.level as f64,
            other => actor
                .thien_phu
                .as_ref()
                .and_then(|tp| tp.get(other))
                .or_else(|| actor.extras.get(other).and_then(Value::as_f64))
                .unwrap_or(0.0),
        };
        return cur_val >= req_val - 1e-6;
    }
    false
}

/// Computes Formula A spirit-stone delivery cost `min(deliver_max, floor(deliver_share * B))`
/// using full Formula A budget `B` rather than `0.20 * B` `reward_stones` (`RC4B-P2-02`).
pub(super) fn deliver_linh_thach_cost(
    db: &WorldDb,
    rec: &sim_data::QuestRecord,
    st: Option<&Value>,
) -> f64 {
    if let Some(stamped) = st
        .and_then(|v| v.get("deliver_price"))
        .and_then(Value::as_f64)
        .filter(|&v| v > 0.0)
    {
        return stamped.floor().max(1.0);
    }
    let b = rec
        .fields
        .get("budget_b")
        .and_then(Value::as_f64)
        .filter(|&v| v > 0.0)
        .or_else(|| {
            rec.fields
                .get("budget")
                .and_then(|bg| bg.get("B"))
                .and_then(Value::as_f64)
                .filter(|&v| v > 0.0)
        })
        .unwrap_or_else(|| {
            let tier = rec
                .fields
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or("ordinary");
            let realm = rec
                .fields
                .get("player_id")
                .and_then(Value::as_str)
                .and_then(|s| s.parse::<sim_core::PersonId>().ok())
                .and_then(|pid| db.people.get(pid))
                .map_or(0, |p| p.realm_index);
            let stages: Vec<crate::quests::generator::QuestStageMeta> = rec
                .fields
                .get("stages")
                .and_then(Value::as_array)
                .map(|arr| {
                    arr.iter()
                        .filter_map(|v| serde_json::from_value(v.clone()).ok())
                        .collect()
                })
                .unwrap_or_default();
            let stage_kinds: Vec<String> = rec
                .fields
                .get("stage_kinds")
                .and_then(Value::as_array)
                .map(|arr| {
                    arr.iter()
                        .filter_map(|v| v.as_str().map(str::to_owned))
                        .collect()
                })
                .unwrap_or_default();
            let calc = crate::quests::rewards::compute_formula_a_budget(
                tier,
                realm,
                &stages,
                &stage_kinds,
                0,
            );
            if calc.b > 0.0 {
                calc.b
            } else {
                let cash_share =
                    crate::quests::rewards::rule_f64("quest_cash_share", 0.20).max(0.05);
                let rs = rec
                    .fields
                    .get("reward_stones")
                    .and_then(Value::as_f64)
                    .unwrap_or(50.0);
                (rs / cash_share).floor().max(1.0)
            }
        });
    let max_share = crate::quests::rewards::rule_f64("deliver_share", 0.50).clamp(0.0, 1.0);
    let deliver_max = (max_share * b + 1e-6).floor().max(1.0);
    let stage_share = st
        .and_then(|v| v.get("deliver_share"))
        .and_then(Value::as_f64)
        .unwrap_or(max_share)
        .clamp(0.0, 1.0);
    deliver_max.min((stage_share * b + 1e-6).floor()).max(1.0)
}
