//! Dynamic Named Ages, Great Powers & Hegemony, Permanent Ruins, and Annual Series (`S10b_dynamic_ages`).
//!
//! Mirrors `dynamic_ages_engine.gd` with zero `session.rng` draws (FNV-1a keyed local streams only)
//! and strict `MoneyLedger` conservation (zero spirit stones minted in ruin formation/delve).

use serde_json::{Map, Value, json};
use sim_core::{EventId, OrdMap, SectId};
use sim_state::WorldDb;

#[path = "dynamic_ages_gp.rs"]
mod gp;
#[path = "dynamic_ages_gp_ops.rs"]
mod gp_ops;
#[path = "dynamic_ages_metrics.rs"]
mod metrics;
#[path = "dynamic_ages_ruins.rs"]
mod ruins;
#[path = "dynamic_ages_score.rs"]
mod score;
#[path = "dynamic_ages_telemetry.rs"]
mod telemetry;

pub use metrics::{avg_market_price_idx, avg_world_qi_ratio};
pub use ruins::{
    RuinFormSpec, downsample_annual_series, form_ruin, form_ruin_with_cfg, resolve_ruin_delve,
};
use ruins::{log_shift_event_bilingual, push_series_row};
pub use score::{
    active_era_modifier, compute_coalition_friction, compute_coalition_friction_ex,
    compute_coalition_friction_with_war_mult, compute_power_score, era_transition_margin,
    evaluate_era_scores,
};

/// Live world telemetry snapshot captured once per annual spring (or at worldgen Y1200)
/// to populate all 16 canonical `annual_series` columns.
#[derive(Debug, Clone)]
pub(super) struct AnnualSeriesSnapshot {
    pub living_pop: u64,
    pub realm_counts: [u64; 5],
    pub money_supply: i64,
    pub avg_price_idx: f64,
    pub live_commons_min_cover: f64,
    pub active_wars: u64,
    pub active_arcs: u64,
    pub era_id: String,
    pub top_sects: Vec<Value>,
}

/// Counts living non-beast cultivators, per-realm breakdown, money supply, market price index,
/// active wars, active arcs, and top 8 active sects for one `annual_series` point.
pub(super) fn collect_annual_series_snapshot(
    db: &WorldDb,
    year: i32,
    era_id: &str,
    ledgers: Option<&OrdMap<String, Value>>,
) -> AnnualSeriesSnapshot {
    let mut living_pop = 0_u64;
    let mut realm_counts = [0_u64; 5];
    for (_, p) in db.people.iter() {
        if p.alive && !p.is_beast {
            living_pop += 1;
            realm_counts[p.realm_index.clamp(0, 4) as usize] += 1;
        }
    }
    let m_world = db.ledger.total_m_iter(
        db.people.iter().map(|(id, _)| id),
        db.sects.iter().map(|(id, _)| id),
    );
    // B#4: exclude Holder::Player so annual_series matches EconomyDetailView.total_money_m & v1.
    let money_supply = m_world.max(0.0).round() as i64;
    let avg_price_idx = sim_core::gmath::snappedf(metrics::avg_market_price_idx(db), 0.001);
    let live_commons_min_cover =
        sim_core::gmath::snappedf(score::compute_commons_min_cover(db), 0.001);
    let active_wars = metrics::collect_war_metrics(db, year, ledgers).active_wars as u64;
    let active_arcs = count_active_story_arcs(db);

    let mut reg_by_sect: OrdMap<SectId, usize> = OrdMap::new();
    for (_, r) in db.regions.iter() {
        if let Some(hs) = r.holder.as_ref().and_then(Value::as_str)
            && let Ok(sid) = hs.parse::<SectId>()
        {
            let prev = reg_by_sect.get(&sid).copied().unwrap_or(0);
            reg_by_sect.insert(sid, prev + 1);
        }
    }
    let mut scored_sects: Vec<(f64, usize, SectId, usize, i64)> = Vec::new();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref().unwrap_or("active") != "active" {
            continue;
        }
        let regs = reg_by_sect.get(&sid).copied().unwrap_or(0);
        let (power_score, members) = score::compute_power_score_with_regs(db, sid, regs, ledgers);
        let treasury = db.ledger.sect_treasury(sid).max(0.0);
        let treasury_q100 = (treasury / 100.0).round() as i64 * 100;
        scored_sects.push((power_score, regs, sid, members, treasury_q100));
    }
    scored_sects.sort_by(|a, b| {
        if (a.0 - b.0).abs() > 1e-6 {
            b.0.total_cmp(&a.0)
        } else if a.1 != b.1 {
            b.1.cmp(&a.1)
        } else {
            a.2.cmp_numeric(b.2)
        }
    });
    let top_sects = scored_sects
        .into_iter()
        .take(8)
        .map(|(power_score, regs, sid, members, treasury_q100)| {
            json!([
                sid.to_string(),
                treasury_q100,
                members,
                power_score.round() as i64,
                regs,
            ])
        })
        .collect();

    AnnualSeriesSnapshot {
        living_pop,
        realm_counts,
        money_supply,
        avg_price_idx,
        live_commons_min_cover,
        active_wars,
        active_arcs,
        era_id: if era_id.is_empty() {
            "great_compact".to_owned()
        } else {
            era_id.to_owned()
        },
        top_sects,
    }
}

/// Builds a complete 16-column Year-0 `annual_series` JSON object for worldgen initialization.
#[must_use]
pub fn build_initial_annual_series(db: &WorldDb, year: i32, era_id: &str) -> Value {
    let snap = collect_annual_series_snapshot(db, year, era_id, db.world.w_world_ledgers.as_ref());
    let mut series = Map::new();
    let accum = Map::new();
    push_series_row(&mut series, year, &accum, &snap);
    Value::Object(series)
}

fn count_active_story_arcs(db: &WorldDb) -> u64 {
    let Some(w_arcs) = db.world.w_npc_arcs.as_ref() else {
        return 0;
    };
    let is_open = |v: &Value| {
        v.get("state")
            .or_else(|| v.get("status"))
            .and_then(Value::as_str)
            .is_none_or(|s| {
                !matches!(
                    s.trim().to_ascii_lowercase().as_str(),
                    "ended"
                        | "cancelled"
                        | "aborted"
                        | "fallback_resolved"
                        | "completed"
                        | "resolved"
                        | "closed"
                        | "expired"
                )
            })
    };
    if let Some(active) = w_arcs.get("active") {
        match active {
            Value::Array(arr) => return arr.iter().filter(|v| is_open(v)).count() as u64,
            Value::Object(map) => return map.values().filter(|v| is_open(v)).count() as u64,
            _ => {}
        }
    }
    w_arcs
        .get("arcs")
        .and_then(Value::as_array)
        .map_or(0, |arr| arr.iter().filter(|v| is_open(v)).count() as u64)
}

/// Canonical 6 Dynamic Age archetype IDs in deterministic evaluation order.
pub const ARCHETYPE_IDS: [&str; 6] = [
    "warring_sects",
    "immortal_ascendance",
    "golden_trade",
    "demon_tide",
    "waning_qi",
    "great_compact",
];

/// Tuning parameters matching `dynamic_ages_engine.gd::_DEFAULT_CONFIG`.
#[derive(Debug, Clone)]
pub struct DynamicAgesConfig {
    pub era_min_years: i32,
    pub era_soft_min_years: i32,
    pub era_soft_jitter_min: i32,
    pub era_soft_jitter_max: i32,
    pub era_max_years: i32,
    pub era_margin_hi: f64,
    pub era_margin_lo: f64,
    pub era_score_floor: f64,
    pub era_repeat_penalty: f64,
    pub era_recent_penalty: f64,
    pub era_fatigue_max: f64,
    pub era_late_fatigue_start_years: i32,
    pub era_late_fatigue_per_year: f64,
    pub era_modifier_cap: f64,
    pub great_power_slots: usize,
    pub great_sect_global_cap: usize,
    pub gp_reentry_cooldown_seasons: i64,
    pub gp_entry_hysteresis_margin: f64,
    pub promote_score_ratio: f64,
    pub promote_score_floor: f64,
    pub promote_min_members: usize,
    pub promote_sustain_years: u32,
    pub promote_rank6_beat_mult: f64,
    pub promotion_shatter_grace_seasons: i64,
    pub demote_score_ratio: f64,
    pub demote_min_members: usize,
    pub demote_sustain_years: u32,
    pub hegemony_ratio_threshold: f64,
    pub coalition_friction_slope: f64,
    pub coalition_friction_cap: i64,
    pub coalition_pact_bonus: f64,
    pub hegemon_overext_ratio: f64,
    pub hegemon_overext_region_share: f64,
    pub hegemon_overext_tenure_years: i64,
    pub hegemon_overext_extra_friction: f64,
    pub hegemon_overext_friction_cap: i64,
    pub ruin_map_cap: usize,
    pub ruin_ledger_cap: usize,
    pub ruin_per_place_cap: usize,
    pub ruin_delve_cap: f64,
    pub ruin_pool_salvage_cap: f64,
    pub annual_series_recent_years: usize,
    pub annual_series_max_points: usize,
    pub gdp_baseline: f64,
    pub auc_baseline: f64,
    /// Per-archetype modifier maps loaded from `dynamic_ages.json` (`RC04-P1-35`).
    pub era_modifiers: OrdMap<String, OrdMap<String, f64>>,
}

impl Default for DynamicAgesConfig {
    fn default() -> Self {
        Self {
            era_min_years: 30,
            era_soft_min_years: 40,
            era_soft_jitter_min: -8,
            era_soft_jitter_max: 8,
            era_max_years: 75,
            era_margin_hi: 0.26,
            era_margin_lo: 0.03,
            era_score_floor: 0.45,
            era_repeat_penalty: 0.65,
            era_recent_penalty: 0.85,
            era_fatigue_max: 0.38,
            era_late_fatigue_start_years: 44,
            era_late_fatigue_per_year: 0.08,
            era_modifier_cap: 0.20,
            great_power_slots: 6,
            great_sect_global_cap: 9,
            gp_reentry_cooldown_seasons: 40,
            gp_entry_hysteresis_margin: 0.12,
            promote_score_ratio: 0.35,
            promote_score_floor: 700.0,
            promote_min_members: 24,
            promote_sustain_years: 3,
            promote_rank6_beat_mult: 1.10,
            promotion_shatter_grace_seasons: 40,
            demote_score_ratio: 0.45,
            demote_min_members: 45,
            demote_sustain_years: 5,
            hegemony_ratio_threshold: 1.50,
            coalition_friction_slope: 40.0,
            coalition_friction_cap: 35,
            coalition_pact_bonus: 15.0,
            hegemon_overext_ratio: 2.0,
            hegemon_overext_region_share: 0.45,
            hegemon_overext_tenure_years: 40,
            hegemon_overext_extra_friction: 24.0,
            hegemon_overext_friction_cap: 68,
            ruin_map_cap: 64,
            ruin_ledger_cap: 128,
            ruin_per_place_cap: 2,
            ruin_delve_cap: 2500.0,
            ruin_pool_salvage_cap: 300.0,
            annual_series_recent_years: 200,
            annual_series_max_points: 250,
            gdp_baseline: 950_000.0,
            auc_baseline: 160_000.0,
            era_modifiers: OrdMap::new(),
        }
    }
}

/// Telemetry input for [`evaluate_era_scores`].
#[derive(Debug, Default, Clone)]
pub struct EraScoreInput {
    pub active_wars: usize,
    pub recent_wars_5y: usize,
    pub deaths_viol_4s: usize,
    pub hegemony_ratio: f64,
    pub living_ht: usize,
    pub living_na: usize,
    pub high_bt_4s: usize,
    pub gdp_turnover: f64,
    pub auction_vol: f64,
    pub active_crises: usize,
    pub collapsing_sects: usize,
    pub recent_ruins_10y: usize,
    pub total_ruins: usize,
    pub demon_war_share: f64,
    pub avg_qi_ratio: f64,
    pub avg_price_idx: f64,
    pub pact_count: usize,
    pub commons_min_cover: f64,
    pub qi_tide_ebb: f64,
    pub qi_tide_surge: f64,
    pub world_seed: u64,
    pub epoch_bucket: i64,
    pub cur_era_id: String,
    /// Optional Storyteller preset era-weight multipliers (`RC04-P1-35`).
    pub storyteller_steering: OrdMap<String, f64>,
}

/// Accumulator row collected each season by [`collect_season_stats_and_ht_falls`].
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DynamicAgesSeasonStats {
    pub year: i32,
    pub births: u64,
    pub deaths_nat: u64,
    pub deaths_viol: u64,
    pub gdp_turnover: f64,
    pub auction_vol: f64,
    pub commons_min_cover: f64,
    pub high_bt_4s: u64,
}

/// Output of [`collect_season_stats_and_ht_falls`].
#[derive(Debug, Default, Clone)]
pub struct S10bCollectResult {
    pub stats: DynamicAgesSeasonStats,
    pub event_ids: Vec<EventId>,
}

/// Output of [`tick_annual_spring`].
#[derive(Debug, Default, Clone)]
pub struct S10bSpringResult {
    pub era_shifted_to: Option<String>,
    pub promoted_sects: Vec<SectId>,
    pub demoted_sects: Vec<SectId>,
    pub hegemon_id: Option<SectId>,
    pub event_ids: Vec<EventId>,
}

/// Result of [`form_ruin`].
#[derive(Debug, Default, Clone, PartialEq)]
pub struct RuinFormResult {
    pub ok: bool,
    pub ruin_id: String,
    pub stash_acct: String,
    pub event_id: Option<EventId>,
}

/// Result of [`resolve_ruin_delve`].
#[derive(Debug, Default, Clone, PartialEq)]
pub struct RuinDelveResult {
    pub ok: bool,
    pub reason: String,
    pub ruin_id: String,
    pub from_stash: f64,
    pub from_pool: f64,
    pub total_paid: f64,
    pub minted: f64,
}

/// Result of [`compute_coalition_friction`].
#[derive(Debug, Default, Clone, Copy, PartialEq)]
pub struct CoalitionTerms {
    pub active: bool,
    pub overextended: bool,
    pub rho: f64,
    pub coalition_friction: f64,
    pub coalition_pact_bonus: f64,
}

/// Inputs for [`collect_season_stats_and_ht_falls`].
#[derive(Debug, Clone)]
pub struct SeasonStatsInput<'a> {
    pub year: i32,
    pub season: u32,
    pub births: u64,
    pub war_deaths: u64,
    pub agency_deaths: u64,
    pub season_event_ids: &'a [EventId],
}

pub use telemetry::{
    collect_season_stats_and_ht_falls, collect_season_stats_and_ht_falls_with_cfg,
};

/// Persists seasonal telemetry into `world.w_world_ledgers["annual_accum"]`.
pub fn accumulate_season(db: &mut WorldDb, stats: &DynamicAgesSeasonStats) {
    let ledgers = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    let acc_key = "annual_accum".to_owned();
    if !ledgers.contains_key(&acc_key) {
        ledgers.insert(acc_key.clone(), Value::Object(Map::new()));
    }
    let Some(acc_val) = ledgers.get_mut(&acc_key) else {
        return;
    };
    if !acc_val.is_object() {
        *acc_val = Value::Object(Map::new());
    }
    if let Some(acc) = acc_val.as_object_mut() {
        acc.insert(
            "year".to_owned(),
            Value::Number(i64::from(stats.year).into()),
        );
        add_u64_field(acc, "births", stats.births);
        add_u64_field(acc, "deaths_nat", stats.deaths_nat);
        add_u64_field(acc, "deaths_viol", stats.deaths_viol);
        add_u64_field(acc, "high_bt_4s", stats.high_bt_4s);
        add_f64_field(acc, "gdp_turnover", stats.gdp_turnover);
        add_f64_field(acc, "auction_vol", stats.auction_vol);
        let prev = acc
            .get("commons_min_cover")
            .and_then(Value::as_f64)
            .unwrap_or(-1.0);
        acc.insert(
            "commons_min_cover".to_owned(),
            json!(if prev < 0.0 {
                stats.commons_min_cover
            } else {
                prev.min(stats.commons_min_cover)
            }),
        );
    }
}

/// Spring `S10b` pass: evaluates Dynamic Age shift, Great Power Top-6 promotion/demotion streaks,
/// coalition friction, appends an `annual_series` point, and downsamples past `200` years.
pub fn tick_annual_spring(
    db: &mut WorldDb,
    year: i32,
    seed: u64,
    cfg: &DynamicAgesConfig,
) -> S10bSpringResult {
    let mut res = S10bSpringResult::default();
    let mut ledgers = db.world.w_world_ledgers.take().unwrap_or_default();
    let terms = gp::tick_great_powers_spring(db, year, cfg, &mut ledgers, &mut res);

    // Persist initial era ID/start year immediately when absent to avoid permanent deadlock (`RC04-P1-34`).
    let cur_era = match ledgers.get("active_era_id").and_then(Value::as_str) {
        Some(s) if !s.is_empty() => s.to_owned(),
        _ => {
            ledgers.insert(
                "active_era_id".to_owned(),
                Value::String("great_compact".to_owned()),
            );
            "great_compact".to_owned()
        }
    };
    let start_year_prev = match ledgers.get("active_era_start_year").and_then(Value::as_i64) {
        Some(y) if y > 0 => y as i32,
        _ => {
            ledgers.insert("active_era_start_year".to_owned(), json!(year));
            year
        }
    };
    let age_years = year - start_year_prev;
    let accum = ledgers
        .shift_remove("annual_accum")
        .and_then(|v| match v {
            Value::Object(m) => Some(m),
            _ => None,
        })
        .unwrap_or_default();
    if age_years >= cfg.era_min_years {
        // Derive `prev_closed` and repeat counts from `ledgers["dynamic_eras"]` (`RC04-P1-34`).
        let prev_closed = ledgers
            .get("dynamic_eras")
            .and_then(Value::as_array)
            .and_then(|arr| {
                arr.iter()
                    .rev()
                    .find(|e| e.get("end_year").and_then(Value::as_i64).unwrap_or(-1) >= 0)
                    .and_then(|e| e.get("archetype_id").and_then(Value::as_str))
            })
            .or_else(|| ledgers.get("prev_closed_era_id").and_then(Value::as_str))
            .unwrap_or("")
            .to_owned();
        let war_metrics = metrics::collect_war_metrics(db, year, Some(&ledgers));
        let (mut living_ht, mut living_na) = (0usize, 0usize);
        for &pid in db.living() {
            if let Some(p) = db.people.get(pid)
                && !p.is_beast
            {
                if p.realm_index >= 4 {
                    living_ht += 1;
                } else if p.realm_index == 3 {
                    living_na += 1;
                }
            }
        }
        let ruins_arr = ledgers.get("ruins").and_then(Value::as_array);
        let total_ruins = ruins_arr.map_or(0, Vec::len);
        let recent_ruins_10y = ruins_arr.map_or(0, |arr| {
            arr.iter()
                .filter(|r| {
                    r.get("year")
                        .and_then(Value::as_i64)
                        .is_some_and(|ry| ry >= i64::from(year - 10))
                })
                .count()
        });
        let collapsing_sects = db
            .sects
            .iter()
            .filter(|(_, s)| matches!(s.status.as_deref(), Some("fallen" | "collapsing")))
            .count();
        // Deduplicate active Beast Tides / Demonic Incursions by `region_id` (`RC6-04-P1-39`).
        let eg_crises = count_deduped_active_crises(db);
        // Read typed `db.world.w_storyteller_rules` dials (`RC504-P1-20`).
        let mut storyteller_steering = OrdMap::new();
        if let Some(st_rules) = db.world.w_storyteller_rules.as_ref() {
            if let Some(preset) = st_rules
                .get("preset")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty() && !s.eq_ignore_ascii_case("standard"))
            {
                let _ = preset;
                storyteller_steering.insert("preset_is_non_standard".to_owned(), 1.0);
            }
            for dial in [
                "war_mult",
                "crisis_freq_mult",
                "qi_mult",
                "breakthrough_mult",
            ] {
                if let Some(f) = st_rules
                    .get(dial)
                    .and_then(Value::as_f64)
                    .filter(|v| v.is_finite())
                {
                    storyteller_steering.insert(dial.to_owned(), f.clamp(0.1, 4.0));
                }
            }
        }
        let pact_count = metrics::count_unique_pacts(db);
        let (qi_tide_ebb, qi_tide_surge) = telemetry::qi_tide_terms(year, seed);
        let input = EraScoreInput {
            active_wars: war_metrics.active_wars,
            recent_wars_5y: war_metrics.recent_wars_5y,
            deaths_viol_4s: accum
                .get("deaths_viol")
                .and_then(Value::as_u64)
                .unwrap_or(0) as usize,
            living_ht,
            living_na,
            high_bt_4s: accum.get("high_bt_4s").and_then(Value::as_u64).unwrap_or(0) as usize,
            gdp_turnover: accum
                .get("gdp_turnover")
                .and_then(Value::as_f64)
                .unwrap_or(0.0),
            auction_vol: accum
                .get("auction_vol")
                .and_then(Value::as_f64)
                .unwrap_or(0.0),
            // `RC16-4B-P2-01`: active crises reflect Evergreen crisis cycles only (no `collapsing_sects` double-count).
            active_crises: eg_crises.min(4),
            collapsing_sects,
            recent_ruins_10y,
            total_ruins,
            demon_war_share: war_metrics.demon_war_share,
            pact_count,
            hegemony_ratio: terms.rho,
            commons_min_cover: accum
                .get("commons_min_cover")
                .and_then(Value::as_f64)
                .unwrap_or(2.0),
            avg_qi_ratio: metrics::avg_world_qi_ratio(db),
            avg_price_idx: metrics::avg_market_price_idx(db),
            qi_tide_ebb,
            qi_tide_surge,
            world_seed: seed,
            epoch_bucket: i64::from((year - 1200).max(0) / 36),
            cur_era_id: cur_era.clone(),
            storyteller_steering,
        };
        let scores = evaluate_era_scores(&input, &prev_closed, cfg);
        let cur_sc = scores.get(&cur_era).copied().unwrap_or(0.0);
        let (mut best_aid, mut best_sc) = (String::new(), -1.0_f64);
        for aid in ARCHETYPE_IDS {
            if aid != cur_era {
                let fatigue = telemetry::era_fatigue_mult(&ledgers, aid, &prev_closed, cfg);
                let sc = scores.get(&aid.to_owned()).copied().unwrap_or(0.0) * fatigue;
                if sc > best_sc {
                    best_sc = sc;
                    best_aid = aid.to_owned();
                }
            }
        }
        // `RC16-4B-P2-01`: exact oracle `eff_cur_score` fatigue + `early_inertia` + clamped late fatigue.
        let mut eff_soft_y = score::effective_soft_min_years(seed, start_year_prev, &cur_era, cfg);
        let dyn_eras_len = ledgers
            .get("dynamic_eras")
            .and_then(Value::as_array)
            .map_or(0, Vec::len);
        let st_war = input
            .storyteller_steering
            .get("war_mult")
            .copied()
            .unwrap_or(1.0);
        let st_crisis = input
            .storyteller_steering
            .get("crisis_freq_mult")
            .copied()
            .unwrap_or(1.0);
        let chaos_idx = 0.5 * st_war + 0.5 * st_crisis;
        let chaotic_opening = cur_era == "great_compact" && dyn_eras_len <= 1 && chaos_idx >= 1.25;
        if chaotic_opening {
            let preset_s = db
                .world
                .w_storyteller_rules
                .as_ref()
                .and_then(|m| m.get("preset"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let chaos_off =
                (sim_core::fnv1a_32_str(&format!("era_chaos_open:{seed}:{preset_s}")) % 7) as i32;
            eff_soft_y = (cfg.era_min_years + 2 + chaos_off)
                .clamp(cfg.era_min_years + 2, cfg.era_min_years + 8);
        }
        let fatigue_max = cfg.era_fatigue_max.clamp(0.0, 0.70);
        let fatigue_t = (f64::from(age_years - eff_soft_y)
            / f64::from((cfg.era_max_years - eff_soft_y).max(1)))
        .clamp(0.0, 1.0);
        let mut eff_cur_score = cur_sc * (1.0 - fatigue_max * fatigue_t);
        if chaotic_opening {
            eff_cur_score *= 0.55;
        }
        let late_start = cfg.era_late_fatigue_start_years.max(cfg.era_min_years);
        let late_rate = cfg.era_late_fatigue_per_year.max(0.0);
        if age_years > late_start && late_rate > 0.0 {
            eff_cur_score =
                (eff_cur_score - late_rate * f64::from(age_years - late_start)).max(0.0);
        }
        let margin = score::era_transition_margin_for(age_years, eff_soft_y, cfg);
        let early_inertia = if age_years < eff_soft_y {
            0.65 * f64::from(eff_soft_y - age_years) / 10.0
        } else {
            0.0
        };
        let threshold = cfg
            .era_score_floor
            .max(eff_cur_score + margin + early_inertia);
        if !best_aid.is_empty() && (age_years >= cfg.era_max_years || best_sc >= threshold) {
            let mut visited = ledgers
                .get("visited_era_counts")
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            let next_visits = visited.get(&best_aid).and_then(Value::as_u64).unwrap_or(0) + 1;
            visited.insert(best_aid.clone(), Value::Number(next_visits.into()));
            ledgers.insert("visited_era_counts".to_owned(), Value::Object(visited));
            ledgers.insert(
                "prev_closed_era_id".to_owned(),
                Value::String(cur_era.clone()),
            );
            ledgers.insert("active_era_id".to_owned(), Value::String(best_aid.clone()));
            ledgers.insert(
                "active_era_start_year".to_owned(),
                Value::Number(i64::from(year).into()),
            );
            telemetry::record_dynamic_era_shift(
                &mut ledgers,
                &cur_era,
                &best_aid,
                start_year_prev,
                year,
            );
            res.era_shifted_to = Some(best_aid.clone());
            let shift_en = format!(
                "Chronicles mark year {year}: the {} ends and the {} dawns.",
                telemetry::era_title(&cur_era),
                telemetry::era_title(&best_aid)
            );
            let shift_vi = format!(
                "Sử sách ghi năm {year}: {} khép lại, {} mở màn.",
                telemetry::era_title_vi(&cur_era),
                telemetry::era_title_vi(&best_aid)
            );
            if let Some(eid) =
                log_shift_event_bilingual(db, year, "dynamic_era_shift", &shift_en, &shift_vi)
            {
                res.event_ids.push(eid);
            }
        }
    }

    let mut series = match ledgers.shift_remove("annual_series") {
        Some(Value::Object(m)) => m,
        _ => Map::new(),
    };
    let final_era = ledgers
        .get("active_era_id")
        .and_then(Value::as_str)
        .unwrap_or("great_compact")
        .to_owned();
    let snap = collect_annual_series_snapshot(db, year, &final_era, Some(&ledgers));
    push_series_row(&mut series, year, &accum, &snap);
    downsample_annual_series(
        &mut series,
        cfg.annual_series_recent_years,
        cfg.annual_series_max_points,
    );
    ledgers.insert("annual_series".to_owned(), Value::Object(series));
    ledgers.insert("annual_accum".to_owned(), json!({ "year": year }));
    db.world.w_world_ledgers = Some(ledgers);
    res
}

/// Counts unique active regional crises (`beast_tide` / `demonic_incursion`) deduplicated by
/// `region_id` across `w_evergreen_cycles.active_cycles` and `db.regions.extras["crisis_pressure"]`
/// (`RC6-04-P1-39`).
#[must_use]
pub fn count_deduped_active_crises(db: &WorldDb) -> usize {
    let mut regions: OrdMap<String, ()> = OrdMap::new();
    let mut anon_crises = 0usize;
    let cycles = db
        .world
        .extras
        .get("w_evergreen_cycles")
        .and_then(|m| m.get("active_cycles"))
        .and_then(Value::as_array);
    for c in cycles.into_iter().flatten() {
        let kind = c.get("kind").and_then(Value::as_str);
        if !matches!(kind, Some("beast_tide" | "demonic_incursion")) {
            continue;
        }
        let rid = c
            .get("region_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .trim();
        if rid.is_empty() {
            anon_crises += 1;
        } else {
            regions.insert(rid.to_owned(), ());
        }
    }
    for (_, r) in db.regions.iter() {
        if r.extras.contains_key("crisis_pressure") && !r.id.is_empty() {
            regions.insert(r.id.clone(), ());
        }
    }
    regions.len() + anon_crises
}

fn add_u64_field(map: &mut Map<String, Value>, key: &str, delta: u64) {
    let next = map.get(key).and_then(Value::as_u64).unwrap_or(0) + delta;
    map.insert(key.to_owned(), Value::Number(next.into()));
}
fn add_f64_field(map: &mut Map<String, Value>, key: &str, delta: f64) {
    if delta.is_finite() && delta > 0.0 {
        let next = map.get(key).and_then(Value::as_f64).unwrap_or(0.0) + delta;
        map.insert(key.to_owned(), json!(next));
    }
}
