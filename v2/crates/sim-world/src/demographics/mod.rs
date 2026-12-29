//! Demographics, aging, admission, beasts, duels, and NPC death (`S2_people`, `S4`, `S4b`, `S5`, `S6_beasts`).
//!
//! Preserves the frozen cross-crate seam [`kill_npc`] used by `sim-story` and
//! ALWAYS invokes `ledger.migrate_player` on player death/transition (Mutation Bug #1, `64b8fa496`).

pub mod admission;
pub mod beasts;
pub(crate) mod death_events;
pub mod duels;
pub mod s2_bt_helpers;
pub mod s2_intake;
pub mod s2_people;
pub(crate) mod traits_grant;

use serde_json::json;
use sim_core::{IdKey, PersonId, SimResult};
use sim_data::GameData;
use sim_rules::dao::tree::DaoDoGraph;
use sim_state::{Holder, MoneyCause, WorldDb};

use crate::build_gen::generator::{
    BuildGenEnv, on_breakthrough, on_breakthrough_cached, on_stage_up, on_stage_up_cached,
};
use crate::ties::{apply_widow_transition, enqueue_tie_op};

pub use admission::{
    AdmissionConfig, AdmissionResult, admits_core, admits_for_rank, admits_head, admits_outer,
    allocate_claims, candidate_q, candidate_score, is_no_lean, refusal_reason,
};
pub use beasts::{BeastTickResult, owner_has_active_beast_pen, run_s4b_beasts, run_s6_beasts};
pub use duels::{
    DuelConfig, DuelResult, DuelTickResult, capture_spectator_replay, duel_is_underdog,
    duel_kill_chance, is_duelist_watched, run_s5_duels,
};
pub use s2_intake::sect_effective_capacity;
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
        .w_clock
        .as_ref()
        .and_then(|c| {
            c.get("season_i")
                .and_then(serde_json::Value::as_u64)
                .or_else(|| {
                    c.get("season")
                        .and_then(serde_json::Value::as_i64)
                        .map(|s| s.rem_euclid(4) as u64)
                })
        })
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

/// Lazy-built living parent/co-parent -> children and master -> disciples index for batch deaths.
pub(crate) struct DeathHeirIndex {
    child_head: Vec<u32>,
    child_nodes: Vec<(PersonId, u32)>,
    disc_head: Vec<u32>,
    disc_nodes: Vec<(PersonId, u32)>,
}

impl DeathHeirIndex {
    pub(crate) fn from_living(db: &WorldDb) -> Self {
        let max_pid = db.people.next_id() as usize + 1;
        let mut child_head = vec![u32::MAX; max_pid];
        let mut child_nodes = Vec::with_capacity(db.living().len());
        let mut disc_head = vec![u32::MAX; max_pid];
        let mut disc_nodes = Vec::with_capacity(db.living().len() / 2);
        let push =
            |head: &mut [u32], nodes: &mut Vec<(PersonId, u32)>, k: PersonId, v: PersonId| {
                let idx = k.get() as usize;
                if idx < head.len() {
                    let next = head[idx];
                    let node = nodes.len() as u32;
                    nodes.push((v, next));
                    head[idx] = node;
                }
            };
        for &cid in db.living() {
            let Some(p) = db.people.get(cid) else {
                continue;
            };
            if !p.alive || p.is_beast {
                continue;
            }
            if let Some(par) = p
                .parent_id
                .as_deref()
                .and_then(s2_people::fast_parse_person_id)
            {
                push(&mut child_head, &mut child_nodes, par, cid);
            }
            if let Some(cp) = p
                .co_parent_id
                .as_deref()
                .and_then(s2_people::fast_parse_person_id)
            {
                push(&mut child_head, &mut child_nodes, cp, cid);
            }
            if let Some(m) = p
                .master_id
                .as_deref()
                .and_then(s2_people::fast_parse_person_id)
            {
                push(&mut disc_head, &mut disc_nodes, m, cid);
            }
        }
        Self {
            child_head,
            child_nodes,
            disc_head,
            disc_nodes,
        }
    }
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
    npc_death_inner(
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
        None,
        false,
        true,
    )
}

/// Handles an old-age death using a pre-built [`DeathHeirIndex`] (avoids O(P) scans per death).
pub(crate) fn old_age_death_indexed(
    db: &mut WorldDb,
    person_id: PersonId,
    year: i32,
    season: u32,
    heir_idx: &DeathHeirIndex,
) -> SimResult<Option<PersonId>> {
    npc_death_inner(
        db,
        &DeathRequest {
            person_id,
            year,
            season,
            cause: "Thọ nguyên cạn kiệt",
            cause_key: "old_age",
            killer: None,
            heir: None,
            next_player_id: None,
        },
        Some(heir_idx),
        false,
        true,
    )
}

/// Full death settlement for mid-season and immediate kills: settles Hóa Thần heirless estates
/// immediately (`defer_ht_estate = false`) so `dead_non_player_lt_nz == 0` holds instantaneously,
/// runs `cleanup_for_detach`, `migrate_player`, beast release, widow transition, sect head
/// succession, `"tick_death"` event emission, and `S8b_ties` death enqueue (`IC-W15-M2-05`).
pub fn npc_death(db: &mut WorldDb, req: &DeathRequest<'_>) -> SimResult<Option<PersonId>> {
    npc_death_inner(db, req, None, false, true)
}

/// Tick-pipeline death settlement (`S5_duels`, `S8.3` arcs & colocation): defers non-old-age
/// Hóa Thần (`realm_index >= 4`) heirless estates strictly for `S10b` `ht_fall` ruin diversion
/// (`IC-W15-M2-05`). Emits `"tick_death"` ONLY for natural `"old_age"` deaths (`RC16-3B-P2-03`).
pub fn npc_death_deferred(db: &mut WorldDb, req: &DeathRequest<'_>) -> SimResult<Option<PersonId>> {
    let emit_tick_death = req.cause_key == "old_age";
    npc_death_inner(db, req, None, true, emit_tick_death)
}

/// Internal deferred death entry for `S5_duels` which immediately logs `"tick_duel_kill"`.
pub(crate) fn npc_death_deferred_silent(
    db: &mut WorldDb,
    req: &DeathRequest<'_>,
) -> SimResult<Option<PersonId>> {
    npc_death_inner(db, req, None, true, false)
}

/// Internal war-casualty death entry (`RC16-3B-P1-02`): defers heirless non-sect Hóa Thần estates,
/// emits `0` `"tick_death"` events (preventing `S10b` double-count), and routes active-sect spirit
/// stones to the sect treasury instead of personal heirs (`sect_politics.gd:3112`).
pub(crate) fn npc_death_war(
    db: &mut WorldDb,
    req: &DeathRequest<'_>,
) -> SimResult<Option<PersonId>> {
    npc_death_inner(db, req, None, true, false)
}

fn npc_death_inner(
    db: &mut WorldDb,
    req: &DeathRequest<'_>,
    heir_idx: Option<&DeathHeirIndex>,
    allow_defer_ht: bool,
    emit_tick_death: bool,
) -> SimResult<Option<PersonId>> {
    let pid = req.person_id;
    // Double-death guard: never settle estates, history, or tie ops twice.
    if db.people.get(pid).is_none_or(|p| !p.alive) {
        return Ok(None);
    }
    let was_player = db.ledger.player_id() == Some(pid);
    let (place_str, home_str, is_beast, has_beasts, sect_opt, realm_index) = db
        .people
        .get(pid)
        .map_or((String::new(), None, false, false, None, 0_i64), |p| {
            (
                p.location_id.clone().unwrap_or_default(),
                p.home_id.clone(),
                p.is_beast,
                !p.beasts.is_empty(),
                p.parsed_sect_id(),
                p.realm_index,
            )
        });
    // Killer MUST never inherit victim's estate; fall back to v1 `Inheritance.heir_of` order.
    let chosen_heir = req
        .heir
        .filter(|&h| h != pid && Some(h) != req.killer && db.people.get(h).is_some_and(|p| p.alive))
        .or_else(|| {
            (!is_beast)
                .then(|| default_heir_of(db, pid, req.killer, heir_idx))
                .flatten()
        });

    // Pre-detach auction escrow/Claim Box cleanup MUST run strictly BEFORE `ledger.migrate_player`
    // and `settle_death` for ALL dying non-beast people (player and NPC alike).
    if !is_beast {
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
    // ALWAYS call `db.try_switch_player` on player death/transition so `is_player`, `by_clan`,
    // and `ledger.migrate_player` update atomically, then unconditionally settle `Holder::Npc(pid)`.
    let target_player = was_player
        .then(|| req.next_player_id.filter(|&np| np != pid))
        .flatten();
    if was_player {
        db.try_switch_player(target_player)?;
    }

    // Drain dead NPC (or detached former player) purse cleanly via `economy::settle_death`.
    // `IC-W15-M2-05` / `RC16-3B-P1-02` / `RC16-3B-P2-03`: defer Hóa Thần (`realm_index >= 4`)
    // non-old-age heirless estates ONLY on live continent worlds (`w_meta.is_some()`), and pass
    // `heir = None` for war deaths so active-sect members revert stones to sect treasury.
    let defer_ht_estate = allow_defer_ht
        && db.world.w_meta.is_some()
        && !is_beast
        && realm_index >= 4
        && req.cause_key != "old_age";
    let stone_heir = if req.cause_key == "war" {
        None
    } else {
        chosen_heir.or(target_player)
    };
    if !is_beast && db.ledger.balance(&Holder::Npc(pid)) > 0.0 {
        let _ = crate::economy::settle_death(
            db,
            crate::economy::economy_config(),
            pid,
            stone_heir,
            defer_ht_estate,
        );
    } else if is_beast && estate > 0.0 {
        if let Some(h) = chosen_heir {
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
        } else {
            let _ = db.ledger.burn(
                &Holder::Npc(pid),
                estate,
                &MoneyCause::Custom("heirless".to_owned()),
            );
        }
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
        // Signal S4b_beasts wild replenishment (`RC03-P2-11`).
        db.world.w_meta.get_or_insert_with(Default::default).insert(
            "wild_beasts_dirty".to_owned(),
            serde_json::Value::Bool(true),
        );
    } else {
        if has_beasts {
            release_npc_beasts(db, pid);
        }
        let _ = apply_widow_transition(db, pid, req.year);
    }

    if let Some(p) = db.people.get_mut(pid) {
        p.death_year = Some(i64::from(req.year));
        p.death_cause = Some(req.cause.to_owned());
        p.is_player = false;
        if !is_beast {
            p.equipped = None;
            p.equip_slots = None;
            p.natal_item_id = None;
            p.natal_paused = None;
            p.natal_anchor_season = None;
            p.natal_base_seasons = None;
            p.natal_seasons = None;
        }
    }
    if !is_beast {
        let pid_s = pid.to_string();
        let owned_ids: Vec<_> = db.items_by_owner(&pid_s).to_vec();
        let heir_s = chosen_heir.map(|h| h.to_string());
        let is_war_death = req.cause_key == "war";
        // Non-war lethal duels (`items_on_death`, `world_db.gd:4735`) transfer unbound loot to
        // a living killer before falling back to `chosen_heir` (`RC6-03-P2-31`).
        let living_killer_s = req
            .killer
            .filter(|&k| k != pid && db.people.get(k).is_some_and(|p| p.alive && !p.is_beast))
            .map(|k| k.to_string());
        let taker_s = if !is_war_death {
            living_killer_s.as_ref().or(heir_s.as_ref())
        } else {
            None
        };
        let drop_place = (!place_str.is_empty())
            .then(|| place_str.clone())
            .or_else(|| {
                home_str
                    .as_deref()
                    .filter(|h| !h.is_empty())
                    .map(str::to_owned)
            });
        let sink_ids = if taker_s.is_none() && !owned_ids.is_empty() {
            crate::pruning::items_clutter::dead_stranger_sink_items(db, pid, &owned_ids)
        } else {
            Vec::new()
        };
        for iid in owned_ids {
            let skip = db.items.get(iid).is_some_and(|it| {
                it.consigned == Some(true)
                    || it.reserved == Some(true)
                    || it.shelf_protected == Some(true)
            });
            if skip {
                continue;
            }
            let bound = db.items.get(iid).is_some_and(|it| it.bound == Some(true));
            if !bound && let Some(ts) = taker_s {
                if let Some(it) = db.items.get_mut(iid) {
                    it.lost = None;
                    it.lost_since = None;
                }
                let _ = db.set_item_owner(iid, Some(ts.clone()));
            } else if !bound && sink_ids.contains(&iid) {
                // `world_db.gd:4741-4769` (`RC15-3B-P1-07`): delete untaken mundane dead-stranger items immediately.
                let _ = db.remove_item(iid);
            } else {
                if let Some(it) = db.items.get_mut(iid) {
                    it.lost = Some(true);
                    it.lost_since = Some(i64::from(req.year));
                }
                let _ = db.set_item_owner(iid, drop_place.clone());
            }
        }
    }
    db.set_person_alive(pid, false)?;
    db.mark_hook_dirty_with_pinned(pid);
    if !is_beast
        && let Some(sid) = sect_opt
        && let Some(s) = db.sects.get_mut(sid)
        && s.status.as_deref() == Some("active")
    {
        let pid_s = pid.to_string();
        s.members.retain(|m| m != &pid_s);
    }

    // Immediately succeed any active sect led by the deceased so 0 dead sect heads remain.
    let mut was_leader = false;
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
            was_leader = true;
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

    if !is_beast {
        death_events::record_killer_kill(db, req.killer, pid, is_beast);
        let abs_season = i64::from(req.year) * 4 + i64::from(req.season);
        traits_grant::apply_bereavement_traits(db, pid, req.killer, req.cause_key, abs_season);
        if emit_tick_death {
            death_events::log_tick_death(
                db,
                &death_events::TickDeathLog {
                    pid,
                    year: req.year,
                    season: req.season,
                    cause_key: req.cause_key,
                    killer: req.killer,
                    place: &place_str,
                    realm_index,
                    was_leader,
                    was_player,
                },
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

/// Applies incremental Dao Do build growth reusing a prebuilt [`BuildGenEnv`] and returns
/// the list of person IDs whose `power` was already updated by `on_stage_up`/`on_breakthrough`.
pub fn apply_s2_build_growth_cached(
    db: &mut WorldDb,
    env: BuildGenEnv<'_>,
    s2_out: &S2Outputs,
    seed: u64,
    abs_season: i64,
    max_per_season: usize,
) -> Vec<PersonId> {
    let BuildGenEnv { graph, gd, cache } = env;
    let mut updated = Vec::with_capacity(max_per_season);
    let bt_cap = max_per_season.min(s2_out.breakthroughs.len());
    for &pid in s2_out.breakthroughs.iter().take(bt_cap) {
        if on_breakthrough_cached(db, pid, graph, gd, cache, seed, abs_season).is_some() {
            updated.push(pid);
        }
    }
    let rem = max_per_season.saturating_sub(updated.len());
    if rem > 0 && !s2_out.stage_ups.is_empty() {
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
            if on_stage_up_cached(db, pid, graph, gd, cache, seed, abs_season).is_some() {
                updated.push(pid);
            }
        }
    }
    updated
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

/// Resolves default heir matching v1 `Inheritance.heir_of` (`dao_lu` -> strongest kin ->
/// strongest disciple -> master), excluding `dead_id` and `killer`.
fn default_heir_of(
    db: &WorldDb,
    dead_id: PersonId,
    killer: Option<PersonId>,
    heir_idx: Option<&DeathHeirIndex>,
) -> Option<PersonId> {
    let eligible = |cand: PersonId| {
        cand != dead_id
            && Some(cand) != killer
            && db.people.get(cand).is_some_and(|p| p.alive && !p.is_beast)
    };
    // Match v1 `inheritance.gd:377-386`: compare `(realm_index, stage, numeric id)` (`RC6-03-P2-31`).
    let stronger = |a: PersonId, b: PersonId| {
        let pa = db.people.get(a);
        let pb = db.people.get(b);
        let ka = pa.map_or((0, 0), |p| (p.realm_index, p.stage));
        let kb = pb.map_or((0, 0), |p| (p.realm_index, p.stage));
        ka.0.cmp(&kb.0)
            .then_with(|| ka.1.cmp(&kb.1))
            .then_with(|| b.cmp_numeric(a))
    };
    let sp_opt = crate::ties::dao_lu_of(db, dead_id).or_else(|| {
        let s = db.people.get(dead_id)?.spouse_id.as_deref()?;
        s2_people::fast_parse_person_id(s)
    });
    if let Some(sp) = sp_opt.filter(|&s| eligible(s)) {
        return Some(sp);
    }
    let dead_s = dead_id.to_string();
    let mut best_kin: Option<PersonId> = None;
    for &tid in db.ties_by_person(dead_id) {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        let is_kin = rec
            .pin
            .as_ref()
            .and_then(serde_json::Value::as_object)
            .is_some_and(|p| p.contains_key("kin"));
        if is_kin
            && let Some(other) = crate::ties::ties_ops::other_endpoint(rec, dead_id)
            && eligible(other)
            && best_kin.is_none_or(|b| stronger(other, b).is_gt())
        {
            best_kin = Some(other);
        }
    }
    if let Some(par) = db
        .people
        .get(dead_id)
        .and_then(|p| p.parent_id.as_deref())
        .and_then(s2_people::fast_parse_person_id)
        .filter(|&p| eligible(p))
        && best_kin.is_none_or(|b| stronger(par, b).is_gt())
    {
        best_kin = Some(par);
    }
    if let Some(cp) = db
        .people
        .get(dead_id)
        .and_then(|p| p.co_parent_id.as_deref())
        .and_then(s2_people::fast_parse_person_id)
        .filter(|&p| eligible(p))
        && best_kin.is_none_or(|b| stronger(cp, b).is_gt())
    {
        best_kin = Some(cp);
    }
    if let Some(hidx) = heir_idx {
        let mut cur = hidx
            .child_head
            .get(dead_id.get() as usize)
            .copied()
            .unwrap_or(u32::MAX);
        while cur != u32::MAX {
            let (child, next) = hidx.child_nodes[cur as usize];
            if eligible(child) && best_kin.is_none_or(|b| stronger(child, b).is_gt()) {
                best_kin = Some(child);
            }
            cur = next;
        }
    } else {
        for child in crate::ties::families::children_of(db, dead_id) {
            if eligible(child) && best_kin.is_none_or(|b| stronger(child, b).is_gt()) {
                best_kin = Some(child);
            }
        }
    }
    if best_kin.is_some() {
        return best_kin;
    }
    let mut best_disc: Option<PersonId> = None;
    if let Some(hidx) = heir_idx {
        let mut cur = hidx
            .disc_head
            .get(dead_id.get() as usize)
            .copied()
            .unwrap_or(u32::MAX);
        while cur != u32::MAX {
            let (cid, next) = hidx.disc_nodes[cur as usize];
            if eligible(cid) && best_disc.is_none_or(|b| stronger(cid, b).is_gt()) {
                best_disc = Some(cid);
            }
            cur = next;
        }
    } else {
        for &cid in db.living() {
            if eligible(cid)
                && db
                    .people
                    .get(cid)
                    .is_some_and(|p| p.master_id.as_deref() == Some(dead_s.as_str()))
                && best_disc.is_none_or(|b| stronger(cid, b).is_gt())
            {
                best_disc = Some(cid);
            }
        }
    }
    if best_disc.is_some() {
        return best_disc;
    }
    if let Some(m) = db
        .people
        .get(dead_id)
        .and_then(|p| p.master_id.as_deref())
        .and_then(|s| s.parse::<PersonId>().ok())
        .filter(|&m| eligible(m))
    {
        return Some(m);
    }
    // Step 5: sect successor (`v1:world/inheritance.gd:74-90`, `RC03-P2-11`).
    let sect_opt = db.people.get(dead_id).and_then(|p| p.parsed_sect_id());
    if let Some(sid) = sect_opt
        && let Some(succ) = crate::sects::succession::pick_successor(db, sid, Some(dead_id))
        && eligible(succ)
    {
        return Some(succ);
    }
    None
}
