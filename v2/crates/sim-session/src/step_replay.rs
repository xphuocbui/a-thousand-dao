//! Step-replay oracle harness parsing `step_replay_deltas.json` and auditing all 32 hooks.

use serde::{Deserialize, Serialize};
use sim_core::GodotPcg32;
use sim_core::rng::fnv1a_64_continue;
use sim_data::GameData;
use sim_state::WorldDb;
use sim_world::builder::bootstrap_world;
use sim_world::{StepName, StepObserver, TickCtx};
use std::sync::Arc;

use crate::SimHost;

/// Returns the canonical 32-hook season pipeline step names.
#[must_use]
pub fn pipeline_hook_names() -> Vec<&'static str> {
    StepName::ALL.iter().map(|s| s.as_oracle_str()).collect()
}

/// Top-level `step_replay_deltas.json` schema.
#[derive(Debug, Clone, Deserialize)]
pub struct StepReplayFixture {
    pub schema_version: u32,
    pub oracle_commit: String,
    pub expected_hooks_per_season: usize,
    pub expected_step_order: Vec<String>,
    pub primary_seeds: Vec<u64>,
    pub primary_seasons_per_seed: usize,
    pub primary_step_records_total: usize,
    pub observer_seasons_per_seed: usize,
    pub observer_step_records_total: usize,
    pub total_step_records: usize,
    pub max_abs_money_gap: f64,
    pub inertness_check: InertnessFixture,
    pub runs: Vec<StepReplayRunFixture>,
    pub observer_runs: Vec<StepReplayRunFixture>,
}

/// Fixture inertness proof block (`with_hook == without_hook`).
#[derive(Debug, Clone, Deserialize)]
pub struct InertnessFixture {
    pub seed: u64,
    pub mode: String,
    pub seasons: usize,
    pub passed: bool,
    pub with_hook_hash: String,
    pub without_hook_hash: String,
    pub with_hook_rng: String,
    pub without_hook_rng: String,
}

/// Single mortal or observer replay run in `step_replay_deltas.json`.
#[derive(Debug, Clone, Deserialize)]
pub struct StepReplayRunFixture {
    pub ok: bool,
    pub seed: u64,
    pub mode: String,
    pub seasons: usize,
    pub start_year: i32,
    pub start_season: u32,
    pub start_rng_state: String,
    pub end_year: i32,
    pub end_season: u32,
    pub end_rng_state: String,
    pub step_count: usize,
    pub per_season_step_counts: Vec<usize>,
    pub order_mismatches: Vec<String>,
    pub max_abs_money_gap: f64,
    pub steps: Vec<StepReplayRecord>,
}

/// Per-step counts snapshot (`c.*`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize)]
pub struct StepCounts {
    pub p: usize,
    pub liv: usize,
    pub dead: usize,
    pub it: usize,
    pub sc: usize,
    pub pr: usize,
    pub ti: usize,
    pub ev: usize,
    pub au: usize,
    pub qu: usize,
    pub ar: usize,
    pub wr: usize,
}

/// Per-step money ledger snapshot (`m.*`).
#[derive(Debug, Clone, Copy, PartialEq, Deserialize)]
pub struct StepMoney {
    pub now: f64,
    pub mint: f64,
    pub burn: f64,
    pub pnet: f64,
    pub gap: f64,
}

/// Per-step delta snapshot (`d.*`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize)]
pub struct StepDeltas {
    pub b: i64,
    pub die: i64,
    pub ev: i64,
    pub ti: i64,
    pub ar: i64,
    pub wr: i64,
    pub au: i64,
    pub it: i64,
    pub rc: bool,
}

/// One recorded hook observation matching `step_replay_deltas.json`.
#[derive(Debug, Clone, PartialEq, Deserialize)]
pub struct StepReplayRecord {
    pub seq: usize,
    pub step: String,
    pub y: i32,
    pub s: u32,
    pub abs: i64,
    pub rng: String,
    pub h: String,
    pub c: StepCounts,
    pub m: StepMoney,
    pub d: StepDeltas,
}

/// Converts Godot's signed decimal `i64` RNG string into two's-complement `u64`.
#[must_use]
pub fn parse_godot_rng_u64(raw: &str) -> Option<u64> {
    if let Ok(v) = raw.parse::<u64>() {
        return Some(v);
    }
    raw.parse::<i64>().ok().map(|v| v as u64)
}

/// Recording [`StepObserver`] capturing all 32 hook records per season.
#[derive(Debug, Default)]
pub struct RecordingObserver {
    pub seq: usize,
    pub records: Vec<StepReplayRecord>,
    prev_rng: Option<u64>,
    prev_counts: Option<StepCounts>,
    prev_next_person_id: Option<u32>,
}

impl RecordingObserver {
    /// Creates a new observer starting at season sequence `0`.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Computes exact hook-order mismatches against `StepName::ALL`.
    #[must_use]
    pub fn order_mismatches(&self, expected_seasons: usize) -> Vec<String> {
        let mut out = Vec::new();
        if self.records.len() != expected_seasons * StepName::ALL.len() {
            out.push(format!(
                "record_count={} expected={}",
                self.records.len(),
                expected_seasons * StepName::ALL.len()
            ));
            return out;
        }
        for season_idx in 0..expected_seasons {
            let base = season_idx * StepName::ALL.len();
            for (i, &expected_step) in StepName::ALL.iter().enumerate() {
                let got = &self.records[base + i].step;
                let exp = expected_step.as_oracle_str();
                if got != exp {
                    out.push(format!("s{season_idx}#{i}: got={got} exp={exp}"));
                }
            }
        }
        out
    }

    /// Maximum `|money_gap|` observed across all recorded hooks.
    #[must_use]
    pub fn max_abs_money_gap(&self) -> f64 {
        self.records
            .iter()
            .map(|r| r.m.gap.abs())
            .fold(0.0_f64, f64::max)
    }

    /// Returns `true` if `S8_3_agency` changed `session.rng` on any recorded season.
    #[must_use]
    pub fn agency_touched_rng(&self) -> bool {
        self.records
            .iter()
            .any(|r| r.step == "S8_3_agency" && r.d.rc)
    }
}

impl StepObserver for RecordingObserver {
    fn on_step(&mut self, step: StepName, db: &WorldDb, rng: &GodotPcg32, ctx: &TickCtx) {
        let c = count_snapshot(db);
        let people_order: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
        let sect_order: Vec<_> = db.sects.iter().map(|(id, _)| id).collect();
        let now = db.ledger.total_m(&people_order, &sect_order);
        let gap = db.ledger.ledger_gap(&people_order, &sect_order);
        let cur_rng = rng.state();
        let rc = self.prev_rng.is_some_and(|prev| prev != cur_rng);
        let cur_next_pid = db.people.next_id();
        let (mint, burn) = extract_ledger_mint_burn(&db.ledger);
        let pnet = db.ledger.player_net();
        let d = match self.prev_counts {
            Some(prev) => {
                let births = self
                    .prev_next_person_id
                    .map_or(0, |p_next| cur_next_pid.saturating_sub(p_next) as i64);
                // S11_prune removes dead person records, never creating negative deaths (`RC14-5B-19`).
                let die = (c.dead as i64 - prev.dead as i64).max(0);
                StepDeltas {
                    b: births,
                    die,
                    ev: c.ev as i64 - prev.ev as i64,
                    ti: c.ti as i64 - prev.ti as i64,
                    ar: c.ar as i64 - prev.ar as i64,
                    wr: c.wr as i64 - prev.wr as i64,
                    au: c.au as i64 - prev.au as i64,
                    it: c.it as i64 - prev.it as i64,
                    rc,
                }
            }
            None => StepDeltas {
                b: 0,
                die: 0,
                ev: 0,
                ti: 0,
                ar: 0,
                wr: 0,
                au: 0,
                it: 0,
                rc: false,
            },
        };
        let h = if step == StepName::S11Prune {
            format!("{:016x}", projection_hash(db, cur_rng))
        } else {
            String::new()
        };
        self.records.push(StepReplayRecord {
            seq: self.seq,
            step: step.as_oracle_str().to_owned(),
            y: ctx.year,
            s: ctx.season,
            abs: ctx.abs_season,
            rng: cur_rng.to_string(),
            h,
            c,
            m: StepMoney {
                now,
                mint,
                burn,
                pnet,
                gap,
            },
            d,
        });
        self.prev_rng = Some(cur_rng);
        self.prev_counts = Some(c);
        self.prev_next_person_id = Some(cur_next_pid);
    }
}

/// Summary of an executed multi-season chain on a live [`SimHost`].
#[derive(Debug, Clone)]
pub struct ReplayChainReport {
    pub seed: u64,
    pub observer_only: bool,
    pub seasons: usize,
    pub end_year: i32,
    pub end_season: u32,
    pub end_rng_state: u64,
    pub end_sim_hash: u64,
    pub order_mismatches: Vec<String>,
    pub max_abs_money_gap: f64,
    pub agency_touched_rng: bool,
    pub audit_errors: Vec<String>,
    pub records: Vec<StepReplayRecord>,
}

/// Builds a fresh seeded [`SimHost`] backed by `sim_world::builder::bootstrap_world`.
pub fn build_seeded_host(
    seed: u64,
    start_year: i32,
    spawn_player: bool,
    gd: Option<Arc<GameData>>,
) -> Result<SimHost, String> {
    let spec = sim_world::builder::WorldBootstrapSpec {
        seed,
        start_year,
        spawn_player,
        ..sim_world::builder::WorldBootstrapSpec::default()
    };
    let (db, rng) = bootstrap_world(&spec).map_err(|e| e.to_string())?;
    let mut host = SimHost::new(seed);
    if let Some(data) = gd {
        host.attach_game_data(data);
    }
    host.install_world_state(start_year, 0, seed, rng.state(), db, !spawn_player);
    Ok(host)
}

/// Executes `seasons` live 32-hook ticks, verifying `WorldDb::audit()` after every season.
#[must_use]
pub fn run_replay_chain(
    host: &mut SimHost,
    seasons: usize,
    observer_only: bool,
    mode: &str,
) -> ReplayChainReport {
    let mut obs = RecordingObserver::new();
    let mut audit_errors = Vec::new();
    let mut end_year = 0;
    let mut end_season = 0;
    let mut end_rng = 0;
    for seq in 0..seasons {
        obs.seq = seq;
        let out = host.step_with_observer(observer_only, mode, Some(&mut obs));
        end_year = out.year;
        end_season = out.season;
        end_rng = out.rng_state;
        if let Err(err) = host.db().audit() {
            audit_errors.push(format!("s{seq}: {err}"));
        }
    }
    ReplayChainReport {
        seed: host.seed(),
        observer_only,
        seasons,
        end_year,
        end_season,
        end_rng_state: end_rng,
        end_sim_hash: host.sim_hash(),
        order_mismatches: obs.order_mismatches(seasons),
        max_abs_money_gap: obs.max_abs_money_gap(),
        agency_touched_rng: obs.agency_touched_rng(),
        audit_errors,
        records: obs.records,
    }
}

/// Verifies observer inertness: attaching a `StepObserver` MUST NOT alter final hash or RNG.
pub fn verify_observer_inertness(
    seed: u64,
    seasons: usize,
    gd: Option<Arc<GameData>>,
) -> Result<(u64, u64, u64, u64), String> {
    let mut with_obs = build_seeded_host(seed, 1200, true, gd.clone())?;
    let mut without_obs = build_seeded_host(seed, 1200, true, gd)?;
    let mut obs = RecordingObserver::new();
    let mut rng_with = 0;
    let mut rng_without = 0;
    for seq in 0..seasons {
        obs.seq = seq;
        rng_with = with_obs
            .step_with_observer(false, "cultivate", Some(&mut obs))
            .rng_state;
        rng_without = without_obs
            .step_with_observer(false, "cultivate", None)
            .rng_state;
    }
    Ok((
        with_obs.sim_hash(),
        without_obs.sim_hash(),
        rng_with,
        rng_without,
    ))
}

fn count_snapshot(db: &WorldDb) -> StepCounts {
    let total_p = db.people.len();
    let liv = db.living().len();
    // Count only active (`SEEDED`/`STAGE_ACTIVE`) arcs from canonical `"active"` with legacy `"arcs"` fallback (`RC14-5B-19`).
    let ar = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| {
            m.get("active")
                .and_then(serde_json::Value::as_array)
                .or_else(|| m.get("arcs").and_then(serde_json::Value::as_array))
        })
        .map_or(0, |arr| {
            arr.iter()
                .filter(|v| {
                    let st = v
                        .get("state")
                        .and_then(serde_json::Value::as_str)
                        .unwrap_or("STAGE_ACTIVE");
                    st == "SEEDED" || st == "STAGE_ACTIVE"
                })
                .count()
        });
    let wr = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(|v| v.as_array().map(Vec::len))
        .unwrap_or(0);
    StepCounts {
        p: total_p,
        liv,
        dead: total_p.saturating_sub(liv),
        it: db.items.len(),
        sc: db.sects.len(),
        pr: db.provinces.len(),
        ti: db.ties.len(),
        ev: db.events.len(),
        au: db.auctions.len(),
        qu: db.quests.len(),
        ar,
        wr,
    }
}

/// Zero-allocation extraction of season `(minted_sum, burned_sum)` from `MoneyLedger::serialize`
/// (`RC14-5B-19`, skipping large balance vectors in a single serializer pass).
fn extract_ledger_mint_burn(ledger: &sim_state::MoneyLedger) -> (f64, f64) {
    let mut state = FlowState::default();
    let _ = ledger.serialize(FlowSer {
        state: &mut state,
        mode: FlowMode::Root,
    });
    (state.minted, state.burned)
}

#[derive(Debug)]
struct FlowErr;
impl std::fmt::Display for FlowErr {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("flow")
    }
}
impl std::error::Error for FlowErr {}
impl serde::ser::Error for FlowErr {
    fn custom<T: std::fmt::Display>(_: T) -> Self {
        Self
    }
}

#[derive(Default)]
struct FlowState {
    minted: f64,
    burned: f64,
}

#[derive(Clone, Copy)]
enum FlowMode {
    Root,
    Ignore,
    MintMap,
    BurnMap,
    AddMint,
    AddBurn,
}

struct FlowSer<'a> {
    state: &'a mut FlowState,
    mode: FlowMode,
}

impl serde::ser::SerializeSeq for FlowSer<'_> {
    type Ok = ();
    type Error = FlowErr;
    fn serialize_element<T: ?Sized + Serialize>(&mut self, _: &T) -> Result<(), FlowErr> {
        Ok(())
    }
    fn end(self) -> Result<(), FlowErr> {
        Ok(())
    }
}
impl serde::ser::SerializeTuple for FlowSer<'_> {
    type Ok = ();
    type Error = FlowErr;
    fn serialize_element<T: ?Sized + Serialize>(&mut self, _: &T) -> Result<(), FlowErr> {
        Ok(())
    }
    fn end(self) -> Result<(), FlowErr> {
        Ok(())
    }
}
impl serde::ser::SerializeTupleStruct for FlowSer<'_> {
    type Ok = ();
    type Error = FlowErr;
    fn serialize_field<T: ?Sized + Serialize>(&mut self, _: &T) -> Result<(), FlowErr> {
        Ok(())
    }
    fn end(self) -> Result<(), FlowErr> {
        Ok(())
    }
}
impl serde::ser::SerializeTupleVariant for FlowSer<'_> {
    type Ok = ();
    type Error = FlowErr;
    fn serialize_field<T: ?Sized + Serialize>(&mut self, _: &T) -> Result<(), FlowErr> {
        Ok(())
    }
    fn end(self) -> Result<(), FlowErr> {
        Ok(())
    }
}
impl serde::ser::SerializeMap for FlowSer<'_> {
    type Ok = ();
    type Error = FlowErr;
    fn serialize_key<T: ?Sized + Serialize>(&mut self, _: &T) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_value<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), FlowErr> {
        let next = match self.mode {
            FlowMode::MintMap => FlowMode::AddMint,
            FlowMode::BurnMap => FlowMode::AddBurn,
            _ => return Ok(()),
        };
        value.serialize(FlowSer {
            state: self.state,
            mode: next,
        })
    }
    fn end(self) -> Result<(), FlowErr> {
        Ok(())
    }
}
impl serde::ser::SerializeStruct for FlowSer<'_> {
    type Ok = ();
    type Error = FlowErr;
    fn serialize_field<T: ?Sized + Serialize>(
        &mut self,
        key: &'static str,
        value: &T,
    ) -> Result<(), FlowErr> {
        if !matches!(self.mode, FlowMode::Root) {
            return Ok(());
        }
        let next = match key {
            "minted" => FlowMode::MintMap,
            "burned" => FlowMode::BurnMap,
            _ => return Ok(()),
        };
        value.serialize(FlowSer {
            state: self.state,
            mode: next,
        })
    }
    fn end(self) -> Result<(), FlowErr> {
        Ok(())
    }
}
impl serde::ser::SerializeStructVariant for FlowSer<'_> {
    type Ok = ();
    type Error = FlowErr;
    fn serialize_field<T: ?Sized + Serialize>(
        &mut self,
        _: &'static str,
        _: &T,
    ) -> Result<(), FlowErr> {
        Ok(())
    }
    fn end(self) -> Result<(), FlowErr> {
        Ok(())
    }
}
impl<'a> serde::Serializer for FlowSer<'a> {
    type Ok = ();
    type Error = FlowErr;
    type SerializeSeq = Self;
    type SerializeTuple = Self;
    type SerializeTupleStruct = Self;
    type SerializeTupleVariant = Self;
    type SerializeMap = Self;
    type SerializeStruct = Self;
    type SerializeStructVariant = Self;
    fn serialize_f64(self, v: f64) -> Result<(), FlowErr> {
        if v.is_finite() {
            match self.mode {
                FlowMode::AddMint => self.state.minted += v,
                FlowMode::AddBurn => self.state.burned += v,
                _ => {}
            }
        }
        Ok(())
    }
    fn serialize_f32(self, v: f32) -> Result<(), FlowErr> {
        self.serialize_f64(f64::from(v))
    }
    fn serialize_bool(self, _: bool) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_i8(self, _: i8) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_i16(self, _: i16) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_i32(self, _: i32) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_i64(self, _: i64) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_u8(self, _: u8) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_u16(self, _: u16) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_u32(self, _: u32) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_u64(self, _: u64) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_char(self, _: char) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_str(self, _: &str) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_bytes(self, _: &[u8]) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_none(self) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_some<T: ?Sized + Serialize>(self, _: &T) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_unit(self) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_unit_struct(self, _: &'static str) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_unit_variant(
        self,
        _: &'static str,
        _: u32,
        _: &'static str,
    ) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_newtype_struct<T: ?Sized + Serialize>(
        self,
        _: &'static str,
        _: &T,
    ) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_newtype_variant<T: ?Sized + Serialize>(
        self,
        _: &'static str,
        _: u32,
        _: &'static str,
        _: &T,
    ) -> Result<(), FlowErr> {
        Ok(())
    }
    fn serialize_seq(self, _: Option<usize>) -> Result<Self, FlowErr> {
        Ok(FlowSer {
            state: self.state,
            mode: FlowMode::Ignore,
        })
    }
    fn serialize_tuple(self, _: usize) -> Result<Self, FlowErr> {
        Ok(FlowSer {
            state: self.state,
            mode: FlowMode::Ignore,
        })
    }
    fn serialize_tuple_struct(self, _: &'static str, _: usize) -> Result<Self, FlowErr> {
        Ok(FlowSer {
            state: self.state,
            mode: FlowMode::Ignore,
        })
    }
    fn serialize_tuple_variant(
        self,
        _: &'static str,
        _: u32,
        _: &'static str,
        _: usize,
    ) -> Result<Self, FlowErr> {
        Ok(FlowSer {
            state: self.state,
            mode: FlowMode::Ignore,
        })
    }
    fn serialize_map(self, _: Option<usize>) -> Result<Self, FlowErr> {
        Ok(self)
    }
    fn serialize_struct(self, _: &'static str, _: usize) -> Result<Self, FlowErr> {
        Ok(self)
    }
    fn serialize_struct_variant(
        self,
        _: &'static str,
        _: u32,
        _: &'static str,
        _: usize,
    ) -> Result<Self, FlowErr> {
        Ok(FlowSer {
            state: self.state,
            mode: FlowMode::Ignore,
        })
    }
}

fn projection_hash(db: &WorldDb, rng_state: u64) -> u64 {
    let mut h = sim_core::rng::FNV1A_64_OFFSET_BASIS;
    h = fnv1a_64_continue(h, &rng_state.to_le_bytes());
    h = fnv1a_64_continue(h, &(db.living().len() as u64).to_le_bytes());
    h = fnv1a_64_continue(h, &(db.items.len() as u64).to_le_bytes());
    h = fnv1a_64_continue(h, &(db.sects.len() as u64).to_le_bytes());
    h = fnv1a_64_continue(h, &(db.ties.len() as u64).to_le_bytes());
    h = fnv1a_64_continue(h, &(db.events.len() as u64).to_le_bytes());
    h
}
