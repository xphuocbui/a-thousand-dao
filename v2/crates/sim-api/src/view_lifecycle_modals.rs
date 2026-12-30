//! Pending blocking modal DTOs split from `view_lifecycle.rs` (`<= 780` LOC).

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use super::TribulationRewardDto;
use crate::view_dao::DaoWayOfferDto;

/// Choice option attached to a pending narrative event modal.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PendingChoiceDto {
    /// Choice ID passed to `Command::ResolveEventChoice`.
    pub choice_id: String,
    /// Display button label.
    pub label: String,
    /// Optional risk/outcome hint.
    pub hint: Option<String>,
    /// True when the choice is disabled due to requirements.
    pub disabled: bool,
}

/// Destiny perk offer shown in the Perk Picker overlay.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PerkOfferDto {
    /// Perk ID passed to `Command::CommitPerk`.
    pub perk_id: String,
    /// Display title.
    pub title: String,
    /// Rarity tier label.
    pub rarity: String,
    /// Effect summary.
    pub summary: String,
}

/// Internally tagged payload for active blocking/Z7 modals.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum PendingModalPayload {
    /// No blocking modal currently waiting.
    None,
    /// Pending narrative event with player choices.
    Event {
        /// Event instance ID.
        event_id: String,
        /// Headline title.
        title: String,
        /// Body markup text.
        body_markup: String,
        /// Available choices.
        choices: Vec<PendingChoiceDto>,
        /// Optional story/chain identifier when part of an event chain.
        #[serde(default)]
        #[ts(optional = nullable)]
        chain_id: Option<String>,
        /// Optional speaker person ID when an NPC speaks in this event.
        #[serde(default)]
        #[ts(optional = nullable)]
        speaker_id: Option<String>,
        /// Resolved speaker display name when `speaker_id` maps to a person record (`T-109`).
        #[serde(default)]
        #[ts(optional = nullable)]
        speaker_name: Option<String>,
        /// True when the player currently owns an eligible event check talisman (`T-109`).
        #[serde(default)]
        #[ts(optional = nullable)]
        check_talisman_available: Option<bool>,
        /// Display name of the owned event check talisman that will be spent if toggled (`T-109`).
        #[serde(default)]
        #[ts(optional = nullable)]
        check_talisman_name: Option<String>,
        /// Difficulty bonus points granted by the eligible check talisman (`T-109`).
        #[serde(
            default,
            serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
        )]
        #[ts(optional = nullable)]
        check_talisman_bonus: Option<f64>,
        /// Recorded fight replay ID when a chained event follows a live event duel (`T-060`).
        #[serde(default, skip_serializing_if = "Option::is_none")]
        #[ts(optional = nullable)]
        last_duel_fight_id: Option<String>,
    },
    /// Post-fight mercy / rob / execute prompt.
    Mercy {
        /// Fight record ID.
        fight_id: String,
        /// Defeated opponent ID.
        opponent_id: String,
        /// Defeated opponent display name.
        opponent_name: String,
        /// Available actions (`"spare"`, `"rob"`, `"execute"`).
        options: Vec<String>,
        /// Consequence/effect summary lines for the mercy prompt.
        #[serde(default)]
        #[ts(optional = nullable)]
        effect_lines: Option<Vec<String>>,
        /// Count of living close ties (pinned kin/master/spouse/sworn) who may avenge the target.
        #[serde(default)]
        #[ts(optional = nullable)]
        target_close_ties: Option<u32>,
        /// Dynamic speaker ID matching `opponent_id` for unified EventDialogue portrait routing (`T-109`).
        #[serde(default)]
        #[ts(optional = nullable)]
        speaker_id: Option<String>,
        /// True when `fight_id` maps to a recorded live replay fetchable via `ViewReq::FightPlayback` (`T-060`).
        #[serde(default, skip_serializing_if = "Option::is_none")]
        #[ts(optional = nullable)]
        has_replay: Option<bool>,
    },
    /// Pending destiny perk offers.
    PerkPicker {
        /// Reason or milestone label.
        prompt: String,
        /// Candidate perks.
        offers: Vec<PerkOfferDto>,
        /// True when this perk pick is resumed after a save reload or later milestone.
        #[serde(default)]
        #[ts(optional = nullable)]
        resumed: Option<bool>,
    },
    /// Life-over prompt routing to Succession.
    LifeOver {
        /// Fallen character name.
        person_name: String,
        /// Cause of death.
        death_cause: String,
        /// True when sandbox resurrection/finalization applies.
        sandbox_active: bool,
    },
    /// Pending Dao Way glimpse choice modal (`kind: "way_glimpse"`).
    WayGlimpse {
        /// Candidate Dao Way offers presented to the player.
        offers: Vec<DaoWayOfferDto>,
        /// Optional pinned Way ID (for example from a bound `dao_glimpse_slip`).
        #[serde(default)]
        #[ts(optional = nullable)]
        way_id: Option<String>,
    },
    /// Pending post-tribulation reward picker modal (`kind: "tribulation_reward"`).
    TribulationReward {
        /// Breakthrough target realm index achieved.
        #[serde(default)]
        target_realm_index: i32,
        /// Candidate post-tribulation reward offers.
        rewards: Vec<TribulationRewardDto>,
    },
}

/// Wrapper struct for `ViewReq::PendingModal` (avoids colliding on `Reply`'s `kind` tag).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PendingModalView {
    /// Whether any blocking modal requires player response.
    pub has_pending: bool,
    /// Structured modal payload.
    pub payload: PendingModalPayload,
    /// Live duel replay routing metadata from the most recent event combat outcome (`T-060`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub last_duel_replay: Option<crate::view_turn_leads::EventDuelReplayMetaDto>,
}
