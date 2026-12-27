//! Secondary mutation handlers for `world_scripted_events.json` (`place_scar`,
//! `great_project_start`, `trade_partnership`, `royal_marriage`, `technique_dissemination`,
//! `sect_diplomacy`, `region_qi_shift`, `market_shock`, `sect_war_start`, `sect_war_end`,
//! `vassal_loyalty`).

use serde_json::{Value, json};
use sim_core::OrdMap;
use sim_state::WorldDb;
use sim_world::provinces::map_change;
use sim_world::sects::wars::{WarRecord, open_war};

use super::mutations::find_sect_by_key;
pub(super) use super::world_ops::{apply_rich_world_mutations, resolve_place_by_cid};

/// Applies array-or-object `region_qi_shift` scoped strictly to `region_id` + top `max_places`.
pub(super) fn apply_region_qi_shift(
    db: &mut WorldDb,
    val: &Value,
    year: i32,
    season: u32,
    ev_id: &str,
) {
    let items: Vec<&Value> = match val.as_array() {
        Some(arr) => arr.iter().collect(),
        None => vec![val],
    };
    for entry in items {
        let Some(reg_cid) = entry
            .get("region_id")
            .or_else(|| entry.get("region"))
            .and_then(Value::as_i64)
        else {
            continue;
        };
        let d_density = entry
            .get("d_density")
            .or_else(|| entry.get("delta"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .clamp(-0.15, 0.20);
        let mut push = OrdMap::new();
        if let Some(pobj) = entry.get("push").and_then(Value::as_object) {
            for (k, v) in pobj {
                if let Some(f) = v.as_f64() {
                    push.insert(k.clone(), f);
                }
            }
        }
        if d_density.abs() < 1e-9 && push.is_empty() {
            continue;
        }
        let max_places = entry
            .get("max_places")
            .and_then(Value::as_u64)
            .unwrap_or(5)
            .clamp(1, 12) as usize;
        let cause = entry.get("cause").and_then(Value::as_str).unwrap_or(ev_id);
        let target_reg = db
            .regions
            .iter()
            .find(|(_, r)| r.continent_id == Some(reg_cid))
            .map_or_else(|| format!("r{reg_cid}"), |(_, r)| r.id.clone());
        let mut candidates: Vec<(f64, String)> = db
            .places
            .iter()
            .filter(|(_, pl)| {
                pl.region_id.as_deref() == Some(target_reg.as_str()) && pl.qi.is_some()
            })
            .map(|(_, pl)| (pl.density.unwrap_or(1.0), pl.id.clone()))
            .collect();
        candidates.sort_by(|a, b| b.0.total_cmp(&a.0).then_with(|| a.1.cmp(&b.1)));
        for (_, pl_id) in candidates.into_iter().take(max_places) {
            let _ = map_change::scar(db, &pl_id, d_density, &push, year, season, cause);
        }
    }
}

/// Shared market-shock applier used by scripted events, cast-life scenarios, and evergreen cycles
/// (`IC-W15-M2-09` / `RC15-4A-P1-02`): strict market locality (`require_target_mk = true`) so
/// omitted or unresolvable `"sect"` is skipped instead of shocking every market worldwide.
pub fn apply_market_shock_val(db: &mut WorldDb, val: &Value, abs_season: i64) {
    apply_market_shock_scoped(db, val, abs_season, None, 4, true);
}

/// Scoped market-shock applier (`RC4A-P1-04`): event effects pass `default_mk` (local market),
/// `default_duration = 2`, and `require_target_mk = true` so omitted `"sect"` shocks ONLY the
/// actor's local market for 2 seasons instead of all markets worldwide for 4 seasons.
pub fn apply_market_shock_scoped(
    db: &mut WorldDb,
    val: &Value,
    abs_season: i64,
    default_mk: Option<&str>,
    default_duration: i64,
    require_target_mk: bool,
) {
    let key = "w_market_shocks".to_owned();
    let mut entry = db.world.extras.get(&key).cloned().unwrap_or_default();
    let mut list: Vec<Value> = entry
        .get("items")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    // Prune expired shocks on write so `w_market_shocks["items"]` stays bounded (`>` matches `scenarios.rs:466`).
    list.retain(|x| {
        x.get("expires_season")
            .and_then(Value::as_i64)
            .is_none_or(|exp| exp > abs_season)
    });
    let items: Vec<&Value> = match val.as_array() {
        Some(arr) => arr.iter().collect(),
        None => vec![val],
    };
    let facts = crate::data_cache::story_data();
    for item in items {
        let mut s_val = item.clone();
        if let Some(obj) = s_val.as_object_mut() {
            let dur = obj
                .get("duration_seasons")
                .and_then(Value::as_i64)
                .unwrap_or(default_duration)
                .clamp(1, 24);
            let gk = obj
                .get("good_kind")
                .or_else(|| obj.get("class_id"))
                .and_then(Value::as_str)
                .unwrap_or("herb")
                .to_owned();
            let delta = obj
                .get("delta")
                .and_then(Value::as_f64)
                .unwrap_or(0.15)
                .clamp(-0.6, 1.0);
            let (p_min, p_max) = facts.facts.price_band(&gk);
            let sect_spec = obj
                .get("sect")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty());
            let target_mk = if let Some(sk) = sect_spec {
                find_sect_by_key(db, sk).and_then(|sid| resolve_market_id_for_sect(db, sid))
            } else {
                default_mk.map(str::to_owned)
            };
            // Skip instead of shocking every market worldwide when an explicit `sect` fails lookup
            // or when a scoped event shock cannot resolve any local market.
            if (sect_spec.is_some() || require_target_mk) && target_mk.is_none() {
                continue;
            }
            let hits = apply_price_shock_to_markets(
                db,
                &MarketShockSpec {
                    only_mk: target_mk.as_deref(),
                    gk: &gk,
                    delta,
                    dur,
                    abs_season,
                    p_min,
                    p_max,
                },
            );
            if hits > 0 {
                obj.insert("expires_season".to_owned(), json!(abs_season + dur));
                list.push(s_val);
            }
        }
    }
    entry.insert("items".to_owned(), Value::Array(list));
    db.world.extras.insert(key, entry);
}

pub(super) fn resolve_market_id_for_sect(db: &WorldDb, sid: sim_core::SectId) -> Option<String> {
    let direct = format!("mk:{sid}");
    if db.markets.contains_key(&direct) {
        return Some(direct);
    }
    let srec = db.sects.get(sid)?;
    let reg_id = srec.region_id.clone().or_else(|| {
        srec.hq_place_id
            .as_deref()
            .and_then(crate::data_cache::parse_place_id_any)
            .and_then(|pl| db.places.get(pl))
            .and_then(|pl| pl.region_id.clone())
    });
    if let Some(rid) = reg_id {
        let mk_id = sim_world::economy::world_economy::market_of_region(db, &rid);
        if !mk_id.is_empty() && db.markets.contains_key(&mk_id) {
            return Some(mk_id);
        }
    }
    srec.lord_id
        .as_deref()
        .map(|l| format!("mk:{l}"))
        .filter(|m| db.markets.contains_key(m))
}

pub(super) struct MarketShockSpec<'a> {
    pub(super) only_mk: Option<&'a str>,
    pub(super) gk: &'a str,
    pub(super) delta: f64,
    pub(super) dur: i64,
    pub(super) abs_season: i64,
    pub(super) p_min: f64,
    pub(super) p_max: f64,
}

pub(super) fn apply_price_shock_to_markets(db: &mut WorldDb, spec: &MarketShockSpec<'_>) -> usize {
    let keys: Vec<String> = match spec.only_mk {
        Some(m) => vec![m.to_owned()],
        None => db
            .markets
            .iter()
            .map(|(k, _)| k.clone())
            .filter(|k| k.starts_with("mk:") && k != "mk_links")
            .collect(),
    };
    let mut hit_markets = 0usize;
    for mk_id in keys {
        let Some(mk) = db.markets.get_mut(&mk_id) else {
            continue;
        };
        let mut hit_in_mk = 0usize;
        for bucket_key in ["classes", "crafted"] {
            if let Some(bucket) = mk.fields.get_mut(bucket_key).and_then(Value::as_object_mut) {
                for (cid, val) in bucket.iter_mut() {
                    if let Some(cl) = val.as_object_mut() {
                        let k = cl.get("kind").and_then(Value::as_str).unwrap_or("");
                        if cid == spec.gk || k == spec.gk {
                            let cur = cl.get("p").and_then(Value::as_f64).unwrap_or(1.0);
                            cl.insert(
                                "p".to_owned(),
                                json!((cur * (1.0 + spec.delta)).clamp(spec.p_min, spec.p_max)),
                            );
                            hit_in_mk += 1;
                        }
                    }
                }
            }
        }
        if hit_in_mk == 0 {
            continue;
        }
        hit_markets += 1;
        let mut shocks = mk
            .fields
            .get("event_shocks")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        shocks.retain(|x| {
            x.get("expires_season")
                .and_then(Value::as_i64)
                .is_none_or(|exp| exp > spec.abs_season)
        });
        shocks.push(json!({
            "kind": spec.gk,
            "delta": spec.delta,
            "expires_season": spec.abs_season + spec.dur,
        }));
        mk.fields
            .insert("event_shocks".to_owned(), Value::Array(shocks));
    }
    hit_markets
}

/// Applies array-or-object `market_shock` entries with explicit `expires_season`.
pub(super) fn apply_market_shocks(db: &mut WorldDb, val: &Value, abs_season: i64) {
    apply_market_shock_val(db, val, abs_season);
}

/// Applies array-or-object `sect_war_start` using live schema (`attacker`, `defender`, `goal_kind`, `place`).
pub(super) fn apply_sect_war_start(db: &mut WorldDb, val: &Value, year: i32, season: u32) {
    let items: Vec<&Value> = match val.as_array() {
        Some(arr) => arr.iter().collect(),
        None => vec![val],
    };
    for w in items {
        let a_key = w
            .get("attacker")
            .or_else(|| w.get("a"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let b_key = w
            .get("defender")
            .or_else(|| w.get("b"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let goal = w
            .get("goal_name")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| {
                w.get("goal_kind")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            })
            .unwrap_or("border_clash");
        let goal_threshold = w
            .get("threshold")
            .or_else(|| w.get("goal_threshold"))
            .and_then(Value::as_i64)
            .filter(|&v| v > 0)
            .unwrap_or(100);
        let target_region = w.get("place").and_then(Value::as_i64).and_then(|cid| {
            let pl_key = resolve_place_by_cid(db, cid)?;
            crate::data_cache::parse_place_id_any(&pl_key)
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.region_id.clone())
        });
        if let (Some(sa), Some(sb)) = (find_sect_by_key(db, a_key), find_sect_by_key(db, b_key))
            && sa != sb
        {
            open_war(
                db,
                &WarRecord {
                    attacker: sa,
                    defender: sb,
                    goal: goal.to_owned(),
                    target_region,
                    warscore: 0,
                    goal_threshold,
                    started_year: year,
                    started_season: season,
                },
            );
        }
    }
}

/// Applies array-or-object `sect_war_end` removing matching active wars and setting relation/truce.
/// Returns `true` when at least one active war between the pair was actually ended (`RC4A-P3-06`).
pub(super) fn apply_sect_war_end(db: &mut WorldDb, val: &Value) -> bool {
    let items: Vec<&Value> = match val.as_array() {
        Some(arr) => arr.iter().collect(),
        None => vec![val],
    };
    let mut any_ended = false;
    for w in items {
        let a_key = w
            .get("a")
            .or_else(|| w.get("attacker"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let b_key = w
            .get("b")
            .or_else(|| w.get("defender"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let rel = w
            .get("relation")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .unwrap_or("truce");
        // Default truce matches v1 `scripted_world_events.gd:1234` (`16` seasons).
        let truce_s = w.get("truce_seasons").and_then(Value::as_i64).unwrap_or(16);
        if let (Some(sa), Some(sb)) = (find_sect_by_key(db, a_key), find_sect_by_key(db, b_key)) {
            let a_active = db
                .sects
                .get(sa)
                .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active");
            let b_active = db
                .sects
                .get(sb)
                .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active");
            if !a_active || !b_active {
                continue;
            }
            let (as_, bs_) = (sa.to_string(), sb.to_string());
            if crate::cast_life::marriages::are_sects_at_war(db, &as_, &bs_) {
                any_ended = true;
            }
            let matches_pair = |row: &Value| {
                let wa = row
                    .get("a")
                    .or_else(|| row.get("attacker"))
                    .and_then(Value::as_str)
                    .unwrap_or("");
                let wd = row
                    .get("d")
                    .or_else(|| row.get("defender"))
                    .or_else(|| row.get("b"))
                    .and_then(Value::as_str)
                    .unwrap_or("");
                (wa == as_ && wd == bs_) || (wa == bs_ && wd == as_)
            };
            let mut archived_rows: Vec<Value> = Vec::new();
            if let Some(w_wars) = db.world.w_wars.as_mut()
                && let Some(wars_v) = w_wars.get_mut("wars")
            {
                match wars_v {
                    Value::Array(list) => {
                        for row in list.iter() {
                            if matches_pair(row) {
                                archived_rows.push(row.clone());
                            }
                        }
                        list.retain(|row| !matches_pair(row));
                    }
                    Value::Object(map) => {
                        for row in map.values() {
                            if matches_pair(row) {
                                archived_rows.push(row.clone());
                            }
                        }
                        map.retain(|_, row| !matches_pair(row));
                    }
                    _ => {}
                }
            }
            if !archived_rows.is_empty() {
                let abs_now = crate::story_facts::abs_season_of_db(db);
                let end_year = abs_now.div_euclid(crate::story_facts::SEASONS_PER_YEAR) as i32;
                let end_season = abs_now
                    .rem_euclid(crate::story_facts::SEASONS_PER_YEAR)
                    .max(0) as u32;
                let ledgers = db
                    .world
                    .w_world_ledgers
                    .get_or_insert_with(Default::default);
                let mut hist = match ledgers.shift_remove("wars") {
                    Some(Value::Array(arr)) => arr,
                    _ => Vec::new(),
                };
                for row in archived_rows {
                    let wa = row
                        .get("a")
                        .or_else(|| row.get("attacker"))
                        .and_then(Value::as_str)
                        .unwrap_or(&as_);
                    let wd = row
                        .get("d")
                        .or_else(|| row.get("defender"))
                        .or_else(|| row.get("b"))
                        .and_then(Value::as_str)
                        .unwrap_or(&bs_);
                    let sy = row
                        .get("start_year")
                        .or_else(|| row.get("started_year"))
                        .and_then(Value::as_i64)
                        .map_or(end_year, |y| y as i32);
                    let ss = row
                        .get("start_season")
                        .or_else(|| row.get("started_season"))
                        .and_then(Value::as_u64)
                        .map_or(end_season, |s| s as u32);
                    let cas = row.get("casualties").and_then(Value::as_u64).unwrap_or(0);
                    let goal = row.get("goal").and_then(Value::as_str).unwrap_or("");
                    let war_id = format!("war:{wa}:{wd}:{sy}:{ss}");
                    let entry = json!({
                        "id": war_id,
                        "war_id": war_id,
                        "a": wa,
                        "attacker": wa,
                        "d": wd,
                        "defender": wd,
                        "goal": goal,
                        "outcome": "scripted_truce",
                        "status": "ended",
                        "winner": "",
                        "winner_sect_id": "",
                        "start_year": sy,
                        "start_season": ss,
                        "end_year": end_year,
                        "end_season": end_season,
                        "year": end_year,
                        "casualties": cas,
                    });
                    if let Some(ex) = hist.iter_mut().find(|w| {
                        w.get("war_id")
                            .or_else(|| w.get("id"))
                            .and_then(Value::as_str)
                            == Some(war_id.as_str())
                    }) {
                        *ex = entry;
                    } else {
                        hist.push(entry);
                    }
                }
                ledgers.insert("wars".to_owned(), Value::Array(hist));
            }
            for (src, dst) in [(sa, bs_), (sb, as_)] {
                if let Some(s) = db.sects.get_mut(src) {
                    if let Some(wars_v) = s.wars.as_mut() {
                        match wars_v {
                            Value::Array(arr) => arr.retain(|v| v.as_str() != Some(dst.as_str())),
                            Value::Object(map) => {
                                map.remove(&dst);
                            }
                            _ => {}
                        }
                    }
                    let mut m = s
                        .relation
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    m.insert(dst.clone(), Value::String(rel.to_owned()));
                    s.relation = Some(Value::Object(m));
                    if rel == "pact" {
                        // Always clear stale truce when upgrading to `"pact"` (`RC4A-P2-14`).
                        if let Some(tr) = s.truce.as_mut().and_then(Value::as_object_mut) {
                            tr.remove(&dst);
                        }
                    } else if truce_s > 0 {
                        let mut tr = s
                            .truce
                            .as_ref()
                            .and_then(Value::as_object)
                            .cloned()
                            .unwrap_or_default();
                        let cur = tr.get(&dst).and_then(Value::as_i64).unwrap_or(0);
                        tr.insert(dst, json!(cur.max(truce_s)));
                        s.truce = Some(Value::Object(tr));
                    }
                }
            }
        }
    }
    any_ended
}

/// Applies array-or-object `vassal_loyalty` (`[{"vassal": "...", "delta": -6}]`).
pub(super) fn apply_vassal_loyalty(db: &mut WorldDb, val: &Value, fallback_sect: Option<&str>) {
    let items: Vec<&Value> = match val.as_array() {
        Some(arr) => arr.iter().collect(),
        None => vec![val],
    };
    for entry in items {
        let sk = entry
            .get("vassal")
            .or_else(|| entry.get("sect"))
            .and_then(Value::as_str)
            .or(fallback_sect)
            .unwrap_or("");
        let delta = entry
            .get("delta")
            .and_then(Value::as_f64)
            .or_else(|| entry.as_f64())
            .unwrap_or(0.0);
        if !sk.is_empty()
            && let Some(sid) = find_sect_by_key(db, sk)
            && let Some(s) = db.sects.get_mut(sid)
            && s.status.as_deref().unwrap_or("active") == "active"
        {
            // Write typed `SectRecord.loyalty` (v1 default 60.0) and sync `loyalty_state`.
            let cur = s.loyalty.unwrap_or(60.0);
            let next = (cur + delta).clamp(0.0, 100.0);
            s.loyalty = Some(next);
            let has_lord = s.lord_id.as_deref().is_some_and(|l| !l.trim().is_empty());
            let lstate = sim_world::sects::loyalty_state(next, has_lord);
            s.loyalty_state = Some(Value::String(lstate.to_owned()));
        }
    }
}

/// Applies symmetric diplomatic deltas between two sects.
/// `truce_seasons` is a relative countdown in seasons (`Some(0)` clears any active truce).
pub fn apply_pairwise_sect_change_ex(
    db: &mut WorldDb,
    a_key: &str,
    b_key: &str,
    delta: f64,
    grudge_delta: f64,
    relation: Option<&str>,
    truce_seasons: Option<i64>,
) {
    let val = json!({ "a": a_key, "b": b_key });
    apply_pairwise_sect_change_val(db, &val, relation, delta, grudge_delta, truce_seasons);
}

pub(super) fn apply_pairwise_sect_change_val(
    db: &mut WorldDb,
    val: &Value,
    relation: Option<&str>,
    delta: f64,
    grudge_delta: f64,
    truce_seasons: Option<i64>,
) {
    let a_key = val.get("a").and_then(Value::as_str).unwrap_or("");
    let b_key = val.get("b").and_then(Value::as_str).unwrap_or("");
    if let (Some(sa), Some(sb)) = (find_sect_by_key(db, a_key), find_sect_by_key(db, b_key))
        && sa != sb
    {
        let (as_, bs_) = (sa.to_string(), sb.to_string());
        let at_war = crate::cast_life::marriages::are_sects_at_war(db, &as_, &bs_);
        let effective_rel = relation.filter(|r| !at_war || *r == "war");
        for (src, dst) in [(sa, bs_), (sb, as_)] {
            if let Some(s) = db.sects.get_mut(src) {
                let need_att_floor = matches!(effective_rel, Some("pact" | "feud"));
                if delta.abs() > 1e-9 || need_att_floor {
                    let mut att = s
                        .attitude
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    let cur = att.get(&dst).and_then(Value::as_f64).unwrap_or(0.0);
                    let mut next = (cur + delta).clamp(-100.0, 100.0);
                    if effective_rel == Some("pact") {
                        next = next.max(45.0);
                    } else if effective_rel == Some("feud") {
                        next = next.min(-45.0);
                    }
                    att.insert(dst.clone(), json!(next));
                    s.attitude = Some(Value::Object(att));
                }
                if grudge_delta.abs() > 1e-9 {
                    let mut gr = s
                        .grudge
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    // Canonical `SectRecord.grudge` is non-positive (`-100.0..=0.0`,
                    // matching `sect_politics.gd:1529-1530`: `clampf(cur - grudge_delta, -100, 0)`).
                    let cur = gr.get(&dst).and_then(Value::as_f64).unwrap_or(0.0);
                    gr.insert(dst.clone(), json!((cur - grudge_delta).clamp(-100.0, 0.0)));
                    s.grudge = Some(Value::Object(gr));
                }
                let eff_truce = if matches!(effective_rel, Some("peace" | "pact" | "feud")) {
                    Some(0)
                } else {
                    truce_seasons
                };
                if let Some(seasons) = eff_truce {
                    let mut tr = s
                        .truce
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    if seasons <= 0 {
                        tr.remove(&dst);
                    } else {
                        let cur = tr.get(&dst).and_then(Value::as_i64).unwrap_or(0);
                        tr.insert(dst.clone(), json!(cur.max(seasons)));
                    }
                    s.truce = Some(Value::Object(tr));
                }
                if let Some(rel_str) = effective_rel {
                    let mut m = s
                        .relation
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    m.insert(dst, Value::String(rel_str.to_owned()));
                    s.relation = Some(Value::Object(m));
                }
            }
        }
    }
}
