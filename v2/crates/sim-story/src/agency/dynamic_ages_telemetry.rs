//! Seasonal telemetry collection, qi-tide phase, GP eligibility, era history, natural ruin
//! stamping (`IC-W16-M2-05`), and Dao Lineage death hooks (`IC-W16-M2-07`).

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, SectId, fnv1a_32_str, gmath};
use sim_state::WorldDb;

use super::DynamicAgesConfig;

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

/// Computes recency & occurrence-count damping for candidate era `aid` across closed
/// `dynamic_eras` history (`RC16-4B-P2-01`, decoupled from outgoing `era_fatigue_max`,
/// oracle `dynamic_ages_engine.gd:1849-1870`).
pub(super) fn era_fatigue_mult(
    ledgers: &OrdMap<String, Value>,
    aid: &str,
    prev_closed: &str,
    cfg: &DynamicAgesConfig,
) -> f64 {
    let recent_pen = cfg.era_recent_penalty.clamp(0.50, 1.0);
    let mut rec_mult = 1.0_f64;
    let mut occ_n = 0u64;
    if let Some(dyn_eras) = ledgers.get("dynamic_eras").and_then(Value::as_array) {
        let closed: Vec<&str> = dyn_eras
            .iter()
            .filter(|e| e.get("end_year").and_then(Value::as_i64).unwrap_or(-1) >= 0)
            .filter_map(|e| e.get("archetype_id").and_then(Value::as_str))
            .filter(|s| !s.is_empty())
            .collect();
        for &c in &closed {
            if c == aid {
                occ_n += 1;
            }
        }
        let n = closed.len();
        if aid != prev_closed {
            if n >= 2 && closed[n - 2] == aid {
                rec_mult = rec_mult.min(recent_pen.min(0.72));
            }
            if n >= 3 && closed[n - 3] == aid {
                rec_mult = rec_mult.min(recent_pen.min(0.82));
            }
            if n >= 4 && closed[n - 4] == aid {
                rec_mult = rec_mult.min(0.90);
            }
        }
    }
    if occ_n == 0 {
        occ_n = ledgers
            .get("visited_era_counts")
            .and_then(Value::as_object)
            .and_then(|m| m.get(aid))
            .and_then(Value::as_u64)
            .unwrap_or(0);
    }
    let occ_mult = if occ_n > 0 {
        gmath::pow(0.84, occ_n as f64)
    } else {
        1.0
    };
    rec_mult * occ_mult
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

/// Collects seasonal telemetry, stamps natural ruins (`ht_fall`, `sect_fall`, `mega_battle`),
/// and propagates seasonal deaths into `dao_lineages::on_person_death`.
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

/// Config-aware variant of [`collect_season_stats_and_ht_falls`] (`RC04-P1-33`, `RC04-P1-35`,
/// `RC16-4B-P1-12` / `IC-W16-M2-05`, `RC16-4B-P1-13` / `IC-W16-M2-07`).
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
    let mut sect_fall_places: Vec<String> = Vec::new();
    let mut mega_battle_places: Vec<String> = Vec::new();
    let mut dead_lineage_pids: Vec<PersonId> = Vec::new();
    let mut consumed_estate: Vec<PersonId> = Vec::new();
    let mut auction_vol = 0.0_f64;
    let mut seen_auction_ids: OrdMap<String, ()> = OrdMap::new();
    let cur_abs_season = i64::from(year) * 4 + i64::from(season);
    let st_war = db
        .world
        .w_storyteller_rules
        .as_ref()
        .and_then(|m| m.get("war_mult"))
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0)
        .unwrap_or(1.0);
    let is_calm_ht = st_war <= 0.75;
    let ruins_below_2 = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("ruins"))
        .and_then(Value::as_array)
        .map_or(0, Vec::len)
        < 2;

    for &eid in input.season_event_ids {
        let Some(ev) = db.events.get(eid) else {
            continue;
        };
        let ev_ty = ev.event_type.as_deref().unwrap_or("");
        match ev_ty {
            "tick_death" => {
                deaths_nat += 1;
                let mut tick_dead: Vec<PersonId> = ev
                    .people
                    .iter()
                    .filter_map(Value::as_str)
                    .filter_map(|s| s.parse::<PersonId>().ok())
                    .collect();
                if tick_dead.is_empty()
                    && let Some(pid) = ev
                        .data
                        .as_ref()
                        .and_then(|d| {
                            d.get("person_id")
                                .or_else(|| d.get("victim_id"))
                                .or_else(|| d.get("dead"))
                        })
                        .and_then(Value::as_str)
                        .and_then(|s| s.parse::<PersonId>().ok())
                {
                    tick_dead.push(pid);
                }
                for pid in tick_dead {
                    let Some(p) = db.people.get(pid) else {
                        continue;
                    };
                    if !p.alive {
                        dead_lineage_pids.push(pid);
                    }
                    let has_deferred_estate = p.extras.contains_key("_ht_heirless_estate");
                    // `RC16-4B-P1-12` (`IC-W16-M2-05`): calm-preset HT passing floor (`npc_agency_guards.gd:862`)
                    // or explicit deferred `_ht_heirless_estate`.
                    if !p.alive
                        && !p.is_beast
                        && p.realm_index >= 4
                        && ((is_calm_ht && ruins_below_2) || has_deferred_estate)
                    {
                        let divert = take_ht_divert_amount(db, pid, p, &mut consumed_estate);
                        let place = resolve_event_place(ev, p.location_id.as_deref());
                        ht_falls.push((pid, place, divert));
                    }
                }
            }
            "tick_duel_kill" | "npc_agency_death" | "arc_climax" | "coloc_duel" | "war_ht_fall" => {
                let lethal = matches!(ev_ty, "tick_duel_kill" | "npc_agency_death" | "war_ht_fall")
                    || ev
                        .data
                        .as_ref()
                        .and_then(|d| d.get("lethal"))
                        .and_then(Value::as_bool)
                        .unwrap_or(false);
                if lethal {
                    let is_war_agency_death = ev_ty == "npc_agency_death"
                        && ev
                            .data
                            .as_ref()
                            .and_then(|d| d.get("cause"))
                            .and_then(Value::as_str)
                            == Some("war");
                    if ev_ty == "tick_duel_kill" {
                        non_agency_duel_kills += 1;
                    } else if ev_ty != "war_ht_fall" && !is_war_agency_death {
                        agency_event_kills += 1;
                    }
                    let victim_raw = ev
                        .data
                        .as_ref()
                        .and_then(|d| {
                            d.get("loser")
                                .or_else(|| d.get("victim_id"))
                                .or_else(|| d.get("dead"))
                                .or_else(|| d.get("person_id"))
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
                    {
                        dead_lineage_pids.push(pid);
                        if !p.is_beast && p.realm_index >= 4 {
                            let divert = take_ht_divert_amount(db, pid, p, &mut consumed_estate);
                            let place = resolve_event_place(ev, p.location_id.as_deref());
                            ht_falls.push((pid, place, divert));
                        }
                    }
                }
            }
            "sect_fallen" => {
                let pl = ev
                    .data
                    .as_ref()
                    .and_then(|d| d.get("hq_place_id").or_else(|| d.get("place_id")))
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .or_else(|| {
                        ev.places
                            .first()
                            .and_then(Value::as_str)
                            .map(str::trim)
                            .filter(|s| !s.is_empty())
                    });
                if let Some(place_id) = pl {
                    sect_fall_places.push(place_id.to_owned());
                }
            }
            "war_mega_battle" => {
                let pl = ev
                    .data
                    .as_ref()
                    .and_then(|d| d.get("place_id").or_else(|| d.get("place")))
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .or_else(|| {
                        ev.places
                            .first()
                            .and_then(Value::as_str)
                            .map(str::trim)
                            .filter(|s| !s.is_empty())
                    });
                if let Some(place_id) = pl {
                    mega_battle_places.push(place_id.to_owned());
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

    // Fallback scan for HQ places stamped `ruin_origin == "sect_fall"` by `sim-world::sects::wars`
    // without a passed `"sect_fallen"` event (`IC-W16-M2-05`).
    let existing_sect_ruins: OrdMap<String, ()> = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("ruins"))
        .and_then(Value::as_array)
        .map(|arr| {
            let mut m = OrdMap::new();
            for r in arr {
                if r.get("kind").and_then(Value::as_str) == Some("sect_fall")
                    && let Some(pl) = r.get("place_id").and_then(Value::as_str)
                {
                    m.insert(pl.to_owned(), ());
                }
            }
            m
        })
        .unwrap_or_default();
    let mut marked_origin_places: Vec<sim_core::PlaceId> = Vec::new();
    for (pl_id, pl) in db.places.iter() {
        if pl.extras.get("ruin_origin").and_then(Value::as_str) == Some("sect_fall")
            && pl.extras.get("ruin_formed").and_then(Value::as_bool) != Some(true)
        {
            marked_origin_places.push(pl_id);
            if !existing_sect_ruins.contains_key(&pl.id) {
                sect_fall_places.push(pl.id.clone());
            }
        }
    }
    for pl_id in marked_origin_places {
        if let Some(pl) = db.places.get_mut(pl_id) {
            pl.extras
                .insert("ruin_formed".to_owned(), Value::Bool(true));
        }
    }

    for pid in consumed_estate {
        if let Some(p) = db.people.get_mut(pid) {
            p.extras.shift_remove("_ht_heirless_estate");
        }
    }
    ht_falls.sort_by(|a, b| a.0.cmp_numeric(b.0));
    ht_falls.dedup_by_key(|x| x.0);
    sect_fall_places.sort();
    sect_fall_places.dedup();
    mega_battle_places.sort();
    mega_battle_places.dedup();

    let mut event_ids = Vec::new();
    for place_id in &sect_fall_places {
        if let Some(eid) = super::ruins::form_ruin_with_cfg(
            db,
            &super::ruins::RuinFormSpec {
                place_id,
                kind: "sect_fall",
                year,
                season,
                source_person: None,
                divert_estate: 0.0,
            },
            cfg,
        )
        .event_id
        {
            event_ids.push(eid);
        }
    }
    for place_id in &mega_battle_places {
        if let Some(eid) = super::ruins::form_ruin_with_cfg(
            db,
            &super::ruins::RuinFormSpec {
                place_id,
                kind: "mega_battle",
                year,
                season,
                source_person: None,
                divert_estate: 0.0,
            },
            cfg,
        )
        .event_id
        {
            event_ids.push(eid);
        }
    }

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

    // `RC16-4B-P1-13` (`IC-W16-M2-07`): propagate seasonal deaths into `dao_lineages::on_person_death`
    // and enforce the hard lineage cap (`<= 128`, O(1) fast-path when already under cap).
    dead_lineage_pids.sort_by(|a, b| a.cmp_numeric(*b));
    dead_lineage_pids.dedup();
    for dead_pid in dead_lineage_pids {
        let _ = crate::agency::dao_lineages::on_person_death(db, dead_pid);
    }
    let _ = crate::agency::dao_lineages::enforce_cap(db, crate::agency::dao_lineages::MAX_LINEAGES);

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
    let is_mortal_world = !sim_world::pruning::is_readonly_observer_mode(db)
        && (db.ledger.player_id().is_some() || db.people.iter().any(|(_, p)| p.is_player));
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
        let settled_now = a.status == "settled"
            && if is_mortal_world {
                settled_s == Some(cur_abs_season - 1)
            } else {
                settled_s == Some(cur_abs_season)
            };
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

fn take_ht_divert_amount(
    db: &WorldDb,
    pid: PersonId,
    p: &sim_data::PersonRecord,
    consumed_estate: &mut Vec<PersonId>,
) -> f64 {
    if let Some(d) = p.extras.get("_ht_heirless_estate").and_then(Value::as_f64) {
        consumed_estate.push(pid);
        d.max(0.0)
    } else {
        db.ledger.balance(&sim_state::Holder::Npc(pid)).max(0.0)
    }
}

fn resolve_event_place(ev: &sim_data::EventRecord, fallback_loc: Option<&str>) -> String {
    ev.data
        .as_ref()
        .and_then(|d| d.get("place_id").or_else(|| d.get("place")))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| fallback_loc.map(str::trim).filter(|s| !s.is_empty()))
        .or_else(|| {
            ev.places
                .first()
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
        })
        .unwrap_or("")
        .to_owned()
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
