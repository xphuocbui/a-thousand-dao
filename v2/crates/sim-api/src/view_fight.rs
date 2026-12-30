//! Typed DTOs for `FormationBoard` and `FightPlayback` views (zero `Value`).

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize, Serializer};
use sim_core::{Breakdown, gmath};
use ts_rs::TS;

fn serialize_opt_map_finite_f64<S: Serializer>(
    value: &Option<BTreeMap<String, f64>>,
    serializer: S,
) -> Result<S::Ok, S::Error> {
    let clean = value.as_ref().map(|map| {
        map.iter()
            .map(|(k, &v)| {
                let finite = if v.is_finite() {
                    gmath::norm_zero(v)
                } else {
                    0.0
                };
                (k.clone(), finite)
            })
            .collect::<BTreeMap<String, f64>>()
    });
    clean.serialize(serializer)
}

fn serialize_opt_vec_finite_f32<S: Serializer>(
    value: &Option<Vec<f32>>,
    serializer: S,
) -> Result<S::Ok, S::Error> {
    let clean = value.as_ref().map(|vec| {
        vec.iter()
            .copied()
            .map(|v| {
                if v.is_finite() {
                    if v == 0.0 { 0.0 } else { v }
                } else {
                    0.0
                }
            })
            .collect::<Vec<f32>>()
    });
    clean.serialize(serializer)
}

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
    /// True when this node is unlocked at the diagram's effective level.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub open: Option<bool>,
    /// Diagram level required to unlock this slot (`1` when open from start).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub unlock_level: Option<u32>,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub cooldown_s: f64,
    /// Art group slug.
    pub group: String,
    /// Active guard mode token.
    pub guard_mode: String,
}

/// Pre-fight effect prep choice option surfaced on [`FormationBoardView`] (`IC-W16-M1-03`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PrepChoiceDto {
    /// Owning combat effect identifier.
    pub effect_id: String,
    /// Localized choice label.
    pub label: String,
    /// Choice mode token (`"select"`, `"slider"`, `"multi"`, ...).
    #[serde(default)]
    pub mode: String,
    /// Minimum numeric selection value when applicable.
    #[serde(default)]
    pub min: i32,
    /// Maximum numeric selection value when applicable.
    #[serde(default)]
    pub max: i32,
    /// Maximum picks allowed when multi-select applies.
    #[serde(default)]
    pub max_picks: u32,
    /// Currently selected choice token or serialized preset value.
    #[serde(default)]
    pub selected_choice: String,
    /// Available choice option keys.
    #[serde(default)]
    pub options: Vec<String>,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub stone_fuel_cost: f64,
    /// Estimated qi reservation fraction (`0.0..=1.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub qi_reserve_share: f64,
    /// All 50 formation diagrams.
    pub diagrams: Vec<DiagramSummaryDto>,
    /// Slots of the active diagram.
    pub slots: Vec<DiagramSlotDto>,
    /// Slottable arts available to the character.
    pub art_pool: Vec<DiagramArtPoolDto>,
    /// Slotted pre-fight offensive talisman template ID.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub offense_talisman: Option<String>,
    /// Slotted pre-fight defensive talisman template ID.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub defense_talisman: Option<String>,
    /// Armed combat belt pill item IDs (`IC-W16-M1-03`).
    #[serde(default)]
    pub armed_belt_pills: Vec<String>,
    /// Chosen Situational Insight (`si`) tag when selected (`IC-W16-M1-03`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub si_chosen_tag: Option<String>,
    /// Available Situational Insight (`si`) tags (`IC-W16-M1-03`).
    #[serde(default)]
    pub si_available_tags: Vec<String>,
    /// Configurable pre-fight effect prep choices (`IC-W16-M1-03`).
    #[serde(default)]
    pub prep_choices: Vec<PrepChoiceDto>,
    /// Compiled `formation_power_pct` bonus from the character's sheet.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub formation_power_pct: Option<f64>,
    /// True when the active preset uses Plain Row mode rather than a formation diagram.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_plain_row: Option<bool>,
    /// Formation layout/node diagnostic warning codes or messages.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub node_warnings: Option<Vec<String>>,
    /// Effective level (`L_eff >= 1`) of the active formation diagram (`diagram_level_eff`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub active_diagram_level: Option<u32>,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub hp_max: f64,
    /// Maximum Qi.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub qi_max: f64,
    /// Final HP after combat.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub hp_end: f64,
    /// Final Qi after combat.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub qi_end: f64,
    /// Total damage dealt.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub dealt: f64,
    /// Total healing performed.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub healed: f64,
    /// Total ward shield damage absorbed.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub ward_paid: f64,
    /// True if knocked down at fight end.
    pub down: bool,
    /// True if fled at fight end.
    pub fled: bool,
    /// Authored cast key (e.g. `"lang_hong_tieu"`) for direct Style C / Chibi lookup.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub cast_key: Option<String>,
    /// Gender token (`"male"` | `"female"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub gender: Option<String>,
    /// True when this side is a spirit beast (`PersonRecord.is_beast`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_beast: Option<bool>,
    /// Beast species/family slug (`PersonRecord.species`, e.g. `"bach_ho_vuong"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub species: Option<String>,
    /// Explicit tribulation boss or beast manifest key (e.g. `"tk_huyen_bang_loi"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub boss_id: Option<String>,
    /// True when this side represents a Heavenly Tribulation entity.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_tribulation: Option<bool>,
    /// True when this side is the active mortal player character (`PersonRecord.is_player`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_player: Option<bool>,
    /// Persisted D7 player birth preset key (`"tan_tu_m"`..`"gia_toc_f"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub fighter_preset: Option<String>,
    /// Equipped weapon base/category hint (`"sword"`, `"polearm"`, `"flute"`, `"talisman"`, `"none"`, etc.).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub weapon_type: Option<String>,
    /// Up to 3 canonical normalized spirit-root element slugs (`["hoa", "loi"]`) for braided RealmPresenceFx.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub root_elements: Option<Vec<String>>,
    /// Primary active ward visual look hint (`"brass_bell"`, `"jade_lotus"`, ..., `"porcelain"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub ward_style_hint: Option<String>,
    /// Non-empty art/ward/effect ID or name when fighter carries a 1-HP death-refusal mechanic (`E12`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub death_refusal_source: Option<String>,
    /// Sorted unique HP threshold ratios (e.g. `[0.25, 0.50]`) derived from fighter arts/effects (`E12`).
    #[serde(default, serialize_with = "serialize_opt_vec_finite_f32")]
    #[ts(optional = nullable)]
    pub threshold_notches: Option<Vec<f32>>,
    /// True when fighter carries `the-handle-points-east` / 7-Star Dipper constellation art (`E14`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub has_dipper: Option<bool>,
    /// True when fighter carries a Soul damage/integrity art (`E16`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub has_soul_art: Option<bool>,
    /// Unique classified ward intents from `["canopy", "reflect", "reserved", "drain", "cast"]` (`E16`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub ward_intents: Option<Vec<String>>,
    /// Fighter sect display name when affiliated.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_name: Option<String>,
    /// Fighter primary unlocked Dao Way display name when present.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub primary_way_name: Option<String>,
    /// Fighter combat power / rating number when known.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub combat_power: Option<f64>,
    /// Compiled flat/effective block value.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub block_val: Option<f64>,
    /// Compiled evade rate fraction (`0.0..=1.0`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub evade_rate: Option<f64>,
    /// Compiled crit rate fraction (`0.0..=1.0`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub crit_rate: Option<f64>,
    /// Compiled divine sense (`than_thuc`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub divine_sense: Option<f64>,
    /// Compiled attack rating / multiplier (`m` or `attack_pct`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub atk_rating: Option<f64>,
    /// Compiled speed rating (`art_speed_pct` / `speed`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub speed_rating: Option<f64>,
    /// Compiled soul resistance fraction (`soul_res`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub soul_res: Option<f64>,
    /// Compiled elemental/physical resistances keyed by damage-type slug.
    #[serde(default, serialize_with = "serialize_opt_map_finite_f64")]
    #[ts(optional = nullable)]
    pub resistances: Option<BTreeMap<String, f64>>,
    /// Display names of the fighter's slotted Cong Phap techniques.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub techniques: Option<Vec<String>>,
    /// Starting body-shield bar capacity (`prof.body_shield * hp_max`, `T-015`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub body_shield_max: Option<f64>,
    /// Total incoming damage absorbed by this side's body shield (`T-015`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub body_shield_soaked: Option<f64>,
    /// Total incoming damage absorbed by this side's ward/talisman/stance shields (`T-015`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub ward_shield_soaked: Option<f64>,
    /// Total overtime fatigue damage suffered by this side (`T-015`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub fatigue_damage: Option<f64>,
    /// First fight timestamp in milliseconds when this side suffered fatigue (`T-015`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub first_fatigue_ms: Option<i32>,
    /// Total number of fatigue damage ticks suffered by this side (`T-015`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub fatigue_ticks: Option<u32>,
    /// First fight timestamp in milliseconds when this side exhausted Qi (`T-015`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub first_qi_dry_ms: Option<i32>,
    /// Aggregated missed-cast counts by refusal reason scoped strictly to this side (`T-015`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub missed_casts_by_reason: Option<BTreeMap<String, u32>>,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_vec_finite_f64")]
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
    /// Per-reason miss count breakdown preserved from `SideEnd::art_misses`.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub by_reason: Option<BTreeMap<String, u32>>,
}

/// Realm-gap combat danger omen comparing Side A / player against Side B / opponent (`T-029`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct RealmGapOmenDto {
    /// Signed major realm gap (`opponent_realm - actor_realm`; positive means opponent is higher realm).
    pub realm_gap: i32,
    /// Severity tier slug (`"even"`, `"caution"`, `"perilous"`, `"mortal_omen"`).
    pub severity: String,
    /// Estimated opponent-to-actor combat power ratio when known (`>= 0.0`, finite).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub power_ratio: Option<f64>,
    /// True when the active player is in an intact One-Life Ironman run (permanent death stakes).
    pub ironman_lethal: bool,
    /// Localized concise omen warning headline (empty when `severity == "even"`).
    pub headline: String,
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
    pub side_a: Box<FighterLookDto>,
    /// Side B fighter look and caps.
    pub side_b: Box<FighterLookDto>,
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
    /// Realm-gap danger omen comparing Side A against Side B (`T-029`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub realm_gap_omen: Option<RealmGapOmenDto>,
}

/// Aggregated combat benchmark statistics for one peer build bucket.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BenchmarkBucketDto {
    /// True when this bucket completed valid sample fights.
    pub ok: bool,
    /// Total benchmark duel samples executed.
    pub samples: u32,
    /// Wins scored by the evaluated fighter.
    pub wins: u32,
    /// Draws recorded across the sample set.
    pub draws: u32,
    /// Losses recorded across the sample set.
    pub losses: u32,
    /// Flights recorded across the sample set.
    #[serde(default)]
    pub flights: u32,
    /// Win rate percentage (`0.0..=100.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub win_pct: f64,
    /// Draw rate percentage (`0.0..=100.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub draw_pct: f64,
    /// Composite score percentage (`0.0..=100.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub score_pct: f64,
    /// Confidence interval half-width in percentage points.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub ci_half: f64,
    /// Median duel duration in seconds.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub median_s: f64,
    /// Out-of-qi rate percentage (`0.0..=100.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub oom_pct: f64,
    /// Mean duel duration in seconds when recorded.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub avg_duration_s: Option<f64>,
    /// Mean remaining HP percentage on victory when recorded.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub avg_hp_left_pct: Option<f64>,
    /// Mean damage per second dealt when recorded.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub avg_dps: Option<f64>,
    /// Count of 1-HP death-refusal triggers observed across samples.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub death_refusal_triggers: Option<u32>,
}

/// Single realm tier step in a fixed-ladder combat benchmark (`T-039`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BenchmarkLadderStepDto {
    /// Evaluated reference opponent realm index (`0..=4`).
    pub realm_index: i32,
    /// Display name for this ladder rung's realm.
    pub realm_name: String,
    /// Results against this realm's typical reference fighter.
    pub typical: BenchmarkBucketDto,
    /// Results against this realm's top-end reference fighter.
    pub top_end: BenchmarkBucketDto,
}

/// Live deterministic combat benchmark report against realm peers.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CombatBenchmarkView {
    /// True when the benchmark completed without error.
    pub ok: bool,
    /// True when served from the deterministic build-hash cache.
    pub cached: bool,
    /// True when consumable items were excluded from benchmark duels.
    pub exclude_consumables: bool,
    /// Evaluated fighter realm index (`0..=4`).
    pub realm_index: i32,
    /// Season index used for the benchmark snapshot.
    pub season: i32,
    /// Requested/executed sample count per bucket.
    pub samples: u32,
    /// Deterministic build hash key identifying the evaluated loadout.
    pub build_hash: String,
    /// Optional diagnostic or refusal reason when unavailable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub reason: Option<String>,
    /// Results against typical peer/target reference builds.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub typical: Option<BenchmarkBucketDto>,
    /// Results against top-end peer/target reference builds.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub top_end: Option<BenchmarkBucketDto>,
    /// Executed tier mode (`"peer"`, `"plus_one"`, or `"ladder"`, `T-039`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub tier_mode: Option<String>,
    /// Reference opponent realm index evaluated (`realm_index` for `"peer"`, `realm_index + 1` for `"plus_one"`, `max_realm` (e.g. `4`) for `"ladder"`, `T-039`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub target_realm_index: Option<i32>,
    /// Per-realm fixed ladder steps (`0..=4`) populated when `tier_mode == "ladder"` (`T-039`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub ladder_steps: Option<Vec<BenchmarkLadderStepDto>>,
}
