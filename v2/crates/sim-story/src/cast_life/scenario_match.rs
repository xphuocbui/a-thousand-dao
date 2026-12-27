//! Scenario actor matching, tie filtering, claim checking, and indexed candidate rotation
//! extracted from `cast_life::scenarios` so every file stays well below 780 LOC.

use serde_json::Value;
use sim_core::{OrdMap, PersonId};
use sim_data::{CastLifeScenarioDef, DataVal, TieRecord};
use sim_state::WorldDb;
use sim_world::tick_ctx::ActorClaims;
use sim_world::ties::ties_ops::{TiesConfig, debt_s, other_endpoint, soft_s};

use crate::story_facts::{fmt_pid_stack, person_has_any_trait};

#[path = "scenario_match_cache.rs"]
mod cache;
pub(super) use cache::SeasonMatchCache;

pub(super) struct ScenarioSearchCtx<'a> {
    pub(super) sc: &'a CastLifeScenarioDef,
    pub(super) cast_index: &'a OrdMap<String, Vec<PersonId>>,
    pub(super) all_cast_sorted: &'a [PersonId],
    pub(super) cache: &'a SeasonMatchCache,
    pub(super) claims: &'a ActorClaims,
    pub(super) abs_season: i64,
    pub(super) pairs_done: &'a [String],
    pub(super) cand_rot: usize,
    pub(super) claim_ref: &'a str,
}

enum TieClause<'a> {
    Pinned(&'a str),
    NotPinned(&'a str),
    MinFriend(f64),
    Debt,
    SoftKind(&'a str),
}

struct ParsedTieSpec<'a> {
    exists_only: bool,
    requires_existing_tie: bool,
    clauses: Vec<TieClause<'a>>,
}

impl<'a> ParsedTieSpec<'a> {
    fn parse(spec: Option<&'a DataVal>) -> Self {
        let raw_spec = match spec {
            Some(DataVal::Bool(true)) => {
                return Self {
                    exists_only: true,
                    requires_existing_tie: true,
                    clauses: Vec::new(),
                };
            }
            Some(DataVal::Str(s)) => s.trim(),
            _ => {
                return Self {
                    exists_only: false,
                    requires_existing_tie: false,
                    clauses: Vec::new(),
                };
            }
        };
        if raw_spec.is_empty() {
            return Self {
                exists_only: false,
                requires_existing_tie: false,
                clauses: Vec::new(),
            };
        }
        let mut clauses = Vec::new();
        let mut requires_existing_tie = false;
        for raw_tok in raw_spec.split(',') {
            let tok = raw_tok.trim();
            if tok.is_empty() {
                continue;
            }
            if let Some(pk) = tok.strip_prefix("pinned:") {
                requires_existing_tie = true;
                clauses.push(TieClause::Pinned(pk));
            } else if let Some(pk) = tok.strip_prefix("not_pinned:") {
                clauses.push(TieClause::NotPinned(pk));
            } else if let Some(rest) = tok.strip_prefix("min_friend:") {
                requires_existing_tie = true;
                clauses.push(TieClause::MinFriend(
                    rest.trim().parse::<f64>().unwrap_or(0.0),
                ));
            } else if tok == "debt" {
                requires_existing_tie = true;
                clauses.push(TieClause::Debt);
            } else {
                requires_existing_tie = true;
                clauses.push(TieClause::SoftKind(tok));
            }
        }
        Self {
            exists_only: false,
            requires_existing_tie,
            clauses,
        }
    }

    fn has_active_constraint(&self) -> bool {
        self.exists_only || !self.clauses.is_empty()
    }

    fn matches_record(
        &self,
        rec: &TieRecord,
        first_pid: PersonId,
        abs_season: i64,
        cfg: &TiesConfig,
    ) -> bool {
        if self.exists_only {
            return true;
        }
        for clause in &self.clauses {
            match *clause {
                TieClause::Pinned(pk) => {
                    let has = rec
                        .pin
                        .as_ref()
                        .and_then(Value::as_object)
                        .is_some_and(|p| {
                            p.get(pk)
                                .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
                        });
                    if !has {
                        return false;
                    }
                }
                TieClause::NotPinned(pk) => {
                    let has = rec
                        .pin
                        .as_ref()
                        .and_then(Value::as_object)
                        .is_some_and(|p| {
                            p.get(pk)
                                .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
                        });
                    if has {
                        return false;
                    }
                }
                TieClause::MinFriend(min_pts) => {
                    let is_fr = rec
                        .soft
                        .as_ref()
                        .and_then(|s| s.get("kind"))
                        .and_then(Value::as_str)
                        == Some("friend");
                    if !is_fr
                        || (soft_s(cfg, rec, first_pid, abs_season) as f64) / 100.0 + 1e-9 < min_pts
                    {
                        return false;
                    }
                }
                TieClause::Debt => {
                    if debt_s(cfg, rec, abs_season) <= 0 {
                        return false;
                    }
                }
                TieClause::SoftKind(want) => {
                    let sk = rec
                        .soft
                        .as_ref()
                        .and_then(|s| s.get("kind"))
                        .and_then(Value::as_str)
                        .unwrap_or("");
                    if sk != want || soft_s(cfg, rec, first_pid, abs_season) <= 0 {
                        return false;
                    }
                }
            }
        }
        true
    }

    fn matches_pair(
        &self,
        db: &WorldDb,
        first_pid: PersonId,
        cand_pid: PersonId,
        abs_season: i64,
        cfg: &TiesConfig,
    ) -> bool {
        if !self.has_active_constraint() {
            return true;
        }
        let Some(rec) = db
            .tie_by_pair(first_pid, cand_pid)
            .and_then(|tid| db.ties.get(tid))
        else {
            return !self.requires_existing_tie;
        };
        self.matches_record(rec, first_pid, abs_season, cfg)
    }
}

struct ParsedSlot<'a> {
    cast_keys: Vec<&'a str>,
    realm_min: i64,
    realm_max: Option<i64>,
    want_sects: Vec<&'a str>,
    traits_any: Vec<&'a str>,
    same_sect: bool,
    different_sect: bool,
    war_side: &'a str,
    tie_spec: ParsedTieSpec<'a>,
}

impl<'a> ParsedSlot<'a> {
    fn parse(slot: &'a DataVal) -> Self {
        let cast_keys = slot
            .get("cast_keys")
            .and_then(DataVal::as_list)
            .map(|l| l.iter().filter_map(DataVal::as_str).collect())
            .unwrap_or_default();
        let want_sects = slot
            .get("sects")
            .and_then(DataVal::as_list)
            .map(|l| l.iter().filter_map(DataVal::as_str).collect())
            .unwrap_or_default();
        let traits_any = slot
            .get("traits_any")
            .and_then(DataVal::as_list)
            .map(|l| l.iter().filter_map(DataVal::as_str).collect())
            .unwrap_or_default();
        Self {
            cast_keys,
            realm_min: slot.get("realm_min").and_then(DataVal::as_i64).unwrap_or(0),
            realm_max: slot.get("realm_max").and_then(DataVal::as_i64),
            want_sects,
            traits_any,
            same_sect: slot
                .get("same_sect")
                .and_then(DataVal::as_bool)
                .unwrap_or(false),
            different_sect: slot
                .get("different_sect")
                .and_then(DataVal::as_bool)
                .unwrap_or(false),
            war_side: slot.get("war_side").and_then(DataVal::as_str).unwrap_or(""),
            tie_spec: ParsedTieSpec::parse(slot.get("tie_to_first")),
        }
    }
}

struct PoolIndex<'db> {
    pids: Vec<PersonId>,
    use_scratch_pos: bool,
    sorted_for_bsearch: bool,
    by_sect: OrdMap<&'db str, Vec<usize>>,
    by_region: OrdMap<u32, Vec<usize>>,
}

struct SearchState<'a, 'db> {
    slots: &'a [ParsedSlot<'a>],
    pools: &'a [PoolIndex<'db>],
    scratch_pos: &'a [u32],
    ties_cfg: TiesConfig,
}

fn slot_matches_base(
    db: &WorldDb,
    slot: &ParsedSlot<'_>,
    slot_idx: usize,
    pid: PersonId,
    sctx: &ScenarioSearchCtx<'_>,
) -> bool {
    if sctx
        .claims
        .is_claimed_at(pid, Some(sctx.claim_ref), sctx.abs_season)
        || sctx.cache.is_persisted_claimed(pid, sctx.claim_ref)
    {
        return false;
    }
    let Some(p) = db.people.get(pid) else {
        return false;
    };
    if !p.alive || p.is_player || p.realm_index < slot.realm_min {
        return false;
    }
    if slot.realm_max.is_some_and(|rmax| p.realm_index > rmax) {
        return false;
    }
    let req_war_unary = sctx.sc.requires_sect_war
        && (slot_idx == 0 || !matches!(slot.war_side, "same" | "ally" | "enemy"));
    if req_war_unary {
        let p_sect = p.sect_id.as_deref().unwrap_or("");
        if p_sect.is_empty() || sctx.cache.war_enemies_of(p_sect).is_empty() {
            return false;
        }
    }
    if !slot.want_sects.is_empty() {
        let p_sect_id = p.sect_id.as_deref().unwrap_or("");
        let p_sect_key = p
            .parsed_sect_id()
            .and_then(|sid| db.sects.get(sid))
            .map_or("", |s| s.key.as_str());
        if !slot
            .want_sects
            .iter()
            .any(|ws| *ws == p_sect_id || *ws == p_sect_key)
        {
            return false;
        }
    }
    if !slot.traits_any.is_empty() && !person_has_any_trait(p, &slot.traits_any) {
        return false;
    }
    if slot_idx == 0 && !sctx.sc.regions.is_empty() {
        let r_num = sctx
            .cache
            .place_region_info(p.location_id.as_deref())
            .and_then(|(_, rn)| rn);
        if !sctx
            .sc
            .regions
            .iter()
            .any(|want| r_num == Some(i64::from(*want)))
        {
            return false;
        }
    }
    true
}

fn slot_matches_pair_no_tie(
    db: &WorldDb,
    slot: &ParsedSlot<'_>,
    first_pid: PersonId,
    cand_pid: PersonId,
    sctx: &ScenarioSearchCtx<'_>,
) -> bool {
    let (Some(a0), Some(pc)) = (db.people.get(first_pid), db.people.get(cand_pid)) else {
        return false;
    };
    let s0 = a0.sect_id.as_deref().unwrap_or("");
    let sc_id = pc.sect_id.as_deref().unwrap_or("");
    if (slot.same_sect || sctx.sc.same_sect) && (s0.is_empty() || sc_id != s0) {
        return false;
    }
    if slot.different_sect && sc_id == s0 {
        return false;
    }
    if matches!(slot.war_side, "same" | "ally") && (sc_id.is_empty() || sc_id != s0) {
        return false;
    }
    if slot.war_side == "enemy"
        && !sctx
            .cache
            .war_enemies_of(s0)
            .iter()
            .any(|e| e.as_str() == sc_id)
    {
        return false;
    }
    if sctx.sc.same_region {
        if let Some((r0, _)) = sctx.cache.place_region_info(a0.location_id.as_deref()) {
            if sctx
                .cache
                .place_region_info(pc.location_id.as_deref())
                .map(|(r, _)| r)
                != Some(r0)
            {
                return false;
            }
        } else if a0.location_id.is_none() || pc.location_id != a0.location_id {
            return false;
        }
    }
    true
}

pub(super) fn resolve_scenario_actors(
    db: &WorldDb,
    sctx: &ScenarioSearchCtx<'_>,
    scratch_pos: &mut Vec<u32>,
) -> Vec<PersonId> {
    let sc = sctx.sc;
    if sc.actors.is_empty()
        || (sc.season >= 0 && sctx.abs_season.rem_euclid(4) != i64::from(sc.season))
    {
        return Vec::new();
    }
    let slots: Vec<ParsedSlot<'_>> = sc.actors.iter().map(ParsedSlot::parse).collect();
    let max_pid = db.people.next_id() as usize + 1;
    let mut pools: Vec<PoolIndex<'_>> = Vec::with_capacity(slots.len());
    let mut scratch_used_by: Option<usize> = None;

    for (idx, slot) in slots.iter().enumerate() {
        let mut pids = Vec::new();
        if !slot.cast_keys.is_empty() {
            for ck in &slot.cast_keys {
                if let Some(list) = sctx.cast_index.get(*ck) {
                    for &pid in list {
                        if slot_matches_base(db, slot, idx, pid, sctx) {
                            pids.push(pid);
                        }
                    }
                }
            }
        } else {
            for &pid in sctx.all_cast_sorted {
                if slot_matches_base(db, slot, idx, pid, sctx) {
                    pids.push(pid);
                }
            }
        }
        if pids.is_empty() {
            if let Some(owner) = scratch_used_by {
                for &pid in &pools[owner].pids {
                    let pi = pid.as_u32() as usize;
                    if pi < scratch_pos.len() {
                        scratch_pos[pi] = u32::MAX;
                    }
                }
            }
            return Vec::new();
        }
        let mut use_scratch_pos = false;
        let mut sorted_for_bsearch = false;
        let mut by_sect: OrdMap<&str, Vec<usize>> = OrdMap::new();
        let mut by_region: OrdMap<u32, Vec<usize>> = OrdMap::new();
        if idx >= 1 {
            let need_sect = slot.same_sect
                || sc.same_sect
                || matches!(slot.war_side, "same" | "ally" | "enemy");
            if slot.tie_spec.requires_existing_tie {
                if pids.is_sorted_by_key(|p| p.as_u32()) {
                    sorted_for_bsearch = true;
                } else if scratch_used_by.is_none() {
                    if scratch_pos.len() < max_pid {
                        scratch_pos.resize(max_pid, u32::MAX);
                    }
                    for (pos, &pid) in pids.iter().enumerate() {
                        let pi = pid.as_u32() as usize;
                        if pi < scratch_pos.len() {
                            scratch_pos[pi] = pos as u32;
                        }
                    }
                    use_scratch_pos = true;
                    scratch_used_by = Some(idx);
                }
            } else if need_sect {
                for (pos, &pid) in pids.iter().enumerate() {
                    if let Some(sid) = db
                        .people
                        .get(pid)
                        .and_then(|p| p.sect_id.as_deref())
                        .filter(|s| !s.is_empty())
                    {
                        if let Some(list) = by_sect.get_mut(sid) {
                            list.push(pos);
                        } else {
                            by_sect.insert(sid, vec![pos]);
                        }
                    }
                }
            } else if sc.same_region {
                for (pos, &pid) in pids.iter().enumerate() {
                    if let Some((reg_idx, _)) = db
                        .people
                        .get(pid)
                        .and_then(|p| sctx.cache.place_region_info(p.location_id.as_deref()))
                    {
                        if let Some(list) = by_region.get_mut(&reg_idx) {
                            list.push(pos);
                        } else {
                            by_region.insert(reg_idx, vec![pos]);
                        }
                    }
                }
            }
        }
        pools.push(PoolIndex {
            pids,
            use_scratch_pos,
            sorted_for_bsearch,
            by_sect,
            by_region,
        });
    }

    let p0_len = pools[0].pids.len();
    let start0 = sctx.cand_rot % p0_len;
    let war_s0 = sc.requires_sect_war || !slots[0].war_side.is_empty();
    let state = SearchState {
        slots: &slots,
        pools: &pools,
        scratch_pos,
        ties_cfg: TiesConfig::default(),
    };
    let mut picked = Vec::with_capacity(slots.len());
    let mut repeat_fallback: Option<Vec<PersonId>> = None;
    let mut found = false;
    for off0 in 0..p0_len {
        let a0 = pools[0].pids[(start0 + off0) % p0_len];
        if war_s0 {
            let s0 = db
                .people
                .get(a0)
                .and_then(|p| p.sect_id.as_deref())
                .unwrap_or("");
            if sctx.cache.war_enemies_of(s0).is_empty() {
                continue;
            }
        }
        picked.clear();
        picked.push(a0);
        if pick_remaining_slots(db, sctx, &state, 1, a0, &mut picked, &mut repeat_fallback) {
            found = true;
            break;
        }
    }
    if let Some(owner) = scratch_used_by {
        for &pid in &pools[owner].pids {
            let pi = pid.as_u32() as usize;
            if pi < scratch_pos.len() {
                scratch_pos[pi] = u32::MAX;
            }
        }
    }
    if found {
        picked
    } else {
        repeat_fallback.unwrap_or_default()
    }
}

/// Canonical sorted pair key preferring `cast_key` (falling back to `PersonId`).
pub(super) fn actor_pair_key(db: &WorldDb, picked: &[PersonId]) -> String {
    let mut ids: Vec<String> = picked
        .iter()
        .map(|&pid| {
            db.people
                .get(pid)
                .and_then(|p| p.cast_key.as_deref())
                .filter(|s| !s.is_empty())
                .map_or_else(
                    || {
                        let mut tmp = [0_u8; 16];
                        fmt_pid_stack(pid, &mut tmp).to_owned()
                    },
                    str::to_owned,
                )
        })
        .collect();
    ids.sort();
    ids.join("|")
}

fn pair_not_done(db: &WorldDb, picked: &[PersonId], pairs_done: &[String]) -> bool {
    if pairs_done.is_empty() {
        return true;
    }
    let pk = actor_pair_key(db, picked);
    !pairs_done.iter().any(|p| p == &pk)
}

fn pick_remaining_slots(
    db: &WorldDb,
    sctx: &ScenarioSearchCtx<'_>,
    state: &SearchState<'_, '_>,
    idx: usize,
    a0: PersonId,
    picked: &mut Vec<PersonId>,
    repeat_fallback: &mut Option<Vec<PersonId>>,
) -> bool {
    if idx >= state.slots.len() {
        if pair_not_done(db, picked, sctx.pairs_done) {
            return true;
        }
        // Honor `CastLifeScenarioDef.once_per_pair` (`RC4A-P3-04` / `IC-W14-M1-05`).
        if !sctx.sc.once_per_pair && repeat_fallback.is_none() {
            *repeat_fallback = Some(picked.clone());
        }
        return false;
    }
    let pinfo = &state.pools[idx];
    let len = pinfo.pids.len();
    if len == 0 {
        return false;
    }
    let start = sctx.cand_rot % len;
    let slot = &state.slots[idx];

    // Fast path 1: positive `tie_to_first` — walk `db.ties_by_person(a0)` (~2 ties vs 1,889 cast).
    if slot.tie_spec.requires_existing_tie {
        let mut cands: Vec<(usize, PersonId)> = Vec::new();
        for &tid in db.ties_by_person(a0) {
            let Some(rec) = db.ties.get(tid) else {
                continue;
            };
            let Some(other) = other_endpoint(rec, a0) else {
                continue;
            };
            let pos_opt = if pinfo.sorted_for_bsearch {
                pinfo
                    .pids
                    .binary_search_by_key(&other.as_u32(), |p| p.as_u32())
                    .ok()
            } else if pinfo.use_scratch_pos {
                state
                    .scratch_pos
                    .get(other.as_u32() as usize)
                    .copied()
                    .filter(|&v| v != u32::MAX)
                    .map(|v| v as usize)
            } else {
                pinfo.pids.iter().position(|&p| p == other)
            };
            let Some(pos) = pos_opt else {
                continue;
            };
            if picked.contains(&other) {
                continue;
            }
            if db.tie_by_pair(a0, other) != Some(tid) {
                continue;
            }
            if !slot_matches_pair_no_tie(db, slot, a0, other, sctx)
                || !slot
                    .tie_spec
                    .matches_record(rec, a0, sctx.abs_season, &state.ties_cfg)
            {
                continue;
            }
            let rot_off = (pos + len - start) % len;
            cands.push((rot_off, other));
        }
        cands.sort_by_key(|&(off, _)| off);
        for (_, pid) in cands {
            picked.push(pid);
            if pick_remaining_slots(db, sctx, state, idx + 1, a0, picked, repeat_fallback) {
                return true;
            }
            picked.pop();
        }
        return false;
    }

    // Fast path 2: same-sect / allied-war bucket (zero alloc, exact rotated order).
    if slot.same_sect || sctx.sc.same_sect || matches!(slot.war_side, "same" | "ally") {
        let s0 = db
            .people
            .get(a0)
            .and_then(|p| p.sect_id.as_deref())
            .unwrap_or("");
        if s0.is_empty() {
            return false;
        }
        let Some(bucket) = pinfo.by_sect.get(s0) else {
            return false;
        };
        let split = bucket.partition_point(|&pos| pos < start);
        for &pos in bucket[split..].iter().chain(&bucket[..split]) {
            let pid = pinfo.pids[pos];
            if picked.contains(&pid)
                || !slot_matches_pair_no_tie(db, slot, a0, pid, sctx)
                || !slot
                    .tie_spec
                    .matches_pair(db, a0, pid, sctx.abs_season, &state.ties_cfg)
            {
                continue;
            }
            picked.push(pid);
            if pick_remaining_slots(db, sctx, state, idx + 1, a0, picked, repeat_fallback) {
                return true;
            }
            picked.pop();
        }
        return false;
    }

    // Fast path 3: enemy-war buckets.
    if slot.war_side == "enemy" {
        let s0 = db
            .people
            .get(a0)
            .and_then(|p| p.sect_id.as_deref())
            .unwrap_or("");
        let enemies = sctx.cache.war_enemies_of(s0);
        if enemies.is_empty() {
            return false;
        }
        let mut cands: Vec<(usize, PersonId)> = Vec::new();
        for enemy in enemies {
            if let Some(bucket) = pinfo.by_sect.get(enemy.as_str()) {
                for &pos in bucket {
                    let rot_off = (pos + len - start) % len;
                    cands.push((rot_off, pinfo.pids[pos]));
                }
            }
        }
        cands.sort_by_key(|&(off, _)| off);
        for (_, pid) in cands {
            if picked.contains(&pid)
                || !slot_matches_pair_no_tie(db, slot, a0, pid, sctx)
                || !slot
                    .tie_spec
                    .matches_pair(db, a0, pid, sctx.abs_season, &state.ties_cfg)
            {
                continue;
            }
            picked.push(pid);
            if pick_remaining_slots(db, sctx, state, idx + 1, a0, picked, repeat_fallback) {
                return true;
            }
            picked.pop();
        }
        return false;
    }

    // Fast path 4: same-region bucket when `a0` has a region.
    if sctx.sc.same_region
        && let Some((r0, _)) = db
            .people
            .get(a0)
            .and_then(|p| sctx.cache.place_region_info(p.location_id.as_deref()))
    {
        let Some(bucket) = pinfo.by_region.get(&r0) else {
            return false;
        };
        let split = bucket.partition_point(|&pos| pos < start);
        for &pos in bucket[split..].iter().chain(&bucket[..split]) {
            let pid = pinfo.pids[pos];
            if picked.contains(&pid)
                || !slot_matches_pair_no_tie(db, slot, a0, pid, sctx)
                || !slot
                    .tie_spec
                    .matches_pair(db, a0, pid, sctx.abs_season, &state.ties_cfg)
            {
                continue;
            }
            picked.push(pid);
            if pick_remaining_slots(db, sctx, state, idx + 1, a0, picked, repeat_fallback) {
                return true;
            }
            picked.pop();
        }
        return false;
    }

    for off in 0..len {
        let pid = pinfo.pids[(start + off) % len];
        if picked.contains(&pid)
            || !slot_matches_pair_no_tie(db, slot, a0, pid, sctx)
            || !slot
                .tie_spec
                .matches_pair(db, a0, pid, sctx.abs_season, &state.ties_cfg)
        {
            continue;
        }
        picked.push(pid);
        if pick_remaining_slots(db, sctx, state, idx + 1, a0, picked, repeat_fallback) {
            return true;
        }
        picked.pop();
    }
    false
}
