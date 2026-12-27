//! Successor selection (`hereditary_clan` kin weighting) and Rule 28 head trial / claim gates.
//!
//! Extracted from `sects/succession.rs` to stay well under the 780-LOC cap (`RC6-03-P1-15..18`).

use serde_json::Value;
use sim_core::{OrdMap, PersonId, SectId, SimError, SimResult, gmath};
use sim_state::WorldDb;

use super::cfg::{SuccessionConfig, abs_season_of, canonical_ladder_rank, current_cfg};
use super::force_succession_with_cfg;
use crate::demographics::{admits_head, is_no_lean};
use crate::sects::members::{SectActionResult, rank_order, standing_key};

fn tie_pin_has_kin(pin: Option<&Value>) -> bool {
    let Some(Value::Object(m)) = pin else {
        return false;
    };
    match m.get("kin") {
        Some(Value::Bool(b)) => *b,
        Some(Value::String(s)) => !s.is_empty(),
        Some(Value::Number(n)) => n.as_f64().unwrap_or(0.0) != 0.0,
        Some(Value::Object(_) | Value::Array(_)) => true,
        _ => false,
    }
}

/// Collects deduplicated bloodline kin IDs of `pid` (`pin["kin"]`, parents, sect-member children
/// and siblings — never non-bloodline `spouse_id` and without scanning all `db.people`), matching
/// `inheritance.gd:46-70` (`RC15-3B-P2-11`, `RC15-3B-P3-06`).
pub(super) fn kin_ids_of_in_sect(
    db: &WorldDb,
    pid: PersonId,
    sect_id: SectId,
) -> OrdMap<PersonId, ()> {
    let mut out: OrdMap<PersonId, ()> = OrdMap::new();
    let pid_s = pid.to_string();
    for &tid in db.ties_by_person(pid) {
        let Some(trec) = db.ties.get(tid) else {
            continue;
        };
        if !tie_pin_has_kin(trec.pin.as_ref()) {
            continue;
        }
        let other_s = if trec.a == pid_s {
            trec.b.as_str()
        } else {
            trec.a.as_str()
        };
        if let Ok(oid) = other_s.parse::<PersonId>()
            && oid != pid
        {
            out.insert(oid, ());
        }
    }
    let mut my_parents: Vec<String> = Vec::new();
    if let Some(rec) = db.people.get(pid) {
        for raw in [rec.parent_id.as_deref(), rec.co_parent_id.as_deref()]
            .into_iter()
            .flatten()
        {
            if !raw.is_empty()
                && let Ok(oid) = raw.parse::<PersonId>()
                && oid != pid
            {
                out.insert(oid, ());
            }
        }
        if let Some(p1) = rec.parent_id.as_deref().filter(|s| !s.is_empty()) {
            my_parents.push(p1.to_owned());
        }
        if let Some(p2) = rec.co_parent_id.as_deref().filter(|s| !s.is_empty()) {
            my_parents.push(p2.to_owned());
        }
    }
    for &other_id in db.by_sect(sect_id) {
        if other_id == pid {
            continue;
        }
        let Some(p) = db.people.get(other_id) else {
            continue;
        };
        if p.is_beast {
            continue;
        }
        let is_child = p.parent_id.as_deref() == Some(pid_s.as_str())
            || p.co_parent_id.as_deref() == Some(pid_s.as_str());
        let is_sibling = !my_parents.is_empty()
            && (p
                .parent_id
                .as_deref()
                .is_some_and(|x| my_parents.iter().any(|mp| mp == x))
                || p.co_parent_id
                    .as_deref()
                    .is_some_and(|x| my_parents.iter().any(|mp| mp == x)));
        if is_child || is_sibling {
            out.insert(other_id, ());
        }
    }
    out
}

/// Selects the strongest eligible living member of `sect_id` using the current cached config.
#[must_use]
pub fn pick_successor(
    db: &WorldDb,
    sect_id: SectId,
    exclude: Option<PersonId>,
) -> Option<PersonId> {
    let cfg = current_cfg();
    pick_successor_with_cfg(db, sect_id, exclude, &cfg)
}

/// Selects the strongest eligible living member of `sect_id` with an explicit [`SuccessionConfig`]
/// (`RC6-03-P1-16`, `RC6-03-P1-17`, `RC6-03-P1-18`).
#[must_use]
pub fn pick_successor_with_cfg(
    db: &WorldDb,
    sect_id: SectId,
    exclude: Option<PersonId>,
    cfg: &SuccessionConfig,
) -> Option<PersonId> {
    let sect = db.sects.get(sect_id)?;
    let is_hereditary = sect
        .marriage_policy
        .as_ref()
        .and_then(Value::as_str)
        .is_some_and(|m| m.eq_ignore_ascii_case("hereditary_clan"));
    let no_lean = is_no_lean(sect);
    let kin_set = if is_hereditary {
        exclude
            .map(|old| kin_ids_of_in_sect(db, old, sect_id))
            .unwrap_or_default()
    } else {
        OrdMap::new()
    };
    let old_leader_s = exclude.map(|p| p.to_string());

    let mut best_kin: Option<(u8, i64, i64, PersonId)> = None;
    let mut best_other: Option<(u8, i64, i64, PersonId)> = None;
    let mut cands: Vec<(u8, u8, i64, i64, PersonId)> = Vec::new();
    for &pid in db.by_sect(sect_id) {
        if Some(pid) == exclude {
            continue;
        }
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive
            || p.is_beast
            || p.is_player
            || p.sect_rank.as_deref() == Some("retired_head")
            || p.authored_rank.as_deref() == Some("retired_head")
        {
            continue;
        }
        let canon = canonical_ladder_rank(p.sect_rank.as_deref().unwrap_or("ngoai_mon"));
        let bucket = u8::from(matches!(canon, "truong_lao" | "tong_chu"));
        // Fix `RC6-03-P1-16`: `linh_can.is_none()` must NOT pass as `root_ok = 1` in leaned sects.
        let root_ok = if no_lean {
            1u8
        } else if p.linh_can.is_some() {
            u8::from(admits_head(&cfg.admission, sect, p))
        } else {
            0u8
        };
        if is_hereditary && exclude.is_some() {
            let is_kin = kin_set.contains_key(&pid)
                || old_leader_s
                    .as_deref()
                    .is_some_and(|ol| p.parent_id.as_deref() == Some(ol));
            let key = (root_ok, p.realm_index, p.stage, pid);
            let slot = if is_kin {
                &mut best_kin
            } else {
                &mut best_other
            };
            let better = match slot.as_ref() {
                None => true,
                Some(prev) => {
                    key.0 > prev.0
                        || (key.0 == prev.0
                            && (key.1 > prev.1
                                || (key.1 == prev.1
                                    && (key.2 > prev.2
                                        || (key.2 == prev.2
                                            && key.3.cmp_numeric(prev.3).is_lt())))))
                }
            };
            if better {
                *slot = Some(key);
            }
        }
        cands.push((bucket, root_ok, p.realm_index, p.stage, pid));
    }

    // Match `inheritance.gd:173-215` (`_hereditary_clan_successor`, `RC15-3B-P2-11`):
    // require `kin.0 >= oth.0` (`root_ok`) before comparing `kin.1 + hereditary_kin_bonus >= oth.1`.
    if is_hereditary && let Some(kin) = best_kin {
        let wins = match best_other {
            None => true,
            Some(oth) => {
                kin.0 > oth.0 || (kin.0 == oth.0 && kin.1 + cfg.hereditary_kin_bonus >= oth.1)
            }
        };
        if wins {
            return Some(kin.3);
        }
    }

    cands.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then(b.1.cmp(&a.1))
            .then(b.2.cmp(&a.2))
            .then(b.3.cmp(&a.3))
            .then_with(|| a.4.cmp_numeric(b.4))
    });
    cands.first().map(|c| c.4)
}

/// Finds an eligible living player Elder in `sect_id` for a Rule 28 pending head-succession window
/// (`inheritance.gd:268-303`: checks rank, realm, root, non-expelled, and standing — NOT contribution).
pub(super) fn find_eligible_player_for_opp(
    db: &WorldDb,
    sect_id: SectId,
    exclude: Option<PersonId>,
    cfg: &SuccessionConfig,
) -> Option<PersonId> {
    let sect = db.sects.get(sect_id)?;
    if sect.status.as_deref() != Some("active") {
        return None;
    }
    let pid = db.ledger.player_id()?;
    if Some(pid) == exclude {
        return None;
    }
    let p = db.people.get(pid)?;
    let sid_s = sect_id.to_string();
    if !p.alive || p.is_beast || p.sect_id.as_deref() != Some(sid_s.as_str()) {
        return None;
    }
    let canon = canonical_ladder_rank(p.sect_rank.as_deref().unwrap_or("ngoai_mon"));
    if canon != "truong_lao" {
        return None;
    }
    let min_realm = if sect.kind.as_deref() == Some("great") {
        cfg.min_realm_great
    } else {
        cfg.min_realm_minor
    };
    if p.realm_index < min_realm {
        return None;
    }
    if !is_no_lean(sect) && !admits_head(&cfg.admission, sect, p) {
        return None;
    }
    let skey = standing_key(sect_id, pid);
    let (st, expelled) = db.standing.get(&skey).map_or((0.0, false), |r| {
        (
            r.standing,
            r.extras
                .get("expelled_from_sect")
                .and_then(Value::as_bool)
                .unwrap_or(false),
        )
    });
    if expelled || st < cfg.min_standing {
        return None;
    }
    Some(pid)
}

pub(super) fn check_rule28_gates(
    db: &WorldDb,
    sect_id: SectId,
    candidate: PersonId,
    abs_season: i64,
    require_open_opp: bool,
    cfg: &SuccessionConfig,
) -> Option<SectActionResult> {
    let sect = db.sects.get(sect_id)?;
    let p = db.people.get(candidate)?;
    let sid_s = sect_id.to_string();
    if p.sect_id.as_deref() != Some(sid_s.as_str()) {
        return Some(SectActionResult::err(
            "not_member",
            "must belong to this sect",
        ));
    }
    let raw_rank = p.sect_rank.as_deref().unwrap_or("ngoai_mon");
    if raw_rank == "tong_chu" {
        return Some(SectActionResult::err("already_head", "already sect head"));
    }
    let canon_rank = canonical_ladder_rank(raw_rank);
    if rank_order(canon_rank) < rank_order("truong_lao") || canon_rank != "truong_lao" {
        return Some(SectActionResult::err(
            "rank_too_low",
            "must hold truong_lao rank",
        ));
    }
    let min_realm = if sect.kind.as_deref() == Some("great") {
        cfg.min_realm_great
    } else {
        cfg.min_realm_minor
    };
    if p.realm_index < min_realm {
        return Some(SectActionResult::err(
            "realm",
            "realm too low for head trial",
        ));
    }
    if !is_no_lean(sect) && !admits_head(&cfg.admission, sect, p) {
        return Some(SectActionResult::err(
            "admission_root",
            "spiritual root does not meet sect head lineage floor",
        ));
    }
    if require_open_opp
        && let Some(opp) = sect
            .extras
            .get("pending_head_succession")
            .and_then(Value::as_object)
    {
        if let Some(st_s) = opp.get("status").and_then(Value::as_str)
            && st_s != "open"
        {
            return Some(SectActionResult::err(
                "not_open",
                "head succession opportunity is not open",
            ));
        }
        let cand_s = candidate.to_string();
        if let Some(pid_s) = opp
            .get("player_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            && pid_s != cand_s
        {
            return Some(SectActionResult::err(
                "wrong_claimant",
                "head succession opportunity belongs to another claimant",
            ));
        }
        let exp = opp
            .get("expires_season")
            .and_then(Value::as_i64)
            .unwrap_or(-1);
        if exp >= 0 && abs_season > exp {
            return Some(SectActionResult::err(
                "expired",
                "head succession opportunity has expired",
            ));
        }
    }
    let skey = standing_key(sect_id, candidate);
    let (st, cp, expelled, cd_until) = db.standing.get(&skey).map_or((0.0, 0.0, false, -1), |r| {
        (
            r.standing,
            r.contribution,
            r.extras
                .get("expelled_from_sect")
                .and_then(Value::as_bool)
                .unwrap_or(false),
            r.extras
                .get("head_trial_cd_until")
                .and_then(Value::as_i64)
                .unwrap_or(-1),
        )
    });
    if expelled || st <= -30.0 {
        return Some(SectActionResult::err("hostile", "hostile or expelled"));
    }
    if cd_until > abs_season {
        return Some(SectActionResult::err(
            "cooldown",
            "head succession trial on cooldown",
        ));
    }
    if st < cfg.min_standing {
        return Some(SectActionResult::err(
            "standing",
            "insufficient standing for head trial",
        ));
    }
    if cp + 1e-9 < cfg.min_contribution {
        return Some(SectActionResult::err(
            "contribution",
            "insufficient contribution for head trial",
        ));
    }
    None
}

/// Challenges the sitting sect head under Rule 28 gates using the current cached config
/// and the scalar power fallback (headless/unit-test compatibility).
pub fn challenge_sect_head(
    db: &mut WorldDb,
    sect_id: SectId,
    challenger: PersonId,
    year: i32,
    season: u32,
) -> SimResult<SectActionResult> {
    let cfg = current_cfg();
    challenge_sect_head_with_cfg(db, sect_id, challenger, year, season, &cfg)
}

/// Challenges the sitting sect head using an injected duel callback (`IC-W16-M2-01(B)`,
/// `RC16-3B-P1-06`). `run_duel` is invoked ONLY after all Rule 28 prechecks pass and a living
/// incumbent head exists (never when claiming a vacant seat).
pub fn challenge_sect_head_with_duel<F>(
    db: &mut WorldDb,
    sect_id: SectId,
    challenger: PersonId,
    year: i32,
    season: u32,
    run_duel: F,
) -> SimResult<SectActionResult>
where
    F: FnOnce(&WorldDb, PersonId, PersonId) -> bool,
{
    let cfg = current_cfg();
    challenge_sect_head_with_cfg_and_duel(db, sect_id, challenger, year, season, &cfg, run_duel)
}

/// Challenges the sitting sect head with an explicit [`SuccessionConfig`] (`RC6-03-P1-15`, `P1-17`).
pub fn challenge_sect_head_with_cfg(
    db: &mut WorldDb,
    sect_id: SectId,
    challenger: PersonId,
    year: i32,
    season: u32,
    cfg: &SuccessionConfig,
) -> SimResult<SectActionResult> {
    challenge_sect_head_with_cfg_and_duel(db, sect_id, challenger, year, season, cfg, |w, c, h| {
        let c_pow = w.people.get(c).and_then(|p| p.power).unwrap_or(0.0);
        let h_pow = w.people.get(h).and_then(|p| p.power).unwrap_or(0.0);
        c_pow > h_pow
    })
}

/// Challenges the sitting sect head with an explicit [`SuccessionConfig`] and injected duel
/// callback (`IC-W16-M2-01(B)`, `RC16-3B-P1-06`).
pub fn challenge_sect_head_with_cfg_and_duel<F>(
    db: &mut WorldDb,
    sect_id: SectId,
    challenger: PersonId,
    year: i32,
    season: u32,
    cfg: &SuccessionConfig,
    run_duel: F,
) -> SimResult<SectActionResult>
where
    F: FnOnce(&WorldDb, PersonId, PersonId) -> bool,
{
    let Some(sect) = db.sects.get(sect_id) else {
        return Err(SimError::NotFound {
            kind: "sect",
            id: sect_id.to_string(),
        });
    };
    if sect.status.as_deref() != Some("active") {
        return Ok(SectActionResult::err("sect_inactive", "sect is not active"));
    }
    let sid_s = sect_id.to_string();
    let Some(c_rec) = db.people.get(challenger) else {
        return Ok(SectActionResult::err(
            "invalid_challenger",
            "unknown challenger",
        ));
    };
    if !c_rec.alive || c_rec.is_beast {
        return Ok(SectActionResult::err(
            "invalid_challenger",
            "challenger must be a living cultivator",
        ));
    }
    let abs_s = abs_season_of(year, season);
    if let Some(fail) = check_rule28_gates(db, sect_id, challenger, abs_s, false, cfg) {
        return Ok(fail);
    }
    let head_opt = db
        .sects
        .get(sect_id)
        .and_then(|s| s.leader_id.as_deref())
        .and_then(|h| h.parse::<PersonId>().ok())
        .filter(|&hid| {
            db.people.get(hid).is_some_and(|p| {
                p.alive && !p.is_beast && p.sect_id.as_deref() == Some(sid_s.as_str())
            })
        });
    if head_opt == Some(challenger) {
        return Ok(SectActionResult::err("already_head", "already sect head"));
    }
    let skey = standing_key(sect_id, challenger);
    let Some(head) = head_opt else {
        if let Some(rec) = db.standing.get_mut(&skey) {
            rec.contribution = (rec.contribution - cfg.trial_cost).max(0.0);
        }
        let _ = force_succession_with_cfg(
            db,
            sect_id,
            Some(challenger),
            "claim_vacant",
            year,
            season,
            cfg,
        )?;
        return Ok(SectActionResult::ok("claimed_vacant"));
    };
    if run_duel(db, challenger, head) {
        if let Some(rec) = db.standing.get_mut(&skey) {
            rec.contribution = (rec.contribution - cfg.trial_cost).max(0.0);
        }
        let _ = force_succession_with_cfg(
            db,
            sect_id,
            Some(challenger),
            "challenge",
            year,
            season,
            cfg,
        )?;
        Ok(SectActionResult::ok("won_seat"))
    } else {
        let loss_cost = gmath::round(cfg.trial_cost * cfg.fail_contribution_share);
        if let Some(rec) = db.standing.get_mut(&skey) {
            rec.contribution = (rec.contribution - loss_cost).max(0.0);
            rec.standing = (rec.standing + cfg.fail_standing_penalty).clamp(-100.0, 100.0);
            rec.extras.insert(
                "head_trial_cd_until".to_owned(),
                Value::from(abs_s + cfg.loss_cd_seasons),
            );
        }
        // Clear pending head succession opportunity on defeat ONLY if owned by `challenger` (`RC3B-P3-08`).
        let ch_s = challenger.to_string();
        if let Some(s) = db.sects.get_mut(sect_id) {
            let owns_opp = s
                .extras
                .get("pending_head_succession")
                .and_then(Value::as_object)
                .is_some_and(|opp| {
                    opp.get("player_id")
                        .and_then(Value::as_str)
                        .filter(|p| !p.is_empty())
                        .is_none_or(|p| p == ch_s)
                });
            if owns_opp {
                s.extras.shift_remove("pending_head_succession");
            }
        }
        Ok(SectActionResult::err(
            "lost_challenge",
            "lost challenge for sect head",
        ))
    }
}

/// Claims a vacant sect head seat or an open Rule 28 head-succession window (`RC6-03-P1-15`).
pub fn claim_sect_succession(
    db: &mut WorldDb,
    sect_id: SectId,
    claimant: PersonId,
    year: i32,
    season: u32,
) -> SimResult<SectActionResult> {
    let cfg = current_cfg();
    claim_sect_succession_with_cfg(db, sect_id, claimant, year, season, &cfg)
}

/// Claims a vacant seat or open Rule 28 head-succession window with an explicit [`SuccessionConfig`].
pub fn claim_sect_succession_with_cfg(
    db: &mut WorldDb,
    sect_id: SectId,
    claimant: PersonId,
    year: i32,
    season: u32,
    cfg: &SuccessionConfig,
) -> SimResult<SectActionResult> {
    let Some(sect_status) = db.sects.get(sect_id).map(|s| s.status.clone()) else {
        return Err(SimError::NotFound {
            kind: "sect",
            id: sect_id.to_string(),
        });
    };
    if sect_status.as_deref() != Some("active") {
        return Ok(SectActionResult::err("sect_inactive", "sect is not active"));
    }
    let sid_s = sect_id.to_string();
    let Some(c_rec) = db.people.get(claimant) else {
        return Ok(SectActionResult::err(
            "invalid_claimant",
            "unknown claimant",
        ));
    };
    if !c_rec.alive || c_rec.is_beast {
        return Ok(SectActionResult::err(
            "invalid_claimant",
            "claimant must be a living cultivator",
        ));
    }
    let abs_s = abs_season_of(year, season);
    let cand_s = claimant.to_string();
    let has_valid_open_opp = db
        .sects
        .get(sect_id)
        .and_then(|s| s.extras.get("pending_head_succession"))
        .and_then(Value::as_object)
        .is_some_and(|opp| {
            let status_ok = opp.get("status").and_then(Value::as_str) == Some("open");
            let player_ok = opp
                .get("player_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .is_none_or(|pid_s| pid_s == cand_s);
            let exp = opp
                .get("expires_season")
                .and_then(Value::as_i64)
                .unwrap_or(-1);
            status_ok && player_ok && (exp < 0 || abs_s <= exp)
        });
    let head_alive = db
        .sects
        .get(sect_id)
        .and_then(|s| s.leader_id.as_deref())
        .and_then(|h| h.parse::<PersonId>().ok())
        .is_some_and(|hid| {
            db.people.get(hid).is_some_and(|p| {
                p.alive && !p.is_beast && p.sect_id.as_deref() == Some(sid_s.as_str())
            })
        });
    // Allow player claim during an open Rule 28 window even while an interim contender holds the seat
    // (`RC6-03-P1-15`), eliminating the `force_succession -> seat_occupied` deadlock.
    if head_alive && !has_valid_open_opp {
        return Ok(SectActionResult::err("seat_occupied", "seat is occupied"));
    }
    if let Some(fail) = check_rule28_gates(db, sect_id, claimant, abs_s, true, cfg) {
        return Ok(fail);
    }
    let skey = standing_key(sect_id, claimant);
    if let Some(rec) = db.standing.get_mut(&skey) {
        rec.contribution = (rec.contribution - cfg.trial_cost).max(0.0);
    }
    let _ = force_succession_with_cfg(
        db,
        sect_id,
        Some(claimant),
        "succession_claim",
        year,
        season,
        cfg,
    )?;
    Ok(SectActionResult::ok("claimed"))
}
