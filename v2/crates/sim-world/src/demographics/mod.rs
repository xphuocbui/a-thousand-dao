//! Demographics, aging, admission, beasts, duels, and NPC death (`S2_people`, `S4`, `S4b`, `S5`, `S6_beasts`).
//!
//! Preserves the frozen cross-crate seam [`kill_npc`] used by `sim-story` and
//! ALWAYS invokes `ledger.migrate_player` on player death/transition (Mutation Bug #1, `64b8fa496`).

pub mod admission;
pub mod beasts;
pub mod duels;
pub mod s2_intake;
pub mod s2_people;

use serde_json::json;
use sim_core::{PersonId, SimResult};
use sim_data::GameData;
use sim_rules::dao::tree::DaoDoGraph;
use sim_state::{Holder, MoneyCause, WorldDb};

use crate::build_gen::generator::{on_breakthrough, on_stage_up};
use crate::ties::{apply_widow_transition, enqueue_tie_op};

pub use admission::{
    AdmissionConfig, AdmissionResult, admits_core, admits_for_rank, admits_head, admits_outer,
    allocate_claims, candidate_q, candidate_score, is_no_lean, refusal_reason,
};
pub use beasts::{BeastTickResult, run_s4b_beasts, run_s6_beasts};
pub use duels::{
    DuelConfig, DuelResult, DuelTickResult, capture_spectator_replay, duel_is_underdog,
    duel_kill_chance, run_s5_duels,
};
pub use s2_people::{
    S2Config, S2Outputs, check_s2_mortality_hazard, effective_fated_bt_prob,
    effective_lifespan_for_mortality, ht_breakthrough_dampener, ht_floor_bt_mult,
    ht_floor_gate_mult, ht_late_age_tribulation_prob, kd_fated_bt_mult, kd_overcrowd_late_age_prob,
    kd_thermostat_mult, na_thermostat_mult, organic_mortality_hazard_prob, run_s2_people,
    tc_thermostat_mult,
};

/// Parameters for full NPC or player death handling.
#[derive(Debug, Clone)]
pub struct DeathRequest<'a> {
    pub person_id: PersonId,
    pub year: i32,
    pub season: u32,
    pub cause: &'a str,
    pub cause_key: &'a str,
    pub killer: Option<PersonId>,
    pub heir: Option<PersonId>,
    /// Optional successor player ID when transitioning from a dying player character.
    pub next_player_id: Option<PersonId>,
}

/// Marks `person_id` dead via full [`npc_death`] settlement (estate, `cleanup_for_detach`,
/// `migrate_player`, beast release, widow transition, sect head succession, and tie-death enqueue).
///
/// Cross-crate seam preserved for `sim-story` (Mutation Bug #1, commit `64b8fa496`).
pub fn kill_npc(db: &mut WorldDb, person_id: PersonId, year: i32, cause: &str) -> SimResult<()> {
    let season = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("season"))
        .and_then(serde_json::Value::as_u64)
        .unwrap_or(0) as u32;
    let _ = npc_death(
        db,
        &DeathRequest {
            person_id,
            year,
            season,
            cause,
            cause_key: "slain",
            killer: None,
            heir: None,
            next_player_id: None,
        },
    )?;
    Ok(())
}

/// Handles an old-age death, delegating to [`npc_death`].
pub fn old_age_death(
    db: &mut WorldDb,
    person_id: PersonId,
    year: i32,
    season: u32,
    heir: Option<PersonId>,
    next_player_id: Option<PersonId>,
) -> SimResult<Option<PersonId>> {
    npc_death(
        db,
        &DeathRequest {
            person_id,
            year,
            season,
            cause: "Thọ nguyên cạn kiệt",
            cause_key: "old_age",
            killer: None,
            heir,
            next_player_id,
        },
    )
}

/// Full death settlement: pre-detach `cleanup_for_detach`, `ledger.migrate_player` on player
/// death, `economy::settle_death` (heir -> active sect -> burn + stash; NEVER `killer`!),
/// orphan beast release, widow transition, immediate sect head succession, and `S8b_ties` death enqueue.
pub fn npc_death(db: &mut WorldDb, req: &DeathRequest<'_>) -> SimResult<Option<PersonId>> {
    let pid = req.person_id;
    let was_player = db.ledger.player_id() == Some(pid);
    let (place_str, is_beast, has_beasts, sect_opt) =
        db.people
            .get(pid)
            .map_or((String::new(), false, false, None), |p| {
                (
                    p.location_id.clone().unwrap_or_default(),
                    p.is_beast,
                    !p.beasts.is_empty(),
                    p.parsed_sect_id(),
                )
            });
    // Killer MUST never inherit victim's estate; only explicit heir (or living spouse/eldest child).
    let chosen_heir = req
        .heir
        .filter(|&h| h != pid && db.people.get(h).is_some_and(|p| p.alive));

    // Pre-detach auction escrow/Claim Box cleanup MUST run strictly BEFORE `ledger.migrate_player`.
    if was_player {
        let _ = crate::auctions::cleanup_for_detach(db, pid);
    }

    // Record estate at death before transferring/migrating balances.
    let pre_holder = if was_player {
        Holder::Player
    } else {
        Holder::Npc(pid)
    };
    let estate = db.ledger.balance(&pre_holder);
    if let Some(p) = db.people.get_mut(pid) {
        p.estate_at_death = Some(json!(estate));
    }

    // CRITICAL (Mutation Bug #1, commit 64b8fa496):
    // ALWAYS call `ledger.migrate_player` on player death/transition so Formula H gap stays 0.0.
    let mut settled_via_migrate = false;
    if was_player {
        let target_player = req.next_player_id.filter(|&np| np != pid);
        db.ledger.migrate_player(Some(pid), target_player);
        if let Some(np) = target_player {
            settled_via_migrate = true;
            if let Some(np_rec) = db.people.get_mut(np) {
                np_rec.is_player = true;
            }
        }
    }

    // Settle dead NPC (or detached former player) purse cleanly via `economy::settle_death`
    // so zero balances ever freeze permanently on dead holders.
    if !is_beast && !settled_via_migrate && estate > 0.0 {
        let _ = crate::economy::settle_death(
            db,
            crate::economy::economy_config(),
            pid,
            chosen_heir,
            true,
        );
    } else if is_beast
        && estate > 0.0
        && let Some(h) = chosen_heir
    {
        let dest = if db.ledger.player_id() == Some(h) {
            Holder::Player
        } else {
            Holder::Npc(h)
        };
        let _ = db.ledger.transfer(
            &Holder::Npc(pid),
            &dest,
            estate,
            &MoneyCause::Moved("estate".to_owned()),
        );
    }

    // Release owned beasts when an owner dies, or detach dead beast from its owner.
    if is_beast {
        let owner_opt = db
            .people
            .get(pid)
            .and_then(|p| p.owner_id.as_deref())
            .and_then(|s| s.parse::<PersonId>().ok());
        if let Some(oid) = owner_opt
            && let Some(owner) = db.people.get_mut(oid)
        {
            let pid_s = pid.to_string();
            owner.beasts.retain(|v| v.as_str() != Some(pid_s.as_str()));
        }
        if let Some(b) = db.people.get_mut(pid) {
            b.owner_id = None;
            b.is_natal = Some(false);
            b.bond_years = Some(0.0);
        }
    } else {
        if has_beasts {
            release_npc_beasts(db, pid);
        }
        if !db.ties_by_person(pid).is_empty() {
            let _ = apply_widow_transition(db, pid, req.year);
        }
    }

    if let Some(p) = db.people.get_mut(pid) {
        p.death_year = Some(i64::from(req.year));
        p.death_cause = Some(req.cause.to_owned());
        p.is_player = false;
    }
    db.set_person_alive(pid, false)?;
    db.mark_hook_dirty(pid);

    // Immediately succeed any active sect led by the deceased so 0 dead sect heads remain.
    if !is_beast {
        let pid_s = pid.to_string();
        let led_sect = sect_opt
            .filter(|&sid| {
                db.sects.get(sid).is_some_and(|s| {
                    s.status.as_deref() == Some("active")
                        && s.leader_id.as_deref() == Some(pid_s.as_str())
                })
            })
            .or_else(|| {
                db.sects
                    .iter()
                    .find(|(_, s)| {
                        s.status.as_deref() == Some("active")
                            && s.leader_id.as_deref() == Some(pid_s.as_str())
                    })
                    .map(|(sid, _)| sid)
            });
        if let Some(sid) = led_sect {
            let _ = crate::sects::succession::force_succession(
                db,
                sid,
                None,
                "leader_death",
                req.year,
                req.season,
            );
        }
    }

    enqueue_tie_op(
        db,
        "death",
        pid,
        req.killer.unwrap_or(pid),
        json!({
            "dead": pid.to_string(),
            "killer": req.killer.map(|k| k.to_string()).unwrap_or_default(),
            "known": req.killer.is_some(),
            "cause": req.cause_key,
            "place": place_str,
            "year": req.year,
            "season": req.season,
        }),
    );

    Ok(chosen_heir)
}

/// Applies incremental Dao Do build growth (`build_gen::on_stage_up` / `on_breakthrough`)
/// for NPCs that advanced in `S2_people`, bounded by `max_per_season` to preserve the Y200 tick budget.
pub fn apply_s2_build_growth(
    db: &mut WorldDb,
    gd: &GameData,
    graph: &DaoDoGraph,
    s2_out: &S2Outputs,
    seed: u64,
    abs_season: i64,
    max_per_season: usize,
) -> (usize, usize) {
    let mut bt_done = 0usize;
    let mut su_done = 0usize;
    let bt_cap = max_per_season.min(s2_out.breakthroughs.len());
    for &pid in s2_out.breakthroughs.iter().take(bt_cap) {
        if on_breakthrough(db, pid, graph, gd, seed, abs_season).is_some() {
            bt_done += 1;
        }
    }
    let rem = max_per_season.saturating_sub(bt_done);
    // Prioritize higher-realm / cast NPCs for incremental stage-up allocations.
    let mut stage_cands: Vec<(i64, PersonId)> = s2_out
        .stage_ups
        .iter()
        .copied()
        .filter_map(|pid| {
            let p = db.people.get(pid)?;
            let prio = p.realm_index * 10 + i64::from(p.cast_key.is_some()) * 5;
            Some((prio, pid))
        })
        .collect();
    stage_cands.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
    for (_, pid) in stage_cands.into_iter().take(rem) {
        if on_stage_up(db, pid, graph, gd, seed, abs_season).is_some() {
            su_done += 1;
        }
    }
    (su_done, bt_done)
}

/// Releases all living beasts owned by `owner_id`.
pub fn release_npc_beasts(db: &mut WorldDb, owner_id: PersonId) {
    let beast_ids: Vec<PersonId> = db
        .people
        .get(owner_id)
        .map(|p| {
            p.beasts
                .iter()
                .filter_map(|v| v.as_str().and_then(|s| s.parse::<PersonId>().ok()))
                .collect()
        })
        .unwrap_or_default();
    for bid in beast_ids {
        if let Some(b) = db.people.get_mut(bid) {
            b.owner_id = None;
            b.is_natal = Some(false);
            b.bond_years = Some(0.0);
        }
    }
    if let Some(owner) = db.people.get_mut(owner_id) {
        owner.beasts.clear();
    }
}
