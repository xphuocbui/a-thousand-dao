//! Live world telemetry, qi-tide phase, GP eligibility, and era history helpers
//! extracted from `agency::dynamic_ages` to keep `dynamic_ages.rs` well under 780 LOC.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, SectId, fnv1a_32_str, gmath};
use sim_state::WorldDb;

use super::DynamicAgesConfig;

/// Live active-war metrics (`active_wars`, `recent_wars_5y`, `demon_war_share`).
#[derive(Debug, Default, Clone, Copy)]
pub(super) struct WarMetrics {
    pub active_wars: usize,
    pub recent_wars_5y: usize,
    pub demon_war_share: f64,
}

/// Counts active wars, recent wars started/ended within the last 5 years (across both active
/// `w_wars` and concluded `w_world_ledgers["wars"]`), and demon-sect war share (`RC15-4B-P2-02`).
pub(super) fn collect_war_metrics(
    db: &WorldDb,
    year: i32,
    ledgers: Option<&OrdMap<String, Value>>,
) -> WarMetrics {
    let eff = ledgers.or(db.world.w_world_ledgers.as_ref());
    let tables = [
        (
            db.world
                .w_wars
                .as_ref()
                .and_then(|m| m.get("wars"))
                .and_then(Value::as_array),
            false,
        ),
        (
            eff.and_then(|l| l.get("wars")).and_then(Value::as_array),
            true,
        ),
    ];
    let demon_keys = [
        "attacker_id",
        "defender_id",
        "attacker",
        "defender",
        "side_a",
        "side_b",
        "a",
        "b",
    ];
    let (mut active, mut recent, mut demon) = (0usize, 0usize, 0usize);
    let mut seen_ids: OrdMap<String, ()> = OrdMap::new();
    let in_win = |y: i64| y >= i64::from(year - 5) && y <= i64::from(year);
    for (arr_opt, from_ledger) in tables {
        for obj in arr_opt.into_iter().flatten().filter_map(Value::as_object) {
            let wid = obj.get("id").and_then(Value::as_str).unwrap_or("");
            if !wid.is_empty() && seen_ids.contains_key(wid) {
                continue;
            }
            if !wid.is_empty() {
                seen_ids.insert(wid.to_owned(), ());
            }
            let status = obj
                .get("status")
                .and_then(Value::as_str)
                .unwrap_or(if from_ledger { "ended" } else { "active" });
            if !from_ledger && !matches!(status, "ended" | "peace" | "closed" | "resolved") {
                active += 1;
                if demon_keys
                    .iter()
                    .filter_map(|k| obj.get(*k).and_then(Value::as_str))
                    .any(|raw| {
                        raw.parse::<SectId>()
                            .ok()
                            .and_then(|sid| db.sects.get(sid))
                            .is_some_and(|s| {
                                matches!(
                                    s.alignment.as_deref(),
                                    Some("demonic" | "demon" | "ma" | "evil")
                                )
                            })
                    })
                {
                    demon += 1;
                }
            }
            let sy = first_i64(obj, &["started_year", "start_year", "year"])
                .or_else(|| first_i64(obj, &["started_season", "start_season"]).map(|s| s / 4));
            let ey = first_i64(obj, &["end_year"])
                .or_else(|| first_i64(obj, &["end_season"]).map(|s| s / 4));
            if sy.is_some_and(in_win) || ey.is_some_and(in_win) {
                recent += 1;
            }
        }
    }
    WarMetrics {
        active_wars: active,
        recent_wars_5y: recent,
        demon_war_share: if active > 0 {
            (demon as f64) / (active as f64)
        } else {
            0.0
        },
    }
}

fn first_i64(obj: &serde_json::Map<String, Value>, keys: &[&str]) -> Option<i64> {
    keys.iter()
        .find_map(|k| obj.get(*k).and_then(Value::as_i64))
}

/// Counts unique bilateral sect pacts (`sid_a < sid_b`).
pub(super) fn count_unique_pacts(db: &WorldDb) -> usize {
    let mut count = 0usize;
    for (_, s) in db.sects.iter() {
        let Some(rel) = s.relation.as_ref().and_then(Value::as_object) else {
            continue;
        };
        for (other, v) in rel {
            if v.as_str() == Some("pact") && s.id.as_str() < other.as_str() {
                count += 1;
            }
        }
    }
    count
}

/// Computes live average world Qi ratio across places (`1.0` when unset).
/// Reads `qi["ratio"]`, falling back to `cur / base` where `cur = qi["density"].or(pl.density)`
/// and `base = qi["base_density" | "land_density" | "base"].or(extras["base_density"])`
/// (`RC6-04-P1-38`, oracle `dynamic_ages_engine.gd:2861`).
#[must_use]
pub fn avg_world_qi_ratio(db: &WorldDb) -> f64 {
    let mut sum = 0.0_f64;
    let mut cnt = 0usize;
    for (_, pl) in db.places.iter() {
        let qi_obj = pl.qi.as_ref().and_then(Value::as_object);
        let ratio = qi_obj
            .and_then(|q| q.get("ratio").and_then(Value::as_f64))
            .or_else(|| {
                let cur = qi_obj
                    .and_then(|q| q.get("density").and_then(Value::as_f64))
                    .or(pl.density)?;
                let base = qi_obj
                    .and_then(|q| {
                        q.get("base_density")
                            .or_else(|| q.get("land_density"))
                            .or_else(|| q.get("base"))
                            .and_then(Value::as_f64)
                    })
                    .or_else(|| pl.extras.get("base_density").and_then(Value::as_f64))?;
                (base > 1e-6).then_some(cur / base)
            });
        if let Some(r) = ratio
            && r.is_finite()
            && r >= 0.0
        {
            sum += r;
            cnt += 1;
        }
    }
    if cnt > 0 {
        (sum / cnt as f64).clamp(0.40, 1.60)
    } else {
        1.0
    }
}

/// Computes live average market price index across active markets (`1.0` when unset).
pub(super) fn avg_market_price_idx(db: &WorldDb) -> f64 {
    let mut sum = 0.0_f64;
    let mut cnt = 0usize;
    for (mk_id, m) in db.markets.iter() {
        if !mk_id.starts_with("mk:")
            || m.fields.get("detached").and_then(Value::as_bool) == Some(true)
        {
            continue;
        }
        let idx = m
            .fields
            .get("price_idx")
            .or_else(|| m.fields.get("price_index"))
            .and_then(Value::as_f64);
        if let Some(p) = idx
            && p.is_finite()
            && p > 0.0
        {
            sum += p;
            cnt += 1;
        }
    }
    if cnt > 0 {
        (sum / cnt as f64).clamp(0.50, 2.50)
    } else {
        1.0
    }
}

/// Seeded 92-year continental Qi-tide ebb/surge terms matching v1 `dynamic_ages_engine.gd:1804-1807`.
pub(super) fn qi_tide_terms(year: i32, seed: u64) -> (f64, f64) {
    let phase_deg = f64::from(fnv1a_32_str(&format!("qi_tide_phase:{seed}")) % 360);
    let phase_rad = phase_deg * core::f64::consts::PI / 180.0;
    let angle = core::f64::consts::TAU * f64::from(year - 1200) / 92.0 + phase_rad;
    let wave = gmath::sin(angle);
    let ebb = (-wave).max(0.0) * 0.45;
    let surge = wave.max(0.0) * 0.34;
    (ebb, surge)
}

/// Checks v1 GP promotion gates: living leader at realm >= 2 (fails closed when vacant,
/// `RC6-04-P3-14`), not a loyal vassal, and past `promotion_shatter_grace_seasons`.
pub(super) fn sect_can_promote_to_gp(
    db: &WorldDb,
    sid: SectId,
    year: i32,
    cfg: &DynamicAgesConfig,
) -> bool {
    let Some(s) = db.sects.get(sid) else {
        return false;
    };
    let lstate = s
        .loyalty_state
        .as_ref()
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    if lstate == "loyal" {
        return false;
    }
    let Some(lid_str) = s.leader_id.as_deref().filter(|id| !id.is_empty()) else {
        return false;
    };
    let leader_ok = lid_str
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .is_some_and(|p| p.alive && p.realm_index >= 2);
    if !leader_ok {
        return false;
    }
    let grace_years = cfg.promotion_shatter_grace_seasons / 4;
    if let Some(fy) = s.founded_year
        && grace_years > 0
        && i64::from(year) - fy < grace_years
    {
        return false;
    }
    true
}

/// Matches v1 `dynamic_ages_engine.gd::_minor_seat_eligible_for_promotion`.
pub(super) fn minor_seat_eligible_for_promotion(db: &WorldDb, sid: SectId) -> bool {
    let Some(s) = db.sects.get(sid) else {
        return false;
    };
    let lstate = s
        .loyalty_state
        .as_ref()
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    let lord_id = s.lord_id.as_deref().unwrap_or("").trim();
    if lstate == "independent" || lord_id.is_empty() {
        return true;
    }
    if s.loyalty.unwrap_or(60.0) < 30.0 {
        return true;
    }
    let Some(lord) = lord_id
        .parse::<SectId>()
        .ok()
        .and_then(|lid| db.sects.get(lid))
    else {
        return true;
    };
    if lord.status.as_deref().unwrap_or("") != "active" {
        return true;
    }
    let lord_st = lord
        .state
        .as_deref()
        .unwrap_or("steady")
        .trim()
        .to_ascii_lowercase();
    matches!(lord_st.as_str(), "strained" | "collapsing" | "fallen")
}

/// Computes fatigue multiplier for candidate era `aid` across closed `dynamic_eras` history.
pub(super) fn era_fatigue_mult(
    ledgers: &OrdMap<String, Value>,
    aid: &str,
    cfg: &DynamicAgesConfig,
) -> f64 {
    let visited = ledgers.get("visited_era_counts").and_then(Value::as_object);
    let visits = visited
        .and_then(|m| m.get(aid))
        .and_then(Value::as_u64)
        .unwrap_or(0);
    let floor = (1.0 - cfg.era_fatigue_max).clamp(0.40, 1.0);
    let mut mult = gmath::pow(0.84, visits as f64).max(floor);
    if let Some(dyn_eras) = ledgers.get("dynamic_eras").and_then(Value::as_array) {
        let closed: Vec<&str> = dyn_eras
            .iter()
            .filter(|e| e.get("end_year").and_then(Value::as_i64).unwrap_or(-1) >= 0)
            .filter_map(|e| e.get("archetype_id").and_then(Value::as_str))
            .collect();
        let n = closed.len();
        if n >= 2 && closed[n - 2] == aid {
            mult *= cfg.era_recent_penalty.min(0.72);
        }
        if n >= 3 && closed[n - 3] == aid {
            mult *= cfg.era_recent_penalty;
        }
    }
    mult
}

/// Appends the closed outgoing era and opens `new_era` in `ledgers["dynamic_eras"]`.
pub(super) fn record_dynamic_era_shift(
    ledgers: &mut OrdMap<String, Value>,
    prev_era: &str,
    new_era: &str,
    start_year_prev: i32,
    year: i32,
) {
    let mut arr = ledgers
        .get("dynamic_eras")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    if let Some(last) = arr.last_mut().and_then(Value::as_object_mut)
        && last.get("end_year").and_then(Value::as_i64).unwrap_or(-1) < 0
    {
        last.insert("end_year".to_owned(), Value::from(i64::from(year)));
    } else {
        arr.push(json!({
            "archetype_id": prev_era,
            "start_year": start_year_prev,
            "end_year": year,
        }));
    }
    arr.push(json!({
        "archetype_id": new_era,
        "start_year": year,
        "end_year": -1,
    }));
    ledgers.insert("dynamic_eras".to_owned(), Value::Array(arr));
}

pub(super) fn era_title_vi(id: &str) -> &'static str {
    match id {
        "warring_sects" => "Loạn Thế Chư Tông",
        "immortal_ascendance" => "Thịnh Thế Tiên Đạo",
        "golden_trade" => "Hoàng Kim Thương Lộ",
        "demon_tide" => "Ma Triều Loạn Khởi",
        "waning_qi" => "Mạt Pháp Linh Khí",
        "great_compact" => "Đại Ước Thái Bình",
        _ => "Kỷ Nguyên Vô Danh",
    }
}

pub(super) fn era_title(id: &str) -> &'static str {
    match id {
        "warring_sects" => "Age of Warring Sects",
        "immortal_ascendance" => "Age of Immortal Ascendance",
        "golden_trade" => "Golden Trade Era",
        "demon_tide" => "Demon Tide Era",
        "waning_qi" => "Age of Waning Qi",
        "great_compact" => "Era of the Great Compact",
        _ => "Unnamed Era",
    }
}

/// Collects seasonal telemetry and stamps violent Soul Formation (`realm_index >= 4`) falls as ruins.
pub fn collect_season_stats_and_ht_falls(
    db: &mut WorldDb,
    input: &super::SeasonStatsInput<'_>,
) -> super::S10bCollectResult {
    let cfg = crate::data_cache::get_cached_story_data()
        .map_or_else(DynamicAgesConfig::default, |c| {
            crate::agency::config_loader::dynamic_ages_config_from_def(&c.dynamic_ages)
        });
    collect_season_stats_and_ht_falls_with_cfg(db, input, &cfg)
}

/// Config-aware variant of [`collect_season_stats_and_ht_falls`] (`RC04-P1-33`, `RC04-P1-35`).
pub fn collect_season_stats_and_ht_falls_with_cfg(
    db: &mut WorldDb,
    input: &super::SeasonStatsInput<'_>,
    cfg: &DynamicAgesConfig,
) -> super::S10bCollectResult {
    let year = input.year;
    let season = input.season;
    let (mut deaths_nat, mut non_agency_duel_kills, mut agency_event_kills, mut high_bt) =
        (0u64, 0u64, 0u64, 0u64);
    let mut ht_falls: Vec<(PersonId, String, f64)> = Vec::new();
    let mut consumed_estate: Vec<PersonId> = Vec::new();
    let mut auction_vol = 0.0_f64;
    let mut seen_auction_ids: OrdMap<String, ()> = OrdMap::new();
    let cur_abs_season = i64::from(year) * 4 + i64::from(season);
    for &eid in input.season_event_ids {
        let Some(ev) = db.events.get(eid) else {
            continue;
        };
        let ev_ty = ev.event_type.as_deref().unwrap_or("");
        match ev_ty {
            "tick_death" => deaths_nat += 1,
            "tick_duel_kill" | "npc_agency_death" | "arc_climax" | "coloc_duel" => {
                let lethal = matches!(ev_ty, "tick_duel_kill" | "npc_agency_death")
                    || ev
                        .data
                        .as_ref()
                        .and_then(|d| d.get("lethal"))
                        .and_then(Value::as_bool)
                        .unwrap_or(false);
                if lethal {
                    if ev_ty == "tick_duel_kill" {
                        non_agency_duel_kills += 1;
                    } else {
                        agency_event_kills += 1;
                    }
                    // Resolve victim strictly from `ev.data["loser" | "victim_id" | "dead"]`
                    // (falling back to `ev.people` ONLY when `ev.people.len() == 1`, `RC6-04-P1-34`).
                    let victim_raw = ev
                        .data
                        .as_ref()
                        .and_then(|d| {
                            d.get("loser")
                                .or_else(|| d.get("victim_id"))
                                .or_else(|| d.get("dead"))
                        })
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .or_else(|| {
                            (ev.people.len() == 1)
                                .then(|| ev.people[0].as_str())
                                .flatten()
                        });
                    if let Some(s) = victim_raw
                        && let Ok(pid) = s.parse::<PersonId>()
                        && let Some(p) = db.people.get(pid)
                        && !p.alive
                        && !p.is_beast
                        && p.realm_index >= 4
                    {
                        let raw_div = p.extras.get("_ht_heirless_estate").and_then(Value::as_f64);
                        let divert = if let Some(d) = raw_div {
                            consumed_estate.push(pid);
                            d.max(0.0)
                        } else {
                            db.ledger.balance(&sim_state::Holder::Npc(pid)).max(0.0)
                        };
                        ht_falls.push((pid, p.location_id.clone().unwrap_or_default(), divert));
                    }
                }
            }
            "tick_breakthrough" => {
                let r_idx = ev
                    .data
                    .as_ref()
                    .and_then(|d| d.get("realm_index"))
                    .and_then(Value::as_i64)
                    .or_else(|| {
                        ev.people
                            .first()
                            .and_then(Value::as_str)
                            .and_then(|s| s.parse::<PersonId>().ok())
                            .and_then(|pid| db.people.get(pid))
                            .map(|p| p.realm_index)
                    })
                    .unwrap_or(0);
                if r_idx >= 3 {
                    high_bt += 1;
                }
            }
            "auction_settled" => {
                // `RC4B-P1-10` (`IC-W14-M2-06`): sum sold lot hammer volume from `"auction_settled"`.
                let ev_data = ev.data.as_ref();
                let aid = ev_data
                    .and_then(|d| d.get("auction_id"))
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .unwrap_or("");
                if !aid.is_empty() && seen_auction_ids.contains_key(aid) {
                    continue;
                }
                if !aid.is_empty() {
                    seen_auction_ids.insert(aid.to_owned(), ());
                }
                let ev_hammer = ev_data
                    .and_then(|d| d.get("total_hammer"))
                    .and_then(Value::as_f64)
                    .filter(|v| v.is_finite() && *v >= 0.0);
                if let Some(h) = ev_hammer {
                    auction_vol += h;
                } else if !aid.is_empty()
                    && let Ok(auc_id) = aid.parse::<sim_core::AuctionId>()
                    && let Some(auc) = db.auctions.get(auc_id)
                {
                    let from_lots = sum_sold_lots_hammer(&auc.lots);
                    auction_vol += if from_lots > 0.0 {
                        from_lots
                    } else {
                        sum_sold_lots_hammer(&auc.resolved_lots)
                    };
                }
            }
            _ => {}
        }
    }
    for pid in consumed_estate {
        if let Some(p) = db.people.get_mut(pid) {
            p.extras.shift_remove("_ht_heirless_estate");
        }
    }
    ht_falls.sort_by(|a, b| a.0.cmp_numeric(b.0));
    ht_falls.dedup_by_key(|x| x.0);
    let mut event_ids = Vec::new();
    let mut ht_fall_pids: Vec<PersonId> = Vec::with_capacity(ht_falls.len());
    for (pid, place_id, divert) in ht_falls {
        ht_fall_pids.push(pid);
        if !place_id.is_empty()
            && let Some(eid) = super::ruins::form_ruin_with_cfg(
                db,
                &super::ruins::RuinFormSpec {
                    place_id: &place_id,
                    kind: "ht_fall",
                    year,
                    season,
                    source_person: Some(pid),
                    divert_estate: divert,
                },
                cfg,
            )
            .event_id
        {
            event_ids.push(eid);
        }
    }
    // `RC4B-P2-29` (`IC-W14-M2-05`): re-settle any unused/leftover deferred `_ht_heirless_estate`
    // (or un-diverted `ht_fall` balances) via `economy::settle_death(..., false)` so
    // `dead_non_player_lt_nz == 0` holds unconditionally at end of `S10b`.
    let mut leftover_ht: Vec<PersonId> = db
        .people
        .iter()
        .filter_map(|(pid, p)| {
            (!p.alive
                && !p.is_player
                && (p.extras.contains_key("_ht_heirless_estate")
                    || (ht_fall_pids.contains(&pid)
                        && db.ledger.balance(&sim_state::Holder::Npc(pid)) > 1e-6)))
                .then_some(pid)
        })
        .collect();
    if !leftover_ht.is_empty() {
        leftover_ht.sort_by(|a, b| a.cmp_numeric(*b));
        let econ_cfg = sim_world::economy::economy_config();
        for pid in leftover_ht {
            if let Some(p) = db.people.get_mut(pid) {
                p.extras.shift_remove("_ht_heirless_estate");
            }
            if db.ledger.balance(&sim_state::Holder::Npc(pid)) > 1e-6 {
                let _ = sim_world::economy::settle_death(db, econ_cfg, pid, None, false);
            }
        }
    }
    let gdp_turnover: f64 = db
        .markets
        .iter()
        .map(|(_, m)| {
            m.fields
                .get("turnover")
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
        })
        .sum();
    // Also capture auctions settled this season whose `"auction_settled"` event wasn't passed in
    // `season_event_ids` (`3A` writes `settled_season` + `total_hammer` on `auc.extras`).
    for (aid, a) in db.auctions.iter() {
        let aid_s = aid.to_string();
        if seen_auction_ids.contains_key(&aid_s)
            || (!a.id.is_empty() && seen_auction_ids.contains_key(&a.id))
        {
            continue;
        }
        let settled_s = a
            .settled_season
            .or_else(|| a.extras.get("settled_season").and_then(Value::as_i64));
        let settled_now = a.status == "settled" && settled_s == Some(cur_abs_season);
        if settled_now {
            let vol = a
                .extras
                .get("total_hammer")
                .and_then(Value::as_f64)
                .filter(|v| v.is_finite() && *v >= 0.0)
                .unwrap_or_else(|| {
                    let from_lots = sum_sold_lots_hammer(&a.lots);
                    if from_lots > 0.0 {
                        from_lots
                    } else {
                        sum_sold_lots_hammer(&a.resolved_lots)
                    }
                });
            auction_vol += vol;
        } else if settled_s.is_none()
            && a.year == i64::from(year)
            && a.season == i64::from(season)
            && let Some(legacy_vol) = a
                .extras
                .get("season_volume")
                .or_else(|| a.extras.get("hammer_price"))
                .and_then(Value::as_f64)
                .filter(|v| v.is_finite() && *v > 0.0)
        {
            auction_vol += legacy_vol;
        }
    }
    let commons_min_cover = super::score::compute_commons_min_cover(db);
    super::S10bCollectResult {
        stats: super::DynamicAgesSeasonStats {
            year,
            births: input.births,
            deaths_nat,
            deaths_viol: input.war_deaths
                + non_agency_duel_kills
                + agency_event_kills.max(input.agency_deaths),
            gdp_turnover,
            auction_vol,
            commons_min_cover,
            high_bt_4s: high_bt,
        },
        event_ids,
    }
}

fn sum_sold_lots_hammer(lots: &[Value]) -> f64 {
    lots.iter()
        .filter(|lot| lot.get("status").and_then(Value::as_str) == Some("sold"))
        .map(|lot| {
            lot.get("hammer")
                .or_else(|| lot.get("winning_bid"))
                .or_else(|| lot.get("final_price"))
                .and_then(Value::as_f64)
                .filter(|v| v.is_finite() && *v > 0.0)
                .unwrap_or(0.0)
        })
        .sum()
}

/// Counts ended wars won by `sect_str` within the last 20 years (`RC15-4B-P1-01`).
pub(super) fn count_recent_war_wins_20y(
    db: &WorldDb,
    sect_str: &str,
    ledgers: Option<&OrdMap<String, Value>>,
) -> Option<f64> {
    let eff_ledgers = ledgers.or(db.world.w_world_ledgers.as_ref());
    let cur_year = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| c.get("year"))
        .and_then(Value::as_i64)
        .or_else(|| {
            eff_ledgers
                .and_then(|l| l.get("annual_accum"))
                .and_then(|a| a.get("year"))
                .and_then(Value::as_i64)
        })
        .unwrap_or(1200);
    let (mut saw_table, mut wins) = (false, 0usize);
    let mut seen_ids: OrdMap<String, ()> = OrdMap::new();
    let tables = [
        eff_ledgers
            .and_then(|l| l.get("wars"))
            .and_then(Value::as_array),
        db.world
            .w_wars
            .as_ref()
            .and_then(|w| w.get("wars"))
            .and_then(Value::as_array),
    ];
    for arr in tables.into_iter().flatten() {
        saw_table = true;
        for w in arr {
            let Some(obj) = w.as_object() else { continue };
            let wid = obj.get("id").and_then(Value::as_str).unwrap_or("");
            if (!wid.is_empty() && seen_ids.contains_key(wid))
                || war_winner_sect_id(obj) != sect_str
            {
                continue;
            }
            let end_yr = obj
                .get("end_year")
                .or_else(|| obj.get("year"))
                .and_then(Value::as_i64)
                .or_else(|| obj.get("end_season").and_then(Value::as_i64).map(|s| s / 4))
                .unwrap_or(cur_year);
            if end_yr >= cur_year - 20 && end_yr <= cur_year {
                if !wid.is_empty() {
                    seen_ids.insert(wid.to_owned(), ());
                }
                wins += 1;
            }
        }
    }
    saw_table.then_some(wins as f64)
}

fn war_winner_sect_id(obj: &serde_json::Map<String, Value>) -> &str {
    if let Some(w) = obj
        .get("winner")
        .or_else(|| obj.get("winner_sect_id"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        return w;
    }
    let keys: &[&str] = match obj.get("outcome").and_then(Value::as_str).unwrap_or("") {
        "attacker_won" | "attacker_win" | "won" | "annex" => {
            &["attacker_id", "attacker", "side_a", "a"]
        }
        "defender_won" | "defender_win" | "failed" => &["defender_id", "defender", "side_b", "b"],
        _ => return "",
    };
    keys.iter()
        .find_map(|k| {
            obj.get(*k)
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        })
        .unwrap_or("")
}

/// Sums Dao Lineage `renown_points` (fallback `"renown"`) for `sect_str` (`RC15-4B-P1-01`).
pub(super) fn sum_lineage_renown_for_sect(
    db: &WorldDb,
    sect_str: &str,
    ledgers: Option<&OrdMap<String, Value>>,
) -> Option<f64> {
    let val = ledgers
        .or(db.world.w_world_ledgers.as_ref())
        .and_then(|l| l.get("dao_lineages"))?;
    let mut sum = 0.0_f64;
    let items: Vec<&Value> = match val {
        Value::Array(a) => a.iter().collect(),
        Value::Object(m) => m.values().collect(),
        _ => return None,
    };
    for obj in items.into_iter().filter_map(Value::as_object) {
        let sid = obj
            .get("sect_id")
            .or_else(|| obj.get("founder_sect_id"))
            .and_then(Value::as_str)
            .unwrap_or("");
        if sid == sect_str {
            let r = obj
                .get("renown_points")
                .or_else(|| obj.get("renown"))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            if r.is_finite() && r > 0.0 {
                sum += r;
            }
        }
    }
    Some(sum)
}
