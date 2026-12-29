//! Deterministic quest offer generation backed by ALL `225` templates from `quest_templates.json`.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::{GodotPcg32, OrdMap, PersonId};
use sim_data::GameData;
use sim_state::WorldDb;

pub use crate::quests::default_templates::default_templates;
use crate::quests::generator_helpers::{
    compute_formula_c_deadline, convert_template, has_unannotated_reach_stage,
    human_stage_objective, legendary_min_realm_index, player_stage_at_max_realm,
    resolve_offer_outcomes, template_has_unspent_fact, tier_draw_share,
    tpl_needs_non_offerer_target, unspent_targets_for,
};
use crate::quests::generator_slots::resolve_quest_slots;
use crate::quests::service_outcomes::QuestOutcomeEntry;

/// Per-stage metadata copied from `quest_templates.json` onto runtime quests.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct QuestStageMeta {
    /// Stage kind (`"visit"`, `"deliver"`, `"defeat"`, `"craft"`, `"mission"`, `"reach"`, `"event"`).
    pub kind: String,
    /// Human-readable stage objective title.
    #[serde(default)]
    pub title: String,
    /// Optional stage narrative description text (`trigger_stage_event`).
    #[serde(default)]
    pub text: String,
    /// Required item class (`"herb"`, `"pill"`, `"artifact"`, `"linh_thach"`, ...).
    #[serde(default)]
    pub item_class: String,
    /// Minimum item quality required for `deliver`/`craft`.
    #[serde(default)]
    pub quality_min: u32,
    /// Target cultivation level for `reach` stages (e.g. `5`, `8`).
    #[serde(default)]
    pub target_level: u32,
    /// Optional explicit target realm index for `reach` stages.
    #[serde(default)]
    pub target_realm: Option<i64>,
    /// Optional target cultivation stage (`0..=3`) for `reach` stages (`RC04-P2-14`).
    #[serde(default)]
    pub target_stage: i64,
    /// Optional target stat slug for `reach` stages (`RC04-P2-14`, `RC504-P2-18`).
    #[serde(default)]
    pub target_stat: String,
    /// Optional target stat threshold for `reach` stages (`RC504-P2-18`).
    #[serde(default)]
    pub target_value: f64,
    /// Optional event template ID for `event` stages (`RC504-P1-26`).
    #[serde(default)]
    pub event_id: String,
    /// Optional event tag slug for `event` stages (`RC504-P1-26`).
    #[serde(default)]
    pub event_tag: String,
    /// Place slot key (`"origin"`, `"target_place"`, ...).
    #[serde(default)]
    pub place_slot: String,
    /// Target actor slot key.
    #[serde(default)]
    pub target_slot: String,
    /// Presence requirement for `mission` stages (`"field"` or `"remote"`).
    #[serde(default)]
    pub presence: String,
    /// Multi-season duration for `mission` stages (`1` default).
    #[serde(default = "default_stage_seasons")]
    pub seasons: u32,
    /// Whether this `"mission"` stage rolls its duration from `params.mission_seasons` (`RC17-4B-04`).
    #[serde(default)]
    pub use_mission_param: bool,
    /// Optional Formula C window in seasons (`quest_templates.json`, `RC4B-P2-03`).
    #[serde(default)]
    pub window: Option<i64>,
    /// Bound per-stage place ID (`l<N>`).
    #[serde(default)]
    pub place_id: String,
    /// Bound per-stage target NPC ID (`p<N>`).
    #[serde(default)]
    pub target_id: String,
    /// Deliver share ratio (when delivering stones).
    #[serde(default)]
    pub deliver_share: Option<f64>,
    /// Stamped Formula A linh-thach delivery cost `min(deliver_max, floor(deliver_share * B))` (`RC4B-P2-02`).
    #[serde(default)]
    pub deliver_price: Option<f64>,
    /// Lost-target policy (`"orphan"`, `"skip"`, `"drop"`) (`RC4B-P1-04`).
    #[serde(default)]
    pub if_target_lost: String,
    /// Per-stage Formula A reward items (`linh_thach`, `material`, `artifact`, ...) (`RC15-4B-P1-05`).
    #[serde(default)]
    pub rewards: Vec<Value>,
}

const fn default_stage_seasons() -> u32 {
    1
}

/// Reusable quest template definition hydrated from `quest_templates.json` (`225` entries).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct QuestTemplate {
    /// Template ID.
    pub id: String,
    /// Quest tier/kind (`"errand"`, `"ordinary"`, `"major"`, `"legendary"`, `"bounty"`, ...).
    pub kind: String,
    /// Base title template.
    pub title: String,
    /// Minimum realm index.
    pub realm_min: i64,
    /// Maximum realm index (`4` default).
    #[serde(default = "default_realm_max")]
    pub realm_max: i64,
    /// Selection weight (`>= 0.0`).
    #[serde(default = "default_weight")]
    pub weight: f64,
    /// Allowed offer sources (`["board", "person", "sect"]`).
    #[serde(default)]
    pub offer_kinds: Vec<String>,
    /// Allowed source fact kinds (`["war", "shortage", "any", ...]`) (`RC15-4B-P3-06`).
    #[serde(default)]
    pub fact_kinds: Vec<String>,
    /// Allowed place kinds.
    #[serde(default)]
    pub place_kinds: Vec<String>,
    /// Requires active sect war.
    #[serde(default)]
    pub requires_sect_war: bool,
    /// Stake description template.
    #[serde(default)]
    pub stake_text: String,
    /// Offer text variants.
    #[serde(default)]
    pub offer_text: Vec<String>,
    /// Primary objective summary drawn from stages.
    #[serde(default)]
    pub objective: String,
    /// Base spirit stone reward before realm scaling.
    pub base_reward_stones: f64,
    /// Base cultivation XP reward.
    pub base_reward_tu_vi: f64,
    /// Duration in seasons before expiration.
    pub deadline_seasons: i64,
    /// Number of sequential stages (`>= 1`).
    pub total_stages: u32,
    /// Ordered stage kinds (`"visit"`, `"deliver"`, `"defeat"`, `"craft"`, `"mission"`, `"reach"`, `"event"`).
    #[serde(default)]
    pub stage_kinds: Vec<String>,
    /// Full per-stage metadata for accurate objective checks.
    #[serde(default)]
    pub stages: Vec<QuestStageMeta>,
    /// Outcome standing reward on completion (if any).
    #[serde(default)]
    pub reward_standing: f64,
    /// Outcome wealth share on completion (from `quest_templates.json`).
    #[serde(default)]
    pub reward_wealth_share: f64,
    /// Whether this template carries a rare reward.
    #[serde(default)]
    pub has_rare_reward: bool,
    /// Full typed rare reward spec (`quest_boon`, `tree_point`, `insight`, `above_cap_item`) (`IC-M2-14`, `RC6-04-P1-19`).
    #[serde(default)]
    pub rare_reward: Option<Value>,
    /// Authored quest outcomes (`wealth`, `standing`, `injury`, `rank`, `death`) (`RC15-4B-P1-06`).
    #[serde(default)]
    pub outcomes: Vec<QuestOutcomeEntry>,
    /// Authored `params.cash_share` `[lo, hi]` range (`RC17-4B-04`).
    #[serde(default)]
    pub cash_share_range: Option<(f64, f64)>,
    /// Authored `params.mission_seasons` `[lo, hi]` range (`RC17-4B-04`).
    #[serde(default)]
    pub mission_seasons_range: Option<(u32, u32)>,
    /// Authored role/place slot binding definitions (`RC17-4B-04`).
    #[serde(default)]
    pub slots: OrdMap<String, Value>,
}

const fn default_realm_max() -> i64 {
    4
}
const fn default_weight() -> f64 {
    1.0
}

/// Generated quest offer stored on a board or offered directly by an NPC/sect.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct QuestOffer {
    /// Unique quest ID (`"q_<place>_<season>_<idx>_<tpl>"`).
    pub id: String,
    /// Source template ID.
    pub template_id: String,
    /// Quest tier/kind.
    pub kind: String,
    /// Offer source (`"board"`, `"person"`, `"sect"`).
    pub source: String,
    /// Display title.
    pub title: String,
    /// Objective text surfaced in `QuestsView`.
    #[serde(default)]
    pub objective: String,
    /// Originating place ID.
    pub place_id: String,
    /// Optional issuer person ID.
    pub issuer_id: String,
    /// Optional target NPC ID.
    pub target_id: String,
    /// Optional owning sect ID.
    pub sect_id: String,
    /// Reward in spirit stones (paid via `MoneyLedger`).
    pub reward_stones: f64,
    /// Reward in `tu_vi`.
    pub reward_tu_vi: f64,
    /// Reward in sect standing/contribution.
    #[serde(default)]
    pub reward_standing: f64,
    /// Full Formula A budget `B` (`RC4B-P2-02`).
    #[serde(default)]
    pub budget_b: f64,
    /// Whether completion grants a bonus rare reward.
    #[serde(default)]
    pub has_rare_reward: bool,
    /// Full typed rare reward payload (`RC6-04-P1-19`).
    #[serde(default)]
    pub rare_reward: Option<Value>,
    /// Formula C deadline duration in seasons anchored at acceptance (`RC4B-P2-03`).
    #[serde(default)]
    pub deadline_span: i64,
    /// Absolute deadline season.
    pub deadline_season: i64,
    /// Total stages required for completion.
    pub total_stages: u32,
    /// Ordered stage kinds.
    #[serde(default)]
    pub stage_kinds: Vec<String>,
    /// Full per-stage objective specs copied onto accepted `QuestRecord`.
    #[serde(default)]
    pub stages: Vec<QuestStageMeta>,
    /// Optional explicit target level for single-level `reach` quests.
    #[serde(default)]
    pub target_level: u32,
    /// Optional explicit target realm for `reach` quests.
    #[serde(default)]
    pub target_realm: Option<i64>,
    /// True for Evergreen Beast Tide / Demonic Incursion defense bounties (`RC04-P1-23`).
    #[serde(default)]
    pub evergreen_defense_quest: bool,
    /// Target region ID for Evergreen defense bounties (`RC04-P1-23`).
    #[serde(default)]
    pub crisis_region_id: String,
    /// Optional source fact ID for `spent_pairs` (`"<tpl_id>|<fact_id>"`, `RC04-P1-24`).
    #[serde(default)]
    pub fact_id: String,
    /// Formula A per-stage budget caps `stage_pays[i]` summing to `budget_b` (`RC15-4B-P1-05`).
    #[serde(default)]
    pub stage_pays: Vec<f64>,
    /// Resolved quest outcomes carried onto runtime `QuestRecord` (`RC15-4B-P1-06`).
    #[serde(default)]
    pub outcomes: Vec<QuestOutcomeEntry>,
    /// Optional resolved adversary sect ID for `"adversary_sect"` outcomes & warscore (`RC15-4B-P1-06`).
    #[serde(default)]
    pub adversary_sect_id: String,
    /// Quest realm index captured at offer generation (`RC15-4B-P1-05`).
    #[serde(default)]
    pub realm_index: i64,
    /// Bound role/place slot IDs (`offerer`, `offer_place`, `offerer_sect`, `anchor_cast`,
    /// `target_person`, `adversary`, `target_place`) (`RC17-4B-04`).
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub slots: OrdMap<String, String>,
    /// Sampled `params.cash_share` ratio when authored on the template (`RC17-4B-04`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cash_share: Option<f64>,
}

/// Input parameters for [`generate_offer`].
#[derive(Debug, Clone)]
pub struct QuestOfferParams<'a> {
    /// Candidate template pool.
    pub templates: &'a [QuestTemplate],
    /// Source slug (`"board"`, `"person"`, `"sect"`).
    pub source: &'a str,
    /// Originating place ID.
    pub place_id: &'a str,
    /// Optional issuer person ID.
    pub issuer_id: &'a str,
    /// Optional sect ID.
    pub sect_id: &'a str,
    /// Player/applicant realm index.
    pub applicant_realm: i64,
    /// World seed.
    pub seed: u64,
    /// Current absolute season.
    pub abs_season: i64,
    /// Monotonic offer index on the board.
    pub offer_idx: i64,
    /// Template IDs to exclude when possible.
    pub exclude_template_ids: &'a [String],
    /// Spent `"<tpl_id>|<fact_id>"` pairs from the originating board (`RC6-04-P1-20`).
    pub spent_pairs: &'a [String],
}

/// Converts ALL `225` authored `quest_templates.json` templates from [`GameData`].
#[must_use]
pub fn templates_from_game_data(gd: &GameData) -> Vec<QuestTemplate> {
    gd.quest_templates
        .iter()
        .map(|(_, _, t)| convert_template(t))
        .collect()
}

/// Generates one deterministic [`QuestOffer`] without touching `session.rng`.
#[must_use]
pub fn generate_offer(db: &WorldDb, params: &QuestOfferParams<'_>) -> Option<QuestOffer> {
    generate_offer_with_fact_kind(db, params, None)
}

/// Generates one deterministic [`QuestOffer`] optionally filtering templates by `fact_kind` (`RC15-4B-P3-06`).
#[must_use]
pub fn generate_offer_with_fact_kind(
    db: &WorldDb,
    params: &QuestOfferParams<'_>,
    fact_kind: Option<&str>,
) -> Option<QuestOffer> {
    let has_war = if !params.sect_id.is_empty() {
        crate::events::conditions_custom::sect_at_war(db, params.sect_id)
    } else {
        db.world
            .w_wars
            .as_ref()
            .and_then(|m| m.get("wars"))
            .and_then(Value::as_array)
            .is_some_and(|w| {
                w.iter().any(|entry| {
                    let st = entry
                        .get("status")
                        .and_then(Value::as_str)
                        .unwrap_or("active");
                    !matches!(st, "ended" | "peace" | "closed" | "resolved")
                })
            })
    };
    let cur_place =
        crate::data_cache::parse_place_id_any(params.place_id).and_then(|pl| db.places.get(pl));
    let cur_place_kind = cur_place.and_then(|p| p.kind.as_deref().or(p.place_type.as_deref()));
    let cur_region = cur_place.and_then(|p| p.region_id.clone());
    let stage_at_cap = if params.applicant_realm >= 4 {
        player_stage_at_max_realm(db)
    } else {
        0
    };
    let at_max_realm_and_stage = params.applicant_realm >= 4 && stage_at_cap >= 3;

    let req_fk = fact_kind.map(str::trim).filter(|s| !s.is_empty());
    // Never bypass `exclude_template_ids`, `offer_kinds`, `place_kinds`, `fact_kinds`, or required targets (`RC15-4B-P1-12`, `RC15-4B-P3-06`).
    let eligible: Vec<&QuestTemplate> = params
        .templates
        .iter()
        .filter(|t| {
            let board_ok = params.source != "board"
                || (t.offer_kinds.iter().any(|k| k == "board")
                    && !matches!(t.kind.as_str(), "major" | "legendary"));
            let reach_ok = !at_max_realm_and_stage || !has_unannotated_reach_stage(t);
            let fact_ok = req_fk.is_none_or(|fk| {
                t.fact_kinds.is_empty() || t.fact_kinds.iter().any(|k| k == "any" || k == fk)
            });
            let target_ok = !tpl_needs_non_offerer_target(t)
                || !unspent_targets_for(db, params, cur_region.as_deref(), &t.id).is_empty();
            t.realm_min <= params.applicant_realm
                && params.applicant_realm <= t.realm_max.max(t.realm_min)
                && (!t.requires_sect_war || has_war)
                && board_ok
                && reach_ok
                && fact_ok
                && target_ok
                && (t.place_kinds.is_empty()
                    || cur_place_kind
                        .is_none_or(|pk| t.place_kinds.iter().any(|k| k == pk || k == "any")))
                && (t.offer_kinds.is_empty() || t.offer_kinds.iter().any(|k| k == params.source))
                && !params.exclude_template_ids.iter().any(|ex| ex == &t.id)
                && template_has_unspent_fact(db, params, cur_region.as_deref(), t)
        })
        .collect();
    if eligible.is_empty() {
        return None;
    }

    let mut lrng = GodotPcg32::keyed(
        params.seed,
        &format!(
            "quest:{}:{}:{}:{}",
            params.place_id, params.source, params.abs_season, params.offer_idx
        ),
    );
    // Two-stage tier-share draw backed by `quest_rules.json["tiers"][tier]["share"]` (`T-063`):
    // pick an eligible tier proportional to its authored share, then pick a template inside
    // that tier weighted by `t.weight`.
    let tier_order = ["errand", "ordinary", "major", "legendary"];
    let mut tier_buckets: Vec<(&str, f64, Vec<&QuestTemplate>)> = Vec::new();
    for tier in tier_order {
        let bucket: Vec<&QuestTemplate> = eligible
            .iter()
            .copied()
            .filter(|t| t.kind == tier)
            .collect();
        if !bucket.is_empty() {
            let share = tier_draw_share(tier);
            tier_buckets.push((tier, share, bucket));
        }
    }
    let other_bucket: Vec<&QuestTemplate> = eligible
        .iter()
        .copied()
        .filter(|t| !tier_order.contains(&t.kind.as_str()))
        .collect();
    if !other_bucket.is_empty() {
        tier_buckets.push(("other", 0.25, other_bucket));
    }
    let chosen_pool: &[&QuestTemplate] = if tier_buckets.len() > 1 {
        let total_share: f64 = tier_buckets.iter().map(|(_, s, _)| s.max(1e-6)).sum();
        let tier_roll = f64::from(lrng.randf()) * total_share;
        let mut t_acc = 0.0;
        let mut picked = 0usize;
        for (idx, (_, s, _)) in tier_buckets.iter().enumerate() {
            t_acc += s.max(1e-6);
            if tier_roll <= t_acc {
                picked = idx;
                break;
            }
        }
        &tier_buckets[picked].2
    } else if let Some((_, _, only)) = tier_buckets.first() {
        only.as_slice()
    } else {
        &eligible
    };
    let total_w: f64 = chosen_pool.iter().map(|t| t.weight.max(0.1)).sum();
    let pick_w = f64::from(lrng.randf()) * total_w;
    let mut acc = 0.0;
    let mut tpl = chosen_pool[0];
    for cand in chosen_pool {
        acc += cand.weight.max(0.1);
        if pick_w <= acc {
            tpl = cand;
            break;
        }
    }

    // Downgrade rolled `"legendary"` tier to `"major"` below `legendary_min_realm` (`RC4B-P3-03`).
    let min_leg_realm = legendary_min_realm_index();
    let eff_kind = if tpl.kind == "legendary" && params.applicant_realm < min_leg_realm {
        "major"
    } else {
        tpl.kind.as_str()
    };

    let resolved = resolve_quest_slots(
        db,
        params,
        cur_region.as_deref(),
        tpl,
        tpl_needs_non_offerer_target(tpl),
        &mut lrng,
    )?;
    let target_id = resolved.target_id;
    let resolved_target_place = resolved.target_place_id;
    let bound_slots = resolved.slots;
    let travel_seasons = resolved.travel_seasons;

    // Draw authored `params` from a dedicated keyed sub-stream in alphabetical key order
    // (`cash_share` before `mission_seasons`), matching oracle `quest_generator.gd::_draw_params`
    // while keeping parameter sampling isolated from template/slot selection (`RC17-4B-04`).
    let mut param_rng = GodotPcg32::keyed(
        params.seed,
        &format!(
            "quest_offer:{}:{}:{}:{}:{}",
            params.place_id, params.source, params.abs_season, params.offer_idx, tpl.id
        ),
    );
    let max_cash_share = crate::quests::rewards::rule_f64("quest_cash_share", 0.20).clamp(0.0, 1.0);
    let sampled_cash_share = tpl.cash_share_range.map(|(lo, hi)| {
        let lo_c = lo.clamp(0.0, max_cash_share);
        let hi_c = hi.clamp(lo_c, max_cash_share);
        let frac = f64::from(param_rng.randf()).clamp(0.0, 1.0);
        lo_c + frac * (hi_c - lo_c)
    });
    let rolled_mission_seasons = tpl.mission_seasons_range.map(|(lo, hi)| {
        let lo_s = lo.max(1);
        let hi_s = hi.max(lo_s);
        let rolled = param_rng.randi_range(lo_s as i32, hi_s as i32);
        u32::try_from(rolled.max(1)).unwrap_or(lo_s)
    });

    let offerer_name = params
        .issuer_id
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id))
        .map_or("Steward", |p| p.name.as_str());
    let sect_name = params
        .sect_id
        .parse::<sim_core::SectId>()
        .ok()
        .and_then(|id| db.sects.get(id))
        .map_or("the sect", |s| s.name.as_str());
    let place_name = cur_place.map_or(params.place_id, |p| p.name.as_str());
    let target_place_name = crate::data_cache::parse_place_id_any(&resolved_target_place)
        .and_then(|pl| db.places.get(pl))
        .map_or(place_name, |p| p.name.as_str());
    let target_person_id = bound_slots
        .get("target_person")
        .map_or(target_id.as_str(), String::as_str);
    let adversary_slot_id = bound_slots
        .get("adversary")
        .map_or(target_id.as_str(), String::as_str);
    let target_person_name = target_person_id
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id))
        .map_or("rival cultivator", |p| p.name.as_str());
    let adversary_name = adversary_slot_id
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id))
        .map_or(target_person_name, |p| p.name.as_str());
    let fill = |raw: &str| {
        raw.replace("{offerer}", offerer_name)
            .replace("{place}", place_name)
            .replace("{target_place}", target_place_name)
            .replace("{adversary}", adversary_name)
            .replace("{target_person}", target_person_name)
            .replace("{sect}", sect_name)
    };
    let title = fill(&tpl.title);
    let objective_raw = if !tpl.objective.trim().is_empty() {
        tpl.objective.as_str()
    } else if !tpl.stake_text.trim().is_empty() {
        tpl.stake_text.as_str()
    } else if let Some(s) = tpl.offer_text.first().filter(|s| !s.trim().is_empty()) {
        s.as_str()
    } else {
        human_stage_objective(tpl.stage_kinds.first().map_or("", String::as_str))
    };
    let objective = fill(objective_raw);
    let mut stages_resolved: Vec<QuestStageMeta> = tpl
        .stages
        .iter()
        .map(|st| {
            let mut s = st.clone();
            if s.kind == "mission"
                && s.use_mission_param
                && let Some(ms) = rolled_mission_seasons
            {
                s.seasons = ms;
                let cur_win = s.window.unwrap_or(1);
                s.window = Some(cur_win.max(i64::from(ms)));
            }
            s.title = fill(&s.title);
            s.text = fill(&s.text);
            if s.title.trim().is_empty() {
                s.title = human_stage_objective(&s.kind).to_owned();
            }
            s.place_id = if !s.place_slot.is_empty()
                && let Some(bound_pl) = bound_slots.get(&s.place_slot)
                && !bound_pl.is_empty()
            {
                bound_pl.clone()
            } else if s.place_slot == "target_place" {
                resolved_target_place.clone()
            } else {
                params.place_id.to_owned()
            };
            if s.target_slot == "offerer" {
                s.target_id = params.issuer_id.to_owned();
            } else if !s.target_slot.is_empty()
                && let Some(bound_tgt) = bound_slots.get(&s.target_slot)
                && !bound_tgt.is_empty()
            {
                s.target_id = bound_tgt.clone();
            } else if s.kind == "defeat"
                || (!s.target_slot.is_empty() && matches!(s.kind.as_str(), "visit" | "deliver"))
            {
                s.target_id = target_id.clone();
            }
            // Target next realm below cap, or next stage within Realm 4 (`RC4B-P3-04`).
            if s.kind == "reach"
                && s.target_level == 0
                && s.target_realm.is_none()
                && s.target_stage <= 0
                && s.target_stat.is_empty()
            {
                if params.applicant_realm >= 4 {
                    s.target_realm = Some(4);
                    s.target_stage = (stage_at_cap + 1).clamp(1, 3);
                } else {
                    s.target_realm = Some(params.applicant_realm + 1);
                }
            }
            if s.if_target_lost.is_empty() {
                s.if_target_lost = "orphan".to_owned();
            }
            s
        })
        .collect();
    let target_level = stages_resolved
        .iter()
        .find_map(|s| (s.kind == "reach" && s.target_level > 0).then_some(s.target_level))
        .unwrap_or(0);
    let target_realm = stages_resolved
        .iter()
        .find_map(|s| (s.kind == "reach").then_some(s.target_realm).flatten());

    let (reward_stones, reward_tu_vi, budget) =
        crate::quests::rewards::compute_formula_a_rewards_with_share(
            eff_kind,
            params.applicant_realm,
            &stages_resolved,
            &tpl.stage_kinds,
            travel_seasons,
            f64::from(lrng.randf()),
            sampled_cash_share,
        );
    // Stamp Formula A `deliver_price` (`RC4B-P2-02`) and per-stage cash + 80% item share rewards (`RC15-4B-P1-05`).
    let stage_rewards =
        crate::quests::rewards::build_stage_rewards(&budget.stage_pays, reward_stones);
    for (idx, st) in stages_resolved.iter_mut().enumerate() {
        if st.kind == "deliver" && st.item_class == "linh_thach" && st.deliver_price.is_none() {
            let d_share = st.deliver_share.unwrap_or(0.50).clamp(0.0, 1.0);
            let price = budget
                .deliver_max
                .min((d_share * budget.b + 1e-6).floor())
                .max(1.0);
            st.deliver_price = Some(price);
        }
        if st.rewards.is_empty()
            && let Some(sr) = stage_rewards.get(idx)
        {
            st.rewards = sr.clone();
        }
    }
    let adversary_sect_id = target_id
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id))
        .and_then(|p| p.sect_id.clone())
        .filter(|s| !s.is_empty() && s != params.sect_id)
        .unwrap_or_default();
    let outcomes = resolve_offer_outcomes(
        &tpl.outcomes,
        budget.b,
        params.issuer_id,
        params.sect_id,
        &target_id,
        &adversary_sect_id,
    );
    let deadline_span =
        compute_formula_c_deadline(eff_kind, &stages_resolved, &tpl.stage_kinds, travel_seasons);

    let fact_id = if !target_id.is_empty() {
        target_id.clone()
    } else if resolved_target_place != params.place_id {
        resolved_target_place.clone()
    } else {
        String::new()
    };
    Some(QuestOffer {
        id: format!(
            "q_{}_{}_{}_{}",
            params.place_id, params.abs_season, params.offer_idx, tpl.id
        ),
        template_id: tpl.id.clone(),
        kind: eff_kind.to_owned(),
        source: params.source.to_owned(),
        title,
        objective,
        place_id: params.place_id.to_owned(),
        issuer_id: params.issuer_id.to_owned(),
        target_id,
        sect_id: params.sect_id.to_owned(),
        reward_stones,
        reward_tu_vi,
        reward_standing: tpl.reward_standing,
        budget_b: budget.b,
        has_rare_reward: tpl.has_rare_reward || tpl.rare_reward.is_some(),
        rare_reward: tpl.rare_reward.clone(),
        deadline_span,
        deadline_season: params.abs_season + deadline_span,
        total_stages: tpl.total_stages.max(1),
        stage_kinds: tpl.stage_kinds.clone(),
        stages: stages_resolved,
        target_level,
        target_realm,
        fact_id,
        stage_pays: budget.stage_pays,
        outcomes,
        adversary_sect_id,
        realm_index: params.applicant_realm,
        slots: bound_slots,
        cash_share: sampled_cash_share,
        ..QuestOffer::default()
    })
}

/// Converts a [`QuestOffer`] into an `OrdMap<String, Value>` suitable for `QuestRecord`.
#[must_use]
pub fn offer_to_fields(offer: &QuestOffer) -> OrdMap<String, Value> {
    let mut map = OrdMap::new();
    if let Ok(Value::Object(obj)) = serde_json::to_value(offer) {
        for (k, v) in obj {
            map.insert(k, v);
        }
    }
    map
}
