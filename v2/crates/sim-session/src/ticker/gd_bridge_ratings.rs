//! Priority live ratings batch selection & Observer budget scaling (`T-083`, `RC14-5B-29`,
//! `RC15-5B-05`, `RC16-5B-07`), extracted from `ticker/gd_bridge.rs` to stay `<= 780` LOC.

use std::collections::{BTreeMap, BTreeSet};

use serde_json::Value;
use sim_core::{IdKey, PersonId};
use sim_data::{GameData, RatingRecord};
use sim_state::WorldDb;

use super::gd_bridge_ratings_batch::panel_knobs_from_gd;

/// Number of top-ranked living cultivators per realm prioritized in the rotating batch (`T-083`).
pub(crate) const REALM_TOP_PRIORITY_N: usize = 50;

/// Resolves `(live_budget, panel_budget_share)` for live rating batches (`RC16-5B-07`,
/// oracle `season_batch.gd:571-574` / `rating_service.gd:1588`).
pub(crate) fn resolve_rating_budget_cfg(gd: &GameData, observer_mode: bool) -> (usize, f64) {
    if observer_mode {
        let r = &gd.observer_mode.ratings;
        let b_min = r
            .get("budget_min")
            .and_then(sim_data::DataVal::as_i64)
            .unwrap_or(2_000)
            .max(1);
        let b_max = r
            .get("budget_max")
            .and_then(sim_data::DataVal::as_i64)
            .unwrap_or(20_000)
            .max(b_min);
        let raw = r
            .get("observer_season_fight_budget")
            .and_then(sim_data::DataVal::as_i64)
            .unwrap_or(2_400);
        let budget = raw.clamp(b_min, b_max) as usize;
        let share = r
            .get("observer_panel_budget_share")
            .and_then(sim_data::DataVal::as_f64)
            .filter(|v| v.is_finite())
            .unwrap_or(0.65)
            .clamp(0.0, 1.0);
        return (budget, share);
    }
    let budget = gd
        .combat_rankings
        .config
        .get("season_fight_budget")
        .and_then(sim_data::DataVal::as_i64)
        .map_or(2_400, |v| v.max(100) as usize);
    let share = gd
        .combat_rankings
        .config
        .get("panel_budget_share")
        .and_then(sim_data::DataVal::as_f64)
        .filter(|v| v.is_finite())
        .unwrap_or(0.50)
        .clamp(0.0, 1.0);
    (budget, share)
}

fn parse_star_val(v: &Value) -> Option<i64> {
    v.as_i64()
        .or_else(|| v.as_f64().filter(|f| f.is_finite()).map(|f| f as i64))
        .or_else(|| v.as_str().and_then(|s| s.trim().parse::<i64>().ok()))
}

fn parse_watched_person_entry(val: &Value) -> Option<(PersonId, Option<i64>)> {
    if let Some(s) = val.as_str() {
        return s.trim().parse::<PersonId>().ok().map(|pid| (pid, None));
    }
    let obj = val.as_object()?;
    let pid = obj
        .get("pid")
        .or_else(|| obj.get("person_id"))
        .or_else(|| obj.get("id"))
        .or_else(|| obj.get("target_id"))
        .and_then(Value::as_str)
        .and_then(|s| s.trim().parse::<PersonId>().ok())?;
    let star = obj
        .get("star_level")
        .or_else(|| obj.get("star"))
        .or_else(|| obj.get("priority"))
        .and_then(parse_star_val)
        .map(|st| st.clamp(0, 2));
    Some((pid, star))
}

/// Collects observer-watched living non-beast NPCs with canonical star priority (`2★` default,
/// `1★` explicit). Called strictly when `is_sandbox_latched(db)` is `true` (`RC-W5AR8-02`).
fn collect_watched_npc_stars(db: &WorldDb, panel_set: &BTreeSet<u32>) -> BTreeMap<u32, i64> {
    let mut stars: BTreeMap<u32, i64> = BTreeMap::new();
    let mut explicit_removed: BTreeSet<u32> = BTreeSet::new();
    if let Some(obs) = db.world.w_observer_state.as_ref() {
        if let Some(Value::Object(map)) = obs.get("watched_targets") {
            for (k, v) in map {
                if (matches!(v.as_str(), Some("person" | "npc")) || v.as_bool() == Some(true))
                    && let Ok(pid) = k.trim().parse::<PersonId>()
                {
                    stars.entry(pid.get()).or_insert(2);
                }
            }
        }
        match obs.get("watchlist_npcs") {
            Some(Value::Array(arr)) => {
                for item in arr {
                    if let Some((pid, star_opt)) = parse_watched_person_entry(item) {
                        match star_opt {
                            Some(st) if st <= 0 => {
                                stars.remove(&pid.get());
                                explicit_removed.insert(pid.get());
                            }
                            Some(st) => {
                                stars.insert(pid.get(), st.clamp(1, 2));
                            }
                            None => {
                                stars.entry(pid.get()).or_insert(2);
                            }
                        }
                    }
                }
            }
            Some(Value::Object(map)) => {
                for (k, v) in map {
                    if let Ok(pid) = k.trim().parse::<PersonId>() {
                        if let Some(st) = parse_star_val(v) {
                            if st <= 0 {
                                stars.remove(&pid.get());
                                explicit_removed.insert(pid.get());
                            } else {
                                stars.insert(pid.get(), st.clamp(1, 2));
                            }
                        } else {
                            stars.entry(pid.get()).or_insert(2);
                        }
                    }
                }
            }
            _ => {}
        }
    }
    for &raw_pid in panel_set {
        if explicit_removed.contains(&raw_pid) {
            continue;
        }
        if let Some(pid) = PersonId::from_u32(raw_pid)
            && let Some(p) = db.people.get(pid)
            && (p.observer_watched == Some(true)
                || p.extras.get("observer_watched").and_then(Value::as_bool) == Some(true))
        {
            stars.entry(raw_pid).or_insert(2);
        }
    }
    // Apply `watchlist_stars` LAST and ONLY to already-watched keys (`RC-W5AR8-02`).
    if let Some(Value::Object(star_map)) = db
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("watchlist_stars"))
    {
        for (k, v) in star_map {
            if let Ok(pid) = k.trim().parse::<PersonId>()
                && let Some(st) = parse_star_val(v)
            {
                if st <= 0 {
                    stars.remove(&pid.get());
                } else if let Some(slot) = stars.get_mut(&pid.get()) {
                    *slot = st.clamp(1, 2);
                }
            }
        }
    }
    stars.retain(|raw_pid, _| {
        panel_set.contains(raw_pid)
            && PersonId::from_u32(*raw_pid)
                .and_then(|pid| db.people.get(pid))
                .is_some_and(|p| p.alive && !p.is_beast)
    });
    stars
}

fn raw_rating_score(rec: &RatingRecord) -> f64 {
    rec.base
        .filter(|v| v.is_finite())
        .map(|b| b + rec.offset.filter(|v| v.is_finite()).unwrap_or(0.0))
        .or_else(|| rec.prev.filter(|v| v.is_finite()))
        .filter(|v| v.is_finite())
        .unwrap_or(0.0)
}

/// Returns `true` when `rec` is cleanly `"rated"` in `p.realm_index` within the freshness cooldown
/// window `(4 * period).max(4)` so Tier 5/6 do not re-panel freshly rated NPCs (`RC-W5AR8-03`).
fn is_freshly_rated(
    rec: &RatingRecord,
    p: &sim_data::PersonRecord,
    abs_s: i64,
    period_i: i64,
) -> bool {
    let cooldown = period_i.saturating_mul(4).max(4);
    rec.state.as_deref() == Some("rated")
        && rec.realm == Some(p.realm_index)
        && rec
            .seeds
            .as_ref()
            .is_some_and(|s| abs_s >= s.season && abs_s - s.season < cooldown)
}

type RealmTopEntry = (f64, u32, f64, PersonId, bool);

/// Collects round-robin realm-top-[`REALM_TOP_PRIORITY_N`] IDs across realms `0..=4`, ranking all
/// eligible cultivators authoritatively first then skipping cleanly fresh ratings (`RC-W5AR8-03`).
fn collect_realm_top_50(
    db: &WorldDb,
    panel_set: &BTreeSet<u32>,
    abs_s: i64,
    period_i: i64,
) -> Vec<PersonId> {
    let mut by_realm: [Vec<RealmTopEntry>; 5] = Default::default();
    for &raw_pid in panel_set {
        let Some(pid) = PersonId::from_u32(raw_pid) else {
            continue;
        };
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_beast || p.extras.get("ascended").and_then(Value::as_bool) == Some(true)
        {
            continue;
        }
        let Some(rec) = db.ratings.get(&pid.to_string()) else {
            continue;
        };
        if rec.state.as_deref() == Some("gone") {
            continue;
        }
        let r = p.realm_index.clamp(0, 4) as usize;
        let fresh = is_freshly_rated(rec, p, abs_s, period_i);
        by_realm[r].push((
            raw_rating_score(rec),
            rec.n.unwrap_or(0).max(0) as u32,
            if p.age.is_finite() { p.age } else { 0.0 },
            pid,
            fresh,
        ));
    }
    for bucket in &mut by_realm {
        bucket.sort_by(|a, b| {
            b.0.total_cmp(&a.0)
                .then_with(|| b.1.cmp(&a.1))
                .then_with(|| b.2.total_cmp(&a.2))
                .then_with(|| a.3.cmp_numeric(b.3))
        });
        bucket.truncate(REALM_TOP_PRIORITY_N);
    }
    let max_len = by_realm.iter().map(Vec::len).max().unwrap_or(0);
    let mut out = Vec::with_capacity(by_realm.iter().map(Vec::len).sum());
    for rank_idx in 0..max_len {
        for bucket in &by_realm {
            if let Some(entry) = bucket.get(rank_idx)
                && !entry.4
            {
                out.push(entry.3);
            }
        }
    }
    out
}

/// Pushes up to `cap` unique IDs from `candidates`, filtering out already-selected IDs first so
/// consecutive rotation steps always advance cleanly without stalling on higher-priority prefixes.
fn push_rotated(
    selected: &mut Vec<PersonId>,
    seen: &mut BTreeSet<u32>,
    candidates: &[PersonId],
    cap: usize,
    step: usize,
) {
    if candidates.is_empty() || cap == 0 {
        return;
    }
    let unseen: Vec<PersonId> = candidates
        .iter()
        .copied()
        .filter(|pid| !seen.contains(&pid.get()))
        .collect();
    if unseen.is_empty() {
        return;
    }
    let start = if unseen.len() > cap {
        (step.saturating_mul(cap)) % unseen.len()
    } else {
        0
    };
    let take_n = cap.min(unseen.len());
    for i in 0..take_n {
        let pid = unseen[(start + i) % unseen.len()];
        if seen.insert(pid.get()) {
            selected.push(pid);
        }
    }
}

/// Selects live ratings panel IDs with deterministic priority tiers (`T-083`, `RC-W5AR8-02`,
/// `RC-W5AR8-03`). Tier 2 (`watched_npcs`) and Tier 3 (`divine_touched`) are strictly gated on
/// `is_sandbox_latched(db)` to preserve Read-Only Observer `ADR-0017` / `m19` invariance.
pub fn select_live_ratings_batch_ids(
    db: &WorldDb,
    gd: &GameData,
    panel_ids: &[PersonId],
    abs_s: i64,
    period: u32,
    observer_mode: bool,
) -> Vec<PersonId> {
    select_live_ratings_batch_ids_with_dirty(
        db,
        gd,
        panel_ids,
        abs_s,
        period,
        observer_mode,
        &BTreeSet::new(),
    )
}

/// Same as [`select_live_ratings_batch_ids`], accepting pre-`S8b_ties` dirty `PersonId` raw keys
/// so `#28 S8b_ties` draining `hook_dirty_people` never erases dirty candidates before Step 7.
pub fn select_live_ratings_batch_ids_with_dirty(
    db: &WorldDb,
    gd: &GameData,
    panel_ids: &[PersonId],
    abs_s: i64,
    period: u32,
    observer_mode: bool,
    captured_dirty: &BTreeSet<u32>,
) -> Vec<PersonId> {
    if panel_ids.is_empty() {
        return Vec::new();
    }
    let (cfg_budget, panel_share) = resolve_rating_budget_cfg(gd, observer_mode);
    let knobs = panel_knobs_from_gd(gd);
    let eff_panel_fights = ((cfg_budget as f64) * panel_share).round().max(1.0) as usize;
    let est_full_cost = (knobs.probe_fights.max(1) as usize) * 10;
    let total_slots = (eff_panel_fights / est_full_cost).clamp(12, 128);

    let period_i = i64::from(period.max(1));
    let step = (abs_s / period_i).max(0) as usize;
    let panel_set: BTreeSet<u32> = panel_ids.iter().map(|p| p.get()).collect();
    let sandbox = crate::ticker::helpers_state::is_sandbox_latched(db);
    let mut hook_dirty: BTreeSet<u32> = db
        .hook_dirty_snapshot()
        .into_iter()
        .map(|p| p.get())
        .collect();
    hook_dirty.extend(captured_dirty.iter().copied());

    let mut selected: Vec<PersonId> = Vec::with_capacity(total_slots.min(panel_ids.len()));
    let mut seen: BTreeSet<u32> = BTreeSet::new();

    // 1. Active living non-beast player first (never rotated off).
    let mut players: Vec<PersonId> = panel_set
        .iter()
        .filter_map(|&raw| PersonId::from_u32(raw))
        .filter(|&pid| {
            db.people
                .get(pid)
                .is_some_and(|p| p.alive && !p.is_beast && p.is_player)
        })
        .collect();
    players.sort_by(|a, b| a.cmp_numeric(*b));
    for pid in players {
        if seen.insert(pid.get()) {
            selected.push(pid);
        }
    }

    // 2. Observer-watched NPCs (`2★` / `1★`) — strictly sandbox-gated (`ADR-0017` / `RC-W5AR8-02`).
    let mut watched_vip: Vec<PersonId> = Vec::new();
    let mut watched_std: Vec<PersonId> = Vec::new();
    if sandbox {
        for (raw_pid, st) in collect_watched_npc_stars(db, &panel_set) {
            if seen.contains(&raw_pid) {
                continue;
            }
            let Some(pid) = PersonId::from_u32(raw_pid) else {
                continue;
            };
            if st >= 2 {
                watched_vip.push(pid);
            } else {
                watched_std.push(pid);
            }
        }
        watched_vip.sort_by(|a, b| a.cmp_numeric(*b));
        watched_std.sort_by(|a, b| a.cmp_numeric(*b));
    }

    // 3. God-touched NPCs — strictly sandbox-gated (`RC-W5AR8-02`).
    let god_touched: Vec<PersonId> = if sandbox {
        let mut g: Vec<PersonId> = panel_set
            .iter()
            .filter_map(|&raw| PersonId::from_u32(raw))
            .filter(|&pid| {
                !seen.contains(&pid.get())
                    && db.people.get(pid).is_some_and(|p| {
                        p.alive
                            && !p.is_beast
                            && p.extras.get("divine_touched").and_then(Value::as_bool) == Some(true)
                    })
            })
            .collect();
        g.sort_by(|a, b| a.cmp_numeric(*b));
        g
    } else {
        Vec::new()
    };

    // 4. Dirty cultivators: (a) dirty cast, (b) hook/realm-changed/stale/provisional, (c) unrated.
    let mut dirty_cast: Vec<PersonId> = Vec::new();
    let mut dirty_active: Vec<PersonId> = Vec::new();
    let mut dirty_unrated: Vec<PersonId> = Vec::new();
    for &raw_pid in &panel_set {
        if seen.contains(&raw_pid) {
            continue;
        }
        let Some(pid) = PersonId::from_u32(raw_pid) else {
            continue;
        };
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_beast {
            continue;
        }
        let rec = db.ratings.get(&pid.to_string());
        let is_hook = hook_dirty.contains(&raw_pid);
        let is_stale_prov_realm = rec.is_some_and(|r| {
            r.realm != Some(p.realm_index)
                || matches!(r.state.as_deref(), Some("stale" | "provisional"))
        });
        let is_unrated = rec.is_none();
        let is_fresh = rec.is_some_and(|r| is_freshly_rated(r, p, abs_s, period_i));
        if p.cast_key.is_some() && (is_hook || is_stale_prov_realm || is_unrated) {
            dirty_cast.push(pid);
        } else if is_stale_prov_realm || (is_hook && !is_fresh) {
            dirty_active.push(pid);
        } else if is_unrated {
            dirty_unrated.push(pid);
        }
    }
    dirty_cast.sort_by(|a, b| a.cmp_numeric(*b));
    dirty_active.sort_by(|a, b| a.cmp_numeric(*b));
    dirty_unrated.sort_by(|a, b| a.cmp_numeric(*b));

    // 5. Realm-top-50 across realms `0..=4` (excluding cleanly fresh ratings, `R8-NEW-01`).
    let realm_top = collect_realm_top_50(db, &panel_set, abs_s, period_i);

    // 6. Tail candidates: prefer non-freshly-rated NPCs first (`R8-NEW-01`).
    let tail_non_fresh: Vec<PersonId> = panel_ids
        .iter()
        .copied()
        .filter(|&pid| {
            let Some(p) = db.people.get(pid) else {
                return false;
            };
            db.ratings
                .get(&pid.to_string())
                .is_none_or(|r| !is_freshly_rated(r, p, abs_s, period_i))
        })
        .collect();
    let tail_pool = if tail_non_fresh.is_empty() {
        panel_ids
    } else {
        tail_non_fresh.as_slice()
    };

    // Wave-budget-proportional allocation with minimum floors so no non-empty tier starves.
    let watched_total = watched_vip.len() + watched_std.len();
    let dirty_total = dirty_cast.len() + dirty_active.len() + dirty_unrated.len();
    let mut rem = total_slots.saturating_sub(selected.len());
    let floor_alloc = |avail: usize, floor: usize, rem: &mut usize| -> usize {
        let take = avail.min(floor).min(*rem);
        *rem -= take;
        take
    };
    let mut watched_cap = floor_alloc(watched_total, 2, &mut rem);
    let mut god_cap = floor_alloc(god_touched.len(), 1, &mut rem);
    let mut dirty_cap = floor_alloc(dirty_total, 4, &mut rem);
    let mut top50_cap = floor_alloc(realm_top.len(), 5, &mut rem);
    let mut tail_cap = floor_alloc(tail_pool.len(), 2, &mut rem);
    // Distribute remaining slots proportionally: watched -> god -> dirty -> top50 -> tail.
    let share_extra = |avail: usize, cap: &mut usize, want: usize, rem: &mut usize| {
        let give = avail.saturating_sub(*cap).min(want).min(*rem);
        *cap += give;
        *rem -= give;
    };
    if rem > 0 {
        share_extra(watched_total, &mut watched_cap, rem / 3 + 1, &mut rem);
        share_extra(god_touched.len(), &mut god_cap, rem / 4 + 1, &mut rem);
        share_extra(dirty_total, &mut dirty_cap, rem / 2 + 1, &mut rem);
        share_extra(realm_top.len(), &mut top50_cap, rem / 2 + 1, &mut rem);
        share_extra(tail_pool.len(), &mut tail_cap, rem, &mut rem);
    }
    // Second spillover pass if any tier hit its own length before exhausting `rem`.
    while rem > 0 {
        let prev = rem;
        share_extra(dirty_total, &mut dirty_cap, rem, &mut rem);
        share_extra(realm_top.len(), &mut top50_cap, rem, &mut rem);
        share_extra(watched_total, &mut watched_cap, rem, &mut rem);
        share_extra(god_touched.len(), &mut god_cap, rem, &mut rem);
        share_extra(tail_pool.len(), &mut tail_cap, rem, &mut rem);
        if rem == prev {
            break;
        }
    }

    // Apply Tier 2: fair `2★` rotation + reserved `1★` slice so `1★` never permanently starves.
    if watched_cap > 0 {
        let std_reserve = if watched_std.is_empty() {
            0
        } else {
            watched_std.len().min((watched_cap / 4).max(1))
        };
        let vip_cap = watched_cap
            .saturating_sub(std_reserve)
            .min(watched_vip.len());
        let before = selected.len();
        push_rotated(&mut selected, &mut seen, &watched_vip, vip_cap, step);
        let added_vip = selected.len() - before;
        push_rotated(
            &mut selected,
            &mut seen,
            &watched_std,
            watched_cap.saturating_sub(added_vip),
            step,
        );
        // Drain any remaining `2★` into unused `1★` watched slots.
        let added_total = selected.len() - before;
        if added_total < watched_cap {
            push_rotated(
                &mut selected,
                &mut seen,
                &watched_vip,
                watched_cap - added_total,
                step,
            );
        }
    }

    // Apply Tier 3: God-touched NPCs.
    push_rotated(&mut selected, &mut seen, &god_touched, god_cap, step);

    // Apply Tier 4: Dirty cast -> dirty active/stale/provisional -> unrated.
    let mut dirty_left = dirty_cap;
    for pool in [&dirty_cast, &dirty_active, &dirty_unrated] {
        let before = selected.len();
        push_rotated(&mut selected, &mut seen, pool, dirty_left, step);
        dirty_left = dirty_left.saturating_sub(selected.len() - before);
    }

    // Apply Tier 5: Realm-top-50 non-fresh slice.
    push_rotated(&mut selected, &mut seen, &realm_top, top50_cap, step);

    // Apply Tier 6: Tail (preferring non-freshly-rated NPCs), up to remaining total budget.
    let slots_left = total_slots.saturating_sub(selected.len());
    let _ = tail_cap;
    push_rotated(&mut selected, &mut seen, tail_pool, slots_left, step);
    selected
}
