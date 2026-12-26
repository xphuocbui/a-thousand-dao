//! Great Power ranking with `+12%` entry hysteresis, re-entry cooldown (`gp_exit_season`),
//! promotion/demotion streaks, and `great_powers` ledger metadata extracted from
//! `agency::dynamic_ages` (`RC6-04-P1-31`, `RC6-04-P2-27`, mandatory LOC split).

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, SectId, gmath};
use sim_state::WorldDb;

use super::{
    CoalitionTerms, DynamicAgesConfig, S10bSpringResult, ruins::log_shift_event_bilingual, score,
    telemetry,
};

/// Scored Great Sect row used by Top-6 ranking & hysteresis.
#[derive(Debug, Clone)]
pub(super) struct ScoredSect {
    pub score: f64,
    pub sid: SectId,
    pub members: usize,
    pub regions: usize,
}

fn cmp_scored_desc(a: &ScoredSect, b: &ScoredSect) -> core::cmp::Ordering {
    if (a.score - b.score).abs() > 1e-6 {
        b.score.total_cmp(&a.score)
    } else if a.regions != b.regions {
        b.regions.cmp(&a.regions)
    } else {
        a.sid.cmp_numeric(b.sid)
    }
}

/// Counts regions held per sect and living high elders (`realm_index >= 3`, non-beast) per sect.
fn collect_sect_counts(db: &WorldDb) -> (OrdMap<SectId, usize>, OrdMap<SectId, usize>) {
    let mut reg_by_sect: OrdMap<SectId, usize> = OrdMap::new();
    for (_, r) in db.regions.iter() {
        if let Some(hs) = r.holder.as_ref().and_then(Value::as_str)
            && let Ok(sid) = hs.parse::<SectId>()
        {
            let prev = reg_by_sect.get(&sid).copied().unwrap_or(0);
            reg_by_sect.insert(sid, prev + 1);
        }
    }
    let mut high_elders: OrdMap<SectId, usize> = OrdMap::new();
    for &pid in db.living() {
        if let Some(p) = db.people.get(pid)
            && p.alive
            && !p.is_beast
            && p.realm_index >= 3
            && let Some(sid) = p.parsed_sect_id()
        {
            let prev = high_elders.get(&sid).copied().unwrap_or(0);
            high_elders.insert(sid, prev + 1);
        }
    }
    (reg_by_sect, high_elders)
}

fn score_active_sects(
    db: &WorldDb,
    reg_by_sect: &OrdMap<SectId, usize>,
    ledgers: Option<&OrdMap<String, Value>>,
) -> (Vec<ScoredSect>, Vec<ScoredSect>) {
    let (mut greats, mut minors) = (Vec::new(), Vec::new());
    let sect_ids: Vec<(SectId, String)> = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref().unwrap_or("active") == "active")
        .map(|(id, s)| (id, s.kind.clone().unwrap_or_else(|| "minor".to_owned())))
        .collect();
    for (sid, kind) in sect_ids {
        let regions = reg_by_sect.get(&sid).copied().unwrap_or(0);
        let (sc, members) = score::compute_power_score_with_regs(db, sid, regions, ledgers);
        let row = ScoredSect {
            score: sc,
            sid,
            members,
            regions,
        };
        if kind == "great" {
            greats.push(row);
        } else {
            minors.push(row);
        }
    }
    greats.sort_by(cmp_scored_desc);
    minors.sort_by(cmp_scored_desc);
    (greats, minors)
}

/// Ports `dynamic_ages_engine.gd::_build_top_ranked_with_hysteresis` (`RC6-04-P1-31`):
/// preserves incumbents, blocks outsiders inside `gp_reentry_cooldown_seasons`, and displaces the
/// weakest incumbent only when an eligible outsider beats it by `>= 1.0 + entry_hyst` (`+12%`).
pub(super) fn build_top_ranked_with_hysteresis(
    sorted_greats: &[ScoredSect],
    slots: usize,
    prev_top6: &OrdMap<String, usize>,
    gp_exit_season: &Map<String, Value>,
    cur_abs_season: i64,
    reentry_cd: i64,
    entry_hyst: f64,
) -> Vec<ScoredSect> {
    let slots = slots.max(1);
    if prev_top6.is_empty() {
        return sorted_greats.iter().take(slots).cloned().collect();
    }
    let on_cd = |sid_s: &str| -> bool {
        reentry_cd > 0
            && gp_exit_season
                .get(sid_s)
                .and_then(Value::as_i64)
                .is_some_and(|ex| (cur_abs_season - ex) < reentry_cd)
    };
    let mut selected: Vec<ScoredSect> = Vec::new();
    let mut outsiders: Vec<ScoredSect> = Vec::new();
    for g in sorted_greats {
        let sk = g.sid.to_string();
        if prev_top6.contains_key(&sk) {
            selected.push(g.clone());
        } else {
            outsiders.push(g.clone());
        }
    }

    let mut used: OrdMap<SectId, ()> = OrdMap::new();
    if selected.len() < slots {
        for o in &outsiders {
            if selected.len() >= slots {
                break;
            }
            if !on_cd(&o.sid.to_string()) {
                selected.push(o.clone());
                used.insert(o.sid, ());
            }
        }
    }

    selected.sort_by(cmp_scored_desc);
    for o in &outsiders {
        if used.contains_key(&o.sid) || on_cd(&o.sid.to_string()) {
            continue;
        }
        if selected.len() < slots {
            selected.push(o.clone());
            used.insert(o.sid, ());
            selected.sort_by(cmp_scored_desc);
            continue;
        }
        if let Some(weakest) = selected.last() {
            if o.score >= weakest.score * (1.0 + entry_hyst.max(0.0)) {
                let last_idx = selected.len() - 1;
                selected[last_idx] = o.clone();
                used.insert(o.sid, ());
                selected.sort_by(cmp_scored_desc);
            } else {
                break;
            }
        }
    }
    selected.sort_by(cmp_scored_desc);
    selected.truncate(slots);
    selected
}

/// Evaluates Great Power promotions, demotions, Top-6 hysteresis ranking, and hegemony/coalition
/// terms for Spring `S10b`, updating `ledgers["great_powers"]` and `res`.
pub(super) fn tick_great_powers_spring(
    db: &mut WorldDb,
    year: i32,
    cfg: &DynamicAgesConfig,
    ledgers: &mut OrdMap<String, Value>,
    res: &mut S10bSpringResult,
) -> CoalitionTerms {
    let cur_abs_season = i64::from(year) * 4;
    let (reg_by_sect, high_elders_by_sect) = collect_sect_counts(db);
    let (pre_greats, pre_minors) = score_active_sects(db, &reg_by_sect, Some(ledgers));
    let lowest_gp = pre_greats
        .iter()
        .take(cfg.great_power_slots)
        .next_back()
        .map_or(0.0, |x| x.score);

    let mut gp = ledgers
        .shift_remove("great_powers")
        .and_then(|v| match v {
            Value::Object(m) => Some(m),
            _ => None,
        })
        .unwrap_or_default();
    let mut streaks = gp
        .remove("streaks")
        .and_then(|v| match v {
            Value::Object(m) => Some(m),
            _ => None,
        })
        .unwrap_or_default();
    let mut last_shift_yr = gp
        .remove("last_shift_year")
        .and_then(|v| match v {
            Value::Object(m) => Some(m),
            _ => None,
        })
        .unwrap_or_default();
    let mut gp_exit_season = gp
        .remove("gp_exit_season")
        .and_then(|v| match v {
            Value::Object(m) => Some(m),
            _ => None,
        })
        .unwrap_or_default();

    let mut prev_top6: OrdMap<String, usize> = OrdMap::new();
    if let Some(arr) = gp.get("ranked").and_then(Value::as_array) {
        for (idx, v) in arr.iter().enumerate() {
            if let Some(sid_s) = v.get("sect_id").and_then(Value::as_str)
                && !sid_s.is_empty()
            {
                let rank = v
                    .get("rank")
                    .and_then(Value::as_u64)
                    .map_or(idx + 1, |r| r as usize);
                prev_top6.insert(sid_s.to_owned(), rank);
            }
        }
    }

    let reentry_cd = cfg.gp_reentry_cooldown_seasons.max(0);
    let on_reentry_cooldown =
        |sk: &str, lsy: &Map<String, Value>, gex: &Map<String, Value>| -> bool {
            if reentry_cd <= 0 {
                return false;
            }
            let s_from_yr = lsy.get(sk).and_then(Value::as_i64).map(|y| y * 4);
            let s_from_exit = gex.get(sk).and_then(Value::as_i64);
            let latest = match (s_from_yr, s_from_exit) {
                (Some(a), Some(b)) => Some(a.max(b)),
                (a, b) => a.or(b),
            };
            latest.is_some_and(|ls| (cur_abs_season - ls) < reentry_cd)
        };

    let prom_thresh = cfg
        .promote_score_floor
        .max(if pre_greats.len() >= cfg.great_power_slots {
            cfg.promote_score_ratio * lowest_gp
        } else {
            0.0
        });
    let dem_thresh = cfg.demote_score_ratio * lowest_gp;
    let mut active_great = pre_greats.len();
    let mut membership_changed = false;

    let mut shift_rows: Vec<Value> = Vec::new();

    for row in &pre_minors {
        let sk = row.sid.to_string();
        let on_cd = on_reentry_cooldown(&sk, &last_shift_yr, &gp_exit_season);
        let eligible = telemetry::sect_can_promote_to_gp(db, row.sid, year, cfg);
        let seat_ok = telemetry::minor_seat_eligible_for_promotion(db, row.sid);
        let eff_prom_thresh = if active_great < cfg.great_power_slots {
            cfg.promote_score_floor
        } else {
            prom_thresh
        };
        let beats_rank6 = lowest_gp > 0.0 && row.score >= lowest_gp * cfg.promote_rank6_beat_mult;
        let beats_bar = row.score >= eff_prom_thresh
            && (seat_ok || active_great < cfg.great_power_slots || beats_rank6);
        if eligible && !on_cd && beats_bar && row.members >= cfg.promote_min_members {
            let next = (streaks
                .get(&sk)
                .and_then(|v| v.get("promote"))
                .and_then(Value::as_u64)
                .unwrap_or(0) as u32
                + 1)
            .min(cfg.promote_sustain_years);
            if next >= cfg.promote_sustain_years && active_great < cfg.great_sect_global_cap {
                apply_gp_promotion(db, row.sid, year);
                streaks.remove(&sk);
                last_shift_yr.insert(sk.clone(), Value::from(i64::from(year)));
                active_great += 1;
                membership_changed = true;
                res.promoted_sects.push(row.sid);
                shift_rows.push(json!({
                    "year": year,
                    "kind": "sect_promoted",
                    "sect_id": sk,
                    "prev_sect_id": "",
                    "rank": 0,
                }));
                let s_name = db
                    .sects
                    .get(row.sid)
                    .map_or_else(|| sk.clone(), |s| s.name.clone());
                let (text_vi, text_en) =
                    sim_rules::text::ProseComposer::compose_sect_shift(&s_name, true, year);
                if let Some(eid) =
                    log_shift_event_bilingual(db, year, "great_power_shift", &text_en, &text_vi)
                {
                    res.event_ids.push(eid);
                }
            } else {
                streaks.insert(sk, json!({ "promote": next, "demote": 0 }));
            }
        } else {
            streaks.remove(&sk);
        }
    }

    // Exact oracle GP demotion disjunction (`dynamic_ages_engine.gd:2129-2140`, `RC6-04-P1-31`).
    for row in &pre_greats {
        let sk = row.sid.to_string();
        let prom_abs = db.sects.get(row.sid).and_then(|s| {
            s.extras
                .get("promoted_abs_season")
                .and_then(Value::as_i64)
                .or_else(|| {
                    s.extras
                        .get("promoted_year")
                        .and_then(Value::as_i64)
                        .map(|y| y * 4)
                })
        });
        let in_prom_grace = prom_abs.is_some_and(|pa| {
            pa >= 0 && (cur_abs_season - pa) < cfg.promotion_shatter_grace_seasons
        });
        // Oracle `dynamic_ages_engine.gd:2128-2140`: only `promotion_shatter_grace` shields a
        // newly promoted Great Sect from demotion (`on_reentry_cooldown` applies strictly to
        // Top-6 re-entry / minor promotion, never to demotion — `RC4B-P1-06`).
        let n_high_elders = high_elders_by_sect.get(&row.sid).copied().unwrap_or(0);
        let weak = !in_prom_grace
            && active_great > 1
            && lowest_gp > 0.0
            && row.score < dem_thresh
            && (n_high_elders == 0
                || row.regions == 0
                || (row.members < cfg.demote_min_members && n_high_elders <= 1)
                || (row.regions <= 1 && row.score < dem_thresh * 0.80));
        if weak {
            let next = (streaks
                .get(&sk)
                .and_then(|v| v.get("demote"))
                .and_then(Value::as_u64)
                .unwrap_or(0) as u32
                + 1)
            .min(cfg.demote_sustain_years);
            if next >= cfg.demote_sustain_years {
                apply_gp_demotion(db, row.sid, year, &mut gp_exit_season);
                streaks.remove(&sk);
                last_shift_yr.insert(sk.clone(), Value::from(i64::from(year)));
                active_great -= 1;
                membership_changed = true;
                res.demoted_sects.push(row.sid);
                shift_rows.push(json!({
                    "year": year,
                    "kind": "sect_demoted",
                    "sect_id": sk,
                    "prev_sect_id": "",
                    "rank": 0,
                }));
                let s_name = db
                    .sects
                    .get(row.sid)
                    .map_or_else(|| sk.clone(), |s| s.name.clone());
                let (text_vi, text_en) =
                    sim_rules::text::ProseComposer::compose_sect_shift(&s_name, false, year);
                if let Some(eid) =
                    log_shift_event_bilingual(db, year, "great_power_shift", &text_en, &text_vi)
                {
                    res.event_ids.push(eid);
                }
            } else {
                streaks.insert(sk, json!({ "promote": 0, "demote": next }));
            }
        } else {
            streaks.remove(&sk);
        }
    }

    let final_greats = if membership_changed {
        let (regs_now, _) = collect_sect_counts(db);
        score_active_sects(db, &regs_now, Some(ledgers)).0
    } else {
        pre_greats
    };
    let ranked = build_top_ranked_with_hysteresis(
        &final_greats,
        cfg.great_power_slots,
        &prev_top6,
        &gp_exit_season,
        cur_abs_season,
        reentry_cd,
        cfg.gp_entry_hysteresis_margin,
    );
    let mut new_top6: OrdMap<String, usize> = OrdMap::new();
    for (idx, row) in ranked.iter().enumerate() {
        new_top6.insert(row.sid.to_string(), idx + 1);
    }
    for (psid, _) in prev_top6.iter() {
        if !new_top6.contains_key(psid) {
            gp_exit_season.insert(psid.clone(), json!(cur_abs_season));
        }
    }

    let total_regions = db.regions.len().max(1);
    let r1_regions = ranked.first().map_or(0, |x| x.regions);
    let r1_share = (r1_regions as f64) / (total_regions as f64);
    let prev_hegemon = gp
        .get("hegemon_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let prev_rank1 = gp
        .get("rank1_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let r1_str = ranked
        .first()
        .map(|x| x.sid.to_string())
        .unwrap_or_default();
    let overext_tenure_est = if !r1_str.is_empty() && r1_str == prev_rank1 {
        let oe = gp
            .get("overext_tenure_years")
            .and_then(Value::as_i64)
            .unwrap_or(0);
        let r1t = gp
            .get("rank1_tenure_years")
            .and_then(Value::as_i64)
            .unwrap_or(0);
        oe.max(r1t)
    } else {
        0
    };
    let st_war = db
        .world
        .w_storyteller_rules
        .as_ref()
        .and_then(|m| m.get("war_mult"))
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0)
        .unwrap_or(1.0);
    let terms = score::compute_coalition_friction_with_war_mult(
        ranked.first().map_or(0.0, |x| x.score),
        ranked.get(1).map_or(0.0, |x| x.score),
        r1_share,
        overext_tenure_est,
        st_war,
        cfg,
    );
    res.hegemon_id = (terms.active && !ranked.is_empty()).then(|| ranked[0].sid);
    let new_hegemon_str = res.hegemon_id.map_or_else(String::new, |s| s.to_string());
    if !prev_top6.is_empty() {
        let heg_shifted = (!new_hegemon_str.is_empty() && new_hegemon_str != prev_hegemon)
            || (!r1_str.is_empty() && !prev_rank1.is_empty() && r1_str != prev_rank1);
        if heg_shifted {
            let heg_winner = if !new_hegemon_str.is_empty() && new_hegemon_str != prev_hegemon {
                new_hegemon_str.as_str()
            } else {
                r1_str.as_str()
            };
            let heg_prev = if !prev_hegemon.is_empty() {
                prev_hegemon.as_str()
            } else {
                prev_rank1.as_str()
            };
            if !heg_winner.is_empty() && heg_winner != heg_prev {
                shift_rows.push(json!({
                    "year": year,
                    "kind": "hegemon_change",
                    "sect_id": heg_winner,
                    "prev_sect_id": heg_prev,
                    "rank": 1,
                }));
            }
        }
        for (idx, row) in ranked.iter().enumerate() {
            let esid = row.sid.to_string();
            if !prev_top6.contains_key(&esid) {
                shift_rows.push(json!({
                    "year": year,
                    "kind": "top6_enter",
                    "sect_id": esid,
                    "prev_sect_id": "",
                    "rank": idx + 1,
                }));
            }
        }
        for (psid, &prank) in prev_top6.iter() {
            if !new_top6.contains_key(psid) {
                let is_active = psid
                    .parse::<SectId>()
                    .ok()
                    .and_then(|sid| db.sects.get(sid))
                    .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active");
                if is_active {
                    shift_rows.push(json!({
                        "year": year,
                        "kind": "top6_exit",
                        "sect_id": psid,
                        "prev_sect_id": "",
                        "rank": prank,
                    }));
                }
            }
        }
    }
    gp.insert("streaks".to_owned(), Value::Object(streaks));
    gp.insert("last_shift_year".to_owned(), Value::Object(last_shift_yr));
    gp.insert("gp_exit_season".to_owned(), Value::Object(gp_exit_season));
    gp.insert(
        "hegemony_ratio".to_owned(),
        json!(gmath::snappedf(terms.rho, 0.0001)),
    );
    gp.insert("overextended".to_owned(), Value::Bool(terms.overextended));
    gp.insert(
        "coalition_friction".to_owned(),
        json!(terms.coalition_friction),
    );
    gp.insert("hegemon_id".to_owned(), Value::String(new_hegemon_str));
    write_gp_metadata(&mut gp, &ranked, terms.active, shift_rows);
    ledgers.insert("great_powers".to_owned(), Value::Object(gp));
    terms
}

/// Applies promotion side-effects when a sect becomes a Great Power:
/// clears `lord_id`, sets `loyalty_state = "independent"`, stamps promotion grace, and assigns
/// seat region when unheld.
pub(super) fn apply_gp_promotion(db: &mut WorldDb, sid: SectId, year: i32) {
    let sk = sid.to_string();
    let seat_region = db
        .sects
        .get(sid)
        .and_then(|s| s.hq_place_id.as_deref())
        .and_then(crate::data_cache::parse_place_id_any)
        .and_then(|pl_id| db.places.get(pl_id))
        .and_then(|pl| pl.region_id.clone());
    if let Some(sect) = db.sects.get_mut(sid) {
        sect.kind = Some("great".to_owned());
        sect.lord_id = None;
        sect.loyalty_state = Some(Value::String("independent".to_owned()));
        sect.extras
            .insert("promoted_year".to_owned(), json!(i64::from(year)));
        sect.extras
            .insert("promoted_abs_season".to_owned(), json!(i64::from(year) * 4));
    }
    if let Some(rid) = seat_region {
        for (_, r) in db.regions.iter_mut() {
            if r.id == rid
                && r.holder
                    .as_ref()
                    .and_then(Value::as_str)
                    .is_none_or(str::is_empty)
            {
                r.holder = Some(Value::String(sk.clone()));
            }
        }
    }
}

/// Applies demotion side-effects when a Great Power falls to minor status:
/// validates `fallback_lord` is an existing active `"great"` sect (`RC6-04-P2-27`),
/// releases vassals, closes active hegemony wars involving it, and records exit season.
pub(super) fn apply_gp_demotion(
    db: &mut WorldDb,
    sid: SectId,
    year: i32,
    gp_exit_season: &mut Map<String, Value>,
) {
    let sk = sid.to_string();
    let fallback_lord = db
        .sects
        .get(sid)
        .and_then(|s| s.hq_place_id.as_deref())
        .and_then(crate::data_cache::parse_place_id_any)
        .and_then(|pl_id| db.places.get(pl_id))
        .and_then(|pl| pl.region_id.as_deref())
        .and_then(|rid| {
            db.regions
                .iter()
                .find(|(_, r)| r.id == rid)
                .and_then(|(_, r)| r.holder.as_ref().and_then(Value::as_str))
                .filter(|h| !h.is_empty() && *h != sk.as_str())
                .and_then(|h| {
                    let lid = h.parse::<SectId>().ok()?;
                    let ls = db.sects.get(lid)?;
                    (ls.status.as_deref().unwrap_or("active") == "active"
                        && ls.kind.as_deref() == Some("great"))
                    .then(|| h.to_owned())
                })
        });
    if let Some(sect) = db.sects.get_mut(sid) {
        sect.kind = Some("minor".to_owned());
        if let Some(ref lord) = fallback_lord {
            sect.lord_id = Some(lord.clone());
            sect.loyalty_state = Some(Value::String("loyal".to_owned()));
        } else {
            sect.lord_id = None;
            sect.loyalty_state = Some(Value::String("independent".to_owned()));
        }
    }
    for (vid, vs) in db.sects.iter_mut() {
        if vid != sid && vs.lord_id.as_deref() == Some(sk.as_str()) {
            vs.lord_id = None;
            vs.loyalty_state = Some(Value::String("independent".to_owned()));
        }
    }
    if let Some(Value::Array(wars)) = db.world.w_wars.as_mut().and_then(|m| m.get_mut("wars")) {
        for w in wars {
            if let Some(obj) = w.as_object_mut() {
                let is_heg = obj
                    .get("kind")
                    .or_else(|| obj.get("cause"))
                    .and_then(Value::as_str)
                    .is_some_and(|k| k.contains("hegemon"));
                let touches = ["a", "d", "attacker", "defender", "side_a", "side_b", "b"]
                    .iter()
                    .any(|k| obj.get(*k).and_then(Value::as_str) == Some(sk.as_str()));
                if is_heg && touches {
                    obj.insert("status".to_owned(), Value::String("ended".to_owned()));
                    obj.insert("end_year".to_owned(), json!(year));
                }
            }
        }
    }
    gp_exit_season.insert(sk, json!(i64::from(year) * 4));
}

/// Populates v1 `great_powers` summary keys (`ranked`, `rank1_id`, `rank1_tenure_years`,
/// `overext_tenure_years`, shift-only `history` capped at `128`, `RC4B-P3-08`).
fn write_gp_metadata(
    gp: &mut Map<String, Value>,
    ranked_rows: &[ScoredSect],
    hegemon_active: bool,
    shift_rows: Vec<Value>,
) {
    const GREAT_POWER_HISTORY_CAP: usize = 128;
    let ranked: Vec<Value> = ranked_rows
        .iter()
        .enumerate()
        .map(|(idx, row)| {
            let sc = gmath::snappedf(row.score, 0.01);
            json!({
                "rank": idx + 1,
                "sect_id": row.sid.to_string(),
                "score": sc,
                "power_score": sc,
                "members": row.members,
                "regions": row.regions,
            })
        })
        .collect();
    let new_rank1 = ranked_rows
        .first()
        .map(|x| x.sid.to_string())
        .unwrap_or_default();
    let prev_rank1 = gp.get("rank1_id").and_then(Value::as_str).unwrap_or("");
    let r1_tenure = if !new_rank1.is_empty() && new_rank1 == prev_rank1 {
        gp.get("rank1_tenure_years")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            + 1
    } else {
        i64::from(!new_rank1.is_empty())
    };
    let overext_tenure = if hegemon_active && !new_rank1.is_empty() && new_rank1 == prev_rank1 {
        gp.get("overext_tenure_years")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            + 1
    } else {
        i64::from(hegemon_active)
    };
    gp.insert("ranked".to_owned(), Value::Array(ranked));
    gp.insert("rank1_id".to_owned(), Value::String(new_rank1));
    gp.insert("rank1_tenure_years".to_owned(), json!(r1_tenure));
    gp.insert("overext_tenure_years".to_owned(), json!(overext_tenure));
    let mut hist = gp
        .get("history")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    if !shift_rows.is_empty() {
        hist.extend(shift_rows);
    }
    if hist.len() > GREAT_POWER_HISTORY_CAP {
        let drop_n = hist.len() - GREAT_POWER_HISTORY_CAP;
        hist.drain(0..drop_n);
    }
    gp.insert("history".to_owned(), Value::Array(hist));
}
