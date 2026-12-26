//! Auxiliary runtime structs, log rows, fight setup/options, and [FightResult].

use sim_core::OrdMap;

use super::constants::ShieldDef;
use super::enums::{ClockKind, LogKind, MAX_CTX_TAGS, TAG_NONE};

/// Active buff or debuff stack batch.
#[derive(Debug, Default, Clone, Copy)]
pub struct StackBatch {
    pub id: u64,
    pub el: usize,
    pub n: f64,
    pub until: i64,
    pub src_idx: usize,
    pub length: i64,
    pub power: f64,
    pub mark: i32,
    pub last_grow_ms: i64,
    pub fading: bool,
}

/// Dynamic ground/domain tag carried on a side.
#[derive(Debug, Default, Clone, Copy)]
pub struct TimedTag {
    pub tag_id: i32,
    pub until_ms: i64,
}

/// Saved clock entry shifted by `stop_clock` for early wake restoration.
#[derive(Debug, Default, Clone, Copy)]
pub struct ClockRec {
    pub kind: ClockKind,
    pub id: u64,
    pub uid2: u64,
    pub sid: i32,
    pub val: i64,
}

/// Independent stack timer entry (`drunk`).
#[derive(Debug, Default, Clone, Copy)]
pub struct StackTimer {
    pub stacks: f64,
    pub until: i64,
    pub id: u64,
}

/// Per-dtype scoped status entry (`sundered`).
#[derive(Debug, Default, Clone, Copy)]
pub struct DtypeEntry {
    pub dtype: i32,
    pub stacks: f64,
    pub until: i64,
    pub src_idx: usize,
}

/// Live status slot on a [`Side`].
#[derive(Debug, Clone)]
pub struct StatusState {
    pub present: bool,
    pub uid: u64,
    pub stacks: f64,
    pub until: i64,
    pub src_idx: usize,
    pub has_tag: bool,
    pub tag: i32,
    pub layer: i32,
    pub crossing: bool,
    pub no_lockout: bool,
    pub fast: bool,
    pub cleanse_resist: f64,
    pub base_stacks: f64,
    pub base_until: i64,
    pub by_dtype: Vec<DtypeEntry>,
    pub stored: f64,
    pub every: f64,
    pub next_release: i64,
    pub each: Vec<StackTimer>,
    pub clock: Vec<ClockRec>,
    pub applied_ms: i64,
    pub seq: i64,
}

impl Default for StatusState {
    fn default() -> Self {
        Self {
            present: false,
            uid: 0,
            stacks: 0.0,
            until: -1,
            src_idx: 0,
            has_tag: false,
            tag: TAG_NONE,
            layer: 4,
            crossing: false,
            no_lockout: false,
            fast: false,
            cleanse_resist: 0.0,
            base_stacks: 0.0,
            base_until: -1,
            by_dtype: Vec::new(),
            stored: 0.0,
            every: 3.0,
            next_release: 0,
            each: Vec::new(),
            clock: Vec::new(),
            applied_ms: 0,
            seq: 0,
        }
    }
}

/// Active temporary talisman ward shield.
#[derive(Debug, Default, Clone)]
pub struct TalShieldState {
    pub uid: u64,
    pub id: String,
    pub id_hash: u64,
    pub left: f64,
    pub until: i64,
}

/// Rolling pulse loss record for `lost_last`.
#[derive(Debug, Default, Clone, Copy)]
pub struct LossLogEntry {
    pub t: i64,
    pub hp_loss: f64,
    pub qi_loss: f64,
}

/// Active standing or cast ward shield bar.
#[derive(Debug, Default, Clone)]
pub struct ShieldState {
    pub def: ShieldDef,
    pub left: f64,
    pub quiet_since: i64,
    pub pieces_left: i32,
    pub bar_id: i32,
}

/// Runtime state of one extra ward slot (indexes into `profile.wards`).
#[derive(Debug, Clone, Copy)]
pub struct WardState {
    pub def_idx: usize,
    pub up: bool,
    pub until: i64,
    pub ready: i64,
    pub bar_id: i32,
    pub paid_hit: i64,
}

/// Active temporary summon.
#[derive(Debug, Default, Clone, Copy)]
pub struct SummonState {
    pub id: u64,
    pub c: f64,
    pub dtype: i32,
    pub cd_ms: i64,
    pub next_ms: i64,
    pub until_ms: i64,
    pub base_cd: f64,
}

/// Per-effect trigger counter/cooldown state.
#[derive(Debug, Default, Clone, Copy)]
pub struct EffectLimitState {
    pub fight: i32,
    pub pulse: i32,
    pub next_ms: i64,
    pub firing: i32,
}

/// Active temporary modifier pushed by `V_MOD`.
#[derive(Debug, Default, Clone)]
pub struct TempMod {
    pub key: super::enums::ModKeyId,
    pub v: f64,
    pub until: i64,
    pub filt: super::expr::FilterDef,
    pub eid_hash: u64,
}

/// Banked held effect waiting for `held_until`.
#[derive(Debug, Default, Clone, Copy)]
pub struct Banked {
    pub eff_idx: usize,
    pub n: f64,
}

/// Recent art firing record for `fired_within` and `since`.
#[derive(Debug, Clone)]
pub struct FireLogEntry {
    pub t: i64,
    pub art_id_hash: u64,
    pub group_hash: u64,
    pub tags: [i32; MAX_CTX_TAGS],
    pub n_tags: usize,
}

impl Default for FireLogEntry {
    fn default() -> Self {
        Self {
            t: 0,
            art_id_hash: 0,
            group_hash: 0,
            tags: [TAG_NONE; MAX_CTX_TAGS],
            n_tags: 0,
        }
    }
}

impl FireLogEntry {
    /// Returns `true` when `tid` is recorded in this firing entry.
    #[must_use]
    pub fn has_tag(&self, tid: i32) -> bool {
        self.tags[..self.n_tags].contains(&tid)
    }
}

/// Runtime foe-written counter not declared on `counter_defs`.
#[derive(Debug, Default, Clone, Copy)]
pub struct ExtraCounter {
    pub id_hash: u64,
    pub val: f64,
}

/// Recorded usage of a slotted combat talisman across loadout swaps.
#[derive(Debug, Default, Clone)]
pub struct TalismanUsageRecord {
    pub slot: i32,
    pub art_id: String,
    pub art_id_hash: u64,
    pub tpl: String,
    pub tier: i32,
    pub free_slot: bool,
    pub fired: i32,
    pub stock_start: i32,
    pub stock_left: i32,
}

/// Log-only miss/refusal summary per art.
#[derive(Debug, Clone)]
pub struct ArtMissEntry {
    pub art_id: String,
    pub first_reason: String,
    pub first_t_ms: i64,
    pub by_reason: OrdMap<String, i32>,
}

impl Default for ArtMissEntry {
    fn default() -> Self {
        Self {
            art_id: String::new(),
            first_reason: String::new(),
            first_t_ms: -1,
            by_reason: OrdMap::new(),
        }
    }
}

/// Telemetry breakdown for one defended hit.
#[derive(Debug, Default, Clone, Copy)]
pub struct HitDefendTelemetry {
    pub ward_sh: f64,
    pub body_sh: f64,
    pub ward_drain: f64,
}

/// Structured fight log entry matching `fc::LogRow`.
#[derive(Debug, Clone)]
pub struct LogRow {
    pub kind: LogKind,
    pub t: i64,
    pub side: char,
    pub other: Option<char>,
    pub hit_kind: String,
    pub name: String,
    pub v: [f64; 10],
    pub nv: usize,
}

impl Default for LogRow {
    fn default() -> Self {
        Self {
            kind: LogKind::Pulse,
            t: 0,
            side: 'A',
            other: None,
            hit_kind: String::new(),
            name: String::new(),
            v: [0.0; 10],
            nv: 0,
        }
    }
}

/// Per-side final summary snapshot matching `fight_core.cpp::side_end_to_dict`.
#[derive(Debug, Default, Clone)]
pub struct SideEnd {
    pub hp: f64,
    pub hp_max: f64,
    pub qi: f64,
    pub qi_max: f64,
    pub qi_base: f64,
    pub dealt: f64,
    pub spent: f64,
    pub fat: f64,
    pub healed: f64,
    pub ward_paid: f64,
    pub dry_at_ms: i64,
    pub fired: Vec<i32>,
    pub down: bool,
    pub fled: bool,
    pub crossed: bool,
    pub pb_charges_used: i32,
    pub pb_blood_hp_paid: f64,
    pub meters: OrdMap<String, f64>,
    pub talisman_usages: Vec<TalismanUsageRecord>,
    pub talisman_non_fire_reasons: Vec<String>,
    pub life_cost_years: f64,
    pub last_seen_foe_art_id: String,
    pub art_misses: OrdMap<String, ArtMissEntry>,
}

/// Fight setup flags matching `fc::Setup`.
#[derive(Debug, Clone)]
pub struct Setup {
    pub no_heal: bool,
    pub tags: Vec<i32>,
    pub start_health_share: f64,
    pub start_qi_share: f64,
}

impl Default for Setup {
    fn default() -> Self {
        Self {
            no_heal: false,
            tags: Vec::new(),
            start_health_share: 1.0,
            start_qi_share: 1.0,
        }
    }
}

/// Execution options for [`crate::engine::Fight`].
#[derive(Debug, Default, Clone)]
pub struct FightOptions {
    pub fixed_order: bool,
    pub log_enabled: bool,
    pub track_telemetry: bool,
    pub setup: Setup,
}

/// Full outcome returned by [`crate::engine::Fight::run`].
#[derive(Debug, Clone)]
pub struct FightResult {
    pub winner: i32,
    pub ending: i32,
    pub timed_out: bool,
    pub fled_side: i32,
    pub t_ms: i64,
    pub deciding_layer: i32,
    pub log: Vec<LogRow>,
    pub a_end: SideEnd,
    pub b_end: SideEnd,
    pub rng_state_end: u64,
    pub rng_draws: u64,
}

impl Default for FightResult {
    fn default() -> Self {
        Self {
            winner: 2,
            ending: 1,
            timed_out: false,
            fled_side: 0,
            t_ms: 0,
            deciding_layer: -1,
            log: Vec::new(),
            a_end: SideEnd::default(),
            b_end: SideEnd::default(),
            rng_state_end: 0,
            rng_draws: 0,
        }
    }
}

impl FightResult {
    /// Returns `"time"`, `"flight"`, `"A"`, `"B"`, or `"draw"` matching `FightResult.win_code()`.
    #[must_use]
    pub const fn win_code(&self) -> &'static str {
        if self.timed_out {
            return "time";
        }
        if self.ending == 2 {
            return "flight";
        }
        match self.winner {
            0 => "A",
            1 => "B",
            _ => "draw",
        }
    }

    /// Returns `"none"`, `"a"`, `"b"`, or `"both"`.
    #[must_use]
    pub const fn fled_side_str(&self) -> &'static str {
        match self.fled_side {
            1 => "a",
            2 => "b",
            3 => "both",
            _ => "none",
        }
    }
}
