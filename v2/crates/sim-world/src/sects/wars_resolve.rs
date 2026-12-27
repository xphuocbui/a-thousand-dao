//! Seasonal war resolution (Formula F8/F9), casualties, weariness truces, and defense multipliers.
//!
//! Extracted from `sects/wars.rs` to stay well under the 780-LOC cap (`RC03-P1-20`, `RC03-P1-21`).

use serde_json::{Map, Value};
use sim_core::{GodotPcg32, IdKey, OrdMap, PersonId, SectId, SimResult, gmath};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

use super::wars_log::{log_war_mega_battle, log_war_truce};
use super::wars_state::{has_active_war, remove_active_war, set_relation_pair};
use super::{conclude_war, conclude_war_failed, sanitize_fallen_roster};
use crate::demographics::s2_people::fast_parse_place_id;
use crate::demographics::traits_grant::{DEFAULT_GAINED_FADE_SEASONS, grant_gained_trait};
use crate::demographics::{DeathRequest, npc_death_war};
use crate::sects::economy;

const DEF_SEAT: f64 = 1.2;
const FORTUNE_MIN: f64 = 0.85;
const FORTUNE_MAX: f64 = 1.15;
const LOSS_K: f64 = 0.013;
const WAR_COST_SHARE: f64 = 0.5;
const MILITARY_DROP_EVERY: i64 = 4;
const WEARINESS_BASE: f64 = 4.6;
const WEARINESS_LOSS_K: f64 = 80.0;
const WEARINESS_SCORE_K: f64 = 0.08;
const WEARINESS_LIMIT: f64 = 40.0;
const COLD_PEACE_DRIFT: f64 = 8.0;
const HO_THANH_STAGES: i64 = 4;
const HO_THANH_DEF_M: f64 = 0.08;
const HO_THANH_DEF_C: f64 = 0.5;

/// Formula F8 defense multiplier for a defending sect (seat bonus + `ho_thanh_dai_tran` dome).
/// Military investment is already included in `strengths()` and is never double-counted here.
#[must_use]
pub fn war_defense_mult(db: &WorldDb, defender: SectId) -> f64 {
    let seat = db.sects.get(defender).and_then(|s| s.region_id.as_deref());
    war_defense_mult_for(db, defender, seat, "region")
}

/// Formula F8 defense multiplier scoped to a specific war target (`goal`, `target_id`).
#[must_use]
pub fn war_defense_mult_for(
    db: &WorldDb,
    defender: SectId,
    target_id: Option<&str>,
    goal: &str,
) -> f64 {
    let Some(s) = db.sects.get(defender) else {
        return 1.0;
    };
    let seat_region = s.region_id.as_deref().unwrap_or("");
    let is_seat =
        goal == "region" && target_id.is_some_and(|tid| !tid.is_empty() && tid == seat_region);
    let base_def = if is_seat { DEF_SEAT } else { 1.0 };
    let target_rid = war_target_region_id(db, s.region_id.as_deref(), target_id, goal);
    if target_rid.is_empty() || db.great_projects.is_empty() {
        return base_def;
    }
    let mut best_wall = 0.0_f64;
    for (_, gp) in db.great_projects.iter() {
        if gp.kind != "ho_thanh_dai_tran" {
            continue;
        }
        if gp.standing_state != crate::provinces::great_projects::STANDING_INTACT {
            continue;
        }
        if crate::provinces::great_projects::effective_stage(gp) < HO_THANH_STAGES {
            continue;
        }
        let gp_rid = fast_parse_place_id(&gp.place_id)
            .and_then(|pl_id| db.places.get(pl_id))
            .and_then(|pl| pl.region_id.as_deref())
            .unwrap_or("");
        if gp_rid != target_rid {
            continue;
        }
        let z = HO_THANH_DEF_C * ((1 + gp.refinement.max(0)) as f64);
        let bonus = HO_THANH_DEF_M * (z / (1.0 + z));
        if bonus > best_wall {
            best_wall = bonus;
        }
    }
    base_def + best_wall
}

fn war_target_region_id(
    db: &WorldDb,
    defender_seat: Option<&str>,
    target_id: Option<&str>,
    goal: &str,
) -> String {
    if let Some(gid) = target_id.filter(|t| !t.is_empty()) {
        if goal == "region" {
            return gid.to_owned();
        }
        if goal == "site"
            && let Some(pl) = fast_parse_place_id(gid).and_then(|pl_id| db.places.get(pl_id))
            && let Some(rid) = pl.region_id.as_deref()
        {
            return rid.to_owned();
        }
        if goal == "vassal"
            && let Ok(vsid) = gid.parse::<SectId>()
            && let Some(vs) = db.sects.get(vsid)
            && let Some(rid) = vs.region_id.as_deref()
        {
            return rid.to_owned();
        }
    }
    defender_seat.unwrap_or("").to_owned()
}

/// Advances all active wars, concluding decisive wars and returning the number concluded.
pub fn resolve_wars(
    db: &mut WorldDb,
    strength: &OrdMap<SectId, f64>,
    year: i32,
    season: u32,
    rng: &mut GodotPcg32,
) -> SimResult<usize> {
    let (concluded, _deaths) = resolve_wars_with_stats(db, strength, year, season, rng)?;
    Ok(concluded)
}

/// Advances all active wars with full F9 fortune, casualties, war cost, military decay,
/// weariness truces, and forced-truce integrity. Returns `(wars_concluded, war_deaths)`.
pub fn resolve_wars_with_stats(
    db: &mut WorldDb,
    strength: &OrdMap<SectId, f64>,
    year: i32,
    season: u32,
    rng: &mut GodotPcg32,
) -> SimResult<(usize, u64)> {
    let eco = economy::sect_economy_config_current();
    resolve_wars_with_stats_cfg(db, &eco, strength, year, season, rng)
}

fn seed_from_world_meta(db: &WorldDb) -> u64 {
    db.world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("seed").or_else(|| m.get("game_seed")))
        .and_then(|v| {
            v.as_u64()
                .or_else(|| v.as_i64().map(|i| i as u64))
                .or_else(|| v.as_str().and_then(sim_state::parse_godot_u64))
        })
        .unwrap_or(0)
}

/// Advances all active wars using an explicitly threaded [`economy::SectEconomyConfig`]
/// (`RC6-03-P1-18`), returning `(wars_concluded, war_deaths)`.
pub fn resolve_wars_with_stats_cfg(
    db: &mut WorldDb,
    eco: &economy::SectEconomyConfig,
    strength: &OrdMap<SectId, f64>,
    year: i32,
    season: u32,
    rng: &mut GodotPcg32,
) -> SimResult<(usize, u64)> {
    let game_seed = seed_from_world_meta(db);
    resolve_wars_with_stats_cfg_seeded(db, eco, strength, year, season, game_seed, rng)
}

/// Advances all active wars using an explicitly threaded [`economy::SectEconomyConfig`] and
/// per-war keyed RNG (`ADR-0002`, `RC3B-P1-06`), consuming `0` draws from `rng`.
pub fn resolve_wars_with_stats_cfg_seeded(
    db: &mut WorldDb,
    eco: &economy::SectEconomyConfig,
    strength: &OrdMap<SectId, f64>,
    year: i32,
    season: u32,
    game_seed: u64,
    _rng: &mut GodotPcg32,
) -> SimResult<(usize, u64)> {
    let wars_raw: Vec<Value> = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    if wars_raw.is_empty() {
        return Ok((0, 0));
    }
    let mut survivors: Vec<Value> = Vec::new();
    let mut concluded = 0usize;
    let mut war_deaths = 0u64;

    for raw in wars_raw {
        let Some(obj) = raw.as_object() else {
            continue;
        };
        if obj
            .get("_forced_truce")
            .and_then(Value::as_bool)
            .unwrap_or(false)
            || obj.get("status").and_then(Value::as_str) == Some("ended")
        {
            continue;
        }
        let (Some(a), Some(d)) = (
            obj.get("a")
                .and_then(Value::as_str)
                .and_then(|s| s.parse::<SectId>().ok()),
            obj.get("d")
                .and_then(Value::as_str)
                .and_then(|s| s.parse::<SectId>().ok()),
        ) else {
            continue;
        };
        // Skip wars forcibly truced by an earlier `compact_enforce` or fall in this same tick.
        if !has_active_war(db, a, d) {
            continue;
        }
        let a_active = db
            .sects
            .get(a)
            .is_some_and(|s| s.status.as_deref() == Some("active"));
        let d_active = db
            .sects
            .get(d)
            .is_some_and(|s| s.status.as_deref() == Some("active"));
        if !a_active || !d_active {
            remove_active_war(db, a, d);
            set_relation_pair(db, a, d, "peace");
            continue;
        }

        let goal = obj
            .get("goal")
            .and_then(Value::as_str)
            .or_else(|| {
                obj.get("goal")
                    .and_then(Value::as_object)
                    .and_then(|g| g.get("kind"))
                    .and_then(Value::as_str)
            })
            .unwrap_or("region")
            .to_owned();
        // Include `target_vassal` (`RC6-03-P1-21`, parity with `wars.rs:186`) before `war_defense_mult_for`.
        // Extract each key as a non-empty `&str` so a stored `null` on `target_region` never masks `target_vassal`.
        let non_empty_str = |k: &str| obj.get(k).and_then(Value::as_str).filter(|s| !s.is_empty());
        let target_id = non_empty_str("goal_id")
            .or_else(|| non_empty_str("target_region"))
            .or_else(|| non_empty_str("target_vassal"))
            .or_else(|| {
                obj.get("goal")
                    .and_then(Value::as_object)
                    .and_then(|g| g.get("id"))
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            })
            .map(str::to_owned);

        // Formula F9 fortune rolls on per-war keyed stream (`sect_politics.gd:2945-2948`, ADR-0002).
        let war_id = obj
            .get("id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| format!("{a}:{d}"));
        let abs_season = i64::from(year) * 4 + i64::from(season);
        let mut wrng = GodotPcg32::keyed_str(&format!("{game_seed}:war:{war_id}:{abs_season}"));
        let ea = FORTUNE_MIN + f64::from(wrng.randf()) * (FORTUNE_MAX - FORTUNE_MIN);
        let ed = FORTUNE_MIN + f64::from(wrng.randf()) * (FORTUNE_MAX - FORTUNE_MIN);
        let sa = strength.get(&a).copied().unwrap_or(1.0).max(0.0);
        let sd = strength.get(&d).copied().unwrap_or(1.0).max(0.0);
        let ta = sa * ea;
        let td = sd * war_defense_mult_for(db, d, target_id.as_deref(), &goal) * ed;
        let dws = gmath::round(20.0 * (ta - td) / (ta + td).max(1e-9)) as i64;
        let prev_score = obj
            .get("warscore")
            .or_else(|| obj.get("ws"))
            .and_then(Value::as_i64)
            .unwrap_or(0);
        let score = prev_score + dws;
        let seasons = obj.get("seasons").and_then(Value::as_i64).unwrap_or(0) + 1;

        let denom_s = (sa + sd).max(1e-9);
        let la = LOSS_K * sd / denom_s;
        let ld = LOSS_K * sa / denom_s;
        let cas_a = apply_war_casualties(db, a, la, year, season)?;
        let cas_d = apply_war_casualties(db, d, ld, year, season)?;
        let season_cas = cas_a.saturating_add(cas_d);
        war_deaths = war_deaths.saturating_add(season_cas);
        let both_great = db
            .sects
            .get(a)
            .is_some_and(|s| s.kind.as_deref() == Some("great"))
            && db
                .sects
                .get(d)
                .is_some_and(|s| s.kind.as_deref() == Some("great"));
        if season_cas >= 12 || (both_great && season_cas >= 6) {
            let battle_place = resolve_battle_place(db, d, target_id.as_deref(), &goal);
            log_war_mega_battle(db, a, d, &battle_place, season_cas, year, season);
        }

        let w_a = obj.get("w_a").and_then(Value::as_f64).unwrap_or(0.0)
            + WEARINESS_BASE
            + WEARINESS_LOSS_K * la
            + (-(dws as f64)).max(0.0) * WEARINESS_SCORE_K;
        let w_d = obj.get("w_d").and_then(Value::as_f64).unwrap_or(0.0)
            + WEARINESS_BASE
            + WEARINESS_LOSS_K * ld
            + (dws as f64).max(0.0) * WEARINESS_SCORE_K;

        for sid in [a, d] {
            charge_war_cost(db, sid)?;
            if seasons % MILITARY_DROP_EVERY == 0 {
                let is_ck_enforce = goal == "compact_enforce"
                    && db.sects.get(sid).is_some_and(|s| {
                        s.doctrine.as_ref().and_then(Value::as_str) == Some("compact_keeper")
                    });
                if !is_ck_enforce {
                    drop_military_level_cfg(db, eco, sid);
                }
            }
        }

        let thresh = obj
            .get("goal_threshold")
            .and_then(Value::as_i64)
            .or_else(|| {
                obj.get("goal")
                    .and_then(Value::as_object)
                    .and_then(|g| g.get("threshold"))
                    .and_then(Value::as_i64)
            })
            .unwrap_or(60)
            .max(1);

        let end = if score >= thresh {
            "won"
        } else if score <= -thresh {
            "failed"
        } else if (score > 0 && w_a >= WEARINESS_LIMIT)
            || (score < 0 && w_d >= WEARINESS_LIMIT)
            || (score == 0 && (w_a >= WEARINESS_LIMIT || w_d >= WEARINESS_LIMIT))
        {
            "truce"
        } else if score > 0 && w_d >= WEARINESS_LIMIT && score.abs() * 2 >= thresh {
            "won"
        } else if score < 0 && w_a >= WEARINESS_LIMIT && score.abs() * 2 >= thresh {
            "failed"
        } else {
            ""
        };

        match end {
            "won" => {
                crate::sects::wars_ledger::add_active_war_casualties(db, a, d, season_cas);
                conclude_war(db, a, d, year, season)?;
                concluded += 1;
            }
            "failed" => {
                crate::sects::wars_ledger::add_active_war_casualties(db, a, d, season_cas);
                conclude_war_failed(db, a, d, &goal, year, season);
                concluded += 1;
            }
            "truce" => {
                let sy = obj
                    .get("start_year")
                    .or_else(|| obj.get("started_year"))
                    .and_then(Value::as_i64)
                    .map_or(year, |y| y as i32);
                let ss = obj
                    .get("start_season")
                    .or_else(|| obj.get("started_season"))
                    .and_then(Value::as_u64)
                    .map_or(season, |s| s as u32);
                let tot_cas = obj
                    .get("casualties")
                    .and_then(Value::as_u64)
                    .unwrap_or(0)
                    .saturating_add(season_cas);
                apply_cold_peace_drift(db, a, d);
                remove_active_war(db, a, d);
                set_relation_pair(db, a, d, "truce");
                if let Some(wm) = db.world.w_wars.as_mut() {
                    let mut tc = match wm.shift_remove("truce_count") {
                        Some(Value::Object(m)) => m,
                        _ => Map::new(),
                    };
                    let pk = if a.get() < d.get() {
                        format!("{a}|{d}")
                    } else {
                        format!("{d}|{a}")
                    };
                    let prev_n = tc.get(&pk).and_then(Value::as_i64).unwrap_or(0);
                    tc.insert(pk, Value::from(prev_n + 1));
                    wm.insert("truce_count".to_owned(), Value::Object(tc));
                }
                crate::sects::wars_ledger::record_war_in_ledger(
                    db,
                    &crate::sects::wars_ledger::WarLedgerEntry {
                        attacker: a,
                        defender: d,
                        winner: None,
                        goal: &goal,
                        outcome: "truce",
                        start_year: sy,
                        start_season: ss,
                        end_year: year,
                        end_season: season,
                        casualties: tot_cas,
                    },
                );
                log_war_truce(db, a, d, year, season);
                concluded += 1;
            }
            _ => {
                let mut next = obj.clone();
                next.insert("warscore".to_owned(), Value::from(score));
                next.remove("ws");
                next.insert("seasons".to_owned(), Value::from(seasons));
                next.insert("w_a".to_owned(), Value::from(w_a));
                next.insert("w_d".to_owned(), Value::from(w_d));
                let prev_cas = next.get("casualties").and_then(Value::as_u64).unwrap_or(0);
                next.insert(
                    "casualties".to_owned(),
                    Value::from(prev_cas.saturating_add(cas_a + cas_d)),
                );
                survivors.push(Value::Object(next));
            }
        }
    }

    // Filter survivors against currently active sects AND active war table so forced truces
    // or fallen-sect wars can never be resurrected.
    survivors.retain(|v| {
        if v.get("_forced_truce")
            .and_then(Value::as_bool)
            .unwrap_or(false)
            || v.get("status").and_then(Value::as_str) == Some("ended")
        {
            return false;
        }
        let Some(a) = v
            .get("a")
            .and_then(Value::as_str)
            .and_then(|s| s.parse::<SectId>().ok())
        else {
            return false;
        };
        let Some(d) = v
            .get("d")
            .and_then(Value::as_str)
            .and_then(|s| s.parse::<SectId>().ok())
        else {
            return false;
        };
        let a_ok = db
            .sects
            .get(a)
            .is_some_and(|s| s.status.as_deref() == Some("active"));
        let d_ok = db
            .sects
            .get(d)
            .is_some_and(|s| s.status.as_deref() == Some("active"));
        a_ok && d_ok && has_active_war(db, a, d)
    });
    if let Some(wm) = db.world.w_wars.as_mut() {
        wm.insert("wars".to_owned(), Value::Array(survivors));
    }
    Ok((concluded, war_deaths))
}

fn resolve_battle_place(
    db: &WorldDb,
    defender: SectId,
    target_id: Option<&str>,
    goal: &str,
) -> String {
    if let Some(tid) = target_id.filter(|s| !s.is_empty()) {
        if goal == "site" && fast_parse_place_id(tid).is_some() {
            return tid.to_owned();
        }
        if goal == "region"
            && let Some((_, pl)) = db
                .places
                .iter()
                .find(|(_, pl)| pl.region_id.as_deref() == Some(tid))
        {
            return pl.id.clone();
        }
    }
    db.sects
        .get(defender)
        .and_then(|s| s.hq_place_id.clone())
        .unwrap_or_default()
}

fn apply_war_casualties(
    db: &mut WorldDb,
    sid: SectId,
    share: f64,
    year: i32,
    season: u32,
) -> SimResult<u64> {
    if share <= 0.0 {
        return Ok(0);
    }
    let (is_great, leader_id_opt) = db.sects.get(sid).map_or((false, None), |s| {
        (
            s.kind.as_deref() == Some("great"),
            s.leader_id
                .as_deref()
                .and_then(|l| l.parse::<PersonId>().ok()),
        )
    });
    let mut alive: Vec<(i64, PersonId)> = db
        .by_sect(sid)
        .iter()
        .copied()
        .filter_map(|pid| {
            let p = db.people.get(pid)?;
            if !p.alive
                || p.is_player
                || p.is_beast
                || !p.cast_key.as_deref().unwrap_or("").is_empty()
            {
                return None;
            }
            Some((p.realm_index, pid))
        })
        .collect();
    if alive.is_empty() {
        return Ok(0);
    }
    let dead_n = (gmath::floori(share * (alive.len() as f64)) as usize).min(alive.len());
    if dead_n == 0 {
        return Ok(0);
    }
    alive.sort_by(|x, y| x.0.cmp(&y.0).then_with(|| x.1.cmp_numeric(y.1)));
    let abs_season = i64::from(year) * 4 + i64::from(season);
    let mut killed = 0u64;
    let mut leader_fell = false;
    let mut survivors_ids: Vec<PersonId> = Vec::new();
    for (idx, (realm_idx, pid)) in alive.into_iter().enumerate() {
        if idx >= dead_n {
            survivors_ids.push(pid);
            continue;
        }
        let place_s = db
            .people
            .get(pid)
            .and_then(|p| p.location_id.clone())
            .unwrap_or_default();
        let res = npc_death_war(
            db,
            &DeathRequest {
                person_id: pid,
                year,
                season,
                cause: "Tử trận",
                cause_key: "war",
                killer: None,
                heir: None,
                next_player_id: None,
            },
        )?;
        if res.is_none() && db.people.get(pid).is_some_and(|p| p.alive) {
            continue;
        }
        killed += 1;
        if leader_id_opt == Some(pid) {
            leader_fell = true;
        }
        // Report slain Hóa Thần war casualties for `S10b` `ht_falls` without `"tick_death"` (`RC16-3B-P1-02`).
        if realm_idx >= 4 {
            let pid_s = pid.to_string();
            let name_en = crate::demographics::death_events::person_display_name(db, pid, false);
            let name_vi = crate::demographics::death_events::person_display_name(db, pid, true);
            let _ = crate::bilingual::log_bilingual(
                db,
                crate::bilingual::BilingualEvent {
                    year: i64::from(year),
                    season: i64::from(season),
                    event_type: "npc_agency_death".to_owned(),
                    en: format!("{name_en} fell in sect warfare."),
                    vi: format!("{name_vi} tử trận trong chiến tranh tông môn."),
                    people: vec![pid_s.clone()],
                    places: if place_s.is_empty() {
                        Vec::new()
                    } else {
                        vec![place_s]
                    },
                    data: serde_json::json!({
                        "victim_id": pid_s,
                        "dead": pid_s,
                        "lethal": true,
                        "cause": "war",
                        "realm_index": realm_idx,
                    })
                    .as_object()
                    .cloned()
                    .unwrap_or_default(),
                    news: true,
                },
            );
        }
    }
    if killed > 0 {
        // Great Sect leader war death pressure (`RC16-3B-P2-04`, `sect_politics.gd:3128-3134`).
        if leader_fell
            && is_great
            && let Some(s) = db.sects.get_mut(sid)
        {
            let prev_col = s
                .extras
                .get("collapse_pressure")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let prev_sch = s
                .extras
                .get("schism_pressure")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            s.extras
                .insert("collapse_pressure".to_owned(), Value::from(prev_col + 22.0));
            s.extras
                .insert("schism_pressure".to_owned(), Value::from(prev_sch + 18.0));
        }
        // Grant `"scarred"` to up to `min(killed, 3)` surviving combatants (`RC16-3B-P2-04`).
        let scar_cap = (killed as usize).min(3);
        for spid in survivors_ids.into_iter().take(scar_cap) {
            if let Some(sp) = db.people.get_mut(spid)
                && sp.alive
            {
                let _ =
                    grant_gained_trait(sp, "scarred", "", abs_season, DEFAULT_GAINED_FADE_SEASONS);
            }
        }
        sanitize_fallen_roster(db, sid);
    }
    Ok(killed)
}

fn charge_war_cost(db: &mut WorldDb, sid: SectId) -> SimResult<()> {
    let Some((kind, lord_id, region_id)) = db
        .sects
        .get(sid)
        .map(|s| (s.kind.clone(), s.lord_id.clone(), s.region_id.clone()))
    else {
        return Ok(());
    };
    const REALM_STIPENDS: [f64; 5] = [1.0, 4.0, 16.0, 64.0, 256.0];
    let sid_s = sid.to_string();
    let stip_est = db
        .ledger
        .stipends_by_sect()
        .get(&sid_s)
        .copied()
        .unwrap_or_else(|| {
            db.by_sect(sid)
                .iter()
                .filter_map(|&pid| {
                    let p = db.people.get(pid)?;
                    (p.alive && !p.is_beast && !p.is_player)
                        .then(|| REALM_STIPENDS[p.realm_index.clamp(0, 4) as usize])
                })
                .sum()
        });
    let due = (WAR_COST_SHARE * stip_est).min(db.ledger.balance(&Holder::Sect(sid)).max(0.0));
    if due <= 1e-9 {
        return Ok(());
    }
    let ms = if kind.as_deref() == Some("great") {
        sid_s
    } else if let Some(lid) = lord_id.filter(|l| !l.is_empty()) {
        lid
    } else if let Some(rid) = region_id.filter(|r| !r.is_empty()) {
        rid.parse::<sim_core::RegionId>()
            .ok()
            .and_then(|r| db.regions.get(r))
            .and_then(|r| r.holder.as_ref()?.as_str().map(str::to_owned))
            .unwrap_or_default()
    } else {
        String::new()
    };
    let ms_bare = ms.strip_prefix("mk:").unwrap_or(&ms).to_owned();
    let mk = if ms_bare.is_empty() {
        String::new()
    } else {
        format!("mk:{ms_bare}")
    };
    let paid = if !ms_bare.is_empty() && db.markets.contains_key(&mk) {
        db.ledger.transfer(
            &Holder::Sect(sid),
            &Holder::Pool(MarketKey(ms_bare)),
            due,
            &MoneyCause::Moved("war_cost".to_owned()),
        )?
    } else {
        db.ledger.burn(
            &Holder::Sect(sid),
            due,
            &MoneyCause::Custom("war_cost".to_owned()),
        )?
    };
    // Accumulate paid war cost in `sect.extras["war_cost_season"]` (`RC16-3B-P2-05`, `IC-W16-M2-11`)
    // so `#16 S7a_money` drains it into `sect.cash_costs` without wiping it to `0.0`.
    if paid > 0.0
        && let Some(s) = db.sects.get_mut(sid)
    {
        let prev = s
            .extras
            .get("war_cost_season")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        s.extras
            .insert("war_cost_season".to_owned(), Value::from(prev + paid));
    }
    Ok(())
}

pub(super) fn drop_military_level_cfg(
    db: &mut WorldDb,
    eco: &economy::SectEconomyConfig,
    sid: SectId,
) {
    if let Some(sa) = db.sects.get_mut(sid) {
        economy::ensure_seeded(eco, sa);
        let cur_lv = economy::level_field_of(sa, "military");
        if cur_lv > 0 {
            let next_lv = cur_lv - 1;
            let worth = economy::total_cost(eco, "military", f64::from(next_lv));
            economy::set_entry(&mut sa.invested, "military", Value::from(worth));
            economy::set_entry(&mut sa.levels, "military", Value::from(next_lv));
        }
    }
}

pub(super) fn drop_military_level(db: &mut WorldDb, sid: SectId) {
    let eco = economy::sect_economy_config_current();
    drop_military_level_cfg(db, &eco, sid);
}

fn apply_cold_peace_drift(db: &mut WorldDb, a: SectId, d: SectId) {
    let (a_s, d_s) = (a.to_string(), d.to_string());
    let mut pairs = [(a, d_s), (d, a_s)];
    for (sid, other) in &mut pairs {
        if let Some(s) = db.sects.get_mut(*sid) {
            if let Some(Value::Object(att)) = s.attitude.as_mut() {
                let cur = att
                    .get(other.as_str())
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                if cur < 0.0 {
                    att.insert(
                        other.clone(),
                        Value::from(0.0_f64.min(cur + COLD_PEACE_DRIFT)),
                    );
                }
            }
            if let Some(Value::Object(gr)) = s.grudge.as_mut()
                && let Some(cur) = gr.get(other.as_str()).and_then(Value::as_f64)
            {
                gr.insert(
                    other.clone(),
                    Value::from(0.0_f64.min(cur + COLD_PEACE_DRIFT * 0.5)),
                );
            }
        }
    }
}
