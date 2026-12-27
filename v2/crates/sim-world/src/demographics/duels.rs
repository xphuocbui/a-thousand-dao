//! `S5_duels`: world duel resolution via `sim_combat::engine::run_fight` (or power-ratio fallback),
//! underdog trait tracking, lethal chance calculation, and zero-RNG spectator replay capture.

use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use sim_combat::engine::run_fight;
use sim_combat::types::{Constants, FightOptions, Profile};
use sim_core::{GodotPcg32, PersonId, gmath};
use sim_state::WorldDb;

use crate::demographics::death_events::{TickDuelLog, log_tick_duel, log_tick_duel_kill};
use crate::demographics::traits_grant::{DEFAULT_GAINED_FADE_SEASONS, grant_gained_trait};
use crate::demographics::{DeathRequest, npc_death_deferred_silent};
use crate::ties::enqueue_tie_op;

/// Default observer replay ring buffer capacity (`observer_mode.json:caps.replay_ring`).
pub const DEFAULT_REPLAY_RING_CAP: usize = 32;

/// Tuning knobs for `S5_duels`.
#[derive(Debug, Clone)]
pub struct DuelConfig {
    pub event_chance_per_season: f64,
    pub duel_kill_p: f64,
    pub duel_kill_p_max: f64,
    pub elo_kill_scale: f64,
    pub rival_gap: f64,
    pub rival_power_ratio: f64,
    pub delta_close_fight_rival: i64,
    pub replay_ring_cap: usize,
    pub health_elo: f64,
    pub injured_power_floor: f64,
    pub khi_van_per_point: f64,
    pub min_win_chance: f64,
    pub max_win_chance: f64,
}

impl Default for DuelConfig {
    fn default() -> Self {
        Self {
            event_chance_per_season: 0.6,
            duel_kill_p: 0.05,
            duel_kill_p_max: 0.25,
            elo_kill_scale: 800.0,
            rival_gap: 100.0,
            rival_power_ratio: 0.85,
            delta_close_fight_rival: 30,
            replay_ring_cap: DEFAULT_REPLAY_RING_CAP,
            health_elo: 2207.449,
            injured_power_floor: 0.4,
            khi_van_per_point: 0.001,
            min_win_chance: 0.02,
            max_win_chance: 0.98,
        }
    }
}

impl DuelConfig {
    /// Loads duel tuning knobs from `world_generation.json:tick`, `combat_rankings.json`,
    /// and `combat_rules.json:duel`.
    #[must_use]
    pub fn from_game_data(gd: &sim_data::GameData) -> Self {
        let mut cfg = Self::default();
        if let Some(tick) = gd.world_generation.sections.get("tick") {
            if let Some(v) = tick
                .get("event_chance_per_season")
                .and_then(sim_data::DataVal::as_f64)
            {
                cfg.event_chance_per_season = v;
            }
            if let Some(v) = tick.get("duel_kill_p").and_then(sim_data::DataVal::as_f64) {
                cfg.duel_kill_p = v;
            }
            if let Some(v) = tick
                .get("duel_kill_p_max")
                .and_then(sim_data::DataVal::as_f64)
            {
                cfg.duel_kill_p_max = v;
            }
            if let Some(v) = tick
                .get("elo_kill_scale")
                .and_then(sim_data::DataVal::as_f64)
            {
                cfg.elo_kill_scale = v;
            }
        }
        if gd.combat_rankings.health_elo.is_finite() && gd.combat_rankings.health_elo > 0.0 {
            cfg.health_elo = gd.combat_rankings.health_elo;
        }
        if let Some(v) = gd
            .combat_rules
            .duel
            .get("injured_power_floor")
            .and_then(sim_data::DataVal::as_f64)
            && v.is_finite()
            && v > 0.0
        {
            cfg.injured_power_floor = v;
        }
        if let Some(v) = gd
            .combat_rules
            .duel
            .get("khi_van_per_point")
            .and_then(sim_data::DataVal::as_f64)
            && v.is_finite()
        {
            cfg.khi_van_per_point = v;
        }
        if let Some(v) = gd
            .combat_rules
            .duel
            .get("min_win_chance")
            .and_then(sim_data::DataVal::as_f64)
            && v.is_finite()
        {
            cfg.min_win_chance = v.clamp(0.0, 0.5);
        }
        if let Some(v) = gd
            .combat_rules
            .duel
            .get("max_win_chance")
            .and_then(sim_data::DataVal::as_f64)
            && v.is_finite()
        {
            cfg.max_win_chance = v.clamp(cfg.min_win_chance, 1.0);
        }
        if let Some(v) = gd
            .npc_relationships
            .config
            .get("rival_gap")
            .and_then(sim_data::DataVal::as_f64)
            && v.is_finite()
            && v > 0.0
        {
            cfg.rival_gap = v;
        }
        if let Some(v) = gd
            .npc_relationships
            .config
            .get("rival_power_ratio")
            .and_then(sim_data::DataVal::as_f64)
            && v.is_finite()
            && v > 0.0
        {
            cfg.rival_power_ratio = v.clamp(0.0, 1.0);
        }
        if let Some(v) = gd
            .npc_relationships
            .config
            .get("delta")
            .and_then(|d| d.get("close_fight_rival"))
            .and_then(sim_data::DataVal::as_i64)
            && v > 0
        {
            cfg.delta_close_fight_rival = v;
        }
        if let Some(v) = gd
            .observer_mode
            .caps
            .get("replay_ring")
            .and_then(sim_data::DataVal::as_i64)
            && v > 0
        {
            cfg.replay_ring_cap = v as usize;
        }
        cfg
    }
}

/// Outcome of one world duel.
#[derive(Debug, Clone, PartialEq)]
pub struct DuelResult {
    pub a_won: bool,
    pub chance: f64,
    pub roll: f64,
    pub elo_gap: f64,
}

/// Result of running `S5_duels`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DuelTickResult {
    pub duel_fired: bool,
    pub winner: Option<PersonId>,
    pub loser: Option<PersonId>,
    pub lethal: bool,
}

/// Returns `true` when `winner` entered weaker than `loser` (`defeated_by_lesser`).
#[must_use]
pub fn duel_is_underdog(winner_rating_or_power: f64, loser_rating_or_power: f64) -> bool {
    winner_rating_or_power < loser_rating_or_power
}

/// Computes world-duel kill probability matching `world_ticker.gd:duel_kill_chance`.
#[must_use]
pub fn duel_kill_chance(winner_val: f64, loser_val: f64, use_elo: bool, cfg: &DuelConfig) -> f64 {
    if cfg.duel_kill_p <= 0.0 {
        return 0.0;
    }
    if use_elo {
        let scale = cfg.elo_kill_scale.max(1e-6);
        let exp = ((winner_val - loser_val) / scale).clamp(-2.0, 2.0);
        (cfg.duel_kill_p * gmath::pow(10.0, exp)).min(cfg.duel_kill_p_max)
    } else {
        (cfg.duel_kill_p * winner_val / loser_val.max(1.0)).min(cfg.duel_kill_p_max)
    }
}

/// Resolves a duel via `sim_combat::engine::run_fight` when both compiled profiles are available,
/// otherwise uses the oracle power-ratio + `khi_van` roll.
#[must_use]
pub fn resolve_duel_combat(
    pa_prof: Option<&Profile>,
    pb_prof: Option<&Profile>,
    constants: Option<&Constants>,
    power_a: f64,
    power_b: f64,
    seed: u64,
    rng: &mut GodotPcg32,
) -> DuelResult {
    if let (Some(pa), Some(pb), Some(k)) = (pa_prof, pb_prof, constants) {
        let res = run_fight(pa, pb, k, seed, &FightOptions::default());
        let a_won = res.winner == 0 || (res.winner != 1 && rng.randf() < 0.5);
        return DuelResult {
            a_won,
            chance: if a_won { 1.0 } else { 0.0 },
            roll: 0.0,
            elo_gap: (power_a - power_b).abs(),
        };
    }
    let pa = power_a.max(1.0);
    let pb = power_b.max(1.0);
    let chance = (pa / (pa + pb)).clamp(0.05, 0.95);
    let roll = f64::from(rng.randf());
    DuelResult {
        a_won: roll < chance,
        chance,
        roll,
        elo_gap: (pa - pb).abs(),
    }
}

/// Input descriptor for [`capture_spectator_replay`] (0 `session.rng` draws).
#[derive(Debug, Clone)]
pub struct ReplayCapture<'a> {
    pub a_id: PersonId,
    pub b_id: PersonId,
    pub place_id: &'a str,
    pub year: i32,
    pub season: u32,
    pub winner_id: PersonId,
    pub lethal: bool,
    pub chance: f64,
    pub roll: f64,
    pub situation: &'a str,
    pub seed: u64,
}

fn build_replay_fighter_snapshot(db: &WorldDb, pid: PersonId) -> (Value, String) {
    let snap = if let Some(p) = db.people.get(pid) {
        let mut tech_rows: Vec<(String, i64)> = p
            .techniques
            .iter()
            .map(|(k, t)| (k.clone(), t.layer.unwrap_or(0)))
            .collect();
        tech_rows.sort_by(|a, b| a.0.cmp(&b.0));
        json!({
            "id": p.id,
            "name": p.name,
            "realm_index": p.realm_index,
            "stage": p.stage,
            "level": p.level,
            "power": p.power.unwrap_or(0.0),
            "canonical_dao": p.canonical_dao,
            "dao_facet": p.dao_facet,
            "sect_id": p.sect_id,
            "equipped": p.equipped,
            "techniques": tech_rows,
            "beasts": p.beasts,
        })
    } else {
        json!({ "id": pid.to_string() })
    };
    let canonical = serde_json::to_string(&snap).unwrap_or_default();
    let digest = Sha256::digest(canonical.as_bytes());
    let mut fp = String::with_capacity(64);
    for b in digest {
        use std::fmt::Write as _;
        let _ = write!(fp, "{b:02x}");
    }
    (snap, fp)
}

/// Captures an immutable pre-settlement spectator replay descriptor into
/// `db.world.w_observer_state.replay_descriptors` (capped ring buffer, 0 RNG draws).
///
/// Includes ADR-0017 Decision 4 fields (`replay_kind`, `build_a`, `build_b`,
/// `build_fp_a`, `build_fp_b`, `cause_ref`, `RC3B-P2-08`).
pub fn capture_spectator_replay(db: &mut WorldDb, cap: usize, req: &ReplayCapture<'_>) -> Value {
    capture_spectator_replay_with_cause(db, cap, req, "")
}

/// Captures a spectator replay descriptor linking `cause_ref` to the originating `"tick_duel"` event
/// (`RC16-3B-P2-02`, `world_ticker.gd:1293-1317`).
pub fn capture_spectator_replay_with_cause(
    db: &mut WorldDb,
    cap: usize,
    req: &ReplayCapture<'_>,
    cause_ref: &str,
) -> Value {
    let key = format!(
        "{}|{}|{}|{}|{}|{}",
        req.seed, req.situation, req.year, req.season, req.a_id, req.b_id
    );
    let fight_seed = sim_core::fnv1a_32_str(&format!("replay_fight:{key}"));
    let replay_id = format!(
        "rep_{}_{}_{}",
        req.year,
        req.season,
        sim_core::fnv1a_32_str(&format!("replay_id:{key}"))
    );
    let (build_a, build_fp_a) = build_replay_fighter_snapshot(db, req.a_id);
    let (build_b, build_fp_b) = build_replay_fighter_snapshot(db, req.b_id);
    let desc = json!({
        "replay_id": replay_id,
        "replay_kind": "reenactment",
        "situation": req.situation,
        "a_id": req.a_id.to_string(),
        "b_id": req.b_id.to_string(),
        "place_id": req.place_id,
        "year": req.year,
        "season": req.season,
        "winner_id": req.winner_id.to_string(),
        "lethal": req.lethal,
        "chance": req.chance,
        "roll": req.roll,
        "fight_seed": fight_seed,
        "build_a": build_a,
        "build_b": build_b,
        "build_fp_a": build_fp_a,
        "build_fp_b": build_fp_b,
        "cause_ref": cause_ref,
    });
    let obs = db
        .world
        .w_observer_state
        .get_or_insert_with(Default::default);
    let mut list = match obs.get("replay_descriptors") {
        Some(Value::Array(arr)) => arr.clone(),
        _ => Vec::new(),
    };
    list.push(desc.clone());
    let ring = cap.max(1);
    if list.len() > ring {
        let drop_n = list.len() - ring;
        list.drain(0..drop_n);
    }
    obs.insert("replay_descriptors".to_owned(), Value::Array(list));
    desc
}

/// Optional combat profile bundle for [`run_s5_duels_with_profiles`].
#[derive(Debug, Clone, Copy)]
pub struct DuelProfiles<'a> {
    pub profiles: &'a sim_core::OrdMap<PersonId, Profile>,
    pub constants: &'a Constants,
}

/// Executes the `S5_duels` season hook using the power-ratio fallback.
pub fn run_s5_duels(
    db: &mut WorldDb,
    cfg: &DuelConfig,
    year: i32,
    season: u32,
    seed: u64,
    rng: &mut GodotPcg32,
) -> DuelTickResult {
    run_s5_duels_with_profiles(db, cfg, year, season, seed, rng, None)
}

/// Executes the `S5_duels` season hook, invoking `sim_combat::engine::run_fight` when compiled
/// fighter profiles and constants are supplied.
pub fn run_s5_duels_with_profiles(
    db: &mut WorldDb,
    cfg: &DuelConfig,
    year: i32,
    season: u32,
    seed: u64,
    rng: &mut GodotPcg32,
    combat: Option<DuelProfiles<'_>>,
) -> DuelTickResult {
    // ADR-0002 Decision 6: non-finite / zero / one probabilities consume 0 RNG draws (`RC15-3B-P2-07`).
    if !cfg.event_chance_per_season.is_finite() || cfg.event_chance_per_season <= 0.0 {
        return DuelTickResult::default();
    }
    if cfg.event_chance_per_season < 1.0 && f64::from(rng.randf()) >= cfg.event_chance_per_season {
        return DuelTickResult::default();
    }
    let fighters: Vec<PersonId> = db
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            db.people
                .get(pid)
                .is_some_and(|p| p.alive && !p.is_player && !p.is_beast)
        })
        .collect();
    if fighters.len() < 2 {
        return DuelTickResult::default();
    }
    let mut a = fighters[0];
    let mut b_opt: Option<PersonId> = None;
    let tries = if fighters.len() >= 20 { 8 } else { 1 };
    for _ in 0..tries {
        let ia = rng.randi_range(0, (fighters.len() - 1) as i32) as usize;
        a = fighters[ia];
        let (a_loc, a_realm) = db
            .people
            .get(a)
            .map_or((None, 0), |p| (p.location_id.as_deref(), p.realm_index));
        let local_cands: Vec<PersonId> = fighters
            .iter()
            .copied()
            .filter(|&pid| {
                pid != a
                    && db.people.get(pid).is_some_and(|p| {
                        a_loc.is_some()
                            && p.location_id.as_deref() == a_loc
                            && (p.realm_index - a_realm).abs() <= 1
                    })
            })
            .collect();
        if !local_cands.is_empty() {
            b_opt = Some(local_cands[rng.randi_range(0, (local_cands.len() - 1) as i32) as usize]);
            break;
        }
        if fighters.len() < 20 {
            let mut ib = rng.randi_range(0, (fighters.len() - 2) as i32) as usize;
            if ib >= ia {
                ib += 1;
            }
            b_opt = Some(fighters[ib]);
            break;
        }
    }
    let Some(b) = b_opt else {
        return DuelTickResult::default();
    };
    let pow_a = db.people.get(a).and_then(|p| p.power).unwrap_or(1.0);
    let pow_b = db.people.get(b).and_then(|p| p.power).unwrap_or(1.0);
    let duel_seed = u64::from(sim_core::fnv1a_32_str(&format!(
        "s5_duel:{seed}:{year}:{season}:{a}:{b}"
    )));
    let rated_elo = |pid: PersonId| -> Option<f64> {
        let rec = db.ratings.get(&pid.to_string())?;
        if rec.state.as_deref() == Some("gone") {
            return None;
        }
        Some(rec.base? + rec.offset.unwrap_or(0.0))
    };
    let (pa_prof, pb_prof, constants) = match combat {
        Some(c) => (c.profiles.get(&a), c.profiles.get(&b), Some(c.constants)),
        None => (None, None, None),
    };
    let res = if pa_prof.is_some() && pb_prof.is_some() && constants.is_some() {
        resolve_duel_combat(pa_prof, pb_prof, constants, pow_a, pow_b, duel_seed, rng)
    } else if let (Some(ea), Some(eb)) = (rated_elo(a), rated_elo(b)) {
        // Formula F world-fight Elo probability with vitality (`health_elo`) and `khi_van`
        // (`rating_service.gd:2273-2295`, `RC15-3B-P2-07`).
        let chance = formula_f_elo_win_chance(db, a, b, ea, eb, cfg);
        let roll = f64::from(rng.randf());
        DuelResult {
            a_won: roll < chance,
            chance,
            roll,
            elo_gap: (ea - eb).abs(),
        }
    } else {
        resolve_duel_combat(None, None, None, pow_a, pow_b, duel_seed, rng)
    };
    let (winner, loser, w_pow, l_pow) = if res.a_won {
        (a, b, pow_a, pow_b)
    } else {
        (b, a, pow_b, pow_a)
    };
    let place = db
        .people
        .get(a)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let (w_elo, l_elo, use_elo) = match (rated_elo(winner), rated_elo(loser)) {
        (Some(we), Some(le)) => (we, le, true),
        _ => (w_pow, l_pow, false),
    };
    let kp = duel_kill_chance(w_elo, l_elo, use_elo, cfg);
    let mut is_lethal = kp > 0.0
        && !db.people.get(loser).is_some_and(|p| p.is_player)
        && (kp >= 1.0 || f64::from(rng.randf()) < kp);
    if is_lethal && is_protected_bond_pair(db, winner, loser) {
        is_lethal = false;
    }
    let is_underdog = duel_is_underdog(w_elo, l_elo);
    let duel_eid = log_tick_duel(
        db,
        &TickDuelLog {
            winner,
            loser,
            year,
            season,
            place: &place,
            upset: is_underdog,
            lethal: is_lethal,
        },
    );
    let cause_ref = duel_eid.map(|id| id.to_string()).unwrap_or_default();
    // Only record spectator replays for player-adjacent or observer-watched duels (`RC6-03-P1-34`).
    let is_watched = is_duelist_watched(db, a) || is_duelist_watched(db, b);
    if is_watched {
        let _ = capture_spectator_replay_with_cause(
            db,
            cfg.replay_ring_cap,
            &ReplayCapture {
                a_id: a,
                b_id: b,
                place_id: &place,
                year,
                season,
                winner_id: winner,
                lethal: is_lethal,
                chance: res.chance,
                roll: res.roll,
                situation: "world_duel",
                seed,
            },
            &cause_ref,
        );
    }
    if is_lethal {
        let _ = npc_death_deferred_silent(
            db,
            &DeathRequest {
                person_id: loser,
                year,
                season,
                cause: "Tử trận",
                cause_key: "duel",
                killer: Some(winner),
                heir: None,
                next_player_id: None,
            },
        );
        log_tick_duel_kill(db, winner, loser, year, season, &place, is_underdog);
    }
    let rival_delta = cfg.delta_close_fight_rival;
    if is_underdog {
        let abs_season = i64::from(year) * 4 + i64::from(season);
        if !is_lethal && let Some(lp) = db.people.get_mut(loser) {
            let _ = grant_gained_trait(lp, "humbled", "", abs_season, DEFAULT_GAINED_FADE_SEASONS);
        }
        if let Some(wp) = db.people.get_mut(winner) {
            let _ = grant_gained_trait(wp, "renowned", "", abs_season, DEFAULT_GAINED_FADE_SEASONS);
        }
        enqueue_tie_op(
            db,
            "soft",
            winner,
            loser,
            json!({"sk": "rival", "delta": rival_delta, "cause": {"kind": "underdog_duel", "event": cause_ref}}),
        );
    } else if (use_elo && (w_elo - l_elo).abs() <= cfg.rival_gap)
        || (!use_elo && w_elo.min(l_elo) >= cfg.rival_power_ratio * w_elo.max(l_elo))
    {
        enqueue_tie_op(
            db,
            "soft",
            a,
            b,
            json!({"sk": "rival", "delta": rival_delta, "cause": {"kind": "close_fight", "event": cause_ref}}),
        );
    }
    DuelTickResult {
        duel_fired: true,
        winner: Some(winner),
        loser: Some(loser),
        lethal: is_lethal,
    }
}

/// Formula F world-fight Elo win probability including `health_elo` vitality scaling and
/// `khi_van` fortune offset (`rating_service.gd:2273-2295`, `RC15-3B-P2-07`).
#[must_use]
pub fn formula_f_elo_win_chance(
    db: &WorldDb,
    a: PersonId,
    b: PersonId,
    ea: f64,
    eb: f64,
    cfg: &DuelConfig,
) -> f64 {
    let floor_v = cfg.injured_power_floor.max(1e-6);
    let vit_of = |pid: PersonId| -> f64 {
        let raw = db.people.get(pid).map_or(1.0, |p| p.vitality);
        // Default PersonRecord has vitality == 0.0 when unset in synthetic fixtures; treat 0.0 as healthy 1.0
        // only when `injured_seasons` is absent, otherwise honor explicit injury vitality!
        let eff = if raw <= 0.0
            && db
                .people
                .get(pid)
                .is_none_or(|p| p.injured_seasons.unwrap_or(0) <= 0)
        {
            1.0
        } else {
            raw
        };
        eff.max(floor_v)
    };
    let kv_of = |pid: PersonId| -> f64 {
        db.people
            .get(pid)
            .and_then(|p| p.thien_phu.as_ref())
            .map_or(50.0, |tp| tp.khi_van)
    };
    let roll_a = ea + cfg.health_elo * gmath::ln(vit_of(a)) / std::f64::consts::LN_10;
    let roll_b = eb + cfg.health_elo * gmath::ln(vit_of(b)) / std::f64::consts::LN_10;
    let base_exp = 1.0 / (1.0 + gmath::pow(10.0, (roll_b - roll_a) / 400.0));
    let raw_chance = base_exp + (kv_of(a) - kv_of(b)) * cfg.khi_van_per_point;
    raw_chance.clamp(cfg.min_win_chance, cfg.max_win_chance)
}

fn watch_container_contains(val: Option<&Value>, ps: &str) -> bool {
    let entry_matches = |v: &Value| {
        v.as_str() == Some(ps)
            || v.get("pid").and_then(Value::as_str) == Some(ps)
            || v.get("id").and_then(Value::as_str) == Some(ps)
            || v.get("person_id").and_then(Value::as_str) == Some(ps)
            || v.get("target_id").and_then(Value::as_str) == Some(ps)
    };
    match val {
        Some(Value::Array(arr)) => arr.iter().any(entry_matches),
        Some(Value::Object(map)) => map.contains_key(ps) || map.values().any(entry_matches),
        _ => false,
    }
}

/// Returns `true` when `pid` is the player or observer-watched via typed `observer_watched`,
/// `w_meta["watch_ids"]`, or `w_observer_state["watched_targets" | "watchlist_npcs" | "memorials"]`
/// (`RC6-03-P1-34`, `RC3B-P2-08`, `IC-W16-M2-04`).
#[must_use]
pub fn is_duelist_watched(db: &WorldDb, pid: PersonId) -> bool {
    if db
        .people
        .get(pid)
        .is_some_and(|p| p.is_player || p.observer_watched == Some(true))
    {
        return true;
    }
    let ps = pid.to_string();
    let in_meta = watch_container_contains(
        db.world.w_meta.as_ref().and_then(|m| m.get("watch_ids")),
        &ps,
    );
    let in_obs = db.world.w_observer_state.as_ref().is_some_and(|m| {
        watch_container_contains(m.get("watched_targets"), &ps)
            || watch_container_contains(m.get("watchlist_npcs"), &ps)
            || watch_container_contains(m.get("memorials"), &ps)
    });
    in_meta || in_obs
}

fn has_betrayal_memory_of(db: &WorldDb, pid: PersonId, other_s: &str) -> bool {
    let Some(p) = db.people.get(pid) else {
        return false;
    };
    p.memories.iter().any(|m| {
        let kind = m.get("kind").and_then(Value::as_str).unwrap_or("");
        if kind != "betrayal" && kind != "betrayed_by_ally" {
            return false;
        }
        m.get("ref_id").and_then(Value::as_str) == Some(other_s)
            || m.get("params")
                .and_then(Value::as_object)
                .is_some_and(|pm| {
                    ["other_id", "counterpart", "target_id", "actor_id"]
                        .iter()
                        .any(|k| pm.get(*k).and_then(Value::as_str) == Some(other_s))
                })
    })
}

fn has_pending_protected_pin(db: &WorldDb, a_s: &str, b_s: &str) -> bool {
    let Some(q) = db.world.w_tie_queue.as_ref() else {
        return false;
    };
    ["queue", "items", "ops"].iter().any(|key| {
        let Some(Value::Array(ops)) = q.get(*key) else {
            return false;
        };
        ops.iter().any(|op| {
            let raw_kind = op
                .get("op")
                .or_else(|| op.get("kind"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let oa = op.get("a").and_then(Value::as_str).unwrap_or("");
            let ob = op.get("b").and_then(Value::as_str).unwrap_or("");
            if !((oa == a_s && ob == b_s) || (oa == b_s && ob == a_s)) {
                return false;
            }
            if matches!(raw_kind, "pin_ket_nghia" | "pin_su_do") {
                return true;
            }
            if raw_kind != "pinned" && raw_kind != "pin" {
                return false;
            }
            let part = op
                .get("part")
                .or_else(|| op.get("kind"))
                .or_else(|| {
                    op.get("payload")
                        .and_then(|p| p.get("part").or_else(|| p.get("kind")))
                })
                .and_then(Value::as_str)
                .unwrap_or("");
            matches!(part, "ket_nghia" | "su_do")
        })
    })
}

/// Protected-bond kill guard matching oracle `npc_agency_guards.gd:749-769` (`RC16-3B-P2-02`):
/// protects `ket_nghia` and `su_do` (including `master_id` and pending `w_tie_queue` pins)
/// unless either side holds a `"betrayal"` / `"betrayed_by_ally"` memory against the other.
fn is_protected_bond_pair(db: &WorldDb, a: PersonId, b: PersonId) -> bool {
    let a_s = a.to_string();
    let b_s = b.to_string();
    if has_betrayal_memory_of(db, a, &b_s) || has_betrayal_memory_of(db, b, &a_s) {
        return false;
    }
    let has_active_pin = db
        .tie_by_pair(a, b)
        .and_then(|tid| db.ties.get(tid))
        .and_then(|t| t.pin.as_ref())
        .and_then(Value::as_object)
        .is_some_and(|pin| pin.contains_key("ket_nghia") || pin.contains_key("su_do"));
    if has_active_pin {
        return true;
    }
    let has_master = db
        .people
        .get(a)
        .is_some_and(|p| p.master_id.as_deref() == Some(b_s.as_str()))
        || db
            .people
            .get(b)
            .is_some_and(|p| p.master_id.as_deref() == Some(a_s.as_str()));
    has_master || has_pending_protected_pin(db, &a_s, &b_s)
}
