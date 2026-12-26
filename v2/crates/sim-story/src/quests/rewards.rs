//! Formula A quest reward sizing (`quest_rules.json`) and typed rare quest reward dispatch
//! (`quest_boon`, `tree_point`, `insight`, `above_cap_item`) extracted from `quests::generator`
//! and `quests::service_deadlines` (`RC6-04-P1-18`, `RC6-04-P1-19`).

use serde_json::{Value, json};
use sim_core::{GodotPcg32, ItemId, PersonId};
use sim_data::{DataVal, ItemRecord};
use sim_state::WorldDb;

use crate::quests::generator::QuestStageMeta;
use crate::quests::service::rule_i64;

/// Converts a compact [`DataVal`] payload (such as `QuestTemplateDef::rare_reward`) into JSON.
#[must_use]
pub(crate) fn data_val_to_json(val: &DataVal) -> Value {
    match val {
        DataVal::Null => Value::Null,
        DataVal::Bool(b) => Value::Bool(*b),
        DataVal::Int(i) => Value::Number((*i).into()),
        DataVal::Float(f) => serde_json::Number::from_f64(*f).map_or(Value::Null, Value::Number),
        DataVal::Str(s) => Value::String(s.clone()),
        DataVal::List(items) => Value::Array(items.iter().map(data_val_to_json).collect()),
        DataVal::Map(map) => {
            let mut obj = serde_json::Map::new();
            for (k, v) in map.iter() {
                obj.insert(k.clone(), data_val_to_json(v));
            }
            Value::Object(obj)
        }
    }
}

pub(crate) fn rule_f64(key: &str, default: f64) -> f64 {
    crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.quest_rules
                .config
                .get(&key.to_owned())
                .and_then(DataVal::as_f64)
        })
        .unwrap_or(default)
}

fn tier_reward_and_cap_mult(tier: &str) -> (f64, f64) {
    let (def_rm, def_cm) = match tier {
        "errand" => (1.25, 0.50),
        "ordinary" => (1.50, 1.00),
        "major" => (2.00, 2.00),
        "legendary" => (2.50, 3.00),
        _ => (1.50, 1.00),
    };
    let Some(cached) = crate::data_cache::get_cached_story_data() else {
        return (def_rm, def_cm);
    };
    let tmap = cached
        .quest_rules
        .config
        .get("tiers")
        .and_then(DataVal::as_map)
        .and_then(|m| m.get(tier))
        .and_then(DataVal::as_map);
    let rm = tmap
        .and_then(|m| m.get("reward_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(def_rm);
    let cm = tmap
        .and_then(|m| m.get("cap_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(def_cm);
    (rm, cm)
}

fn stage_default_seasons(kind: &str) -> i64 {
    let def = match kind {
        "event" | "deliver" | "defeat" | "mission" => 1,
        "craft" => 2,
        "visit" | "reach" => 0,
        _ => 1,
    };
    crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.quest_rules
                .config
                .get("stage_seasons_default")
                .and_then(DataVal::as_map)
                .and_then(|m| m.get(kind))
                .and_then(DataVal::as_i64)
        })
        .unwrap_or(def)
}

/// Returns Formula A season cost `s_i` for a single [`QuestStageMeta`] (`quest_rules.gd:127-139`).
#[must_use]
pub(crate) fn stage_seasons_of(st: &QuestStageMeta) -> i64 {
    if st.kind == "visit" || st.kind == "reach" {
        return 0;
    }
    if st.kind == "mission" {
        return i64::from(st.seasons.max(1));
    }
    stage_default_seasons(&st.kind)
}

/// Returns Formula A season cost `s_i` for a runtime JSON stage object.
#[must_use]
pub(crate) fn stage_seasons_val(st: &Value) -> i64 {
    let kind = st.get("kind").and_then(Value::as_str).unwrap_or("");
    if kind == "visit" || kind == "reach" {
        return 0;
    }
    if kind == "mission" {
        return st
            .get("seasons")
            .or_else(|| st.get("mission_seasons"))
            .and_then(Value::as_i64)
            .unwrap_or(1)
            .max(1);
    }
    stage_default_seasons(kind)
}

/// Formula A `I_r`: `round(mission.sect_base_income * income_realm_scale[realm])` (`quest_rules.gd:69-74`, `RC15-4B-P3-01`).
#[must_use]
pub(crate) fn realm_income_ir(realm_index: i64) -> f64 {
    const FALLBACK_IR: [f64; 5] = [10.0, 80.0, 600.0, 4_000.0, 30_000.0];
    let realm_slug = crate::data_cache::realm_index_to_slug(realm_index);
    if let Some(cached) = crate::data_cache::get_cached_story_data()
        && let Some(mission) = cached
            .facts
            .rules
            .session_actions
            .sections
            .get("mission")
            .and_then(DataVal::as_map)
    {
        let base = mission
            .get("sect_base_income")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0);
        let scale = mission
            .get("income_realm_scale")
            .and_then(DataVal::as_map)
            .and_then(|m| m.get(realm_slug))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0);
        if base > 0.0 && scale > 0.0 {
            return sim_core::gmath::roundf(base * scale);
        }
    }
    FALLBACK_IR[realm_index.clamp(0, 4) as usize]
}

/// Formula A `E_r`: `events_budgets.json` `per_realm[realm].linh_thach_max` (`quest_rules.gd:78-79`, `RC15-4B-P3-01`).
#[must_use]
pub(crate) fn realm_ceiling_er(realm_index: i64) -> f64 {
    const FALLBACK_ER: [f64; 5] = [80.0, 600.0, 5_000.0, 40_000.0, 300_000.0];
    if let Some(cached) = crate::data_cache::get_cached_story_data() {
        let v = crate::data_cache::realm_budget_value(
            &cached.events_budgets,
            realm_index,
            "linh_thach_max",
        );
        if v > 0.0 {
            return v;
        }
    }
    FALLBACK_ER[realm_index.clamp(0, 4) as usize]
}

/// Formula A budget breakdown matching `quest_rules.gd:153-193` (`RC4B-P1-03`, `RC4B-P2-02`, `RC15-4B-P1-05`).
#[derive(Debug, Default, Clone, PartialEq)]
pub(crate) struct FormulaABudget {
    /// Total quest budget `B = floor(min(reward_mult * I_r * S_plan, cap_mult * E_r))`.
    pub b: f64,
    /// Realm ceiling `E_r`.
    pub e_r: f64,
    /// Maximum cash payout at default `quest_cash_share`.
    pub cash_max: f64,
    /// Maximum linh-thach delivery cost `floor(deliver_share * B)`.
    pub deliver_max: f64,
    /// Cultivation XP cap `quest_tu_vi_share * tv_b`.
    pub tu_vi_cap: f64,
    /// Per-stage budget caps `stage_pays[i]` summing to `B` (`quest_rules.gd:170-182`).
    pub stage_pays: Vec<f64>,
}

/// Computes full Formula A budget terms (`B`, `stage_pays`, `cash_max`, `deliver_max`, `tu_vi_cap`).
#[must_use]
pub(crate) fn compute_formula_a_budget(
    tier: &str,
    realm_index: i64,
    stages: &[QuestStageMeta],
    stage_kinds: &[String],
    travel_seasons: i64,
) -> FormulaABudget {
    let i_r = realm_income_ir(realm_index);
    let e_r = realm_ceiling_er(realm_index);
    let (reward_mult, cap_mult) = tier_reward_and_cap_mult(tier);
    let s_list: Vec<i64> = if !stages.is_empty() {
        stages.iter().map(stage_seasons_of).collect()
    } else if !stage_kinds.is_empty() {
        stage_kinds
            .iter()
            .map(|k| stage_default_seasons(k))
            .collect()
    } else {
        vec![1]
    };
    let s_sum: i64 = s_list.iter().sum();
    let s_plan_i = (s_sum + travel_seasons.max(0)).max(0);
    let s_plan = s_plan_i as f64;
    let raw_b = (reward_mult * i_r * s_plan).min(cap_mult * e_r).max(0.0);
    let b = (raw_b + 1e-6).floor();
    let stage_share = rule_f64("stage_reward_share", 0.30).clamp(0.0, 1.0);
    let n = s_list.len();
    let mut stage_pays = Vec::with_capacity(n);
    let mut non_final_sum = 0.0;
    for (idx, &s_i) in s_list.iter().enumerate() {
        if idx + 1 < n {
            let pay_i = if s_plan_i > 0 && s_i > 0 {
                (stage_share * b * (s_i as f64) / s_plan + 1e-6)
                    .floor()
                    .max(0.0)
            } else {
                0.0
            };
            stage_pays.push(pay_i);
            non_final_sum += pay_i;
        } else {
            stage_pays.push((b - non_final_sum).max(0.0));
        }
    }
    let cash_share = rule_f64("quest_cash_share", 0.20).clamp(0.0, 1.0);
    let cash_max = (cash_share * b + 1e-6).floor().max(0.0);
    let deliver_share = rule_f64("deliver_share", 0.50).clamp(0.0, 1.0);
    let deliver_max = (deliver_share * b + 1e-6).floor().max(0.0);

    let tu_vi_share = rule_f64("quest_tu_vi_share", 0.50).clamp(0.0, 1.0);
    let tv_b = if let Some(cached) = crate::data_cache::get_cached_story_data() {
        let tv_pct = crate::data_cache::realm_budget_value(
            &cached.events_budgets,
            realm_index,
            "tu_vi_pct_max",
        );
        let st_cost =
            sim_rules::cultivation::ladder::stage_total_cost(&cached.facts.rules, realm_index, 0);
        if st_cost > 0.0 && tv_pct > 0.0 {
            st_cost * tv_pct
        } else {
            40.0 * (1.0 + realm_index.max(0) as f64 * 2.5)
        }
    } else {
        40.0 * (1.0 + realm_index.max(0) as f64 * 2.5)
    };
    let tu_vi_cap = (tu_vi_share * tv_b).max(0.0);
    FormulaABudget {
        b,
        e_r,
        cash_max,
        deliver_max,
        tu_vi_cap,
        stage_pays,
    }
}

/// Splits Formula A `stage_pays` into per-stage cash (up to `cash_budget`) plus item share
/// (`"material"` on intermediate stages, `"artifact"` on final stage) matching `quest_generator.gd:1440-1459` (`RC15-4B-P1-05`).
#[must_use]
pub(crate) fn build_stage_rewards(stage_pays: &[f64], cash_budget: f64) -> Vec<Vec<Value>> {
    let mut cash_left = cash_budget.floor().max(0.0);
    let n = stage_pays.len();
    let mut out = Vec::with_capacity(n);
    for (i, &cap_i) in stage_pays.iter().enumerate() {
        let cap_f = cap_i.floor().max(0.0);
        let mut rewards = Vec::new();
        if cap_f > 0.0 {
            let cash_i = cash_left.min(cap_f);
            if cash_i > 0.0 {
                rewards.push(json!({ "type": "linh_thach", "amount": cash_i }));
                cash_left = (cash_left - cash_i).max(0.0);
            }
            let item_val = (cap_f - cash_i).max(0.0);
            if item_val > 0.0 {
                let item_type = if i + 1 < n { "material" } else { "artifact" };
                rewards.push(json!({ "type": item_type, "value": item_val }));
            }
        }
        out.push(rewards);
    }
    out
}

/// Mints a budgeted ordinary stage reward item (`"material"`, `"artifact"`, etc.) capped at the
/// quest's realm rarity cap with `value = item_val` (`quest_service.gd:1718-1763`, `RC15-4B-P1-05`).
pub(crate) fn grant_stage_reward_item(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_id: &str,
    stage_idx: u32,
    item_type: &str,
    item_val: f64,
    quest_realm: i64,
) -> Option<ItemId> {
    if item_val <= 0.0 {
        return None;
    }
    let iid = ItemId::from_u32(db.alloc_id("items"))?;
    let cap = realm_rarity_cap(quest_realm, 0);
    let seed = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("seed"))
        .and_then(Value::as_u64)
        .unwrap_or(0);
    let mut rng = GodotPcg32::keyed(
        seed,
        &format!("quest_stage_item:{quest_id}:{stage_idx}:{item_type}"),
    );
    let (tpl_id, name, rarity, grade) = pick_catalogue_item(item_type, cap, &mut rng);
    let mut extras = sim_core::OrdMap::new();
    extras.insert("quest_id".to_owned(), Value::String(quest_id.to_owned()));
    extras.insert("quest_stage".to_owned(), json!(stage_idx));
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(actor_id.to_string()),
            kind: Some(item_type.to_owned()),
            template_id: tpl_id,
            name: Some(name),
            rarity: Some(rarity.clamp(1, cap)),
            tier: Some((quest_realm + 1).clamp(1, 5)),
            grade: Some(grade),
            qty: Some(1.0),
            value: Some(item_val.floor().max(1.0)),
            extras,
            ..ItemRecord::default()
        },
    );
    Some(iid)
}

fn pick_catalogue_item(
    item_type: &str,
    cap: i64,
    rng: &mut GodotPcg32,
) -> (Option<String>, String, i64, i64) {
    if let Some(cached) = crate::data_cache::get_cached_story_data() {
        let r = &cached.facts.rules;
        if item_type == "material" {
            let pool: Vec<_> = r
                .items_materials
                .iter()
                .map(|(_, _, m)| m)
                .filter(|m| i64::from(m.rarity) <= cap)
                .collect();
            if !pool.is_empty() {
                let m = pool[rng.rand_bounded(pool.len() as u32) as usize];
                return (
                    Some(m.id.clone()),
                    m.name.clone(),
                    i64::from(m.rarity.max(1)),
                    1,
                );
            }
        } else if item_type == "herb" {
            let pool: Vec<_> = r
                .items_herbs
                .herbs
                .iter()
                .map(|(_, _, h)| h)
                .filter(|h| i64::from(h.rarity) <= cap)
                .collect();
            if !pool.is_empty() {
                let h = pool[rng.rand_bounded(pool.len() as u32) as usize];
                return (
                    Some(h.id.clone()),
                    h.name.clone(),
                    i64::from(h.rarity.max(1)),
                    1,
                );
            }
        }
    }
    let label = match item_type {
        "material" => "Refining Material",
        "artifact" => "Spirit Artifact",
        "herb" => "Spirit Herb",
        "pill" => "Cultivation Pill",
        _ => "Quest Reward Item",
    };
    (None, label.to_owned(), cap.clamp(1, 2), 1)
}

/// Computes Formula A `(reward_stones, reward_tu_vi, budget)` with an optional explicit
/// `cash_share_override` (e.g. `0.40` for Evergreen defense bounties, `RC4B-P1-03`).
#[must_use]
pub(crate) fn compute_formula_a_rewards_with_share(
    tier: &str,
    realm_index: i64,
    stages: &[QuestStageMeta],
    stage_kinds: &[String],
    travel_seasons: i64,
    jitter_01: f64,
    cash_share_override: Option<f64>,
) -> (f64, f64, FormulaABudget) {
    let budget = compute_formula_a_budget(tier, realm_index, stages, stage_kinds, travel_seasons);
    let reward_stones = if let Some(share) = cash_share_override {
        let eff_share = share.clamp(0.0, 1.0);
        let er_cap = (eff_share * budget.e_r + 1e-6).floor().max(0.0);
        (eff_share * budget.b + 1e-6).floor().min(er_cap).max(0.0)
    } else {
        let cash_scale = (0.85 + jitter_01.clamp(0.0, 1.0) * 0.15).min(1.0);
        (budget.cash_max * cash_scale + 1e-6)
            .floor()
            .min(budget.cash_max)
    };
    let tier_tv_frac = match tier {
        "errand" => 0.35,
        "ordinary" => 0.60,
        "major" => 0.85,
        "legendary" => 1.00,
        _ => 0.50,
    };
    let reward_tu_vi = (budget.tu_vi_cap * tier_tv_frac)
        .floor()
        .min(budget.tu_vi_cap);
    (reward_stones, reward_tu_vi, budget)
}

fn boon_stat_weight(stat: &str) -> f64 {
    if let Some(cached) = crate::data_cache::get_cached_story_data()
        && let Some(w) = cached
            .quest_rules
            .config
            .get("boon_stat_weights")
            .and_then(DataVal::as_map)
            .and_then(|m| m.get(stat))
            .and_then(DataVal::as_f64)
    {
        return w;
    }
    match stat {
        "travel_speed_pct" | "block_rating" => 0.5,
        "herb_growth_pct" | "dan_doc_resist_pct" | "tam_ma_resist_pct" => 0.8,
        "evade_pct" => 1.2,
        "crit_chance_pct" => 1.5,
        _ => 1.0,
    }
}

/// Dispatches all 4 typed rare quest rewards (`quest_boon`, `tree_point`, `insight`,
/// `above_cap_item`) matching `quest_service.gd:1491-1715` (`RC6-04-P1-19`).
pub(crate) fn grant_rare_quest_reward(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_id: &str,
    quest_kind: &str,
    title: &str,
    rare_reward: Option<&Value>,
) {
    let Some(rare) = rare_reward.filter(|v| v.is_object()) else {
        grant_legacy_rare_treasure(db, actor_id, quest_kind, title);
        return;
    };
    let rtype = rare.get("type").and_then(Value::as_str).unwrap_or("");
    match rtype {
        "quest_boon" => grant_quest_boon(db, actor_id, quest_id, title, rare),
        "tree_point" => grant_tree_point(db, actor_id, rare),
        "insight" => grant_insight(db, actor_id),
        "above_cap_item" => grant_above_cap_item(db, actor_id, quest_id, quest_kind, title, rare),
        _ => grant_legacy_rare_treasure(db, actor_id, quest_kind, title),
    }
}

fn grant_quest_boon(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_id: &str,
    fallback_title: &str,
    rare: &Value,
) {
    let cap_w = rule_f64("quest_gain_cap_w", 48.0).max(0.0);
    let per_q = rule_f64("quest_boon_w", 8.0).max(0.0);
    let Some(p) = db.people.get_mut(actor_id) else {
        return;
    };
    let cur_w = p.quest_gain_total_w.unwrap_or(0.0).max(0.0);
    let allowed_w = per_q.min((cap_w - cur_w).max(0.0));
    if allowed_w <= 1e-6 {
        return;
    }
    let mut raw_mods: Vec<(String, f64)> = Vec::new();
    if let Some(arr) = rare.get("mods").and_then(Value::as_array) {
        for m in arr {
            let Some(stat) = m
                .get("stat")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            else {
                continue;
            };
            let val = m.get("value").and_then(Value::as_f64).unwrap_or(0.0);
            if val > 1e-6 {
                raw_mods.push((stat.to_owned(), val));
            }
        }
    }
    if let Some(obj) = rare.get("stats").and_then(Value::as_object) {
        for (stat, v) in obj {
            let val = v.as_f64().unwrap_or(0.0);
            if val > 1e-6 {
                raw_mods.push((stat.clone(), val));
            }
        }
    }
    if raw_mods.is_empty() {
        return;
    }
    let raw_w: f64 = raw_mods.iter().map(|(s, v)| v * boon_stat_weight(s)).sum();
    if raw_w <= 1e-6 {
        return;
    }
    let scale = (allowed_w / raw_w).min(1.0);
    let mut paid_mods = Vec::new();
    let mut paid_w = 0.0;
    for (s, v) in raw_mods {
        let sv = v * scale;
        if sv > 1e-6 {
            paid_w += sv * boon_stat_weight(&s);
            paid_mods.push(json!({ "stat": s, "value": sv }));
        }
    }
    if paid_mods.is_empty() || paid_w <= 1e-6 {
        return;
    }
    let boon_title = rare
        .get("title")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(fallback_title);
    let entry = json!({
        "quest_id": quest_id,
        "title": boon_title,
        "mods": paid_mods,
    });
    match p.quest_boons.as_mut() {
        Some(Value::Array(arr)) => arr.push(entry),
        _ => p.quest_boons = Some(Value::Array(vec![entry])),
    }
    p.quest_gain_total_w = Some((cur_w + paid_w).min(cap_w));
}

fn grant_tree_point(db: &mut WorldDb, actor_id: PersonId, rare: &Value) {
    let cap_w = rule_f64("quest_gain_cap_w", 48.0).max(0.0);
    let per_q = rule_f64("quest_boon_w", 8.0).max(0.0);
    let tp_w = rule_f64("tree_point_w", 2.58);
    let tp_cap = rule_i64("quest_tree_point_cap", 3).max(0);
    let tp_req = rare
        .get("tree_points")
        .or_else(|| rare.get("amount"))
        .and_then(Value::as_i64)
        .unwrap_or(1)
        .max(0);
    if tp_req <= 0 {
        return;
    }
    let Some(p) = db.people.get_mut(actor_id) else {
        return;
    };
    let cur_w = p.quest_gain_total_w.unwrap_or(0.0).max(0.0);
    let cur_tp_used = p.quest_tree_points_used.unwrap_or(0).max(0);
    let allowed_w = per_q.min((cap_w - cur_w).max(0.0));
    let max_by_w = if tp_w > 1e-6 {
        ((allowed_w / tp_w) + 1e-6).floor() as i64
    } else {
        tp_req
    };
    let max_by_cap = (tp_cap - cur_tp_used).max(0);
    let tp_paid = tp_req.min(max_by_w).min(max_by_cap).max(0);
    if tp_paid <= 0 {
        return;
    }
    p.tree_points = Some(p.tree_points.unwrap_or(0) + tp_paid);
    p.quest_tree_points_used = Some(cur_tp_used + tp_paid);
    p.quest_gain_total_w = Some((cur_w + (tp_paid as f64) * tp_w).min(cap_w));
}

fn grant_insight(db: &mut WorldDb, actor_id: PersonId) {
    let Some(p) = db.people.get_mut(actor_id) else {
        return;
    };
    // Nascent Soul (`nguyen_anh`, realm_index == 3) only (`quest_service.gd:1686`, `RC4B-P2-13`).
    if p.has_insight.unwrap_or(false) || p.realm_index != 3 {
        return;
    }
    p.has_insight = Some(true);
}

fn realm_rarity_cap(realm: i64, bonus: i64) -> i64 {
    let realm_slug = crate::data_cache::realm_index_to_slug(realm);
    let cfg_cap = crate::data_cache::get_cached_story_data().and_then(|c| {
        c.quest_rules
            .config
            .get("realm_rarity_cap")
            .and_then(DataVal::as_map)
            .and_then(|m| m.get(realm_slug))
            .and_then(DataVal::as_i64)
    });
    let base_cap = cfg_cap.unwrap_or_else(|| {
        if realm >= 4 {
            6
        } else {
            (realm + 1).clamp(1, 6)
        }
    });
    (base_cap + bonus.max(0)).clamp(1, 6)
}

fn grant_above_cap_item(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_id: &str,
    quest_kind: &str,
    title: &str,
    rare: &Value,
) {
    // `above_cap_item` is strictly restricted to `"legendary"` quests (`quest_service.gd:1506`, `RC4B-P2-13`).
    if quest_kind != "legendary" {
        return;
    }
    let Some(iid) = ItemId::from_u32(db.alloc_id("items")) else {
        return;
    };
    let realm = db.people.get(actor_id).map_or(0, |p| p.realm_index);
    let leg_bonus = rule_i64("legendary_rarity_bonus", 1).max(0);
    let cap = realm_rarity_cap(realm, leg_bonus);
    let item_class = rare
        .get("item_class")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or("artifact");
    let target_rarity = rare
        .get("rarity")
        .and_then(Value::as_i64)
        .unwrap_or(cap)
        .clamp(1, cap);
    let item_name = rare
        .get("name")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(if title.is_empty() {
            "Legendary Relic"
        } else {
            title
        });
    let mut extras = sim_core::OrdMap::new();
    extras.insert("above_cap".to_owned(), Value::Bool(true));
    extras.insert("quest_id".to_owned(), Value::String(quest_id.to_owned()));
    if !quest_kind.is_empty() {
        extras.insert(
            "quest_kind".to_owned(),
            Value::String(quest_kind.to_owned()),
        );
    }
    let tier_val = if item_class == "cong_phap" {
        (realm + 1).clamp(1, 4)
    } else {
        (realm + 1).clamp(1, 5)
    };
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(actor_id.to_string()),
            kind: Some(item_class.to_owned()),
            name: Some(item_name.to_owned()),
            rarity: Some(target_rarity),
            tier: Some(tier_val),
            grade: Some(4),
            qty: Some(1.0),
            value: Some(220.0 * (1.0 + realm.max(0) as f64)),
            extras,
            ..ItemRecord::default()
        },
    );
}

fn grant_legacy_rare_treasure(db: &mut WorldDb, actor_id: PersonId, quest_kind: &str, title: &str) {
    let Some(iid) = ItemId::from_u32(db.alloc_id("items")) else {
        return;
    };
    let realm = db.people.get(actor_id).map_or(0, |p| p.realm_index);
    let leg_bonus = if quest_kind == "legendary" {
        rule_i64("legendary_rarity_bonus", 1).max(0)
    } else {
        0
    };
    let cap = realm_rarity_cap(realm, leg_bonus);
    let tpl_match = crate::data_cache::get_cached_story_data().and_then(|c| {
        c.facts
            .rules
            .items_treasures
            .iter()
            .map(|(_, _, tr)| tr)
            .filter(|tr| i64::from(tr.rarity) <= cap)
            .max_by(|a, b| a.rarity.cmp(&b.rarity).then_with(|| b.id.cmp(&a.id)))
            .cloned()
    });
    let (tpl_id_opt, item_name, rarity_val, item_val) = if let Some(tr) = tpl_match {
        (
            Some(tr.id),
            tr.name,
            i64::from(tr.rarity.max(1)).clamp(1, cap),
            tr.base_value.max(1.0),
        )
    } else {
        (
            None,
            title.to_owned(),
            cap,
            180.0 * (1.0 + realm.max(0) as f64),
        )
    };
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(actor_id.to_string()),
            kind: Some("treasure".to_owned()),
            template_id: tpl_id_opt,
            name: Some(item_name),
            rarity: Some(rarity_val),
            tier: Some((realm + 1).clamp(1, 5)),
            qty: Some(1.0),
            value: Some(item_val),
            ..ItemRecord::default()
        },
    );
}
