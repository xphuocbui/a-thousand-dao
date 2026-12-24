//! Deterministic quest offer generation keyed by `(seed, season, place, offer_idx)`.

use serde::{Deserialize, Serialize};
use sim_core::{GodotPcg32, OrdMap, PersonId};
use sim_state::WorldDb;

/// Reusable quest template definition.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct QuestTemplate {
    /// Template ID.
    pub id: String,
    /// Quest kind (`"bounty"`, `"delivery"`, `"gather"`, `"sect_errand"`, `"rumor"`).
    pub kind: String,
    /// Base title key or display title.
    pub title: String,
    /// Minimum realm index.
    pub realm_min: i64,
    /// Base spirit stone reward before realm scaling.
    pub base_reward_stones: f64,
    /// Base cultivation XP reward.
    pub base_reward_tu_vi: f64,
    /// Duration in seasons before expiration.
    pub deadline_seasons: i64,
    /// Number of sequential stages (`>= 1`).
    pub total_stages: u32,
}

/// Generated quest offer stored on a board or offered directly by an NPC/sect.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct QuestOffer {
    /// Unique quest ID (`"q_<seed>_<season>_<idx>"`).
    pub id: String,
    /// Source template ID.
    pub template_id: String,
    /// Quest kind.
    pub kind: String,
    /// Offer source (`"board"`, `"person"`, `"sect"`).
    pub source: String,
    /// Display title.
    pub title: String,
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
    /// Absolute deadline season.
    pub deadline_season: i64,
    /// Total stages required for completion.
    pub total_stages: u32,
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

/// Default built-in quest templates used when custom templates are not supplied.
#[must_use]
pub fn default_templates() -> Vec<QuestTemplate> {
    vec![
        QuestTemplate {
            id: "bounty_rogue".to_owned(),
            kind: "bounty".to_owned(),
            title: "Subdue Rogue Cultivator".to_owned(),
            realm_min: 0,
            base_reward_stones: 60.0,
            base_reward_tu_vi: 12.0,
            deadline_seasons: 12,
            total_stages: 2,
        },
        QuestTemplate {
            id: "herb_gather".to_owned(),
            kind: "gather".to_owned(),
            title: "Gather Spirit Herbs".to_owned(),
            realm_min: 0,
            base_reward_stones: 40.0,
            base_reward_tu_vi: 8.0,
            deadline_seasons: 8,
            total_stages: 1,
        },
        QuestTemplate {
            id: "sect_dispatch".to_owned(),
            kind: "delivery".to_owned(),
            title: "Deliver Sealed Scroll".to_owned(),
            realm_min: 0,
            base_reward_stones: 50.0,
            base_reward_tu_vi: 10.0,
            deadline_seasons: 10,
            total_stages: 2,
        },
        QuestTemplate {
            id: "ruin_survey".to_owned(),
            kind: "rumor".to_owned(),
            title: "Survey Ancient Ruin".to_owned(),
            realm_min: 1,
            base_reward_stones: 140.0,
            base_reward_tu_vi: 30.0,
            deadline_seasons: 16,
            total_stages: 3,
        },
    ]
}

/// Generates one deterministic [`QuestOffer`] without touching `session.rng`.
#[must_use]
pub fn generate_offer(db: &WorldDb, params: &QuestOfferParams<'_>) -> Option<QuestOffer> {
    let mut eligible: Vec<&QuestTemplate> = params
        .templates
        .iter()
        .filter(|t| {
            t.realm_min <= params.applicant_realm
                && !params.exclude_template_ids.iter().any(|ex| ex == &t.id)
        })
        .collect();
    if eligible.is_empty() {
        eligible = params
            .templates
            .iter()
            .filter(|t| t.realm_min <= params.applicant_realm)
            .collect();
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
    let pick_idx = lrng.rand_bounded(eligible.len() as u32) as usize;
    let tpl = eligible[pick_idx];

    let mut target_id = String::new();
    if tpl.kind == "bounty" {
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
        title: tpl.title.clone(),
        place_id: params.place_id.to_owned(),
        issuer_id: params.issuer_id.to_owned(),
        target_id,
        sect_id: params.sect_id.to_owned(),
        reward_stones,
        reward_tu_vi,
        deadline_season: params.abs_season + tpl.deadline_seasons.max(1),
        total_stages: tpl.total_stages.max(1),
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
