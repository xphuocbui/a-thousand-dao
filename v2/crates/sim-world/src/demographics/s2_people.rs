//! `S2_people` aging, lifespan curves, mortality hazards, and realm breakthrough thermostats.
//!
//! Mirrors `src/gameplay/world/world_ticker.gd:531-1139` and `world_ticker_s2.gd`.

#[path = "s2_people_helpers.rs"]
mod helpers;
#[path = "s2_tension.rs"]
pub mod s2_tension;

pub(crate) use self::helpers::{
    db_bypass_caps, fast_parse_person_id, fast_parse_place_id, fast_parse_province_id,
    fast_parse_region_id,
};
pub use self::helpers::{
    effective_fated_bt_prob, effective_lifespan_for_mortality, ht_breakthrough_dampener,
    ht_bypass_tribulation_prob, ht_floor_bt_mult, ht_floor_gate_mult, ht_late_age_tribulation_prob,
    kd_fated_bt_mult, kd_overcrowd_late_age_prob, kd_thermostat_mult, na_thermostat_mult,
    organic_mortality_hazard_prob, sandbox_thermostat_volatility, tc_thermostat_mult,
};
use self::helpers::{
    fmt_person_id, hazard_rng, maybe_stamp_life_memory, record_spatial_id,
    stamp_life_memories_batch,
};

use sim_core::{GodotPcg32, OrdMap, PersonId, ProvinceId, RegionId, SectId};
use sim_data::records_entities::{BtFateRecord, NpcTraitsRecord};
use sim_data::{DataVal, GameData};
use sim_state::WorldDb;

use crate::demographics::s2_intake::{
    IntakeSpawnCtx, MAX_INTAKE_PER_SEASON, TARGET_LIVING_CULTIVATORS,
    spawn_intake_cultivators_with_gd,
};
use crate::demographics::{DeathHeirIndex, old_age_death_indexed};

/// Default season duration in years (`1 / 4`).
pub const SEASON_YEARS: f64 = 0.25;
/// Default realm lifespans matching `assets/data/cultivation_realms.json` `[LK, TC, KD, NA, HT]`.
pub const DEFAULT_REALM_LIFESPANS: [f64; 5] = [120.0, 200.0, 500.0, 1000.0, 2000.0];
/// Default max stage per realm (`0..=3` -> `3`).
pub const DEFAULT_MAX_STAGES: [i64; 5] = [3, 3, 3, 3, 3];

#[inline]
fn roll_chance(rng: &mut GodotPcg32, p: f64) -> bool {
    p.is_finite() && p > 0.0 && (p >= 1.0 || f64::from(rng.randf()) < p)
}

/// Configuration knobs for one `S2_people` pass.
#[derive(Debug, Clone)]
pub struct S2Config {
    pub season_years: f64,
    pub mortality_mult: f64,
    pub breakthrough_mult: f64,
    pub cult_mult: f64,
    pub fated_bt_per_season: f64,
    pub waning_share: f64,
    pub bypass_caps: bool,
    pub ht_damp_at_5: f64,
    pub ht_damp_at_6: f64,
    pub stage_seasons_per_realm: [f64; 5],
    pub realm_lifespans: [f64; 5],
    pub beast_lifespans: [f64; 5],
    pub max_stages: [i64; 5],
}

impl Default for S2Config {
    fn default() -> Self {
        Self {
            season_years: SEASON_YEARS,
            mortality_mult: 1.0,
            breakthrough_mult: 1.0,
            cult_mult: 1.0,
            fated_bt_per_season: 0.08,
            waning_share: 0.10,
            bypass_caps: false,
            ht_damp_at_5: 0.001,
            ht_damp_at_6: 0.0002,
            stage_seasons_per_realm: [18.0, 28.0, 60.0, 120.0, 220.0],
            realm_lifespans: DEFAULT_REALM_LIFESPANS,
            beast_lifespans: [150.0, 260.0, 650.0, 1400.0, 3000.0],
            max_stages: DEFAULT_MAX_STAGES,
        }
    }
}

impl S2Config {
    /// Derives realm lifespans, beast lifespans, stage durations, HT dampeners,
    /// `fated_breakthrough_per_season` (`character_edges.json:npc`), and `waning_share`
    /// (`traits.json:roll_v2`) from [`GameData`] (`RC16-3B-P1-04`).
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut cfg = Self::default();
        for (idx, (_, _, rdef)) in gd.realms.iter().enumerate() {
            if idx < 5 && rdef.lifespan > 0 {
                cfg.realm_lifespans[idx] = f64::from(rdef.lifespan);
            }
        }
        if let Some(ls) = gd
            .creatures_linh_thu
            .config
            .get("beast_lifespan")
            .and_then(DataVal::as_list)
        {
            for (idx, v) in ls.iter().enumerate().take(5) {
                if let Some(n) = v.as_f64()
                    && n > 0.0
                {
                    cfg.beast_lifespans[idx] = n;
                }
            }
        }
        if let Some(fb) = gd
            .character_edges
            .sections
            .get("npc")
            .and_then(|n| n.get("fated_breakthrough_per_season"))
            .and_then(DataVal::as_f64)
        {
            cfg.fated_bt_per_season = fb.max(0.0);
        }
        if let Some(ws) = gd
            .traits_meta
            .config
            .get("roll_v2")
            .and_then(|rv| rv.get("waning_share"))
            .and_then(DataVal::as_f64)
        {
            cfg.waning_share = ws.clamp(0.0, 1.0);
        }
        if let Some(tick) = gd.world_generation.sections.get("tick") {
            if let Some(ss) = tick
                .get("npc_cultivation_seasons_per_stage")
                .and_then(DataVal::as_list)
            {
                for (idx, v) in ss.iter().enumerate().take(5) {
                    if let Some(n) = v.as_f64()
                        && n > 0.0
                    {
                        cfg.stage_seasons_per_realm[idx] = n;
                    }
                }
            }
            if let Some(d5) = tick.get("ht_damp_at_5").and_then(DataVal::as_f64) {
                cfg.ht_damp_at_5 = d5;
            }
            if let Some(d6) = tick.get("ht_damp_at_6").and_then(DataVal::as_f64) {
                cfg.ht_damp_at_6 = d6;
            }
            if let Some(fb) = tick.get("fated_bt_per_season").and_then(DataVal::as_f64) {
                cfg.fated_bt_per_season = fb.max(0.0);
            }
            if let Some(ws) = tick.get("waning_share").and_then(DataVal::as_f64) {
                cfg.waning_share = ws.clamp(0.0, 1.0);
            }
        }
        cfg
    }
}

fn level_for_stage(gd_opt: Option<&GameData>, realm_idx: usize, stage: i64) -> i64 {
    if let Some(gd) = gd_opt {
        sim_rules::cultivation::ladder::stage_first_level(gd, realm_idx as i64, stage)
    } else {
        stage_first_level_default(realm_idx, stage)
    }
}

fn points_total_default(level: i64) -> i64 {
    const BANDS: [[i64; 2]; 5] = [[1, 10], [11, 40], [41, 80], [81, 100], [101, 110]];
    const GREAT_BONUS: [i64; 4] = [30, 40, 61, 100];
    const SMALL_BONUS: [[i64; 3]; 5] = [
        [13, 13, 14],
        [3, 3, 3],
        [5, 5, 6],
        [20, 20, 20],
        [33, 33, 33],
    ];
    let mut total = 2 + level - 1;
    for (i, [b0, b1]) in BANDS.iter().enumerate() {
        if i > 0 && level >= *b0 {
            total += GREAT_BONUS[i - 1];
        }
        let n = b1 - b0 + 1;
        let starts = [b0 + n / 3, b0 + (2 * n) / 3, *b1];
        for (s, start_lv) in starts.iter().enumerate() {
            if level >= *start_lv {
                total += SMALL_BONUS[i][s];
            }
        }
    }
    total
}

fn credit_level_peak_tree_points(
    gd_opt: Option<&GameData>,
    p: &mut sim_data::PersonRecord,
    old_peak: i64,
    new_peak: i64,
) {
    if new_peak <= old_peak {
        return;
    }
    if let Some(cur_pts) = p.tree_points {
        let delta = if let Some(gd) = gd_opt {
            sim_rules::cultivation::ladder::points_total(gd, new_peak)
                - sim_rules::cultivation::ladder::points_total(gd, old_peak)
        } else {
            points_total_default(new_peak) - points_total_default(old_peak)
        };
        if delta > 0 {
            p.tree_points = Some(cur_pts.saturating_add(delta));
        }
    }
}

fn authored_fate_for(p: &sim_data::PersonRecord, realm_idx: usize) -> Option<bool> {
    let raw = p.extras.get("fates")?;
    let val = match raw {
        serde_json::Value::Object(map) => map.get(&realm_idx.to_string())?,
        serde_json::Value::Array(arr) => arr.get(realm_idx)?,
        _ => return None,
    };
    if let Some(b) = val.as_bool() {
        return Some(b);
    }
    match val
        .as_str()
        .map(|s| s.trim().to_ascii_lowercase())
        .as_deref()
    {
        Some("will") => Some(true),
        Some("won't" | "wont") => Some(false),
        _ => None,
    }
}

/// First level for `(realm_idx, stage)` matching `sim_rules::cultivation::ladder::stage_first_level`.
fn stage_first_level_default(realm_idx: usize, stage: i64) -> i64 {
    const BANDS: [[i64; 2]; 5] = [[1, 10], [11, 40], [41, 80], [81, 100], [101, 110]];
    let [b0, b1] = BANDS[realm_idx.min(4)];
    if stage <= 0 {
        return b0;
    }
    let n = b1 - b0 + 1;
    let starts = [b0 + n / 3, b0 + (2 * n) / 3, b1];
    starts[(stage.min(3) - 1) as usize]
}

/// Summary outputs consumed by downstream hooks (`S3_sects`, `S4_admission`, `S5_duels`, `S6_beasts`).
#[derive(Debug, Default, Clone)]
pub struct S2Outputs {
    pub cultivators: usize,
    pub births: usize,
    pub deaths: Vec<PersonId>,
    pub stage_ups: Vec<PersonId>,
    pub breakthroughs: Vec<PersonId>,
    pub loose_people: Vec<PersonId>,
    pub npc_beasts: Vec<PersonId>,
    pub sect_realm_counts: OrdMap<SectId, [usize; 5]>,
    pub region_pop_count: OrdMap<RegionId, usize>,
    pub province_pop_count: OrdMap<ProvinceId, usize>,
}

/// Evaluates S2 organic mortality hazard, late-age HT tribulation, and KD overcrowding hazard.
#[derive(Debug, Clone, Copy)]
pub struct HazardInput {
    pub mort_mult: f64,
    pub is_waning: bool,
    pub lifespan: f64,
    pub new_age: f64,
    pub eff_lifespan: f64,
    pub realm_index: usize,
    pub apply_live_macro_band: bool,
    pub living_ht: usize,
    pub living_kd: usize,
    pub game_seed: u64,
    pub abs_season: i64,
}

/// Checks whether `pid` triggers a mortality hazard this season (FNV-1a keyed stream, 0 `session.rng` draws).
#[must_use]
pub fn check_s2_mortality_hazard(pid: PersonId, input: HazardInput) -> bool {
    let mut pid_buf = [0_u8; 16];
    let pid_bytes = fmt_person_id(pid.as_u32(), &mut pid_buf);
    if input.mort_mult > 1.0 {
        let haz_p = organic_mortality_hazard_prob(input.mort_mult, input.is_waning, input.lifespan);
        if haz_p > 0.0 {
            let mut hrng = hazard_rng(input.game_seed, input.abs_season, b":", pid_bytes);
            if f64::from(hrng.randf()) < haz_p {
                return true;
            }
        }
    }
    if input.realm_index >= 4 && input.apply_live_macro_band {
        let p = ht_late_age_tribulation_prob(
            input.new_age,
            input.eff_lifespan,
            input.mort_mult,
            input.living_ht,
        );
        if p > 0.0 {
            let mut hrng = hazard_rng(input.game_seed, input.abs_season, b":ht:", pid_bytes);
            if f64::from(hrng.randf()) < p {
                return true;
            }
        }
    }
    if input.realm_index == 2 && input.apply_live_macro_band {
        let p = kd_overcrowd_late_age_prob(input.new_age, input.eff_lifespan, input.living_kd);
        if p > 0.0 {
            let mut hrng = hazard_rng(input.game_seed, input.abs_season, b":kd:", pid_bytes);
            if f64::from(hrng.randf()) < p {
                return true;
            }
        }
    }
    false
}

/// Runs the `S2_people` season pass in exact living-index order.
pub fn run_s2_people(
    db: &mut WorldDb,
    cfg: &S2Config,
    year: i32,
    season: u32,
    game_seed: u64,
    rng: &mut GodotPcg32,
) -> S2Outputs {
    run_s2_people_with_gd(db, None, cfg, year, season, game_seed, rng)
}

/// Runs the `S2_people` season pass using optional [`GameData`] for intake admission/family knobs.
pub fn run_s2_people_with_gd(
    db: &mut WorldDb,
    gd_opt: Option<&GameData>,
    cfg: &S2Config,
    year: i32,
    season: u32,
    game_seed: u64,
    rng: &mut GodotPcg32,
) -> S2Outputs {
    let abs_season = i64::from(year) * 4 + i64::from(season);
    let _ = s2_tension::seed_turbulent_day1_tension(db, game_seed, year, season);
    let eff_bypass_caps = cfg.bypass_caps || db_bypass_caps(db);
    let living: Vec<PersonId> = db.living().to_vec();
    let player_str = db.ledger.player_id().map(|id| id.to_string());
    let mut living_np = 0usize;
    let mut snap_tc = 0usize;
    let mut snap_kd = 0usize;
    let mut snap_na = 0usize;
    let mut snap_ht = 0usize;
    for &pid in &living {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if p.alive && !p.is_player && !p.is_beast {
            living_np += 1;
            match p.realm_index {
                1 => snap_tc += 1,
                2 => snap_kd += 1,
                3 => snap_na += 1,
                r if r >= 4 => snap_ht += 1,
                _ => {}
            }
        }
    }
    let apply_live_macro = living_np >= 2_000 && !eff_bypass_caps;
    let allow_intake = living_np >= 2_000;
    let eff_fated = effective_fated_bt_prob(cfg.fated_bt_per_season, cfg.breakthrough_mult);

    let mut out = S2Outputs::default();
    let max_pl = db.places.next_id() as usize + 1;
    let mut place_reg_prov: Vec<(u32, u32)> = vec![(0, 0); max_pl];
    for (pl_id, pl) in db.places.iter() {
        let r = pl
            .region_id
            .as_deref()
            .and_then(fast_parse_region_id)
            .map_or(0, |id| id.as_u32());
        let pr = pl
            .province_id
            .as_deref()
            .and_then(fast_parse_province_id)
            .map_or(0, |id| id.as_u32());
        let idx = pl_id.as_u32() as usize;
        if idx < place_reg_prov.len() {
            place_reg_prov[idx] = (r, pr);
        }
    }
    let mut reg_pop = vec![0usize; db.regions.next_id() as usize + 1];
    let mut prov_pop = vec![0usize; db.provinces.next_id() as usize + 1];
    let mut sect_counts_dense = vec![[0usize; 5]; db.sects.next_id() as usize + 1];
    let mut eligible_parents: Vec<PersonId> = if allow_intake {
        Vec::with_capacity(living.len() / 2)
    } else {
        Vec::new()
    };
    let mut heir_idx: Option<DeathHeirIndex> = None;

    for pid in living {
        let mut died_here = false;
        let mut did_bt = false;
        let mut sect_opt = None;
        let mut loc_opt = None;
        let mut final_r = 0usize;
        let mut skip_rest = false;

        // Pre-compute read-only lineage cultivation bonus & gate step chance before mutable borrow.
        let (extra_cult_pct, pre_step_p) = match db.people.get(pid) {
            Some(p) if p.alive && !p.is_player && !p.is_beast => {
                let r_idx = p.realm_index.clamp(0, 4) as usize;
                let cult = crate::demographics::s2_bt_helpers::s2_extra_cult_pct(db, p);
                let step = if p.stage >= cfg.max_stages[r_idx]
                    && r_idx < 4
                    && p.bt_fate
                        .as_ref()
                        .is_none_or(|f| f.realm != Some(r_idx as i64))
                    && authored_fate_for(p, r_idx).is_none()
                {
                    Some(crate::demographics::s2_bt_helpers::npc_bt_step_chance(
                        db,
                        p,
                        gd_opt,
                        crate::demographics::s2_bt_helpers::BtStepCtx {
                            realm_idx: r_idx,
                            snap_tc,
                            snap_kd,
                            snap_na,
                            snap_ht,
                            apply_live_macro,
                            bt_mult: cfg.breakthrough_mult,
                        },
                    ))
                } else {
                    None
                };
                (cult, step)
            }
            _ => (0.0, None),
        };

        // Single mutable borrow per living person per season.
        {
            let Some(p) = db.people.get_mut(pid) else {
                continue;
            };
            if !p.alive {
                continue;
            }
            if p.is_player {
                if !p.is_beast {
                    loc_opt = p.location_id.as_deref().and_then(fast_parse_place_id);
                }
                skip_rest = true;
            } else if p.is_beast
                && player_str
                    .as_deref()
                    .is_some_and(|ps| p.owner_id.as_deref() == Some(ps))
            {
                // Skip player-owned beasts from NPC aging/mortality and `out.npc_beasts` (`RC6-03-P1-33`).
                continue;
            } else {
                let is_beast = p.is_beast;
                let realm_idx = p.realm_index.clamp(0, 4) as usize;
                final_r = realm_idx;
                let new_age = p.age + cfg.season_years;
                let base_life = if is_beast {
                    cfg.beast_lifespans[realm_idx]
                } else {
                    cfg.realm_lifespans[realm_idx]
                };
                let lifespan = (base_life + p.lifespan_bonus).max(1.0);
                let eff_lifespan = effective_lifespan_for_mortality(lifespan, cfg.mortality_mult);
                let is_waning = (eff_lifespan - new_age) <= cfg.waning_share * eff_lifespan + 1e-6;
                p.age = new_age;
                if !is_beast && !p.aged_old && new_age >= 0.92 * lifespan.max(1.0) {
                    p.aged_old = true;
                }
                if !is_beast {
                    if is_waning {
                        let nt = p.npc_traits.get_or_insert_with(NpcTraitsRecord::default);
                        if !nt.health.iter().any(|h| h == "waning_years") {
                            nt.health.push("waning_years".to_owned());
                        }
                    } else if let Some(nt) = p.npc_traits.as_mut() {
                        nt.health.retain(|h| h != "waning_years");
                    }
                }

                let mut should_die = new_age >= eff_lifespan;
                if !should_die && !is_beast && (cfg.mortality_mult > 1.0 || apply_live_macro) {
                    should_die = check_s2_mortality_hazard(
                        pid,
                        HazardInput {
                            mort_mult: cfg.mortality_mult,
                            is_waning,
                            lifespan,
                            new_age,
                            eff_lifespan,
                            realm_index: realm_idx,
                            apply_live_macro_band: apply_live_macro,
                            living_ht: snap_ht,
                            living_kd: snap_kd,
                            game_seed,
                            abs_season,
                        },
                    );
                }
                if !should_die && !is_beast && realm_idx >= 4 && eff_bypass_caps {
                    let p = ht_bypass_tribulation_prob(
                        new_age,
                        eff_lifespan,
                        cfg.mortality_mult,
                        snap_ht,
                    );
                    if p > 0.0 {
                        let mut pid_buf = [0_u8; 16];
                        let pb = fmt_person_id(pid.as_u32(), &mut pid_buf);
                        let mut hrng = hazard_rng(game_seed, abs_season, b":ht_bc:", pb);
                        if f64::from(hrng.randf()) < p {
                            should_die = true;
                        }
                    }
                }
                if should_die {
                    if !is_beast {
                        living_np = living_np.saturating_sub(1);
                        match realm_idx {
                            1 => snap_tc = snap_tc.saturating_sub(1),
                            2 => snap_kd = snap_kd.saturating_sub(1),
                            3 => snap_na = snap_na.saturating_sub(1),
                            r if r >= 4 => snap_ht = snap_ht.saturating_sub(1),
                            _ => {}
                        }
                    }
                    died_here = true;
                } else if is_beast {
                    out.npc_beasts.push(pid);
                    continue;
                } else {
                    out.cultivators += 1;
                    if allow_intake
                        && p.cast_key.is_none()
                        && new_age >= 34.0
                        && new_age < eff_lifespan * 0.88
                    {
                        eligible_parents.push(pid);
                    }
                    let tie_pct: f64 = if p.tie_rows.is_empty() {
                        0.0
                    } else {
                        p.tie_rows
                            .iter()
                            .filter(|r| r.stat == "cultivation_speed_pct")
                            .map(|r| r.value)
                            .sum()
                    };
                    let econ_mult =
                        (1.0 + p.prov.unwrap_or(0.0)) * (1.0 + p.stone_boost.unwrap_or(0.0));
                    let (caus_stage_m, caus_bt_m) =
                        crate::demographics::s2_bt_helpers::s2_causality_stage_and_bt_mults(p);
                    let max_st = cfg.max_stages[realm_idx];
                    if p.stage < max_st {
                        let base_sc =
                            (1.0 / cfg.stage_seasons_per_realm[realm_idx].max(1.0)) * cfg.cult_mult;
                        let stage_p = (base_sc
                            * econ_mult
                            * caus_stage_m
                            * (1.0 + (tie_pct + extra_cult_pct) * 0.01))
                            .clamp(0.0, 1.0);
                        if roll_chance(rng, stage_p) {
                            let old_peak = p.level_peak;
                            p.stage += 1;
                            p.level = level_for_stage(gd_opt, realm_idx, p.stage);
                            p.level_peak = p.level_peak.max(p.level);
                            credit_level_peak_tree_points(gd_opt, p, old_peak, p.level_peak);
                            maybe_stamp_life_memory(p, "stage_advancement", year, season);
                            out.stage_ups.push(pid);
                        }
                    } else if realm_idx < 4 {
                        // Roll and persist per-realm `bt_fate` when missing/stale (`world_ticker.gd:998-1017`, `RC15-3B-P2-06`).
                        let fate_ok = if let Some(f) = p
                            .bt_fate
                            .as_ref()
                            .filter(|f| f.realm == Some(realm_idx as i64))
                        {
                            f.ok.unwrap_or(false)
                        } else if let Some(auth_ok) = authored_fate_for(p, realm_idx) {
                            p.bt_fate = Some(BtFateRecord {
                                realm: Some(realm_idx as i64),
                                ok: Some(auth_ok),
                                authored: Some(true),
                            });
                            auth_ok
                        } else {
                            let step_p = pre_step_p.unwrap_or(0.0);
                            let rolled = roll_chance(rng, step_p);
                            p.bt_fate = Some(BtFateRecord {
                                realm: Some(realm_idx as i64),
                                ok: Some(rolled),
                                authored: None,
                            });
                            rolled
                        };
                        let eff_bt = if !fate_ok {
                            0.0
                        } else if apply_live_macro {
                            match realm_idx {
                                0 if snap_tc >= 920 => 0.0,
                                0 => (eff_fated * 0.015 * tc_thermostat_mult(snap_tc))
                                    .clamp(0.0, 1.0),
                                1 => (eff_fated
                                    * 0.012
                                    * kd_thermostat_mult(snap_kd)
                                    * kd_fated_bt_mult(snap_kd, abs_season))
                                .clamp(0.0, 1.0),
                                2 if snap_na >= 58 => 0.0,
                                2 => {
                                    let taper = if snap_na >= 48 {
                                        ((58 - snap_na) as f64) / 10.0
                                    } else {
                                        1.0
                                    };
                                    (eff_fated * 0.010 * na_thermostat_mult(snap_na) * taper)
                                        .clamp(0.0, 1.0)
                                }
                                3 if snap_ht >= 9 => 0.0,
                                3 => (eff_fated
                                    * 0.08
                                    * ht_floor_gate_mult(snap_ht)
                                    * ht_breakthrough_dampener(
                                        snap_ht,
                                        eff_bypass_caps,
                                        cfg.ht_damp_at_5,
                                        cfg.ht_damp_at_6,
                                    )
                                    * ht_floor_bt_mult(snap_ht))
                                .clamp(0.0, 1.0),
                                _ => eff_fated,
                            }
                        } else if realm_idx == 3 {
                            (eff_fated
                                * ht_floor_gate_mult(snap_ht)
                                * ht_breakthrough_dampener(
                                    snap_ht,
                                    eff_bypass_caps,
                                    cfg.ht_damp_at_5,
                                    cfg.ht_damp_at_6,
                                ))
                            .clamp(0.0, 1.0)
                        } else {
                            eff_fated
                        };
                        let eff_bt = (eff_bt * caus_bt_m).clamp(0.0, 1.0);
                        if roll_chance(rng, eff_bt) {
                            did_bt = true;
                            crate::demographics::s2_bt_helpers::clear_breakthrough_catalyst(p);
                            final_r = realm_idx + 1;
                            match realm_idx {
                                1 => snap_tc = snap_tc.saturating_sub(1),
                                2 => snap_kd = snap_kd.saturating_sub(1),
                                3 => snap_na = snap_na.saturating_sub(1),
                                _ => {}
                            }
                            match final_r {
                                1 => snap_tc += 1,
                                2 => snap_kd += 1,
                                3 => snap_na += 1,
                                r if r >= 4 => snap_ht += 1,
                                _ => {}
                            }
                            let old_peak = p.level_peak;
                            p.realm_index = final_r as i64;
                            p.stage = 0;
                            p.bt_fate = None;
                            p.level = level_for_stage(gd_opt, final_r, 0);
                            p.level_peak = p.level_peak.max(p.level);
                            credit_level_peak_tree_points(gd_opt, p, old_peak, p.level_peak);
                            maybe_stamp_life_memory(p, "breakthrough", year, season);
                            out.breakthroughs.push(pid);
                        }
                    }
                    if apply_live_macro && realm_idx >= 2 {
                        let age_frac = new_age / eff_lifespan.max(1.0);
                        stamp_life_memories_batch(p, realm_idx, age_frac, season, year);
                    }
                    crate::demographics::s2_bt_helpers::tick_s2_causality_modifiers(p);
                    sect_opt = p.parsed_sect_id();
                    loc_opt = p.location_id.as_deref().and_then(fast_parse_place_id);
                }
            }
        }

        if skip_rest {
            record_spatial_id(loc_opt, &place_reg_prov, &mut reg_pop, &mut prov_pop);
            continue;
        }
        if died_here {
            let idx = heir_idx.get_or_insert_with(|| DeathHeirIndex::from_living(db));
            let _ = old_age_death_indexed(db, pid, year, season, idx);
            out.deaths.push(pid);
            continue;
        }
        if did_bt {
            db.mark_hook_dirty_with_pinned(pid);
            let place_s = loc_opt.map(|l| l.to_string()).unwrap_or_default();
            crate::demographics::death_events::log_tick_breakthrough(
                db, pid, year, season, final_r, &place_s,
            );
        }
        if let Some(sid) = sect_opt {
            let s_idx = sid.as_u32() as usize;
            if s_idx < sect_counts_dense.len() {
                sect_counts_dense[s_idx][final_r] += 1;
            }
        } else {
            out.loose_people.push(pid);
        }
        record_spatial_id(loc_opt, &place_reg_prov, &mut reg_pop, &mut prov_pop);
    }
    if allow_intake && living_np < TARGET_LIVING_CULTIVATORS {
        let spawns = (TARGET_LIVING_CULTIVATORS - living_np).min(MAX_INTAKE_PER_SEASON);
        let spawned = spawn_intake_cultivators_with_gd(
            db,
            &IntakeSpawnCtx {
                gd: gd_opt,
                count: spawns,
                eligible_parents: &eligible_parents,
                year,
                season,
                game_seed,
                abs_season,
            },
        );
        for sp in spawned {
            out.cultivators += 1;
            if sp.is_birth {
                out.births += 1;
            }
            if let Some(sid) = sp.sect_id {
                let s_idx = sid.as_u32() as usize;
                if s_idx < sect_counts_dense.len() {
                    sect_counts_dense[s_idx][0] += 1;
                }
            } else {
                out.loose_people.push(sp.person_id);
            }
            let loc_opt = sp.location_id.as_deref().and_then(fast_parse_place_id);
            record_spatial_id(loc_opt, &place_reg_prov, &mut reg_pop, &mut prov_pop);
        }
    }
    for (raw, arr) in sect_counts_dense.into_iter().enumerate() {
        if arr != [0; 5]
            && let Some(sid) = SectId::from_u32(raw as u32)
        {
            out.sect_realm_counts.insert(sid, arr);
        }
    }
    for (raw, c) in reg_pop.into_iter().enumerate() {
        if c > 0
            && let Some(rid) = RegionId::from_u32(raw as u32)
        {
            out.region_pop_count.insert(rid, c);
        }
    }
    for (raw, c) in prov_pop.into_iter().enumerate() {
        if c > 0
            && let Some(prid) = ProvinceId::from_u32(raw as u32)
        {
            out.province_pop_count.insert(prid, c);
        }
    }
    out
}
