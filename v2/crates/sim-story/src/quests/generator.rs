//! Deterministic quest offer generation backed by ALL `225` templates from `quest_templates.json`.

use serde::{Deserialize, Serialize};
use sim_core::{GodotPcg32, OrdMap, PersonId};
use sim_data::{GameData, QuestTemplateDef};
use sim_state::WorldDb;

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
    /// Outcome standing reward on completion (if any).
    #[serde(default)]
    pub reward_standing: f64,
    /// Whether this template carries a rare item reward.
    #[serde(default)]
    pub has_rare_reward: bool,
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
    /// Whether completion grants a bonus rare item.
    #[serde(default)]
    pub has_rare_reward: bool,
    /// Absolute deadline season.
    pub deadline_season: i64,
    /// Total stages required for completion.
    pub total_stages: u32,
    /// Ordered stage kinds.
    #[serde(default)]
    pub stage_kinds: Vec<String>,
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
}

/// Converts ALL `225` authored `quest_templates.json` templates from [`GameData`].
#[must_use]
pub fn templates_from_game_data(gd: &GameData) -> Vec<QuestTemplate> {
    gd.quest_templates
        .iter()
        .map(|(_, _, t)| convert_template(t))
        .collect()
}

fn convert_template(t: &QuestTemplateDef) -> QuestTemplate {
    let tier = if t.tier.is_empty() {
        "ordinary"
    } else {
        t.tier.as_str()
    };
    let (base_stones, base_tu_vi, default_deadline) = match tier {
        "errand" => (45.0, 10.0, 10),
        "ordinary" => (95.0, 22.0, 14),
        "major" => (240.0, 55.0, 20),
        "legendary" => (650.0, 140.0, 32),
        _ => (75.0, 16.0, 12),
    };
    let stage_kinds: Vec<String> = t.stages.iter().map(|s| s.kind.clone()).collect();
    let deadline: i64 = t
        .stages
        .iter()
        .map(|s| i64::from(s.window.unwrap_or(2) + s.seasons.unwrap_or(0)))
        .sum::<i64>()
        .max(default_deadline);
    let objective = t
        .stages
        .first()
        .map(|s| {
            if !s.title.is_empty() {
                s.title.clone()
            } else {
                s.kind.clone()
            }
        })
        .unwrap_or_else(|| t.stake_text.clone());
    let reward_standing = t
        .outcomes
        .iter()
        .filter(|o| o.on == "completed" && o.effect == "standing")
        .filter_map(|o| o.amount)
        .sum();
    QuestTemplate {
        id: t.id.clone(),
        kind: tier.to_owned(),
        title: if t.name.is_empty() {
            t.id.clone()
        } else {
            t.name.clone()
        },
        realm_min: i64::from(t.realm_min),
        realm_max: i64::from(t.realm_max.max(t.realm_min)),
        weight: f64::from(t.weight).max(0.1),
        offer_kinds: t.offer_kinds.clone(),
        place_kinds: t.place_kinds.clone(),
        requires_sect_war: t.requires_sect_war,
        stake_text: t.stake_text.clone(),
        offer_text: t.offer_text.clone(),
        objective,
        base_reward_stones: base_stones,
        base_reward_tu_vi: base_tu_vi,
        deadline_seasons: deadline,
        total_stages: (t.stages.len() as u32).max(1),
        stage_kinds,
        reward_standing,
        has_rare_reward: t.rare_reward.is_some(),
    }
}

/// Returns the cached `225` authored quest templates when `GameData` has been loaded,
/// falling back to minimal built-in templates only for isolated unit tests.
#[must_use]
pub fn default_templates() -> Vec<QuestTemplate> {
    if let Some(cached) = crate::data_cache::get_cached_story_data()
        && !cached.quest_templates.is_empty()
    {
        return cached.quest_templates.clone();
    }
    vec![
        QuestTemplate {
            id: "bounty_rogue".to_owned(),
            kind: "bounty".to_owned(),
            title: "Subdue Rogue Cultivator".to_owned(),
            realm_min: 0,
            realm_max: 4,
            weight: 1.0,
            objective: "Defeat the marked rogue cultivator.".to_owned(),
            base_reward_stones: 60.0,
            base_reward_tu_vi: 12.0,
            deadline_seasons: 12,
            total_stages: 2,
            stage_kinds: vec!["visit".to_owned(), "defeat".to_owned()],
            ..QuestTemplate::default()
        },
        QuestTemplate {
            id: "herb_gather".to_owned(),
            kind: "gather".to_owned(),
            title: "Gather Spirit Herbs".to_owned(),
            realm_min: 0,
            realm_max: 4,
            weight: 1.0,
            objective: "Deliver fresh spirit herbs to the steward.".to_owned(),
            base_reward_stones: 40.0,
            base_reward_tu_vi: 8.0,
            deadline_seasons: 8,
            total_stages: 1,
            stage_kinds: vec!["deliver".to_owned()],
            ..QuestTemplate::default()
        },
        QuestTemplate {
            id: "sect_dispatch".to_owned(),
            kind: "delivery".to_owned(),
            title: "Deliver Sealed Scroll".to_owned(),
            realm_min: 0,
            realm_max: 4,
            weight: 1.0,
            objective: "Carry the sealed scroll to the outpost.".to_owned(),
            base_reward_stones: 50.0,
            base_reward_tu_vi: 10.0,
            deadline_seasons: 10,
            total_stages: 2,
            stage_kinds: vec!["visit".to_owned(), "event".to_owned()],
            ..QuestTemplate::default()
        },
        QuestTemplate {
            id: "ruin_survey".to_owned(),
            kind: "rumor".to_owned(),
            title: "Survey Ancient Ruin".to_owned(),
            realm_min: 1,
            realm_max: 4,
            weight: 1.0,
            objective: "Investigate the ancient ruin markers.".to_owned(),
            base_reward_stones: 140.0,
            base_reward_tu_vi: 30.0,
            deadline_seasons: 16,
            total_stages: 3,
            stage_kinds: vec!["visit".to_owned(), "mission".to_owned(), "event".to_owned()],
            ..QuestTemplate::default()
        },
    ]
}

/// Generates one deterministic [`QuestOffer`] without touching `session.rng`.
#[must_use]
pub fn generate_offer(db: &WorldDb, params: &QuestOfferParams<'_>) -> Option<QuestOffer> {
    let has_war = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(serde_json::Value::as_array)
        .is_some_and(|w| !w.is_empty());
    let cur_place_kind = params
        .place_id
        .strip_prefix('l')
        .and_then(|d| d.parse::<u32>().ok())
        .and_then(sim_core::PlaceId::from_u32)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.kind.as_deref().or(p.place_type.as_deref()));
    let filter = |strict_exclude: bool, strict_source: bool| -> Vec<&QuestTemplate> {
        params
            .templates
            .iter()
            .filter(|t| {
                t.realm_min <= params.applicant_realm
                    && params.applicant_realm <= t.realm_max.max(t.realm_min)
                    && (!t.requires_sect_war || has_war)
                    && (!strict_source
                        || t.place_kinds.is_empty()
                        || cur_place_kind
                            .is_none_or(|pk| t.place_kinds.iter().any(|k| k == pk || k == "any")))
                    && (!strict_source
                        || t.offer_kinds.is_empty()
                        || t.offer_kinds.iter().any(|k| k == params.source))
                    && (!strict_exclude
                        || !params.exclude_template_ids.iter().any(|ex| ex == &t.id))
            })
            .collect()
    };
    let mut eligible = filter(true, true);
    if eligible.is_empty() {
        eligible = filter(false, true);
    }
    if eligible.is_empty() {
        eligible = filter(false, false);
    }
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
    let total_w: f64 = eligible.iter().map(|t| t.weight.max(0.1)).sum();
    let pick_w = f64::from(lrng.randf()) * total_w;
    let mut acc = 0.0;
    let mut tpl = eligible[0];
    for cand in &eligible {
        acc += cand.weight.max(0.1);
        if pick_w <= acc {
            tpl = cand;
            break;
        }
    }

    let mut target_id = String::new();
    let needs_target = tpl.kind == "bounty" || tpl.stage_kinds.iter().any(|s| s == "defeat");
    if needs_target {
        let mut living: Vec<PersonId> = db
            .living()
            .iter()
            .copied()
            .filter(|&pid| {
                db.people
                    .get(pid)
                    .is_some_and(|p| p.alive && !p.is_player && !p.is_beast)
            })
            .collect();
        living.sort_by(|a, b| a.cmp_numeric(*b));
        if !living.is_empty() {
            let ti = lrng.rand_bounded(living.len() as u32) as usize;
            target_id = living[ti].to_string();
        }
    }

    let offerer_name = params
        .issuer_id
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id))
        .map_or("Steward", |p| p.name.as_str());
    let place_name = params
        .place_id
        .strip_prefix('l')
        .and_then(|d| d.parse::<u32>().ok())
        .and_then(sim_core::PlaceId::from_u32)
        .and_then(|pl| db.places.get(pl))
        .map_or(params.place_id, |p| p.name.as_str());
    let target_name = target_id
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id))
        .map_or("rival cultivator", |p| p.name.as_str());
    let title = tpl
        .title
        .replace("{offerer}", offerer_name)
        .replace("{place}", place_name)
        .replace("{target_place}", place_name)
        .replace("{adversary}", target_name);
    let objective = if !tpl.objective.is_empty() {
        tpl.objective.as_str()
    } else if !tpl.stake_text.is_empty() {
        tpl.stake_text.as_str()
    } else {
        tpl.offer_text.first().map_or("", String::as_str)
    }
    .replace("{offerer}", offerer_name)
    .replace("{place}", place_name)
    .replace("{target_place}", place_name)
    .replace("{adversary}", target_name);

    let realm_scale = 1.0 + (params.applicant_realm.max(0) as f64) * 0.5;
    let jitter = 0.9 + f64::from(lrng.randf()) * 0.25;
    let reward_stones = (tpl.base_reward_stones * realm_scale * jitter)
        .round()
        .max(1.0);
    let reward_tu_vi = (tpl.base_reward_tu_vi * realm_scale).round().max(1.0);

    Some(QuestOffer {
        id: format!(
            "q_{}_{}_{}_{}",
            params.place_id, params.abs_season, params.offer_idx, tpl.id
        ),
        template_id: tpl.id.clone(),
        kind: tpl.kind.clone(),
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
        has_rare_reward: tpl.has_rare_reward,
        deadline_season: params.abs_season + tpl.deadline_seasons.max(1),
        total_stages: tpl.total_stages.max(1),
        stage_kinds: tpl.stage_kinds.clone(),
    })
}

/// Converts a [`QuestOffer`] into an `OrdMap<String, Value>` suitable for `QuestRecord`.
#[must_use]
pub fn offer_to_fields(offer: &QuestOffer) -> OrdMap<String, serde_json::Value> {
    let mut map = OrdMap::new();
    if let Ok(serde_json::Value::Object(obj)) = serde_json::to_value(offer) {
        for (k, v) in obj {
            map.insert(k, v);
        }
    }
    map
}
