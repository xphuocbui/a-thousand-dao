//! `S5_duels`: world duel resolution via `sim_combat::engine::run_fight` (or power-ratio fallback),
//! underdog trait tracking, lethal chance calculation, and zero-RNG spectator replay capture.

use serde_json::{Value, json};
use sim_combat::engine::run_fight;
use sim_combat::types::{Constants, FightOptions, Profile};
use sim_core::{GodotPcg32, PersonId, gmath};
use sim_state::WorldDb;

use crate::demographics::{DeathRequest, npc_death};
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
    pub replay_ring_cap: usize,
}

impl Default for DuelConfig {
    fn default() -> Self {
        Self {
            event_chance_per_season: 0.15,
            duel_kill_p: 0.05,
            duel_kill_p_max: 0.25,
            elo_kill_scale: 800.0,
            rival_gap: 100.0,
            rival_power_ratio: 0.85,
            replay_ring_cap: DEFAULT_REPLAY_RING_CAP,
        }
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

/// Captures an immutable pre-settlement spectator replay descriptor into
/// `db.world.w_observer_state.replay_descriptors` (capped ring buffer, 0 RNG draws).
pub fn capture_spectator_replay(db: &mut WorldDb, cap: usize, req: &ReplayCapture<'_>) -> Value {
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
    let desc = json!({
        "replay_id": replay_id,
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
    });
    let obs = db
        .world
        .w_observer_state
        .get_or_insert_with(Default::default);
    let mut list = match obs.get(&"replay_descriptors".to_owned()) {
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

/// Executes the `S5_duels` season hook.
pub fn run_s5_duels(
    db: &mut WorldDb,
    cfg: &DuelConfig,
    year: i32,
    season: u32,
    seed: u64,
    rng: &mut GodotPcg32,
) -> DuelTickResult {
    if f64::from(rng.randf()) >= cfg.event_chance_per_season {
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
    let ia = rng.randi_range(0, (fighters.len() - 1) as i32) as usize;
    let mut ib = rng.randi_range(0, (fighters.len() - 2) as i32) as usize;
    if ib >= ia {
        ib += 1;
    }
    let a = fighters[ia];
    let b = fighters[ib];
    let pow_a = db.people.get(a).and_then(|p| p.power).unwrap_or(1.0);
    let pow_b = db.people.get(b).and_then(|p| p.power).unwrap_or(1.0);
    let duel_seed = u64::from(sim_core::fnv1a_32_str(&format!(
        "s5_duel:{seed}:{year}:{season}:{a}:{b}"
    )));
    let res = resolve_duel_combat(None, None, None, pow_a, pow_b, duel_seed, rng);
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
    let kp = duel_kill_chance(w_pow, l_pow, false, cfg);
    let mut is_lethal = kp > 0.0
        && !db.people.get(loser).is_some_and(|p| p.is_player)
        && f64::from(rng.randf()) < kp;
    if is_lethal && is_protected_bond_pair(db, winner, loser) {
        is_lethal = false;
    }
    let _ = capture_spectator_replay(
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
    );
    if is_lethal {
        let _ = npc_death(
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
    }
    if duel_is_underdog(w_pow, l_pow) {
        enqueue_tie_op(
            db,
            "soft",
            winner,
            loser,
            json!({"sk": "rival", "delta": 30, "cause": {"kind": "underdog_duel"}}),
        );
    } else if w_pow.min(l_pow) >= cfg.rival_power_ratio * w_pow.max(l_pow) {
        enqueue_tie_op(
            db,
            "soft",
            a,
            b,
            json!({"sk": "rival", "delta": 30, "cause": {"kind": "close_fight"}}),
        );
    }
    DuelTickResult {
        duel_fired: true,
        winner: Some(winner),
        loser: Some(loser),
        lethal: is_lethal,
    }
}

fn is_protected_bond_pair(db: &WorldDb, a: PersonId, b: PersonId) -> bool {
    let Some(tid) = db.tie_by_pair(a, b) else {
        return false;
    };
    db.ties
        .get(tid)
        .and_then(|t| t.pin.as_ref())
        .and_then(Value::as_object)
        .is_some_and(|pin| pin.contains_key("ket_nghia") || pin.contains_key("su_do"))
}
