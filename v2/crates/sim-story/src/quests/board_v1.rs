//! v1 pre-baked quest board slot parser (`y200_prestate.json` compatibility, `RC18-4B-01`,
//! `IC-W18-M2-02`).
//!
//! Pre-baked v1 `quest_boards[*].slots[*]` records serialize `tier`, `offer_kind`, `name`,
//! `offer_text`/`stake_text`, `offerer_id`/`offerer_root_id`, `offerer_sect_id`, `budget.B`,
//! `deadline` (span), and `plan.stages[*]` (with array `text`, `text_rendered`, and float
//! `window`/`quality_min`) instead of native v2 [`QuestOffer`] fields.

use serde_json::{Map, Value};
use sim_core::OrdMap;

use crate::quests::generator::{QuestOffer, QuestStageMeta};
use crate::quests::service_outcomes::QuestOutcomeEntry;

fn str_field<'a>(obj: &'a Map<String, Value>, key: &str) -> Option<&'a str> {
    obj.get(key)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
}

fn text_field<'a>(obj: &'a Map<String, Value>, key: &str) -> Option<&'a str> {
    match obj.get(key)? {
        Value::String(s) => {
            let t = s.trim();
            (!t.is_empty()).then_some(t)
        }
        Value::Array(arr) => arr
            .iter()
            .filter_map(Value::as_str)
            .map(str::trim)
            .find(|s| !s.is_empty()),
        _ => None,
    }
}

fn num_field(obj: &Map<String, Value>, key: &str) -> Option<f64> {
    obj.get(key)
        .and_then(Value::as_f64)
        .filter(|f| f.is_finite())
}

fn int_field(obj: &Map<String, Value>, key: &str) -> Option<i64> {
    let val = obj.get(key)?;
    val.as_i64()
        .or_else(|| val.as_u64().and_then(|u| i64::try_from(u).ok()))
        .or_else(|| {
            val.as_f64()
                .filter(|f| f.is_finite())
                .map(|f| f.round() as i64)
        })
}

fn parse_stage_meta(v: &Value) -> Option<QuestStageMeta> {
    let obj = v.as_object()?;
    let kind = str_field(obj, "kind")?.to_owned();
    let title = str_field(obj, "title").unwrap_or("").to_owned();
    let text = text_field(obj, "text_rendered")
        .or_else(|| text_field(obj, "text"))
        .unwrap_or("")
        .to_owned();
    let quality_min = int_field(obj, "quality_min")
        .and_then(|n| u32::try_from(n.max(0)).ok())
        .unwrap_or(0);
    let target_level = int_field(obj, "target_level")
        .and_then(|n| u32::try_from(n.max(0)).ok())
        .unwrap_or(0);
    let seasons = int_field(obj, "seasons")
        .and_then(|n| u32::try_from(n.max(1)).ok())
        .unwrap_or(1);
    let if_target_lost = str_field(obj, "if_target_lost")
        .unwrap_or("orphan")
        .to_owned();
    let rewards = obj
        .get("rewards")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();

    Some(QuestStageMeta {
        kind,
        title,
        text,
        item_class: str_field(obj, "item_class").unwrap_or("").to_owned(),
        quality_min,
        target_level,
        target_realm: int_field(obj, "target_realm"),
        target_stage: int_field(obj, "target_stage").unwrap_or(0),
        target_stat: str_field(obj, "target_stat").unwrap_or("").to_owned(),
        target_value: num_field(obj, "target_value").unwrap_or(0.0),
        event_id: str_field(obj, "event_id").unwrap_or("").to_owned(),
        event_tag: str_field(obj, "event_tag").unwrap_or("").to_owned(),
        place_slot: str_field(obj, "place_slot").unwrap_or("").to_owned(),
        target_slot: str_field(obj, "target_slot").unwrap_or("").to_owned(),
        presence: str_field(obj, "presence").unwrap_or("").to_owned(),
        seasons,
        use_mission_param: obj
            .get("use_mission_param")
            .and_then(Value::as_bool)
            .unwrap_or(false),
        window: int_field(obj, "window"),
        place_id: str_field(obj, "place_id").unwrap_or("").to_owned(),
        target_id: str_field(obj, "target_id").unwrap_or("").to_owned(),
        deliver_share: num_field(obj, "deliver_share"),
        deliver_price: num_field(obj, "deliver_price"),
        if_target_lost,
        rewards,
    })
}

fn parse_outcome_entry(v: &Value) -> Option<QuestOutcomeEntry> {
    let obj = v.as_object()?;
    let on = str_field(obj, "on")?.to_owned();
    let effect = str_field(obj, "effect")?.to_owned();
    let role = str_field(obj, "role").unwrap_or("").to_owned();
    Some(QuestOutcomeEntry {
        on,
        role,
        effect,
        amount: num_field(obj, "amount"),
        amount_share: num_field(obj, "amount_share"),
        resolved_amount: int_field(obj, "resolved_amount"),
    })
}

/// Parses either a native v2 [`QuestOffer`] JSON record or a v1 pre-baked board slot JSON record.
#[must_use]
pub(super) fn parse_board_offer_value(val: &Value) -> Option<QuestOffer> {
    if let Ok(offer) = serde_json::from_value::<QuestOffer>(val.clone()) {
        return Some(offer);
    }
    let obj = val.as_object()?;
    let plan = obj.get("plan").and_then(Value::as_object);
    let budget = obj.get("budget").and_then(Value::as_object);

    let id = str_field(obj, "id")?.to_owned();
    let template_id = str_field(obj, "template_id")
        .or_else(|| plan.and_then(|p| str_field(p, "template_id")))?
        .to_owned();

    let mut slots = OrdMap::new();
    if let Some(slot_map) = obj.get("slots").and_then(Value::as_object) {
        for (k, v) in slot_map {
            if let Some(s) = v.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                slots.insert(k.clone(), s.to_owned());
            }
        }
    }

    let raw_stages = obj
        .get("stages")
        .and_then(Value::as_array)
        .or_else(|| plan.and_then(|p| p.get("stages")).and_then(Value::as_array));
    let stages: Vec<QuestStageMeta> = raw_stages
        .map(|arr| arr.iter().filter_map(parse_stage_meta).collect())
        .unwrap_or_default();
    let stage_kinds: Vec<String> =
        if let Some(arr) = obj.get("stage_kinds").and_then(Value::as_array) {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        } else {
            stages.iter().map(|s| s.kind.clone()).collect()
        };
    let total_stages = int_field(obj, "total_stages")
        .and_then(|n| u32::try_from(n.max(1)).ok())
        .unwrap_or_else(|| u32::try_from(stages.len().max(stage_kinds.len()).max(1)).unwrap_or(1));

    let kind = str_field(obj, "tier")
        .or_else(|| str_field(obj, "kind"))
        .or_else(|| plan.and_then(|p| str_field(p, "tier")))
        .unwrap_or("ordinary")
        .to_owned();
    let source = str_field(obj, "offer_kind")
        .or_else(|| str_field(obj, "source"))
        .or_else(|| plan.and_then(|p| str_field(p, "offer_kind")))
        .unwrap_or("board")
        .to_owned();
    let title = str_field(obj, "name")
        .or_else(|| str_field(obj, "title"))
        .or_else(|| plan.and_then(|p| str_field(p, "name")))
        .unwrap_or(template_id.as_str())
        .to_owned();
    let objective = text_field(obj, "objective")
        .or_else(|| text_field(obj, "offer_text"))
        .or_else(|| text_field(obj, "stake_text"))
        .or_else(|| {
            plan.and_then(|p| text_field(p, "offer_text").or_else(|| text_field(p, "stake_text")))
        })
        .or_else(|| {
            stages
                .first()
                .map(|s| s.title.as_str())
                .filter(|s| !s.is_empty())
        })
        .unwrap_or("")
        .to_owned();
    let place_id = str_field(obj, "place_id")
        .or_else(|| slots.get("offer_place").map(String::as_str))
        .or_else(|| plan.and_then(|p| str_field(p, "place_id")))
        .unwrap_or("")
        .to_owned();
    let issuer_id = str_field(obj, "offerer_root_id")
        .or_else(|| slots.get("offerer").map(String::as_str))
        .or_else(|| str_field(obj, "offerer_id"))
        .or_else(|| {
            plan.and_then(|p| {
                str_field(p, "offerer_root_id").or_else(|| str_field(p, "offerer_id"))
            })
        })
        .unwrap_or("")
        .to_owned();
    let sect_id = str_field(obj, "offerer_sect_id")
        .or_else(|| str_field(obj, "sect_id"))
        .or_else(|| slots.get("offerer_sect").map(String::as_str))
        .or_else(|| plan.and_then(|p| str_field(p, "offerer_sect_id")))
        .unwrap_or("")
        .to_owned();
    let target_id = str_field(obj, "adversary_root_id")
        .or_else(|| str_field(obj, "adversary_id"))
        .or_else(|| slots.get("adversary").map(String::as_str))
        .or_else(|| {
            plan.and_then(|p| {
                str_field(p, "adversary_root_id").or_else(|| str_field(p, "adversary_id"))
            })
        })
        .unwrap_or("")
        .to_owned();
    let adversary_sect_id = str_field(obj, "adversary_sect_id")
        .or_else(|| slots.get("adversary_sect").map(String::as_str))
        .unwrap_or("")
        .to_owned();

    let budget_b = num_field(obj, "budget_b")
        .or_else(|| budget.and_then(|b| num_field(b, "B")))
        .unwrap_or(0.0);
    let reward_stones = num_field(obj, "reward_stones").unwrap_or(budget_b);
    let reward_tu_vi = num_field(obj, "reward_tu_vi").unwrap_or(0.0);
    let reward_standing = num_field(obj, "reward_standing").unwrap_or(0.0);
    let stage_pays: Vec<f64> = obj
        .get("stage_pays")
        .or_else(|| budget.and_then(|b| b.get("stage_pays")))
        .and_then(Value::as_array)
        .map(|arr| arr.iter().filter_map(Value::as_f64).collect())
        .unwrap_or_default();

    let deadline_span = int_field(obj, "deadline_span")
        .or_else(|| int_field(obj, "deadline"))
        .unwrap_or(8)
        .max(1);
    let offered_season = int_field(obj, "offered_season")
        .or_else(|| int_field(obj, "board_slot_season"))
        .unwrap_or(0);
    let deadline_season = int_field(obj, "deadline_season")
        .filter(|&d| d > 0)
        .unwrap_or_else(|| offered_season + deadline_span);

    let rare_reward = obj
        .get("rare_reward")
        .filter(|v| !v.is_null())
        .or_else(|| {
            plan.and_then(|p| p.get("rare_reward"))
                .filter(|v| !v.is_null())
        })
        .cloned();
    let has_rare_reward = rare_reward.is_some()
        || obj
            .get("has_rare_reward")
            .and_then(Value::as_bool)
            .unwrap_or(false);
    let outcomes: Vec<QuestOutcomeEntry> = obj
        .get("outcomes")
        .and_then(Value::as_array)
        .or_else(|| {
            plan.and_then(|p| p.get("outcomes"))
                .and_then(Value::as_array)
        })
        .map(|arr| arr.iter().filter_map(parse_outcome_entry).collect())
        .unwrap_or_default();
    let realm_index = int_field(obj, "realm_index")
        .or_else(|| plan.and_then(|p| int_field(p, "realm_index")))
        .unwrap_or(0);
    let fact_id = str_field(obj, "source_fact_id")
        .or_else(|| {
            obj.get("source_fact")
                .and_then(Value::as_object)
                .and_then(|f| str_field(f, "id"))
        })
        .or_else(|| {
            plan.and_then(|p| p.get("source_fact"))
                .and_then(Value::as_object)
                .and_then(|f| str_field(f, "id"))
        })
        .or_else(|| str_field(obj, "fact_id"))
        .unwrap_or("")
        .to_owned();
    let target_level = stages
        .iter()
        .find_map(|s| (s.kind == "reach" && s.target_level > 0).then_some(s.target_level))
        .unwrap_or(0);
    let target_realm = stages
        .iter()
        .find_map(|s| (s.kind == "reach").then_some(s.target_realm).flatten());
    let cash_share = obj
        .get("params")
        .and_then(Value::as_object)
        .and_then(|p| num_field(p, "cash_share"))
        .or_else(|| num_field(obj, "cash_share"));
    let evergreen_defense_quest = obj
        .get("evergreen_defense_quest")
        .and_then(Value::as_bool)
        .unwrap_or(false)
        || template_id == "evergreen_beast_tide_defense";
    let crisis_region_id = str_field(obj, "crisis_region_id").unwrap_or("").to_owned();

    Some(QuestOffer {
        id,
        template_id,
        kind,
        source,
        title,
        objective,
        place_id,
        issuer_id,
        target_id,
        sect_id,
        reward_stones,
        reward_tu_vi,
        reward_standing,
        budget_b,
        has_rare_reward,
        rare_reward,
        deadline_span,
        deadline_season,
        total_stages,
        stage_kinds,
        stages,
        target_level,
        target_realm,
        evergreen_defense_quest,
        crisis_region_id,
        fact_id,
        stage_pays,
        outcomes,
        adversary_sect_id,
        realm_index,
        slots,
        cash_share,
    })
}
