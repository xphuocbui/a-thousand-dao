//! Claim synchronization (`ActorClaims` + `w_npc_arcs["actor_claims"]`), forced-cycle drain,
//! and deterministic candidate selection for `evergreen` (`RC4B-P1-13`, `RC4B-P2-19`, `RC4B-P2-20`).

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, SectId, fnv1a_64_str};
use sim_data::{EventFlagRecord, PlaceRecord};
use sim_state::WorldDb;
use sim_world::tick_ctx::ActorClaims;

use super::{
    CLAIM_OWNER, CYCLE_BEAST_TIDE, CYCLE_GRAND_GATHERING, CYCLE_PRODIGY_WAVE, CYCLE_SECRET_REALM,
    PRODIGY_MAX_AGE, PRODIGY_MAX_COUNT,
};

/// Parses canonical `"l<N>"` or legacy `"pl<N>"` place IDs.
pub(super) fn parse_place_id(raw: &str) -> Option<PlaceId> {
    crate::data_cache::parse_place_id_any(raw)
}

/// Returns `true` when `pl` is neither hidden nor explicitly closed (`RC4B-P2-20`).
pub(super) fn is_place_visible_and_open(pl: &PlaceRecord) -> bool {
    !pl.hidden.unwrap_or(false) && pl.open.as_ref().and_then(Value::as_bool) != Some(false)
}

/// Returns `true` when `pid` holds an active non-evergreen claim in either `ActorClaims`
/// or persisted `w_npc_arcs["actor_claims"]` (`IC-W14-M1-03`).
pub(super) fn is_claimed_by_other(
    db: &WorldDb,
    claims: &ActorClaims,
    pid: PersonId,
    abs_season: i64,
) -> bool {
    if claims.is_claimed(pid, Some(CLAIM_OWNER)) {
        return true;
    }
    let pid_s = pid.to_string();
    db.world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(Value::as_object)
        .and_then(|ac| ac.get(&pid_s))
        .and_then(Value::as_object)
        .is_some_and(|entry| {
            let until = entry
                .get("until_season")
                .and_then(Value::as_i64)
                .unwrap_or(-1);
            let owner = entry.get("owner").and_then(Value::as_str).unwrap_or("");
            until >= abs_season && !owner.is_empty() && owner != CLAIM_OWNER
        })
}

/// Claims `pid` in BOTH `ActorClaims` and persisted `w_npc_arcs["actor_claims"]` with
/// `owner: "evergreen", ref_id: "evergreen"` (`IC-W14-M1-03`, `RC4B-P1-13`, `RC4B-P2-19`).
pub(super) fn claim_evergreen_actor(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    pid: PersonId,
    until_season: i64,
) -> bool {
    if !claims.try_claim(pid, CLAIM_OWNER, until_season) {
        return false;
    }
    let arcs = db.world.w_npc_arcs.get_or_insert_with(OrdMap::new);
    if !matches!(arcs.get("actor_claims"), Some(Value::Object(_))) {
        arcs.insert(
            "actor_claims".to_owned(),
            Value::Object(serde_json::Map::new()),
        );
    }
    if let Some(Value::Object(ac)) = arcs.get_mut("actor_claims") {
        ac.insert(
            pid.to_string(),
            json!({
                "owner": CLAIM_OWNER,
                "ref_id": CLAIM_OWNER,
                "until_season": until_season,
            }),
        );
    }
    true
}

/// Releases an evergreen claim on `pid` from BOTH `ActorClaims` and `w_npc_arcs["actor_claims"]`.
pub(super) fn release_evergreen_actor(db: &mut WorldDb, claims: &mut ActorClaims, pid: PersonId) {
    claims.release(pid, Some(CLAIM_OWNER));
    release_evergreen_actor_db_only(db, pid);
}

/// Releases an evergreen-owned entry on `pid` from persisted `w_npc_arcs["actor_claims"]`.
pub(super) fn release_evergreen_actor_db_only(db: &mut WorldDb, pid: PersonId) {
    let pid_s = pid.to_string();
    if let Some(arcs) = db.world.w_npc_arcs.as_mut()
        && let Some(Value::Object(ac)) = arcs.get_mut("actor_claims")
    {
        let owned_by_eg = ac
            .get(&pid_s)
            .and_then(|v| v.get("owner"))
            .and_then(Value::as_str)
            == Some(CLAIM_OWNER);
        if owned_by_eg {
            ac.remove(&pid_s);
        }
    }
}

pub(super) fn is_evergreen_cycle_id(cid: &str) -> bool {
    matches!(
        cid,
        CYCLE_SECRET_REALM
            | CYCLE_BEAST_TIDE
            | "demonic_incursion"
            | CYCLE_GRAND_GATHERING
            | "sect_tournament"
            | "grand_auction"
            | CYCLE_PRODIGY_WAVE
    )
}

pub(super) fn drain_forced_cycles(db: &mut WorldDb) -> Vec<(String, String)> {
    let Some(ledgers) = db.world.w_world_ledgers.as_mut() else {
        return Vec::new();
    };
    let Some(arr) = ledgers.shift_remove("forced_cycles").and_then(|v| match v {
        Value::Array(a) => Some(a),
        _ => None,
    }) else {
        return Vec::new();
    };
    let mut mine = Vec::new();
    let mut others = Vec::new();
    for v in arr {
        let cid = v.get("cycle_id").and_then(Value::as_str).unwrap_or("");
        if is_evergreen_cycle_id(cid) {
            let reg = v
                .get("region_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            mine.push((cid.to_owned(), reg));
        } else {
            others.push(v);
        }
    }
    if !others.is_empty() {
        ledgers.insert("forced_cycles".to_owned(), Value::Array(others));
    }
    mine
}

pub(super) fn set_world_flag(db: &mut WorldDb, flag: &str, expires: i64) {
    db.event_store.set_flag(EventFlagRecord {
        id: format!("flag:world|{flag}"),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: flag.to_owned(),
        value: Value::Bool(true),
        expires_season: Some(expires),
        ..EventFlagRecord::default()
    });
}

/// Selects a visible, open (`!hidden && open != false`) secret realm place (`RC4B-P2-20`).
pub(super) fn pick_secret_realm_place_id(db: &WorldDb, lrng: &mut GodotPcg32) -> Option<PlaceId> {
    let mut preferred: Vec<_> = db
        .places
        .iter()
        .filter(|(_, pl)| {
            is_place_visible_and_open(pl)
                && (matches!(
                    pl.kind.as_deref().or(pl.place_type.as_deref()),
                    Some(
                        "secret_realm"
                            | "ruin"
                            | "gorge"
                            | "peak"
                            | "forest"
                            | "lake"
                            | "island"
                            | "beast_lair"
                            | "blessed_land"
                    )
                ) || pl.cycle.is_some())
        })
        .map(|(id, _)| id)
        .collect();
    if preferred.is_empty() {
        preferred = db
            .places
            .iter()
            .filter(|(_, pl)| is_place_visible_and_open(pl))
            .map(|(id, _)| id)
            .collect();
    }
    if preferred.is_empty() {
        return None;
    }
    preferred.sort_by(|a, b| a.cmp_numeric(*b));
    let idx = lrng.rand_bounded(preferred.len() as u32) as usize;
    Some(preferred[idx])
}

pub(super) fn pick_tournament_champion(
    db: &WorldDb,
    cycle_contender_ids: &[String],
    lrng: &mut GodotPcg32,
) -> Option<PersonId> {
    let rating_of = |pid: PersonId| -> Option<(f64, PersonId)> {
        let p = db.people.get(pid)?;
        if !p.alive || p.is_beast || p.is_player {
            return None;
        }
        let gear_bonus = db.items_by_owner(&p.id).len() as f64 * 0.15;
        let rating = (p.realm_index as f64) * 10.0
            + (p.stage as f64) * 2.5
            + (p.level as f64) * 0.5
            + gear_bonus;
        Some((rating, pid))
    };
    // Primary pool: active cycle's `contender_ids` (`RC15-4B-P1-11`), strictly excluding players.
    let mut pool: Vec<(f64, PersonId)> = Vec::new();
    for raw in cycle_contender_ids {
        if let Ok(pid) = raw.parse::<PersonId>()
            && !pool.iter().any(|(_, id)| *id == pid)
            && let Some(entry) = rating_of(pid)
        {
            pool.push(entry);
        }
    }
    // Secondary fallback: `w_world_ledgers["tournament_participants"]` (non-player only).
    if pool.is_empty()
        && let Some(parts) = db
            .world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get("tournament_participants"))
            .and_then(Value::as_array)
    {
        for v in parts {
            if let Some(pid) = v.as_str().and_then(|s| s.parse::<PersonId>().ok())
                && !pool.iter().any(|(_, id)| *id == pid)
                && let Some(entry) = rating_of(pid)
            {
                pool.push(entry);
            }
        }
    }
    // Final fallback: top-8 living non-beast non-player cultivators.
    if pool.is_empty() {
        let mut contenders: Vec<(f64, PersonId)> =
            db.living().iter().copied().filter_map(rating_of).collect();
        contenders.sort_by(|a, b| b.0.total_cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
        pool = contenders.into_iter().take(8).collect();
    }
    if pool.is_empty() {
        return None;
    }
    pool.sort_by(|a, b| b.0.total_cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
    let weights: Vec<f64> = pool.iter().map(|(r, _)| (r + 1.0).max(1.0)).collect();
    let total: f64 = weights.iter().sum();
    let roll = f64::from(lrng.randf()) * total;
    let mut acc = 0.0;
    for (i, &w) in weights.iter().enumerate() {
        acc += w;
        if roll <= acc {
            return Some(pool[i].1);
        }
    }
    Some(pool[0].1)
}

/// Selects top generational prodigies by talent score `khi_van + can_cot + realm * 25 + stage * 6`
/// (`evergreen_world_cycles.gd:3068-3118`, `RC4B-P2-19`).
pub(super) fn pick_prodigies(
    db: &WorldDb,
    claims: &ActorClaims,
    seed: u64,
    occ_idx: u32,
    abs_season: i64,
    region_hint: &str,
) -> Vec<PersonId> {
    let mut eligible: Vec<PersonId> = db
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            !is_claimed_by_other(db, claims, pid, abs_season)
                && db.people.get(pid).is_some_and(|p| {
                    let already_cap = p.realm_index >= 4 || (p.realm_index >= 2 && p.stage >= 3);
                    p.alive
                        && !p.is_beast
                        && !p.is_player
                        && p.age <= PRODIGY_MAX_AGE
                        && !already_cap
                        && p.extras.get("evergreen_prodigy").and_then(Value::as_bool) != Some(true)
                        && !p.extras.contains_key("prodigy_wave_year")
                })
        })
        .collect();
    if !region_hint.is_empty() {
        let reg_cands: Vec<PersonId> = eligible
            .iter()
            .copied()
            .filter(|&pid| {
                db.people
                    .get(pid)
                    .and_then(|p| p.location_id.as_deref())
                    .and_then(parse_place_id)
                    .and_then(|pl_id| db.places.get(pl_id))
                    .and_then(|pl| pl.region_id.as_deref())
                    == Some(region_hint)
            })
            .collect();
        if !reg_cands.is_empty() {
            eligible = reg_cands;
        }
    }
    let mut scored: Vec<(f64, u64, PersonId)> = eligible
        .into_iter()
        .filter_map(|pid| {
            let p = db.people.get(pid)?;
            let kv = p
                .thien_phu
                .as_ref()
                .and_then(|tp| tp.get("khi_van"))
                .unwrap_or(50.0);
            let cc = p
                .thien_phu
                .as_ref()
                .and_then(|tp| tp.get("can_cot"))
                .unwrap_or(50.0);
            let sc = kv + cc + (p.realm_index as f64) * 25.0 + (p.stage as f64) * 6.0;
            let tie = fnv1a_64_str(&format!("{seed}:eg_prod:{occ_idx}:{}", p.id)) & 0x3fff_ffff;
            Some((sc, tie, pid))
        })
        .collect();
    scored.sort_by(|a, b| {
        b.0.total_cmp(&a.0)
            .then_with(|| b.1.cmp(&a.1))
            .then_with(|| a.2.cmp_numeric(b.2))
    });
    scored
        .into_iter()
        .take(PRODIGY_MAX_COUNT)
        .map(|(_, _, pid)| pid)
        .collect()
}

pub(super) fn pick_host_sect(
    db: &WorldDb,
    region_hint: &str,
    lrng: &mut GodotPcg32,
) -> Option<SectId> {
    let mut great: Vec<SectId> = db
        .sects
        .iter()
        .filter(|(_, s)| {
            s.status.as_deref().unwrap_or("active") == "active"
                && s.kind.as_deref() == Some("great")
        })
        .map(|(sid, _)| sid)
        .collect();
    if great.is_empty() {
        great = db
            .sects
            .iter()
            .filter(|(_, s)| s.status.as_deref().unwrap_or("active") == "active")
            .map(|(sid, _)| sid)
            .collect();
    }
    if !region_hint.is_empty() {
        let reg_matched: Vec<SectId> = great
            .iter()
            .copied()
            .filter(|&sid| {
                db.sects.get(sid).and_then(|s| s.region_id.as_deref()) == Some(region_hint)
            })
            .collect();
        if !reg_matched.is_empty() {
            great = reg_matched;
        }
    }
    if great.is_empty() {
        return None;
    }
    great.sort_by(|a, b| a.cmp_numeric(*b));
    let idx = lrng.rand_bounded(great.len() as u32) as usize;
    Some(great[idx])
}

pub(super) fn pick_tournament_contenders(
    db: &WorldDb,
    claims: &ActorClaims,
    abs_season: i64,
    max_n: usize,
) -> Vec<PersonId> {
    let mut scored: Vec<(f64, PersonId)> = db
        .living()
        .iter()
        .copied()
        .filter_map(|pid| {
            let p = db.people.get(pid)?;
            if !p.alive || p.is_beast || p.is_player {
                return None;
            }
            if is_claimed_by_other(db, claims, pid, abs_season) {
                return None;
            }
            let gear_bonus = db.items_by_owner(&p.id).len() as f64 * 0.15;
            let rating = (p.realm_index as f64) * 10.0
                + (p.stage as f64) * 2.5
                + (p.level as f64) * 0.5
                + gear_bonus;
            Some((rating, pid))
        })
        .collect();
    scored.sort_by(|a, b| b.0.total_cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
    scored.into_iter().take(max_n).map(|(_, pid)| pid).collect()
}
