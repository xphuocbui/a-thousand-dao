//! Dynamic Named Ages, Great Powers & Hegemony, Permanent Ruins, and Annual Series (`S10b_dynamic_ages`).
//!
//! Mirrors `dynamic_ages_engine.gd` with zero `session.rng` draws (FNV-1a keyed local streams only)
//! and strict `MoneyLedger` conservation (zero spirit stones minted in ruin formation/delve).

use serde_json::{Map, Value, json};
use sim_core::{EventId, OrdMap, PersonId, SectId, fnv1a_32_str, gmath};
use sim_state::WorldDb;

#[path = "dynamic_ages_ruins.rs"]
mod ruins;

pub use ruins::{downsample_annual_series, form_ruin, resolve_ruin_delve};
use ruins::{log_shift_event, push_series_row};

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
    pub era_max_years: i32,
    pub era_margin_hi: f64,
    pub era_margin_lo: f64,
    pub era_score_floor: f64,
    pub era_repeat_penalty: f64,
    pub era_modifier_cap: f64,
    pub great_power_slots: usize,
    pub great_sect_global_cap: usize,
    pub promote_score_floor: f64,
    pub promote_min_members: usize,
    pub promote_sustain_years: u32,
    pub demote_score_ratio: f64,
    pub demote_min_members: usize,
    pub demote_sustain_years: u32,
    pub hegemony_ratio_threshold: f64,
    pub coalition_friction_slope: f64,
    pub coalition_friction_cap: i64,
    pub coalition_pact_bonus: f64,
    pub ruin_delve_cap: f64,
    pub ruin_pool_salvage_cap: f64,
    pub annual_series_recent_years: usize,
    pub annual_series_max_points: usize,
    pub gdp_baseline: f64,
    pub auc_baseline: f64,
}

impl Default for DynamicAgesConfig {
    fn default() -> Self {
        Self {
            era_min_years: 30,
            era_soft_min_years: 40,
            era_max_years: 75,
            era_margin_hi: 0.26,
            era_margin_lo: 0.03,
            era_score_floor: 0.45,
            era_repeat_penalty: 0.65,
            era_modifier_cap: 0.20,
            great_power_slots: 6,
            great_sect_global_cap: 9,
            promote_score_floor: 700.0,
            promote_min_members: 24,
            promote_sustain_years: 3,
            demote_score_ratio: 0.45,
            demote_min_members: 45,
            demote_sustain_years: 5,
            hegemony_ratio_threshold: 1.50,
            coalition_friction_slope: 40.0,
            coalition_friction_cap: 35,
            coalition_pact_bonus: 15.0,
            ruin_delve_cap: 2500.0,
            ruin_pool_salvage_cap: 300.0,
            annual_series_recent_years: 200,
            annual_series_max_points: 250,
            gdp_baseline: 950_000.0,
            auc_baseline: 160_000.0,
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
    pub rho: f64,
    pub coalition_friction: f64,
    pub coalition_pact_bonus: f64,
}

/// Pure lookup for the active Dynamic Age's bounded modifier (`[0.80, 1.20]`).
#[must_use]
pub fn active_era_modifier(db: &WorldDb, key: &str, cfg: &DynamicAgesConfig) -> f64 {
    let era_id = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get(&"active_era_id".to_owned()))
        .and_then(Value::as_str)
        .unwrap_or("great_compact");
    let raw = match (era_id, key) {
        ("warring_sects", "war_mult") | ("demon_tide", "war_mult") => 1.15,
        ("warring_sects", "weariness_mult") => 0.80,
        ("immortal_ascendance", "bt_mult") | ("golden_trade", "trade_mult") => 1.20,
        ("immortal_ascendance", "qi_mult" | "cult_mult") => 1.15,
        ("demon_tide", "crisis_mult") => 1.20,
        ("waning_qi", "bt_mult") => 0.82,
        ("waning_qi", "qi_mult") => 0.80,
        ("waning_qi", "cult_mult") => 0.85,
        ("great_compact", "war_mult" | "crisis_mult") => 0.85,
        ("great_compact", "weariness_mult" | "peace_mult") => 1.15,
        _ => 1.0,
    };
    let cap = gmath::clamp_f64(cfg.era_modifier_cap, 0.05, 0.20);
    gmath::clamp_f64(raw, 1.0 - cap, 1.0 + cap)
}

/// Formula A Dynamic Age archetype scorer (6 archetypes, deterministic FNV-1a tie-break).
#[must_use]
pub fn evaluate_era_scores(
    input: &EraScoreInput,
    prev_closed_era: &str,
    cfg: &DynamicAgesConfig,
) -> OrdMap<String, f64> {
    let cl = gmath::clamp_f64;
    let rep_pen = cl(cfg.era_repeat_penalty, 0.30, 1.0);
    let aw = input.active_wars as f64;
    let ht = input.living_ht as f64;
    let gt_damp = if input.cur_era_id == "great_compact" {
        0.62
    } else {
        1.0
    };

    let base_scores = [
        (
            "warring_sects",
            cl(
                aw / 2.2
                    + 0.45 * cl(input.deaths_viol_4s as f64 / 35.0, 0.0, 1.3)
                    + 0.25 * cl(input.recent_wars_5y as f64 / 3.0, 0.0, 1.1)
                    + if input.hegemony_ratio > cfg.hegemony_ratio_threshold.min(1.28) {
                        0.25
                    } else {
                        0.0
                    },
                0.0,
                1.65,
            ),
        ),
        (
            "immortal_ascendance",
            cl(
                (ht / 4.6) * 0.36
                    + (input.living_na as f64 / 56.0) * 0.26
                    + cl(input.high_bt_4s as f64 / 3.0, 0.0, 1.25) * 0.42
                    + cl(input.qi_tide_surge, 0.0, 0.35),
                0.0,
                1.65,
            ),
        ),
        (
            "golden_trade",
            cl(
                (cl(
                    input.gdp_turnover.max(0.0) / cfg.gdp_baseline.max(1.0),
                    0.0,
                    1.40,
                ) * 0.55
                    + cl(
                        input.auction_vol.max(0.0) / cfg.auc_baseline.max(1.0),
                        0.0,
                        1.40,
                    ) * 0.36
                    + (1.0 - aw.min(3.0) / 3.0) * 0.28)
                    * gt_damp,
                0.0,
                1.45,
            ),
        ),
        (
            "demon_tide",
            cl(
                (input.active_crises as f64).min(2.0) * 0.28
                    + (input.collapsing_sects as f64).min(2.0) * 0.16
                    + (input.recent_ruins_10y as f64).min(3.0) * 0.09
                    + cl(input.demon_war_share, 0.0, 1.0) * 0.34,
                0.0,
                1.65,
            ),
        ),
        (
            "waning_qi",
            cl(
                (1.0 - input.avg_qi_ratio.max(0.0)).max(0.0) * 1.65
                    + (input.avg_price_idx.max(0.0) - 1.02).max(0.0) * 2.6
                    + ((4.0 - ht) / 4.0).max(0.0) * 0.44
                    + if ht <= 3.0 { 0.22 } else { 0.0 }
                    + cl(input.total_ruins as f64 / 9.0, 0.0, 0.55)
                    + cl(input.qi_tide_ebb, 0.0, 0.65),
                0.0,
                1.65,
            ),
        ),
        (
            "great_compact",
            cl(
                (1.0 - aw.min(3.0) / 3.0) * 0.48
                    + cl(input.pact_count as f64 / 5.5, 0.0, 1.0) * 0.40
                    + cl((input.commons_min_cover - 2.0) / 3.0, 0.0, 1.0) * 0.28,
                0.0,
                1.65,
            ),
        ),
    ];

    let mut out = OrdMap::new();
    for (aid, base) in base_scores {
        let fine_h = fnv1a_32_str(&format!(
            "era_seed_fine:{}:{}:{aid}",
            input.world_seed, input.epoch_bucket
        )) % 1000;
        let jitter = ((fine_h as f64) / 999.0 - 0.5) * 0.12;
        let mult = if !prev_closed_era.is_empty() && aid == prev_closed_era {
            rep_pen
        } else {
            1.0
        };
        out.insert(aid.to_owned(), cl(base + jitter, 0.0, 1.75) * mult);
    }
    out
}

/// Formula A hysteresis margin at era age `age_years`.
#[must_use]
pub fn era_transition_margin(age_years: i32, cfg: &DynamicAgesConfig) -> f64 {
    let soft_y = cfg.era_soft_min_years;
    let max_y = cfg.era_max_years.max(soft_y + 1);
    let t = gmath::clamp_f64(
        f64::from(age_years - soft_y) / f64::from(max_y - soft_y),
        0.0,
        1.0,
    );
    cfg.era_margin_hi - (cfg.era_margin_hi - cfg.era_margin_lo) * t
}

/// Formula B composite power score for a sect, reading treasury strictly from `MoneyLedger`.
#[must_use]
pub fn compute_power_score(db: &WorldDb, sect_id: SectId) -> (f64, usize) {
    let sect_str = sect_id.to_string();
    let regs = db
        .regions
        .iter()
        .filter(|(_, r)| r.holder.as_ref().and_then(Value::as_str) == Some(sect_str.as_str()))
        .count();
    compute_power_score_with_regs(db, sect_id, regs)
}

fn compute_power_score_with_regs(db: &WorldDb, sect_id: SectId, regs: usize) -> (f64, usize) {
    const P_R: [f64; 5] = [1.0, 8.0, 60.0, 400.0, 3000.0];
    let mut realms = 0.0;
    let mut members = 0usize;
    for &pid in db.by_sect(sect_id) {
        if let Some(p) = db.people.get(pid)
            && p.alive
            && !p.is_beast
        {
            realms += P_R[p.realm_index.clamp(0, 4) as usize];
            members += 1;
        }
    }
    let treasury = db.ledger.sect_treasury(sect_id).max(0.0);
    let t_s = 100.0 * gmath::ln(1.0 + treasury / 10_000.0);
    let pacts = db
        .sects
        .get(sect_id)
        .and_then(|s| s.relation.as_ref())
        .and_then(Value::as_object)
        .map_or(0, |m| {
            m.values().filter(|v| v.as_str() == Some("pact")).count()
        });
    let raw = realms + 2.0 * t_s + 1.6 * (350.0 * regs as f64) + 1.25 * (80.0 * pacts as f64);
    (gmath::snappedf(raw, 0.01), members)
}

/// Formula C coalition friction terms from ranked `#1` and `#2` power scores (`#1 > 1.5x #2`).
#[must_use]
pub fn compute_coalition_friction(
    score_1: f64,
    score_2: f64,
    cfg: &DynamicAgesConfig,
) -> CoalitionTerms {
    let rho = score_1 / score_2.max(1.0);
    if rho <= cfg.hegemony_ratio_threshold {
        return CoalitionTerms {
            active: false,
            rho,
            coalition_friction: 0.0,
            coalition_pact_bonus: 0.0,
        };
    }
    let cf = (gmath::roundf(cfg.coalition_friction_slope * (rho - cfg.hegemony_ratio_threshold))
        as i64)
        .min(cfg.coalition_friction_cap)
        .max(0) as f64;
    CoalitionTerms {
        active: cf > 0.0 || cfg.coalition_pact_bonus > 0.0,
        rho,
        coalition_friction: cf,
        coalition_pact_bonus: cfg.coalition_pact_bonus.max(0.0),
    }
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

/// Collects seasonal telemetry and stamps violent Soul Formation (`realm_index >= 4`) falls as ruins.
pub fn collect_season_stats_and_ht_falls(
    db: &mut WorldDb,
    input: &SeasonStatsInput<'_>,
) -> S10bCollectResult {
    let year = input.year;
    let season = input.season;
    let births = input.births;
    let war_deaths = input.war_deaths;
    let agency_deaths = input.agency_deaths;
    let season_event_ids = input.season_event_ids;
    let (mut deaths_nat, mut event_duel_kills, mut high_bt) = (0u64, 0u64, 0u64);
    let mut ht_falls: Vec<(PersonId, String)> = Vec::new();
    for &eid in season_event_ids {
        let Some(ev) = db.events.get(eid) else {
            continue;
        };
        match ev.event_type.as_deref().unwrap_or("") {
            "tick_death" => deaths_nat += 1,
            "tick_duel_kill" | "npc_agency_death" | "arc_climax" | "coloc_duel" => {
                let lethal = matches!(
                    ev.event_type.as_deref(),
                    Some("tick_duel_kill" | "npc_agency_death")
                ) || ev
                    .data
                    .as_ref()
                    .and_then(|d| d.get("lethal"))
                    .and_then(Value::as_bool)
                    .unwrap_or(false);
                if lethal {
                    event_duel_kills += 1;
                    for raw_pid in &ev.people {
                        if let Some(s) = raw_pid.as_str()
                            && let Ok(pid) = s.parse::<PersonId>()
                            && let Some(p) = db.people.get(pid)
                            && !p.alive
                            && !p.is_beast
                            && p.realm_index >= 4
                        {
                            ht_falls.push((pid, p.location_id.clone().unwrap_or_default()));
                        }
                    }
                }
            }
            "tick_breakthrough"
                if ev
                    .data
                    .as_ref()
                    .and_then(|d| d.get("realm_index"))
                    .and_then(Value::as_i64)
                    .unwrap_or(0)
                    >= 3 =>
            {
                high_bt += 1;
            }
            _ => {}
        }
    }
    ht_falls.sort_by(|a, b| a.0.cmp_numeric(b.0));
    ht_falls.dedup_by_key(|x| x.0);
    let mut event_ids = Vec::new();
    for (pid, place_id) in ht_falls {
        if !place_id.is_empty()
            && let Some(eid) =
                form_ruin(db, &place_id, "ht_fall", year, season, Some(pid), 0.0).event_id
        {
            event_ids.push(eid);
        }
    }
    S10bCollectResult {
        stats: DynamicAgesSeasonStats {
            year,
            births,
            deaths_nat,
            deaths_viol: war_deaths + event_duel_kills.max(agency_deaths),
            gdp_turnover: 0.0,
            auction_vol: 0.0,
            commons_min_cover: 2.0,
            high_bt_4s: high_bt,
        },
        event_ids,
    }
}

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
    let mut reg_by_sect: OrdMap<SectId, usize> = OrdMap::new();
    for (_, r) in db.regions.iter() {
        if let Some(hs) = r.holder.as_ref().and_then(Value::as_str)
            && let Ok(sid) = hs.parse::<SectId>()
        {
            let prev = reg_by_sect.get(&sid).copied().unwrap_or(0);
            reg_by_sect.insert(sid, prev + 1);
        }
    }

    let (mut greats, mut minors) = (Vec::new(), Vec::new());
    let sect_ids: Vec<(SectId, String)> = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref().unwrap_or("active") == "active")
        .map(|(id, s)| (id, s.kind.clone().unwrap_or_else(|| "minor".to_owned())))
        .collect();
    for (sid, kind) in sect_ids {
        let regs = reg_by_sect.get(&sid).copied().unwrap_or(0);
        let (sc, mem) = compute_power_score_with_regs(db, sid, regs);
        if kind == "great" {
            greats.push((sc, sid, mem));
        } else {
            minors.push((sc, sid, mem));
        }
    }
    greats.sort_by(|a, b| b.0.total_cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
    minors.sort_by(|a, b| b.0.total_cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
    let lowest_gp = greats
        .iter()
        .take(cfg.great_power_slots)
        .next_back()
        .map_or(0.0, |x| x.0);

    // Move w_world_ledgers out temporarily (O(1) pointer swap, zero deep clone!) to satisfy borrow checker.
    let mut ledgers = db.world.w_world_ledgers.take().unwrap_or_default();
    let mut gp = ledgers
        .shift_remove(&"great_powers".to_owned())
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
    let mut active_great = greats.len();

    for (score, sid, members) in &minors {
        let sk = sid.to_string();
        if *score >= cfg.promote_score_floor && *members >= cfg.promote_min_members {
            let next = (streaks
                .get(&sk)
                .and_then(|v| v.get("promote"))
                .and_then(Value::as_u64)
                .unwrap_or(0) as u32
                + 1)
            .min(cfg.promote_sustain_years);
            if next >= cfg.promote_sustain_years && active_great < cfg.great_sect_global_cap {
                if let Some(sect) = db.sects.get_mut(*sid) {
                    sect.kind = Some("great".to_owned());
                }
                streaks.remove(&sk);
                active_great += 1;
                res.promoted_sects.push(*sid);
                if let Some(eid) = log_shift_event(
                    db,
                    year,
                    "great_power_shift",
                    &format!("sect_promoted:{sk}"),
                ) {
                    res.event_ids.push(eid);
                }
            } else {
                streaks.insert(sk, json!({ "promote": next, "demote": 0 }));
            }
        } else {
            streaks.remove(&sk);
        }
    }
    for (score, sid, members) in &greats {
        let sk = sid.to_string();
        let weak = *score < cfg.demote_score_ratio * lowest_gp && *members < cfg.demote_min_members;
        if weak && active_great > 1 {
            let next = (streaks
                .get(&sk)
                .and_then(|v| v.get("demote"))
                .and_then(Value::as_u64)
                .unwrap_or(0) as u32
                + 1)
            .min(cfg.demote_sustain_years);
            if next >= cfg.demote_sustain_years {
                if let Some(sect) = db.sects.get_mut(*sid) {
                    sect.kind = Some("minor".to_owned());
                }
                streaks.remove(&sk);
                active_great -= 1;
                res.demoted_sects.push(*sid);
                if let Some(eid) =
                    log_shift_event(db, year, "great_power_shift", &format!("sect_demoted:{sk}"))
                {
                    res.event_ids.push(eid);
                }
            } else {
                streaks.insert(sk, json!({ "promote": 0, "demote": next }));
            }
        } else if !weak {
            streaks.remove(&sk);
        }
    }

    let terms = compute_coalition_friction(
        greats.first().map_or(0.0, |x| x.0),
        greats.get(1).map_or(0.0, |x| x.0),
        cfg,
    );
    res.hegemon_id = (terms.active && !greats.is_empty()).then(|| greats[0].1);
    gp.insert("streaks".to_owned(), Value::Object(streaks));
    gp.insert(
        "hegemony_ratio".to_owned(),
        json!(gmath::snappedf(terms.rho, 0.0001)),
    );
    gp.insert(
        "hegemon_id".to_owned(),
        Value::String(res.hegemon_id.map_or_else(String::new, |s| s.to_string())),
    );
    ledgers.insert("great_powers".to_owned(), Value::Object(gp));

    let cur_era = ledgers
        .get(&"active_era_id".to_owned())
        .and_then(Value::as_str)
        .unwrap_or("great_compact")
        .to_owned();
    let age_years = year
        - ledgers
            .get(&"active_era_start_year".to_owned())
            .and_then(Value::as_i64)
            .unwrap_or(i64::from(year)) as i32;
    let accum = ledgers
        .shift_remove(&"annual_accum".to_owned())
        .and_then(|v| match v {
            Value::Object(m) => Some(m),
            _ => None,
        })
        .unwrap_or_default();
    if age_years >= cfg.era_min_years {
        let prev_closed = ledgers
            .get(&"prev_closed_era_id".to_owned())
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let active_wars = db
            .world
            .w_wars
            .as_ref()
            .and_then(|m| m.get(&"wars".to_owned()))
            .and_then(Value::as_array)
            .map_or(0, Vec::len);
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
        let ruins_arr = ledgers.get(&"ruins".to_owned()).and_then(Value::as_array);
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
        let pact_count: usize = db
            .sects
            .iter()
            .map(|(_, s)| {
                s.relation
                    .as_ref()
                    .and_then(Value::as_object)
                    .map_or(0, |m| {
                        m.values().filter(|v| v.as_str() == Some("pact")).count()
                    })
            })
            .sum();
        let phase = f64::from(year - 1200) * (core::f64::consts::TAU / 100.0);
        let wave = gmath::sin(phase);
        let input = EraScoreInput {
            active_wars,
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
            active_crises: collapsing_sects.min(2),
            collapsing_sects,
            recent_ruins_10y,
            total_ruins,
            pact_count,
            hegemony_ratio: terms.rho,
            commons_min_cover: accum
                .get("commons_min_cover")
                .and_then(Value::as_f64)
                .unwrap_or(2.0),
            avg_qi_ratio: (1.0 - 0.14 * (-wave).max(0.0)).clamp(0.75, 1.05),
            avg_price_idx: (1.0 + 0.08 * (-wave).max(0.0)).clamp(0.95, 1.15),
            qi_tide_ebb: (0.45 * (-wave).max(0.0)).clamp(0.0, 0.65),
            qi_tide_surge: (0.32 * wave.max(0.0)).clamp(0.0, 0.35),
            world_seed: seed,
            epoch_bucket: i64::from((year - 1200).max(0) / 36),
            cur_era_id: cur_era.clone(),
            ..EraScoreInput::default()
        };
        let mut visited = ledgers
            .get(&"visited_era_counts".to_owned())
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let scores = evaluate_era_scores(&input, &prev_closed, cfg);
        let cur_sc = scores.get(&cur_era).copied().unwrap_or(0.0);
        let (mut best_aid, mut best_sc) = (String::new(), -1.0_f64);
        for aid in ARCHETYPE_IDS {
            if aid != cur_era {
                let visits = visited.get(aid).and_then(Value::as_u64).unwrap_or(0);
                let fatigue = gmath::pow(0.84, visits as f64).max(0.50);
                let sc = scores.get(&aid.to_owned()).copied().unwrap_or(0.0) * fatigue;
                if sc > best_sc {
                    best_sc = sc;
                    best_aid = aid.to_owned();
                }
            }
        }
        if !best_aid.is_empty()
            && (age_years >= 52
                || age_years >= cfg.era_max_years
                || best_sc
                    >= cfg
                        .era_score_floor
                        .max(cur_sc + era_transition_margin(age_years, cfg)))
        {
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
            res.era_shifted_to = Some(best_aid.clone());
            let shift_msg = format!(
                "Chronicles mark year {year}: the {} ends and the {} dawns.",
                era_title(&cur_era),
                era_title(&best_aid)
            );
            if let Some(eid) = log_shift_event(db, year, "dynamic_era_shift", &shift_msg) {
                res.event_ids.push(eid);
            }
        }
    }

    let mut series = ledgers
        .shift_remove(&"annual_series".to_owned())
        .and_then(|v| match v {
            Value::Object(m) => Some(m),
            _ => None,
        })
        .unwrap_or_default();
    push_series_row(&mut series, year, &accum);
    downsample_annual_series(
        &mut series,
        cfg.annual_series_recent_years,
        cfg.annual_series_max_points,
    );
    ledgers.insert("annual_series".to_owned(), Value::Object(series));
    ledgers.insert("annual_accum".to_owned(), json!({ "year": year }));
    db.world.w_world_ledgers = Some(ledgers);

    // Organic permanent ruins from ancient battlefields / calamities when few exist.
    if matches!(year, 1245 | 1295 | 1345 | 1385) && db.places.len() > 8 {
        let idx = (fnv1a_32_str(&format!("ruin:{seed}:{year}")) as usize) % db.places.len();
        let pid_opt = db.places.iter().nth(idx).map(|(_, pl)| pl.id.clone());
        if let Some(pid) = pid_opt {
            let rkind = if year % 100 == 45 {
                "calamity"
            } else {
                "ancient_battlefield"
            };
            if let Some(eid) = form_ruin(db, &pid, rkind, year, 0, None, 0.0).event_id {
                res.event_ids.push(eid);
            }
        }
    }
    res
}

fn era_title(id: &str) -> &'static str {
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

fn add_u64_field(map: &mut Map<String, Value>, key: &str, delta: u64) {
    map.insert(
        key.to_owned(),
        Value::Number((map.get(key).and_then(Value::as_u64).unwrap_or(0) + delta).into()),
    );
}
fn add_f64_field(map: &mut Map<String, Value>, key: &str, delta: f64) {
    if delta.is_finite() && delta > 0.0 {
        map.insert(
            key.to_owned(),
            json!(map.get(key).and_then(Value::as_f64).unwrap_or(0.0) + delta),
        );
    }
}
