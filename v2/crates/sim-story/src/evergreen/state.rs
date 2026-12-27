//! Persistent state, save/load (including flat v1 `cycles` compatibility), and cycle expiry
//! for `evergreen`.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId};
use sim_data::EventRecord;
use sim_rules::text::ProseComposer;
use sim_state::WorldDb;
use sim_world::{
    memories::record_memory,
    tick_ctx::{ActorClaims, NewsEntry, TickCtx},
};

use super::select::{parse_place_id, pick_tournament_champion, release_evergreen_actor};
use super::tournament::OPEN_TOURNAMENT_META_KEY;
use super::{
    CYCLE_BEAST_TIDE, CYCLE_GRAND_GATHERING, CYCLE_SCHEDULES, CYCLE_SECRET_REALM,
    OPEN_TOURNAMENT_UNTIL_KEY, WORLD_STATE_KEY,
};

/// Persistent summary state for evergreen cycles stored inside `w_evergreen_cycles`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct EvergreenState {
    /// Next scheduled trigger year per cycle ID.
    pub next_years: OrdMap<String, i32>,
    /// Unscaled base gap in years since `last_year` (or `start_year`) so era/Storyteller
    /// multiplier shifts adapt cadence immediately (`RC6-04-P1-33`).
    pub base_gaps: OrdMap<String, i32>,
    /// Last natural trigger year per cycle ID (mirrored to v1 `cycles.<cid>.last_year`).
    pub last_years: OrdMap<String, i32>,
    /// Natural occurrence count per cycle ID.
    pub counts: OrdMap<String, u32>,
    /// Forced occurrence count per cycle ID (isolated from natural `counts`).
    pub forced_counts: OrdMap<String, u32>,
    /// Last tournament champion person ID, if any.
    pub last_champion_id: String,
    /// Last crisis region ID for anti-repeat region scoring (`RC4B-P2-18`).
    pub last_crisis_region_id: String,
    /// Most recent prodigy wave IDs.
    pub active_prodigy_ids: Vec<String>,
    /// Expiration season for the active prodigy wave.
    pub prodigy_expires_season: i64,
    /// Currently active world cycle windows (`secret_realm`, `beast_tide`, `grand_auction`, `sect_tournament`).
    pub active_cycles: Vec<Value>,
}

/// Reads the persisted [`EvergreenState`] from `db.world.extras`, accepting both v2 nested
/// `"state"` and flat v1 saves (`cycles.<cid>.{last_year, next_year, count, previous_winner}` + `active_cycles`).
/// Parses each field defensively so one malformed field never resets unrelated state (`RC04-P3-06`).
#[must_use]
pub fn load_state(db: &WorldDb) -> EvergreenState {
    let Some(map) = db.world.extras.get(&WORLD_STATE_KEY.to_owned()) else {
        return EvergreenState::default();
    };
    let mut obj = serde_json::Map::new();
    for (k, v) in map.iter() {
        obj.insert(k.clone(), v.clone());
    }
    let root = Value::Object(obj);
    let src = root.get("state").unwrap_or(&root);
    let mut st = parse_state_defensive(src);
    let seed = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("seed"))
        .and_then(Value::as_u64)
        .unwrap_or(0);
    hydrate_v1_cycles(
        &mut st,
        src.get("cycles").or_else(|| root.get("cycles")),
        seed,
    );
    st
}

fn parse_state_defensive(src: &Value) -> EvergreenState {
    let mut st = EvergreenState::default();
    if let Some(m) = src.get("next_years").and_then(Value::as_object) {
        for (k, v) in m {
            if let Some(y) = v.as_i64().and_then(|n| i32::try_from(n).ok()) {
                st.next_years.insert(k.clone(), y);
            }
        }
    }
    if let Some(m) = src.get("base_gaps").and_then(Value::as_object) {
        for (k, v) in m {
            if let Some(g) = v.as_i64().and_then(|n| i32::try_from(n).ok()) {
                st.base_gaps.insert(k.clone(), g.max(1));
            }
        }
    }
    if let Some(m) = src.get("last_years").and_then(Value::as_object) {
        for (k, v) in m {
            if let Some(y) = v.as_i64().and_then(|n| i32::try_from(n).ok()) {
                st.last_years.insert(k.clone(), y);
            }
        }
    }
    if let Some(m) = src.get("counts").and_then(Value::as_object) {
        for (k, v) in m {
            if let Some(c) = v.as_u64().and_then(|n| u32::try_from(n).ok()) {
                st.counts.insert(k.clone(), c);
            }
        }
    }
    if let Some(m) = src.get("forced_counts").and_then(Value::as_object) {
        for (k, v) in m {
            if let Some(c) = v.as_u64().and_then(|n| u32::try_from(n).ok()) {
                st.forced_counts.insert(k.clone(), c);
            }
        }
    }
    if let Some(s) = src.get("last_champion_id").and_then(Value::as_str) {
        st.last_champion_id = s.to_owned();
    }
    if let Some(s) = src.get("last_crisis_region_id").and_then(Value::as_str) {
        st.last_crisis_region_id = s.to_owned();
    }
    if let Some(arr) = src.get("active_prodigy_ids").and_then(Value::as_array) {
        st.active_prodigy_ids = arr
            .iter()
            .filter_map(Value::as_str)
            .map(str::to_owned)
            .collect();
    }
    if let Some(exp) = src.get("prodigy_expires_season").and_then(Value::as_i64) {
        st.prodigy_expires_season = exp;
    }
    if let Some(arr) = src.get("active_cycles").and_then(Value::as_array) {
        st.active_cycles = arr.clone();
    }
    st
}

fn hydrate_v1_cycles(st: &mut EvergreenState, cycles_val: Option<&Value>, seed: u64) {
    let Some(cycles) = cycles_val.and_then(Value::as_object) else {
        return;
    };
    for (cid, entry) in cycles {
        if !st.last_years.contains_key(cid)
            && let Some(ly) = entry
                .get("last_year")
                .and_then(Value::as_i64)
                .filter(|&v| v > 0)
                .and_then(|v| i32::try_from(v).ok())
        {
            st.last_years.insert(cid.clone(), ly);
        }
        if !st.next_years.contains_key(cid) {
            if let Some(ny) = entry
                .get("next_year")
                .and_then(Value::as_i64)
                .and_then(|v| i32::try_from(v).ok())
            {
                st.next_years.insert(cid.clone(), ny);
            } else if let Some(ly) = entry
                .get("last_year")
                .and_then(Value::as_i64)
                .filter(|&v| v > 0)
                .and_then(|v| i32::try_from(v).ok())
                && let Some(sched) = CYCLE_SCHEDULES.iter().find(|s| s.id == cid.as_str())
            {
                let mut lrng = GodotPcg32::keyed(seed, &format!("evergreen_v1_next:{cid}:{ly}"));
                let gap = lrng.randi_range(sched.min_gap, sched.max_gap);
                st.next_years.insert(cid.clone(), ly + gap);
            }
        }
        if !st.counts.contains_key(cid)
            && let Some(cnt) = entry
                .get("count")
                .and_then(Value::as_u64)
                .and_then(|v| u32::try_from(v).ok())
        {
            st.counts.insert(cid.clone(), cnt);
        }
        if st.last_champion_id.is_empty()
            && let Some(pw) = entry
                .get("previous_winner")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        {
            st.last_champion_id = pw.to_owned();
        }
        if cid == CYCLE_BEAST_TIDE
            && st.last_crisis_region_id.is_empty()
            && let Some(pr) = entry
                .get("previous_region_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        {
            st.last_crisis_region_id = pr.to_owned();
        }
    }
}

pub(super) fn save_state(db: &mut WorldDb, st: &EvergreenState) {
    let mut rec = db
        .world
        .extras
        .get(&WORLD_STATE_KEY.to_owned())
        .cloned()
        .unwrap_or_default();
    rec.insert("id".to_owned(), Value::String(WORLD_STATE_KEY.to_owned()));
    if let Ok(val) = serde_json::to_value(st) {
        if let Some(obj) = val.as_object() {
            for (k, v) in obj {
                rec.insert(k.clone(), v.clone());
            }
        }
        rec.insert("state".to_owned(), val);
    }
    let mut cycles_obj = rec
        .get("cycles")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    for sched in CYCLE_SCHEDULES {
        let cid = sched.id;
        let has_prev_winner = cid == CYCLE_GRAND_GATHERING && !st.last_champion_id.is_empty();
        let has_prev_reg = cid == CYCLE_BEAST_TIDE && !st.last_crisis_region_id.is_empty();
        let has_any = st.last_years.contains_key(cid)
            || st.next_years.contains_key(cid)
            || st.counts.contains_key(cid)
            || has_prev_winner
            || has_prev_reg;
        if !has_any {
            continue;
        }
        let mut entry = cycles_obj
            .get(cid)
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        if let Some(&ly) = st.last_years.get(cid) {
            entry.insert("last_year".to_owned(), json!(ly));
        }
        if let Some(&ny) = st.next_years.get(cid) {
            entry.insert("next_year".to_owned(), json!(ny));
        }
        if let Some(&cnt) = st.counts.get(cid) {
            entry.insert("count".to_owned(), json!(cnt));
        }
        if has_prev_winner {
            entry.insert(
                "previous_winner".to_owned(),
                Value::String(st.last_champion_id.clone()),
            );
        }
        if has_prev_reg {
            entry.insert(
                "previous_region_id".to_owned(),
                Value::String(st.last_crisis_region_id.clone()),
            );
        }
        cycles_obj.insert(cid.to_owned(), Value::Object(entry));
    }
    if !cycles_obj.is_empty() {
        rec.insert("cycles".to_owned(), Value::Object(cycles_obj));
    }
    db.world.extras.insert(WORLD_STATE_KEY.to_owned(), rec);
}

/// Clears active generational prodigy wave flags AND releases their `CLAIM_OWNER` claims
/// in BOTH `ActorClaims` and persisted `w_npc_arcs["actor_claims"]` (`RC4B-P2-19`, `IC-W14-M1-03`).
pub(super) fn clear_active_prodigies(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    st: &mut EvergreenState,
) {
    for pid_s in std::mem::take(&mut st.active_prodigy_ids) {
        if let Ok(pid) = pid_s.parse::<PersonId>() {
            release_evergreen_actor(db, claims, pid);
            if let Some(p) = db.people.get_mut(pid) {
                p.extras.shift_remove("evergreen_prodigy");
            }
        }
    }
    st.prodigy_expires_season = 0;
    db.event_store
        .remove_flag("flag:world|evergreen_prodigy_wave_active");
}

pub(super) fn expire_active_cycles(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    st: &mut EvergreenState,
    ctx: &mut TickCtx,
    event_ids: &mut Vec<EventId>,
) -> bool {
    let abs_season = ctx.abs_season;
    let before = st.active_cycles.len();
    let mut dirty = false;
    let mut tournament_still_open = false;
    let mut expired_list = Vec::new();
    st.active_cycles.retain(|c| {
        let exp = c
            .get("expires_season")
            .and_then(Value::as_i64)
            .unwrap_or(-1);
        let alive = exp < 0 || abs_season < exp;
        if alive {
            if c.get("kind").and_then(Value::as_str) == Some("sect_tournament") {
                tournament_still_open = true;
            }
        } else {
            expired_list.push(c.clone());
        }
        alive
    });
    if st.prodigy_expires_season > 0 && abs_season >= st.prodigy_expires_season {
        clear_active_prodigies(db, claims, st);
        dirty = true;
    }
    for c in expired_list {
        match c.get("kind").and_then(Value::as_str).unwrap_or("") {
            CYCLE_SECRET_REALM => {
                if let Some(pl_str) = c.get("place_id").and_then(Value::as_str)
                    && let Some(pl_id) = parse_place_id(pl_str)
                    && let Some(pl) = db.places.get_mut(pl_id)
                {
                    let added = c
                        .get("density_added")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0);
                    if added > 0.0 {
                        pl.density = Some((pl.density.unwrap_or(1.0) - added).clamp(0.1, 10.0));
                    }
                    let still_open = st.active_cycles.iter().any(|ac| {
                        ac.get("kind").and_then(Value::as_str) == Some(CYCLE_SECRET_REALM)
                            && ac
                                .get("place_id")
                                .and_then(Value::as_str)
                                .and_then(parse_place_id)
                                == Some(pl_id)
                    });
                    if !still_open {
                        pl.extras.shift_remove("secret_realm_open");
                    }
                }
                let still_any_sr = st
                    .active_cycles
                    .iter()
                    .any(|ac| ac.get("kind").and_then(Value::as_str) == Some(CYCLE_SECRET_REALM));
                if !still_any_sr {
                    db.event_store
                        .remove_flag("flag:world|evergreen_secret_realm_active");
                    db.event_store.remove_flag("flag:world|secret_realm_open");
                }
            }
            CYCLE_BEAST_TIDE | "demonic_incursion" => {
                let reg_id = c.get("region_id").and_then(Value::as_str).unwrap_or("");
                if let Some(deltas) = c.get("danger_added_by_place").and_then(Value::as_object) {
                    for (pl_s, dv) in deltas {
                        if let Some(pl_id) = parse_place_id(pl_s)
                            && let Some(pl) = db.places.get_mut(pl_id)
                            && let Some(added) = dv.as_f64()
                        {
                            pl.danger = Some((pl.danger.unwrap_or(0.0) - added).max(0.0));
                        }
                    }
                }
                let still_any_tide = st.active_cycles.iter().any(|ac| {
                    matches!(
                        ac.get("kind").and_then(Value::as_str),
                        Some(CYCLE_BEAST_TIDE | "demonic_incursion")
                    )
                });
                let still_tide = st.active_cycles.iter().any(|ac| {
                    matches!(
                        ac.get("kind").and_then(Value::as_str),
                        Some(CYCLE_BEAST_TIDE | "demonic_incursion")
                    ) && ac.get("region_id").and_then(Value::as_str).unwrap_or("") == reg_id
                });
                if !still_tide && !reg_id.is_empty() {
                    for (_, r) in db.regions.iter_mut() {
                        if r.id == reg_id {
                            r.extras.shift_remove("crisis_pressure");
                        }
                    }
                    for (_, prov) in db.provinces.iter_mut() {
                        if prov.region_id == reg_id {
                            prov.extras.shift_remove("beast_tide_hazard");
                        }
                    }
                    db.event_store
                        .remove_flag(&format!("flag:world|evergreen_beast_tide_region_{reg_id}"));
                    db.event_store.remove_flag(&format!(
                        "flag:world|evergreen_defense_quest_region_{reg_id}"
                    ));
                }
                if !still_any_tide {
                    db.event_store.remove_flag("flag:world|beast_tide_active");
                    let stale_def: Vec<String> = db
                        .event_store
                        .flags
                        .iter()
                        .filter(|(_, f)| {
                            f.scope_id == "world"
                                && (f.name.starts_with("evergreen_defense_quest_region_")
                                    || f.name.starts_with("evergreen_beast_tide_region_"))
                                && f.expires_season
                                    .is_some_and(|exp| exp >= 0 && abs_season >= exp)
                        })
                        .map(|(k, _)| k.clone())
                        .collect();
                    for fk in stale_def {
                        db.event_store.remove_flag(&fk);
                    }
                }
            }
            "sect_tournament" => {
                if let Some(arr) = c.get("contender_ids").and_then(Value::as_array) {
                    for v in arr {
                        if let Some(pid) = v.as_str().and_then(|s| s.parse::<PersonId>().ok()) {
                            release_evergreen_actor(db, claims, pid);
                        }
                    }
                }
                if let Some(inc_pid) = c
                    .get("incumbent_id")
                    .and_then(Value::as_str)
                    .and_then(|s| s.parse::<PersonId>().ok())
                {
                    release_evergreen_actor(db, claims, inc_pid);
                }
                let already_settled = db
                    .world
                    .w_world_ledgers
                    .as_ref()
                    .and_then(|l| l.get(OPEN_TOURNAMENT_META_KEY))
                    .is_some_and(|m| {
                        m.get("player_challenged")
                            .and_then(Value::as_bool)
                            .unwrap_or(false)
                            || m.get("status").and_then(Value::as_str) == Some("settled")
                    });
                if !already_settled {
                    let count = c.get("occurrence").and_then(Value::as_u64).unwrap_or(0);
                    let mut lrng = GodotPcg32::keyed(
                        ctx.seed,
                        &format!("evergreen_tour_settle:{abs_season}:{count}"),
                    );
                    let cycle_contenders: Vec<String> = c
                        .get("contender_ids")
                        .and_then(Value::as_array)
                        .map(|arr| {
                            arr.iter()
                                .filter_map(Value::as_str)
                                .map(str::to_owned)
                                .collect()
                        })
                        .unwrap_or_default();
                    if let Some(pid) = pick_tournament_champion(db, &cycle_contenders, &mut lrng) {
                        st.last_champion_id = pid.to_string();
                        let cname = db
                            .people
                            .get(pid)
                            .map_or_else(|| pid.to_string(), |p| p.name.clone());
                        if let Some(p) = db.people.get_mut(pid) {
                            p.extras
                                .insert("evergreen_champion".to_owned(), Value::Bool(true));
                        }
                        record_memory(
                            db,
                            pid,
                            json!({ "yr": ctx.year, "kind": "tournament_champion" }),
                        );
                        let (vi, en) = ProseComposer::compose_evergreen(
                            &format!("tour:{count}"),
                            "sect_tournament",
                            &cname,
                            ctx.year,
                        );
                        if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
                            let mut tp = OrdMap::new();
                            tp.insert("vi".to_owned(), Value::String(vi));
                            tp.insert("en".to_owned(), Value::String(en.clone()));
                            db.upsert_event(
                                eid,
                                EventRecord {
                                    id: eid.to_string(),
                                    year: i64::from(ctx.year),
                                    season: i64::from(ctx.season),
                                    event_type: Some("evergreen_sect_tournament".to_owned()),
                                    kind: Some(CYCLE_GRAND_GATHERING.to_owned()),
                                    text: en.clone(),
                                    text_params: Some(tp),
                                    news: Some(true),
                                    people: vec![Value::String(pid.to_string())],
                                    data: Some(json!({
                                        "cycle_id": "sect_tournament",
                                        "occurrence": count + 1,
                                    })),
                                    ..EventRecord::default()
                                },
                            );
                            event_ids.push(eid);
                            ctx.news.push(NewsEntry {
                                category: "evergreen".to_owned(),
                                text_markup: en,
                                entity_ids: vec![pid.to_string()],
                            });
                        }
                        dirty = true;
                    }
                }
                if let Some(ledgers) = db.world.w_world_ledgers.as_mut() {
                    let meta_expired = ledgers.get(OPEN_TOURNAMENT_META_KEY).is_some_and(|m| {
                        let m_occ = m.get("occurrence").and_then(Value::as_u64);
                        let c_occ = c.get("occurrence").and_then(Value::as_u64);
                        let m_exp = m.get("expires_season").and_then(Value::as_i64);
                        (m_occ.is_some() && m_occ == c_occ)
                            || m_exp.is_some_and(|e| abs_season >= e)
                    });
                    if !tournament_still_open || meta_expired {
                        ledgers.insert("open_tournament".to_owned(), Value::Bool(false));
                        ledgers.shift_remove("tournament_participants");
                        ledgers.shift_remove(OPEN_TOURNAMENT_UNTIL_KEY);
                        ledgers.shift_remove("open_tournament_expires");
                        ledgers.shift_remove(OPEN_TOURNAMENT_META_KEY);
                        dirty = true;
                    }
                }
            }
            _ => {}
        }
    }
    if !tournament_still_open && let Some(ledgers) = db.world.w_world_ledgers.as_mut() {
        let is_open = ledgers
            .get("open_tournament")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let exp_opt = ledgers
            .get(OPEN_TOURNAMENT_UNTIL_KEY)
            .or_else(|| ledgers.get("open_tournament_expires"))
            .and_then(Value::as_i64);
        match exp_opt {
            Some(exp) if abs_season >= exp => {
                ledgers.insert("open_tournament".to_owned(), Value::Bool(false));
                ledgers.shift_remove("tournament_participants");
                ledgers.shift_remove(OPEN_TOURNAMENT_UNTIL_KEY);
                ledgers.shift_remove("open_tournament_expires");
                ledgers.shift_remove(OPEN_TOURNAMENT_META_KEY);
                dirty = true;
            }
            None if is_open => {
                ledgers.insert(OPEN_TOURNAMENT_UNTIL_KEY.to_owned(), json!(abs_season + 4));
                dirty = true;
            }
            _ => {}
        }
    }
    dirty || before != st.active_cycles.len()
}

/// Returns `true` when an unsettled, unexpired Great Sect Tournament is already open (`RC16-4B-P2-03`).
pub(super) fn has_open_sect_tournament(db: &WorldDb, st: &EvergreenState, abs_season: i64) -> bool {
    let ledger_open = db.world.w_world_ledgers.as_ref().is_some_and(|ledgers| {
        let is_open = ledgers
            .get("open_tournament")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let until_ok = ledgers
            .get(OPEN_TOURNAMENT_UNTIL_KEY)
            .or_else(|| ledgers.get("open_tournament_expires"))
            .and_then(Value::as_i64)
            .is_none_or(|exp| exp > abs_season);
        let unsettled = ledgers.get(OPEN_TOURNAMENT_META_KEY).is_some_and(|m| {
            m.get("status").and_then(Value::as_str) != Some("settled")
                && !m
                    .get("player_challenged")
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
        });
        is_open && until_ok && unsettled
    });
    ledger_open
        || st.active_cycles.iter().any(|c| {
            c.get("kind").and_then(Value::as_str) == Some("sect_tournament")
                && c.get("expires_season")
                    .and_then(Value::as_i64)
                    .is_none_or(|exp| exp > abs_season)
        })
}

/// Collects every distinct contender/incumbent ID across `st.active_cycles` tournament rows
/// plus `contender_ids` and `incumbent_id` so settlement never leaks claims (`RC16-4B-P2-03`).
pub(super) fn collect_tournament_release_ids(
    st: &EvergreenState,
    contender_ids: &[String],
    incumbent_id: &str,
) -> Vec<PersonId> {
    let mut out: Vec<PersonId> = Vec::new();
    let mut push = |raw: &str| {
        if let Ok(pid) = raw.parse::<PersonId>()
            && !out.contains(&pid)
        {
            out.push(pid);
        }
    };
    for c in &st.active_cycles {
        if c.get("kind").and_then(Value::as_str) != Some("sect_tournament") {
            continue;
        }
        if let Some(arr) = c.get("contender_ids").and_then(Value::as_array) {
            for v in arr {
                if let Some(s) = v.as_str() {
                    push(s);
                }
            }
        }
        if let Some(s) = c.get("incumbent_id").and_then(Value::as_str) {
            push(s);
        }
    }
    for s in contender_ids {
        push(s);
    }
    push(incumbent_id);
    out
}
