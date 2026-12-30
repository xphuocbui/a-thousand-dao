//! Session-scoped runtime envelope state matching all 41 keys in `state_census.json`.
//!
//! Includes `FrontendState` (9 top-level + 19 `observer_auto_pause` keys + legacy
//! `map_lens` alias) so `sim-state` stays strictly below `sim-api` in the DAG.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::{IdKey, MAX_TABLE_ID, OrdMap, PersonId, SimError, SimResult, gmath};

/// All 19 allowlisted `observer_auto_pause` settings (ADR-0007).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct AutoPauseState {
    /// Pause when a watched NPC dies.
    pub watched_npc_death: bool,
    /// Pause when a watched NPC enters a duel.
    pub watched_npc_duel: bool,
    /// Pause on Hoa Than+ ascension.
    pub world_realm_ascension_hoa_than_plus: bool,
    /// Pause on watched sect war or treaty.
    pub watched_sect_war_or_treaty: bool,
    /// Pause on watched sect succession or rebellion.
    pub watched_sect_succession_or_rebellion: bool,
    /// Pause on world catastrophe or cycle.
    pub world_catastrophe_or_cycle: bool,
    /// Pause on watched betrayal.
    pub watched_betrayal: bool,
    /// Pause on watched NPC arc climax.
    pub watched_npc_arc_climax: bool,
    /// Pause on watched milestone.
    pub watched_milestone: bool,
    /// Pause on watched NPC realm breakthrough.
    pub watched_npc_realm_breakthrough: bool,
    /// Pause on watched NPC major bond.
    pub watched_npc_major_bond: bool,
    /// Pause on watched arc stage advance.
    pub watched_arc_stage_advance: bool,
    /// Pause on world artifact forged or claimed.
    pub world_artifact_forged_or_claimed: bool,
    /// Pause on world era change.
    pub world_era_change: bool,
    /// Pause when a run-until target is reached.
    pub run_until_target_reached: bool,
    /// Pause on era shift.
    pub era_shift: bool,
    /// Pause on great power shift.
    pub great_power_shift: bool,
    /// Preset slug (`"story"` default).
    pub preset: String,
    /// Spoiler-safe duels toggle.
    pub spoiler_safe_duels: bool,
}

impl Default for AutoPauseState {
    fn default() -> Self {
        Self {
            watched_npc_death: true,
            watched_npc_duel: true,
            world_realm_ascension_hoa_than_plus: true,
            watched_sect_war_or_treaty: true,
            watched_sect_succession_or_rebellion: true,
            world_catastrophe_or_cycle: false,
            watched_betrayal: true,
            watched_npc_arc_climax: true,
            watched_milestone: true,
            watched_npc_realm_breakthrough: true,
            watched_npc_major_bond: false,
            watched_arc_stage_advance: false,
            world_artifact_forged_or_claimed: false,
            world_era_change: true,
            run_until_target_reached: true,
            era_shift: true,
            great_power_shift: true,
            preset: "story".to_owned(),
            spoiler_safe_duels: true,
        }
    }
}

/// All 9 persisted `frontend` block keys (ADR-0007, accepting legacy `map_lens` alias).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct FrontendState {
    /// Pinned outliner entries.
    pub outliner_pins: Vec<Value>,
    /// Focus comparison baselines.
    pub focus_baselines: OrdMap<String, Value>,
    /// One-shot bottleneck coaching prompt flag.
    pub once_per_bottleneck: bool,
    /// One-shot lifespan coaching prompt flag.
    pub once_per_lifespan: bool,
    /// Last observer speed token.
    pub observer_last_run_speed: String,
    /// 19-key auto-pause configuration.
    pub observer_auto_pause: AutoPauseState,
    /// Observer drawer expanded flag.
    pub observer_drawer_open: bool,
    /// Traveler filter map (`mortal` / `observer`).
    pub map_traveler_filter: OrdMap<String, String>,
    /// Active observer map lens (accepts legacy `map_lens` alias).
    #[serde(alias = "map_lens")]
    pub observer_map_lens: String,
    /// Legacy onboarding dismissal flag from Godot saves (does not affect `sim_hash`).
    pub first_steps_dismissed: bool,
    /// Legacy onboarding completed-step flags from Godot saves (does not affect `sim_hash`).
    pub first_steps_done: OrdMap<String, bool>,
    /// Immutable Turn-1 worldgen news baseline ID (hash-pure, ADR-0007, `RC-W5AR6-03`).
    #[serde(default)]
    pub worldgen_news_floor_id: Option<String>,
    /// Explicit UI read cursor for chronicle news (hash-pure, ADR-0007, `RC-W5AR6-03`).
    #[serde(default)]
    pub last_seen_news_id: Option<String>,
}

impl Default for FrontendState {
    fn default() -> Self {
        let mut filter = OrdMap::new();
        filter.insert("mortal".to_owned(), "off".to_owned());
        filter.insert("observer".to_owned(), "watched".to_owned());
        Self {
            outliner_pins: Vec::new(),
            focus_baselines: OrdMap::new(),
            once_per_bottleneck: false,
            once_per_lifespan: false,
            observer_last_run_speed: "1x".to_owned(),
            observer_auto_pause: AutoPauseState::default(),
            observer_drawer_open: false,
            map_traveler_filter: filter,
            observer_map_lens: "sect_realms".to_owned(),
            first_steps_dismissed: false,
            first_steps_done: OrdMap::new(),
            worldgen_news_floor_id: None,
            last_seen_news_id: None,
        }
    }
}

/// Result block inside a rating panel entry (`{}` when pending/empty).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct RatingPanelResult {
    /// Computed base rating when present.
    pub base: Option<f64>,
    /// Probe rows `(opponent_rank, fights, score)`.
    pub probes: Vec<(i64, i64, f64)>,
    /// Total panel fights executed.
    pub fights: Option<i64>,
}

/// Typed panel record inside [`RatingBatchState`].
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct RatingPanelRecord {
    /// Person ID string (`"p16"`).
    pub id: String,
    /// Realm index.
    pub realm: i64,
    /// Coarse sweep flag.
    pub coarse: bool,
    /// Warm-start flag.
    pub warm: bool,
    /// Starting rank index.
    pub start_k: i64,
    /// Build signature string.
    pub sig: String,
    /// Prior panel count.
    pub panels_before: i64,
    /// Fight counts keyed by rank index string.
    pub counts: OrdMap<String, i64>,
    /// Computed panel result block.
    pub result: RatingPanelResult,
    /// Maximum panel fights allocated to this job (`0` in legacy saves).
    #[serde(default)]
    pub max_fights: i64,
}

/// Typed rating batch state for `session.rating_pending` and `session.rating_current`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct RatingBatchState {
    /// Game seed string.
    pub game_seed: String,
    /// Season index.
    pub season: i64,
    /// Total fight budget.
    pub budget: i64,
    /// Panel fight budget.
    pub panel_budget: i64,
    /// Waiting entity count.
    pub waiting: i64,
    /// Executed panel fights.
    pub panel_fights: i64,
    /// Executed pair fights.
    pub pair_fights: i64,
    /// Executed mirror fights.
    pub mirror_fights: i64,
    /// Panel records.
    pub panels: Vec<RatingPanelRecord>,
    /// Pair fight records `(a, b, side, kind, score, seed)`.
    pub pairs: Vec<(String, String, i64, String, f64, String)>,
    /// Mirror fight records.
    pub mirrors: Vec<Value>,
}

/// Session-level envelope state matching all 40 non-`db` keys including `frontend` (41 total).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct SessionState {
    /// Save schema version (`3` in Godot v3 JSON exports).
    pub version: i64,
    /// World seed stored as decimal string.
    pub seed: String,
    /// PCG32 state stored as decimal string.
    pub rng_state: String,
    /// PCG32 seed stored as decimal string.
    pub rng_seed: String,
    /// Current year.
    pub year: i64,
    /// Current season (`0..=3`).
    pub season: i64,
    /// Active player person ID (`"p5267"`).
    pub player_id: String,
    /// Pending event payload.
    pub pending_event: Value,
    /// Pending event meta payload.
    pub pending_meta: Value,
    /// Pending mercy payload.
    pub pending_mercy: Value,
    /// Pending perk offer list.
    pub pending_perk_offer: Vec<Value>,
    /// Pending perk context string.
    pub pending_perk_context: String,
    /// Pending way glimpse payload.
    pub pending_way_glimpse: Value,
    /// Whether current life ended.
    pub life_over: bool,
    /// Epitaph string.
    pub epitaph: String,
    /// Cheated flag.
    pub cheated: bool,
    /// Edge mode flag.
    pub edge: bool,
    /// Used co-duyen map.
    pub co_duyen_used: OrdMap<String, Value>,
    /// Elapsed season time used.
    pub season_time_used: f64,
    /// World discovery/knowledge state (`w`, `h`, `known`, `crossed`, `places`, `clues`, `found`).
    pub knowledge: OrdMap<String, Value>,
    /// Pending T-1 rating batch.
    pub rating_pending: RatingBatchState,
    /// Active rating batch.
    pub rating_current: RatingBatchState,
    /// Playthrough mode (`"continue"`, `"mortal"`, `"observer"`).
    pub playthrough_mode: String,
    /// Playthrough identifier.
    pub playthrough_id: String,
    /// Playthrough status.
    pub playthrough_status: String,
    /// Karma balance.
    pub karma: i64,
    /// Karma earned this life.
    pub k_new_this_life: i64,
    /// Starting realm index this life.
    pub start_realm_this_life: i64,
    /// Heir life flag.
    pub is_heir_life: bool,
    /// Continue generation count.
    pub continue_generation: i64,
    /// Fated continue generation count.
    pub fated_continue_generation: i64,
    /// Heir baseline map.
    pub heir_baselines: OrdMap<String, Value>,
    /// Death reloaded flag.
    pub death_reloaded: bool,
    /// Past ties list.
    pub past_ties: Vec<Value>,
    /// Recognition count used.
    pub recognition_used: i64,
    /// Tribulation toggle.
    pub tribulation_enabled: bool,
    /// Pending tribulation reward payload.
    pub pending_tribulation_reward: Value,
    /// Retreat wake preferences (6 keys).
    pub retreat_wake_prefs: OrdMap<String, bool>,
    /// Last death summary (10 keys).
    pub last_death: OrdMap<String, Value>,
    /// ADR-0007 frontend preference block (9 top-level + 19 auto-pause keys).
    pub frontend: FrontendState,
    /// Optional v1 pending rating mirror batch (appended for backwards compatibility).
    pub rating_mirror_pending: Value,
    /// Optional v1 active rating mirror batch (appended for backwards compatibility).
    pub rating_mirror_current: Value,
    /// Active formation diagram preset (`""` in legacy saves; defaults to `"default"` on load).
    #[serde(default)]
    pub active_diagram_preset: String,
    /// Monotonic fight replay/seed sequence counter (`0` in legacy saves; defaults to `1` on load).
    #[serde(default)]
    pub next_fight_seq: u32,
}

/// Valid non-empty `SessionState::playthrough_mode` tokens.
const VALID_PLAYTHROUGH_MODES: &[&str] = &[
    "continue",
    "one_life",
    "mortal",
    "observer",
    "sandbox",
    "fated_continue",
    "endless",
];

/// Valid non-empty `SessionState::playthrough_status` tokens.
const VALID_PLAYTHROUGH_STATUSES: &[&str] =
    &["active", "succession", "ended", "observer", "completed"];

impl RatingBatchState {
    /// Validates that fight budgets/counters are non-negative and all float scores are finite.
    pub fn validate(&self, label: &str) -> SimResult<()> {
        for (field, val) in [
            ("budget", self.budget),
            ("panel_budget", self.panel_budget),
            ("waiting", self.waiting),
            ("panel_fights", self.panel_fights),
            ("pair_fights", self.pair_fights),
            ("mirror_fights", self.mirror_fights),
        ] {
            if val < 0 {
                return Err(SimError::SaveCorrupt {
                    reason: format!("negative {label}.{field}: {val}"),
                });
            }
        }
        for p in &self.panels {
            if let Some(b) = p.result.base
                && !b.is_finite()
            {
                return Err(SimError::SaveCorrupt {
                    reason: format!("non-finite {label}.panels[{}].result.base: {b}", p.id),
                });
            }
            for &(_, _, score) in &p.result.probes {
                if !score.is_finite() {
                    return Err(SimError::SaveCorrupt {
                        reason: format!(
                            "non-finite {label}.panels[{}].result.probe score: {score}",
                            p.id
                        ),
                    });
                }
            }
        }
        for (a, _, _, _, score, _) in &self.pairs {
            if !score.is_finite() {
                return Err(SimError::SaveCorrupt {
                    reason: format!("non-finite {label}.pairs[{a}] score: {score}"),
                });
            }
        }
        Ok(())
    }

    /// Normalizes `-0.0` to `+0.0` across all float scores in this rating batch.
    pub fn normalize_negative_zeros(&mut self) {
        for p in &mut self.panels {
            if let Some(b) = &mut p.result.base {
                *b = gmath::norm_zero(*b);
            }
            for (_, _, score) in &mut p.result.probes {
                *score = gmath::norm_zero(*score);
            }
        }
        for (_, _, _, _, score, _) in &mut self.pairs {
            *score = gmath::norm_zero(*score);
        }
    }
}

impl SessionState {
    /// Validates session envelope invariants on save load/import without breaking valid v1/v2
    /// saves or default envelopes.
    pub fn validate(&self) -> SimResult<()> {
        if self.version < 0 {
            return Err(SimError::SaveCorrupt {
                reason: format!("invalid negative session.version: {}", self.version),
            });
        }
        if self.year < 0 || i32::try_from(self.year).is_err() {
            return Err(SimError::SaveCorrupt {
                reason: format!("out-of-range session.year: {}", self.year),
            });
        }
        if !(0..=3).contains(&self.season) {
            return Err(SimError::SaveCorrupt {
                reason: format!("invalid session.season {}, expected 0..=3", self.season),
            });
        }
        for (field, raw) in [
            ("seed", self.seed.as_str()),
            ("rng_state", self.rng_state.as_str()),
            ("rng_seed", self.rng_seed.as_str()),
        ] {
            if !raw.is_empty() && parse_godot_u64(raw).is_none() {
                return Err(SimError::SaveCorrupt {
                    reason: format!("invalid session.{field} '{raw}'"),
                });
            }
        }
        if !self.player_id.is_empty() {
            let pid: PersonId = self
                .player_id
                .parse()
                .map_err(|err| SimError::SaveCorrupt {
                    reason: format!("invalid player_id '{}': {err}", self.player_id),
                })?;
            if pid.get() > MAX_TABLE_ID {
                return Err(SimError::SaveCorrupt {
                    reason: format!("player_id '{pid}' exceeds {MAX_TABLE_ID}"),
                });
            }
        }
        if !self.season_time_used.is_finite() || self.season_time_used < 0.0 {
            return Err(SimError::SaveCorrupt {
                reason: format!(
                    "invalid session.season_time_used: {}",
                    self.season_time_used
                ),
            });
        }
        for (field, val) in [
            ("karma", self.karma),
            ("k_new_this_life", self.k_new_this_life),
            ("start_realm_this_life", self.start_realm_this_life),
            ("continue_generation", self.continue_generation),
            ("fated_continue_generation", self.fated_continue_generation),
            ("recognition_used", self.recognition_used),
        ] {
            if val < 0 {
                return Err(SimError::SaveCorrupt {
                    reason: format!("negative session.{field}: {val}"),
                });
            }
        }
        if !self.playthrough_mode.is_empty()
            && !VALID_PLAYTHROUGH_MODES.contains(&self.playthrough_mode.as_str())
        {
            return Err(SimError::SaveCorrupt {
                reason: format!(
                    "unknown session.playthrough_mode '{}'",
                    self.playthrough_mode
                ),
            });
        }
        if !self.playthrough_status.is_empty()
            && !VALID_PLAYTHROUGH_STATUSES.contains(&self.playthrough_status.as_str())
        {
            return Err(SimError::SaveCorrupt {
                reason: format!(
                    "unknown session.playthrough_status '{}'",
                    self.playthrough_status
                ),
            });
        }
        self.rating_pending.validate("rating_pending")?;
        self.rating_current.validate("rating_current")?;
        Ok(())
    }

    /// Normalizes `-0.0` to `+0.0` across persisted `SessionState` float fields.
    pub fn normalize_negative_zeros(&mut self) {
        self.season_time_used = gmath::norm_zero(self.season_time_used);
        self.rating_pending.normalize_negative_zeros();
        self.rating_current.normalize_negative_zeros();
    }
}

/// Parses a Godot 64-bit integer string (unsigned decimal or signed two's-complement `i64`).
#[must_use]
pub fn parse_godot_u64(raw: &str) -> Option<u64> {
    let s = raw.trim();
    s.parse::<u64>()
        .ok()
        .or_else(|| s.parse::<i64>().ok().map(|v| v as u64))
}

#[cfg(test)]
mod tests {
    use super::parse_godot_u64;

    #[test]
    fn parse_godot_u64_accepts_signed_and_unsigned_values() {
        assert_eq!(parse_godot_u64("0"), Some(0));
        assert_eq!(parse_godot_u64(" 42 "), Some(42));
        assert_eq!(
            parse_godot_u64("-936830831940579812"),
            Some(17_509_913_241_768_971_804_u64)
        );
        assert_eq!(parse_godot_u64("-1"), Some(u64::MAX));
        assert_eq!(parse_godot_u64(&u64::MAX.to_string()), Some(u64::MAX));
        assert_eq!(parse_godot_u64(""), None);
        assert_eq!(parse_godot_u64("abc"), None);
    }
}
