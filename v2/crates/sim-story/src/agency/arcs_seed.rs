//! Emergent arc seeding, Formula D slot calculation, live-actor guards, and pair cooldowns
//! extracted from `agency::arcs_store` (`RC16-4B-P1-08`, `RC16-4B-P2-14`).

use serde_json::{Map, Value};
use sim_core::{GodotPcg32, PersonId};
use sim_data::DataVal;
use sim_state::WorldDb;
use sim_world::tick_ctx::{ActorClaims, TickCtx};

use super::{ARC_FAMILIES, ArcRecord, CLAIM_OWNER, arcs_climax, is_protected_close_bond_pair};
use crate::agency::tier_cadence::{STATE_IDLE, STATE_IN_ARC};

/// Returns `true` when `pid` is currently a living, non-player, non-beast NPC (`RC16-4B-P1-08`).
#[must_use]
pub(super) fn is_live_npc_actor(db: &WorldDb, pid: PersonId) -> bool {
    db.people
        .get(pid)
        .is_some_and(|p| p.alive && !p.is_player && !p.is_beast)
}

/// Canonical order-independent cooldown key `"{min_pid}|{max_pid}"` (`RC16-4B-P2-14`).
#[must_use]
pub(super) fn pair_cooldown_key(a: PersonId, b: PersonId) -> String {
    let (lo, hi) = if a.cmp_numeric(b).is_le() {
        (a, b)
    } else {
        (b, a)
    };
    format!("{lo}|{hi}")
}

/// Configured `pair_arc_cooldown_seasons` from `npc_emergent_arcs.json` (default `40`).
#[must_use]
pub(super) fn pair_cooldown_seasons() -> i64 {
    crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.npc_emergent_arcs
                .config
                .get("pair_arc_cooldown_seasons")
                .and_then(DataVal::as_i64)
        })
        .unwrap_or(40)
        .max(1)
}

/// Returns `true` when `(a, b)` is still inside `w_npc_arcs["pair_cooldowns"]` at `abs_season`.
#[must_use]
pub(super) fn is_pair_on_cooldown(db: &WorldDb, a: PersonId, b: PersonId, abs_season: i64) -> bool {
    let Some(cd_map) = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("pair_cooldowns"))
        .and_then(Value::as_object)
    else {
        return false;
    };
    let k1 = format!("{a}|{b}");
    let k2 = format!("{b}|{a}");
    let read_until = |k: &str| {
        cd_map.get(k).and_then(|v| {
            v.as_i64()
                .or_else(|| v.as_f64().filter(|f| f.is_finite()).map(|f| f as i64))
        })
    };
    read_until(&k1).is_some_and(|u| u > abs_season)
        || (k2 != k1 && read_until(&k2).is_some_and(|u| u > abs_season))
}

/// Formula D organic arc slot budget matching `npc_arc_engine.gd:197-210` (`RC16-4B-P2-14`):
/// warmup triggers while `eff_active < arc_band_min - 5`, forced arcs admitted in the same
/// season count against `effective_cap`, and organic seeding targets `min(arc_target, arc_hard_max)`.
#[must_use]
pub(super) fn compute_arc_slots_open(
    eff_active: usize,
    forced_admitted: usize,
    arc_hard_max: usize,
    max_new: usize,
    warmup_cap: usize,
) -> usize {
    if arc_hard_max == 0 {
        return 0;
    }
    let (arc_band_min, arc_target) =
        crate::data_cache::get_cached_story_data().map_or((60, 70), |c| {
            let bmin = c
                .npc_emergent_arcs
                .config
                .get("arc_band_min")
                .and_then(DataVal::as_i64)
                .map_or(60, |v| v.clamp(1, 256) as usize);
            let tgt = c
                .npc_emergent_arcs
                .config
                .get("arc_target")
                .and_then(DataVal::as_i64)
                .map_or(70, |v| v.clamp(1, 256) as usize);
            (bmin, tgt)
        });
    let effective_cap = if eff_active < arc_band_min.saturating_sub(5) {
        warmup_cap.max(max_new)
    } else {
        max_new
    };
    let room = arc_target.min(arc_hard_max).saturating_sub(eff_active);
    let cap_room = effective_cap.saturating_sub(forced_admitted);
    room.min(cap_room)
}

/// Prefers co-located -> same-region -> tied -> fallback partners via keyed RNG (`RC6-04-P3-13`).
pub(super) fn pick_forced_arc_partner(
    db: &WorldDb,
    pa: PersonId,
    fam: &str,
    pool: &[PersonId],
    claims: &ActorClaims,
    ctx: &TickCtx,
) -> Option<PersonId> {
    if !is_live_npc_actor(db, pa) {
        return None;
    }
    let pa_loc = db.people.get(pa).and_then(|p| p.location_id.as_deref());
    let pa_reg = pa_loc
        .and_then(crate::data_cache::parse_place_id_any)
        .and_then(|id| db.places.get(id))
        .and_then(|pl| pl.region_id.as_deref());
    let (mut coloc, mut same_reg, mut tied, mut fallback) =
        (Vec::new(), Vec::new(), Vec::new(), Vec::new());
    for &pid in pool {
        if pid == pa
            || !is_live_npc_actor(db, pid)
            || claims.is_claimed(pid, None)
            || is_protected_close_bond_pair(db, pa, pid)
        {
            continue;
        }
        // `RC4B-P2-10`: enforce marriage eligibility on forced `forbidden_bond` arcs too.
        if fam == "forbidden_bond"
            && !crate::cast_life::marriages::can_pair_marry_ex(db, pa, pid, ctx.player_id, false)
        {
            continue;
        }
        let p_loc = db.people.get(pid).and_then(|p| p.location_id.as_deref());
        if pa_loc.is_some_and(|l| !l.is_empty() && p_loc == Some(l)) {
            coloc.push(pid);
            continue;
        }
        let p_reg = p_loc
            .and_then(crate::data_cache::parse_place_id_any)
            .and_then(|id| db.places.get(id))
            .and_then(|pl| pl.region_id.as_deref());
        if pa_reg.is_some_and(|r| !r.is_empty() && p_reg == Some(r)) {
            same_reg.push(pid);
            continue;
        }
        if db.tie_by_pair(pa, pid).is_some() {
            tied.push(pid);
            continue;
        }
        fallback.push(pid);
    }
    let chosen = if !coloc.is_empty() {
        coloc
    } else if !same_reg.is_empty() {
        same_reg
    } else if !tied.is_empty() {
        tied
    } else {
        fallback
    };
    if chosen.is_empty() {
        return None;
    }
    let mut lrng = GodotPcg32::keyed(
        ctx.seed,
        &format!(
            "arc_forced_partner:{}:{}:{}",
            ctx.abs_season,
            pa.as_u32(),
            fam
        ),
    );
    Some(chosen[lrng.rand_bounded(chosen.len() as u32) as usize])
}

/// Selects one organic arc pair from `pool`, enforcing live-actor status, claim freedom,
/// close-bond protection, pair cooldowns (`RC16-4B-P2-14`), and family constraints.
pub(super) fn pick_new_arc_pair_from_pool(
    db: &WorldDb,
    pool: &mut [PersonId],
    claims: &ActorClaims,
    ctx: &TickCtx,
    seed_idx: usize,
) -> Option<(PersonId, PersonId, &'static str)> {
    if pool.len() < 2 {
        return None;
    }
    if !pool.is_sorted_by(|a, b| a.cmp_numeric(*b).is_le()) {
        pool.sort_by(|a, b| a.cmp_numeric(*b));
    }
    let mut lrng = GodotPcg32::keyed(
        ctx.seed,
        &format!("arc_seed:{}:{}:{}", ctx.year, ctx.season, seed_idx),
    );
    let fam = ARC_FAMILIES[lrng.rand_bounded(ARC_FAMILIES.len() as u32) as usize];
    for _ in 0..16 {
        let i = lrng.rand_bounded(pool.len() as u32) as usize;
        let j = lrng.rand_bounded(pool.len() as u32) as usize;
        if i == j {
            continue;
        }
        let (a, b) = (pool[i], pool[j]);
        if !is_live_npc_actor(db, a)
            || !is_live_npc_actor(db, b)
            || claims.is_claimed(a, None)
            || claims.is_claimed(b, None)
        {
            continue;
        }
        if is_pair_on_cooldown(db, a, b, ctx.abs_season) {
            continue;
        }
        if is_protected_close_bond_pair(db, a, b) {
            continue;
        }
        if !pair_matches_family_filters(db, a, b, fam, ctx.player_id) {
            continue;
        }
        return Some((a, b, fam));
    }
    None
}

/// Evaluates per-family partner constraints from `npc_emergent_arcs.json` (`RC4B-P2-25`).
pub(super) fn pair_matches_family_filters(
    db: &WorldDb,
    a: PersonId,
    b: PersonId,
    fam: &str,
    player_id: Option<PersonId>,
) -> bool {
    let (Some(pa), Some(pb)) = (db.people.get(a), db.people.get(b)) else {
        return false;
    };
    if !pa.alive || pa.is_player || pa.is_beast || !pb.alive || pb.is_player || pb.is_beast {
        return false;
    }
    let (min_realm, allows_same_sect, requires_hostility, is_romance, prefers_sect) =
        if let Some(cached) = crate::data_cache::get_cached_story_data()
            && let Some(fdef) = cached.npc_emergent_arcs.families.get_by_key(fam)
        {
            (
                i64::from(fdef.min_realm),
                fdef.allows_same_sect,
                fdef.requires_tie_or_hostility.unwrap_or(false),
                fdef.is_romance || fdef.respects_celibate,
                fdef.prefers_sect_member,
            )
        } else {
            match fam {
                "forbidden_bond" => (0, None, false, true, false),
                "relic_scramble" => (1, None, false, false, false),
                "sect_schism" => (1, None, false, false, true),
                _ => (0, None, false, false, false),
            }
        };
    if pa.realm_index < min_realm || pb.realm_index < min_realm {
        return false;
    }
    if is_romance && !crate::cast_life::marriages::can_pair_marry_ex(db, a, b, player_id, false) {
        return false;
    }
    let sa = pa.sect_id.as_deref().unwrap_or("");
    let sb = pb.sect_id.as_deref().unwrap_or("");
    if allows_same_sect == Some(false) && !sa.is_empty() && sa == sb {
        return false;
    }
    if prefers_sect && (sa.is_empty() || sb.is_empty()) {
        return false;
    }
    if requires_hostility {
        let has_tie = db.tie_by_pair(a, b).is_some();
        let at_war = !sa.is_empty()
            && !sb.is_empty()
            && sa != sb
            && pa
                .parsed_sect_id()
                .and_then(|sid| db.sects.get(sid))
                .and_then(|s| s.relation.as_ref())
                .and_then(Value::as_object)
                .and_then(|r| r.get(sb))
                .and_then(Value::as_str)
                == Some("war");
        if !has_tie && !at_war {
            return false;
        }
    }
    true
}

pub(super) fn try_seed_arc_pair(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    (pa, pb): (PersonId, PersonId),
    (arc_id, family): (String, String),
    (ctx, claim_until): (&TickCtx, i64),
    claim_writes: &mut Vec<(String, String, i64)>,
) -> Option<ArcRecord> {
    if !is_live_npc_actor(db, pa) || !is_live_npc_actor(db, pb) {
        return None;
    }
    if !claims.try_claim(pa, &arc_id, claim_until) {
        return None;
    }
    if !claims.try_claim(pb, &arc_id, claim_until) {
        claims.release(pa, Some(&arc_id));
        return None;
    }
    let variant_id = arcs_climax::pick_variant_id_for_family(&family, ctx.seed, &arc_id);
    let beat1 = arcs_climax::stage_beat_spec(&family, &variant_id, 1);
    arcs_climax::apply_stage1_seed_beat(db, pa, pb, &family, &arc_id, &beat1, ctx);
    set_agent_arc_id(db, pa, Some(&arc_id));
    set_agent_arc_id(db, pb, Some(&arc_id));
    claim_writes.push((pa.to_string(), arc_id.clone(), claim_until));
    claim_writes.push((pb.to_string(), arc_id.clone(), claim_until));
    Some(ArcRecord {
        id: arc_id,
        family,
        variant_id,
        state: "SEEDED".to_owned(),
        lead_a: pa.to_string(),
        lead_b: pb.to_string(),
        stage: 1,
        stage_started_season: ctx.abs_season,
        next_eligible_season: Some(ctx.abs_season + beat1.cooldown_seasons),
    })
}

pub(super) fn renew_active_arc_pair(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    (pa, pb): (PersonId, PersonId),
    arc_id: &str,
    (abs_season, renewed_until): (i64, i64),
    claim_writes: &mut Vec<(String, String, i64)>,
) {
    for p in [pa, pb] {
        // `RC16-4B-P1-09`: renew ONLY if unclaimed/expired or already owned by this arc.
        let mem_ok = claims.owner_of_at(p, abs_season).is_none()
            || claims.owner_of_at(p, abs_season) == Some(arc_id);
        let p_str = p.to_string();
        let db_ok = db
            .world
            .w_npc_arcs
            .as_ref()
            .and_then(|m| m.get("actor_claims"))
            .and_then(Value::as_object)
            .and_then(|ac| ac.get(&p_str))
            .is_none_or(|entry| {
                let until = entry
                    .get("until_season")
                    .and_then(Value::as_i64)
                    .unwrap_or(-1);
                if until < abs_season {
                    return true;
                }
                let cur_ref = entry.get("ref_id").and_then(Value::as_str).unwrap_or("");
                let cur_owner = entry.get("owner").and_then(Value::as_str).unwrap_or("");
                cur_ref == arc_id || (cur_ref.is_empty() && cur_owner == CLAIM_OWNER)
            });
        if mem_ok && db_ok {
            set_agent_arc_id(db, p, Some(arc_id));
            claims.upsert_from_db(p, arc_id, renewed_until);
            claim_writes.push((p_str, arc_id.to_owned(), renewed_until));
        }
    }
}

pub(super) fn release_arc_pair(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    pa: PersonId,
    pb: PersonId,
    arc_id: &str,
    claim_clears: &mut Vec<(String, String)>,
) {
    for p in [pa, pb] {
        claims.release(p, Some(arc_id));
        set_agent_arc_id(db, p, None);
        claim_clears.push((p.to_string(), arc_id.to_owned()));
    }
}

pub(super) fn set_agent_arc_id(db: &mut WorldDb, pid: PersonId, arc_id: Option<&str>) {
    let Some(p) = db.people.get_mut(pid) else {
        return;
    };
    match arc_id {
        Some(id) => {
            let ag = p.agent.get_or_insert_with(|| Value::Object(Map::new()));
            if let Some(obj) = ag.as_object_mut() {
                obj.insert("arc_id".to_owned(), Value::String(id.to_owned()));
                obj.insert("state".to_owned(), Value::String(STATE_IN_ARC.to_owned()));
            }
        }
        None => {
            if let Some(obj) = p.agent.as_mut().and_then(Value::as_object_mut) {
                obj.remove("arc_id");
                if obj.get("state").and_then(Value::as_str) == Some(STATE_IN_ARC) {
                    obj.insert("state".to_owned(), Value::String(STATE_IDLE.to_owned()));
                }
            }
        }
    }
}
