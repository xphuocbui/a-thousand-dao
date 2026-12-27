//! Actor resolution, legacy fallback roles, and royal-marriage eligibility checks
//! extracted from `scripted::mod` so every file stays well below 780 LOC.

use serde_json::Value;
use sim_core::{OrdMap, PersonId, SectId};
use sim_state::WorldDb;
use sim_world::tick_ctx::ActorClaims;

use super::ScriptedBranch;
use super::ScriptedEventDef;
use super::mutations;

pub(super) enum ActorResolution {
    Ready(
        Vec<PersonId>,
        OrdMap<String, PersonId>,
        bool,
        String,
        String,
    ),
    Busy,
    MissingOrDead,
}

fn is_actor_claimed_any(
    db: &WorldDb,
    claims: &ActorClaims,
    pid: PersonId,
    owner: &str,
    abs_season: i64,
) -> bool {
    crate::events::validator::is_actor_claimed_synced(db, claims, pid, Some(owner), abs_season)
}

fn effective_fallback_rank(p: &sim_data::PersonRecord) -> &str {
    p.authored_rank
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| p.sect_rank.as_deref().filter(|s| !s.is_empty()))
        .unwrap_or("")
}

fn find_live_required(db: &WorldDb, key: &str) -> Option<PersonId> {
    if let Ok(pid) = key.parse::<PersonId>() {
        return db.people.get(pid).filter(|p| p.alive).map(|_| pid);
    }
    db.living().iter().copied().find(|&pid| {
        db.people
            .get(pid)
            .is_some_and(|p| p.alive && p.cast_key.as_deref() == Some(key))
    })
}

pub(super) fn resolve_required_actors(
    db: &WorldDb,
    def: &ScriptedEventDef,
    claims: &ActorClaims,
    owner: &str,
    abs_season: i64,
) -> ActorResolution {
    let mut actors = Vec::with_capacity(def.required_cast.len().max(1));
    let mut actor_map = OrdMap::new();
    let mut any_busy = false;
    let mut is_legacy = false;
    let mut orig_name = String::new();
    let mut fb_name = String::new();
    let ev_sect = (!def.sect.is_empty())
        .then(|| mutations::find_sect_by_key(db, &def.sect))
        .flatten();

    // Two-pass resolution (`RC4A-P2-14` / `scripted_world_events.gd:490-545`):
    // Pass 1 reserves all living required cast IDs so Pass 2 fallbacks never collide with them.
    let mut live_by_key: OrdMap<&str, PersonId> = OrdMap::new();
    let mut reserved: Vec<PersonId> = Vec::with_capacity(def.required_cast.len());
    for key in &def.required_cast {
        if let Some(pid) = find_live_required(db, key) {
            live_by_key.insert(key.as_str(), pid);
            if !reserved.contains(&pid) {
                reserved.push(pid);
            }
        }
    }

    let mut resolve_one =
        |key: &str, prebound: Option<PersonId>, required: bool, busy: &mut bool| -> Option<bool> {
            let live_match = prebound.or_else(|| find_live_required(db, key));
            let found = match live_match {
                Some(pid) => Some(pid),
                None if !def.fallback_actors.is_empty() => {
                    let dead_rec = db
                        .people
                        .iter()
                        .map(|(_, p)| p)
                        .find(|p| p.id == key || p.cast_key.as_deref() == Some(key));
                    let dead_id = dead_rec.map(|p| p.id.as_str()).unwrap_or("");
                    let sect_id = dead_rec
                        .and_then(sim_data::PersonRecord::parsed_sect_id)
                        .or(ev_sect);
                    let mut used_and_reserved = reserved.clone();
                    for &a in &actors {
                        if !used_and_reserved.contains(&a) {
                            used_and_reserved.push(a);
                        }
                    }
                    let fb = find_fallback_actor(
                        db,
                        &FallbackQuery {
                            dead_id,
                            sect_id,
                            roles: &def.fallback_actors,
                            used: &used_and_reserved,
                            claims,
                            owner,
                            abs_season,
                        },
                    );
                    if let Some(fb_pid) = fb {
                        is_legacy = true;
                        if orig_name.is_empty() {
                            orig_name = dead_rec.map_or_else(|| key.to_owned(), |p| p.name.clone());
                        }
                        if fb_name.is_empty() {
                            fb_name = db
                                .people
                                .get(fb_pid)
                                .map_or_else(|| fb_pid.to_string(), |p| p.name.clone());
                        }
                    }
                    fb
                }
                None => None,
            };
            let Some(found) = found else {
                return if required { None } else { Some(false) };
            };
            if is_actor_claimed_any(db, claims, found, owner, abs_season) {
                *busy = true;
            } else {
                actors.push(found);
                actor_map.insert(key.to_owned(), found);
            }
            Some(true)
        };
    for key in &def.required_cast {
        let pre = live_by_key.get(key.as_str()).copied();
        if resolve_one(key, pre, true, &mut any_busy).is_none() {
            return ActorResolution::MissingOrDead;
        }
    }
    if any_busy {
        return ActorResolution::Busy;
    }
    // Match v1 `scripted_world_events.gd:497-500`: optional-cast `def.cast_key` legacy fallback
    // whenever `requires_alive` is empty (87 live events rely on this binding).
    if def.required_cast.is_empty() && !def.cast_key.is_empty() {
        let _ = resolve_one(&def.cast_key, None, false, &mut any_busy);
        if any_busy {
            return ActorResolution::Busy;
        }
    } else if !def.cast_key.is_empty()
        && !actor_map.contains_key(&def.cast_key)
        && let Some(pid) = mutations::find_person_by_key(db, &def.cast_key)
        && !is_actor_claimed_any(db, claims, pid, owner, abs_season)
    {
        actor_map.insert(def.cast_key.clone(), pid);
    }
    ActorResolution::Ready(actors, actor_map, is_legacy, orig_name, fb_name)
}

pub(super) fn branch_marriages_eligible(
    db: &WorldDb,
    branch: &ScriptedBranch,
    actor_map: &OrdMap<String, PersonId>,
    claims: &ActorClaims,
    claim_ref: &str,
    abs_season: i64,
) -> bool {
    let mut reserved_spouses: Vec<PersonId> = Vec::new();
    let mut pair_ok = |a_k: &str, b_k: &str, allow_vow: bool, guard_player: bool| -> bool {
        let resolve = |k: &str| {
            actor_map
                .get(k)
                .copied()
                .filter(|id| db.people.get(*id).is_some_and(|p| p.alive))
                .or_else(|| mutations::find_person_by_key(db, k))
        };
        let (Some(pa), Some(pb)) = (resolve(a_k), resolve(b_k)) else {
            return false;
        };
        if pa == pb || reserved_spouses.contains(&pa) || reserved_spouses.contains(&pb) {
            return false;
        }
        if is_actor_claimed_any(db, claims, pa, claim_ref, abs_season)
            || is_actor_claimed_any(db, claims, pb, claim_ref, abs_season)
        {
            return false;
        }
        let player_id = guard_player.then(|| db.ledger.player_id()).flatten();
        if !crate::cast_life::marriages::can_pair_marry_ex(db, pa, pb, player_id, allow_vow) {
            return false;
        }
        reserved_spouses.push(pa);
        reserved_spouses.push(pb);
        true
    };
    if let Some(val) = branch.mutations.get("royal_marriage") {
        let items: Vec<&Value> = val
            .as_array()
            .map(|a| a.iter().collect())
            .unwrap_or_else(|| vec![val]);
        for rm in items {
            let sa_k = rm.get("spouse_a").and_then(Value::as_str).unwrap_or("");
            let sb_k = rm.get("spouse_b").and_then(Value::as_str).unwrap_or("");
            let allow_vow = rm
                .get("allow_vow_break")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let guard_player = rm
                .get("respect_player_guardrail")
                .and_then(Value::as_bool)
                .unwrap_or(true);
            if !pair_ok(sa_k, sb_k, allow_vow, guard_player) {
                return false;
            }
        }
    }
    if let Some(ties) = branch.mutations.get("ties_add").and_then(Value::as_array) {
        for t in ties {
            if t.get("kind")
                .and_then(Value::as_str)
                .map(|k| k.strip_prefix("pin_").unwrap_or(k))
                == Some("dao_lu")
            {
                let a_k = t.get("a").and_then(Value::as_str).unwrap_or("");
                let b_k = t.get("b").and_then(Value::as_str).unwrap_or("");
                let allow_vow = t
                    .get("allow_vow_break")
                    .and_then(Value::as_bool)
                    .unwrap_or(false);
                if !pair_ok(a_k, b_k, allow_vow, true) {
                    return false;
                }
            }
        }
    }
    true
}

pub(super) struct FallbackQuery<'a> {
    pub(super) dead_id: &'a str,
    pub(super) sect_id: Option<SectId>,
    pub(super) roles: &'a [String],
    pub(super) used: &'a [PersonId],
    pub(super) claims: &'a ActorClaims,
    pub(super) owner: &'a str,
    pub(super) abs_season: i64,
}

pub(super) fn find_fallback_actor(db: &WorldDb, q: &FallbackQuery<'_>) -> Option<PersonId> {
    let FallbackQuery {
        dead_id,
        sect_id,
        roles,
        used,
        claims,
        owner,
        abs_season,
    } = *q;
    let pick_free = |mut cands: Vec<PersonId>| -> Option<PersonId> {
        cands.retain(|pid| {
            !used.contains(pid)
                && !is_actor_claimed_any(db, claims, *pid, owner, abs_season)
                && db
                    .people
                    .get(*pid)
                    .is_some_and(|p| p.alive && !p.is_player && !p.is_beast)
        });
        cands.sort_by(|a, b| {
            let rk = |pid: PersonId| {
                db.people
                    .get(pid)
                    .map(effective_fallback_rank)
                    .filter(|s| !s.is_empty())
                    .map_or(0, sim_world::sects::members::rank_order)
            };
            let ra = db.people.get(*a).map_or(0, |p| p.realm_index);
            let rb = db.people.get(*b).map_or(0, |p| p.realm_index);
            rk(*b)
                .cmp(&rk(*a))
                .then_with(|| rb.cmp(&ra))
                .then_with(|| a.cmp_numeric(*b))
        });
        cands.into_iter().next()
    };
    for (idx, role) in roles.iter().enumerate() {
        let has_later_elder =
            role == "sect_successor" && roles[idx + 1..].iter().any(|r| r == "elder");
        let hit = match role.as_str() {
            "disciple" => pick_free(
                db.living()
                    .iter()
                    .copied()
                    .filter(|&pid| {
                        !dead_id.is_empty()
                            && db
                                .people
                                .get(pid)
                                .is_some_and(|p| p.master_id.as_deref() == Some(dead_id))
                    })
                    .collect(),
            ),
            "widow" | "spouse" | "dao_lu" => {
                let mut sp_cands = Vec::new();
                if let Ok(did) = dead_id.parse::<PersonId>() {
                    if let Some(sp) = db
                        .people
                        .get(did)
                        .and_then(|p| p.spouse_id.as_deref())
                        .and_then(|sp| sp.parse::<PersonId>().ok())
                    {
                        sp_cands.push(sp);
                    }
                    if let Some(dl) = sim_world::ties::ties_ops::dao_lu_of(db, did) {
                        sp_cands.push(dl);
                    }
                }
                if !dead_id.is_empty() {
                    let id_matches = |v: &Value| {
                        v.as_str() == Some(dead_id)
                            || v.get("id").and_then(Value::as_str) == Some(dead_id)
                    };
                    for &pid in db.living() {
                        if let Some(p) = db.people.get(pid) {
                            let ls_hit = p.late_spouse.as_ref().is_some_and(id_matches);
                            let ldl_hit = p.late_dao_lu.as_ref().is_some_and(id_matches);
                            let ps_hit = p.past_spouses.iter().any(id_matches);
                            if (ls_hit || ldl_hit || ps_hit) && !sp_cands.contains(&pid) {
                                sp_cands.push(pid);
                            }
                        }
                    }
                }
                pick_free(sp_cands)
            }
            "sect_successor" => sect_id.and_then(|sid| {
                let mut heads: Vec<PersonId> = db
                    .by_sect(sid)
                    .iter()
                    .copied()
                    .filter(|&pid| {
                        db.people
                            .get(pid)
                            .is_some_and(|p| effective_fallback_rank(p) == "tong_chu")
                    })
                    .collect();
                if let Some(lid) = db
                    .sects
                    .get(sid)
                    .and_then(|s| s.leader_id.as_deref())
                    .and_then(|l| l.parse::<PersonId>().ok())
                    && !heads.contains(&lid)
                {
                    heads.push(lid);
                }
                pick_free(heads).or_else(|| {
                    if has_later_elder {
                        None
                    } else {
                        pick_free(db.by_sect(sid).to_vec())
                    }
                })
            }),
            "elder" => sect_id.and_then(|sid| {
                let elders: Vec<PersonId> = db
                    .by_sect(sid)
                    .iter()
                    .copied()
                    .filter(|&pid| {
                        db.people.get(pid).is_some_and(|p| {
                            matches!(
                                effective_fallback_rank(p),
                                "thai_thuong"
                                    | "retired_head"
                                    | "truong_lao"
                                    | "khach_khanh"
                                    | "chan_truyen"
                                    | "chap_su"
                            )
                        })
                    })
                    .collect();
                pick_free(elders).or_else(|| pick_free(db.by_sect(sid).to_vec()))
            }),
            _ => None,
        };
        if hit.is_some() {
            return hit;
        }
    }
    None
}
