//! Typed DTOs for `FormationBoard` and `FightPlayback` views (zero `Value`).

use serde::{Deserialize, Serialize};
use sim_core::Breakdown;
use ts_rs::TS;

/// Summary row for one of the 50 combat formation diagrams.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DiagramSummaryDto {
    /// Diagram ID.
    pub id: String,
    /// Display name (localized).
    pub name: String,
    /// Grade (`1..=5`).
    pub grade: u32,
    /// Minimum realm index.
    pub realm_min: u32,
    /// Minimum formation skill level.
    pub skill_min: u32,
    /// True when unlocked/known by the character.
    pub unlocked: bool,
    /// Current diagram slot count.
    pub slot_count: u32,
}

/// Single editable slot inside a formation diagram.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DiagramSlotDto {
    /// Zero-based slot index.
    pub slot_index: u32,
    /// Slot polarity (`"plus"`, `"minus"`, `"cond"`).
    pub polarity: String,
    /// Condition tag when applicable.
    pub condition: Option<String>,
    /// Assigned combat art ID when occupied.
    pub art_id: Option<String>,
    /// Assigned combat art display name.
    pub art_name: Option<String>,
    /// Feed target slot indices.
    pub feeds_to: Vec<u32>,
}

/// Available combat art entry in the Formation Board art pool.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DiagramArtPoolDto {
    /// Combat art ID.
    pub art_id: String,
    /// Display name.
    pub name: String,
    /// Element slug.
    pub element: String,
    /// Cooldown in seconds.
    pub cooldown_s: f64,
    /// Art group slug.
    pub group: String,
    /// Active guard mode token.
    pub guard_mode: String,
}

/// Complete Formation Board view covering all 50 diagrams and live preset state.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct FormationBoardView {
    /// Target person ID.
    pub person_id: String,
    /// Active preset slot (`"foreseen"`, `"ambush"`, `"default"`).
    pub preset_slot: String,
    /// Active diagram ID when set.
    pub active_diagram_id: Option<String>,
    /// Active lay mode (`"auto"`, `"always"`, `"save"`).
    pub lay_mode: String,
    /// Estimated spirit stone fuel per activation.
    pub stone_fuel_cost: f64,
    /// Estimated qi reservation fraction (`0.0..=1.0`).
    pub qi_reserve_share: f64,
    /// All 50 formation diagrams.
    pub diagrams: Vec<DiagramSummaryDto>,
    /// Slots of the active diagram.
    pub slots: Vec<DiagramSlotDto>,
    /// Slottable arts available to the character.
    pub art_pool: Vec<DiagramArtPoolDto>,
    /// Slotted pre-fight offensive talisman template ID.
    #[serde(default)]
    pub offense_talisman: Option<String>,
    /// Slotted pre-fight defensive talisman template ID.
    #[serde(default)]
    pub defense_talisman: Option<String>,
}

/// Fighter visual look and starting caps for Fight P4a playback.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct FighterLookDto {
    /// Side label (`"A"` or `"B"`).
    pub side: String,
    /// Person ID if backed by a `WorldDb` character.
    pub person_id: Option<String>,
    /// Display name.
    pub name: String,
    /// Realm index (`0..=4`).
    pub realm_index: i32,
    /// Portrait asset path when available.
    pub portrait_path: Option<String>,
    /// Primary element slug for palette/aura styling.
    pub element: String,
    /// Maximum HP.
    pub hp_max: f64,
    /// Maximum Qi.
    pub qi_max: f64,
    /// Final HP after combat.
    pub hp_end: f64,
    /// Final Qi after combat.
    pub qi_end: f64,
    /// Total damage dealt.
    pub dealt: f64,
    /// Total healing performed.
    pub healed: f64,
    /// Total ward shield damage absorbed.
    pub ward_paid: f64,
    /// True if knocked down at fight end.
    pub down: bool,
    /// True if fled at fight end.
    pub fled: bool,
}

/// One typed combat log row synchronized to `t_ms` playback time.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct LogRowDto {
    /// Row index in the timeline.
    pub index: u32,
    /// Timestamp in milliseconds.
    pub t_ms: i32,
    /// Log kind token (`"pulse"`, `"art"`, `"hit"`, `"tick"`, `"status"`, ...).
    pub kind: String,
    /// Acting side (`"A"` or `"B"`).
    pub side: String,
    /// Optional target side (`"A"` or `"B"`).
    pub other: Option<String>,
    /// Optional hit kind token (`"phys"`, `"elem"`, `"evade"`, ...).
    pub hit_kind: String,
    /// Art/status/effect identifier or name.
    pub name: String,
    /// Numeric row parameters.
    pub values: Vec<f64>,
    /// Optional resolved VFX recipe key from `vfx_recipes.json`.
    pub vfx_recipe_key: Option<String>,
    /// Optional resolved SFX cue key.
    pub sfx_cue_key: Option<String>,
}

/// Summary of an art that failed to fire or was skipped during the fight.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MissedCastDto {
    /// Side (`"A"` or `"B"`).
    pub side: String,
    /// Art identifier.
    pub art_id: String,
    /// First refusal/miss reason token.
    pub first_reason: String,
    /// First timestamp in milliseconds.
    pub first_t_ms: i32,
    /// Total miss occurrences.
    pub count: u32,
}

/// Complete deterministic Fight P4a playback payload.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct FightPlaybackView {
    /// Fight identifier.
    pub fight_id: String,
    /// Seed used for this fight (`U64Str`).
    pub seed: crate::U64Str,
    /// Outcome code (`"A"`, `"B"`, `"draw"`, `"flight"`, `"time"`).
    pub win_code: String,
    /// Ending code (`0` = KO, `1` = timeout/draw, `2` = flight).
    pub ending: i32,
    /// Total duration in milliseconds.
    pub duration_ms: i32,
    /// Side A fighter look and caps.
    pub side_a: FighterLookDto,
    /// Side B fighter look and caps.
    pub side_b: FighterLookDto,
    /// Ordered timeline log rows.
    pub log_rows: Vec<LogRowDto>,
    /// Structured autopsy breakdowns for damage/defence/qi inspection.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_vec_breakdown")]
    pub autopsy: Vec<Breakdown>,
    /// Missed or refused art casts.
    pub missed_casts: Vec<MissedCastDto>,
    /// Distinct resolved VFX recipe keys referenced in this fight.
    pub vfx_recipe_keys: Vec<String>,
    /// Distinct resolved SFX cue keys referenced in this fight.
    pub sfx_cue_keys: Vec<String>,
}
