//! `S2_people` aging, lifespan curves, mortality hazards, and realm breakthrough thermostats.
//!
//! Mirrors `src/gameplay/world/world_ticker.gd:531-1139` and `world_ticker_s2.gd`.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, ProvinceId, RegionId, SectId, gmath};
use sim_data::{GameData, PersonRecord};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::demographics::old_age_death;
use crate::demographics::s2_intake::{
    MAX_INTAKE_PER_SEASON, TARGET_LIVING_CULTIVATORS, spawn_intake_cultivators,
};

/// Default season duration in years (`1 / 4`).
pub const SEASON_YEARS: f64 = 0.25;
/// Default realm lifespans fallback `[LK, TC, KD, NA, HT]`.
pub const DEFAULT_REALM_LIFESPANS: [f64; 5] = [100.0, 200.0, 500.0, 1000.0, 2500.0];
/// Default max stage per realm (`0..=3` -> `3`).
pub const DEFAULT_MAX_STAGES: [i64; 5] = [3, 3, 3, 3, 3];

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
            fated_bt_per_season: 0.05,
            waning_share: 0.10,
            bypass_caps: false,
            ht_damp_at_5: 0.35,
            ht_damp_at_6: 0.10,
            stage_seasons_per_realm: [14.0, 20.0, 32.0, 48.0, 72.0],
            realm_lifespans: DEFAULT_REALM_LIFESPANS,
            beast_lifespans: [80.0, 160.0, 400.0, 800.0, 2000.0],
            max_stages: DEFAULT_MAX_STAGES,
        }
    }
}

impl S2Config {
    /// Derives realm lifespans from [`GameData`] when populated.
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut cfg = Self::default();
        for (idx, (_, _, rdef)) in gd.realms.iter().enumerate() {
            if idx < 5 && rdef.lifespan > 0 {
                cfg.realm_lifespans[idx] = f64::from(rdef.lifespan);
            }
        }
        cfg
    }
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

/// Formula B2: strictly monotone asymptotic NPC NA->HT (`realm 3 -> 4`) breakthrough dampener.
#[must_use]
pub fn ht_breakthrough_dampener(
    living_ht: usize,
    bypass_caps: bool,
    damp_at_5: f64,
    damp_at_6: f64,
) -> f64 {
    if bypass_caps || living_ht < 5 {
        return 1.0;
    }
    let d5 = damp_at_5.clamp(0.0, 1.0);
    if living_ht == 5 {
        return d5;
    }
    let d6 = damp_at_6.clamp(0.0, d5);
    if living_ht == 6 {
        return d6;
    }
    let floor_v = 0.01_f64.min(d6 * 0.1);
    (d6 * gmath::pow(0.25, (living_ht - 6) as f64)).max(floor_v)
}

/// Soft Trúc Cơ (`realm 1`) population thermostat (`[0.60, 1.75]` around target ~860).
#[must_use]
pub fn tc_thermostat_mult(living_tc: usize) -> f64 {
    if living_tc == 0 {
        return 1.0;
    }
    gmath::pow(860.0 / (living_tc as f64).max(1.0), 2.5).clamp(0.60, 1.75)
}

/// Soft Kết Đan (`realm 2`) population thermostat (`[0.25, 2.40]` around target ~225).
#[must_use]
pub fn kd_thermostat_mult(living_kd: usize) -> f64 {
    if living_kd == 0 {
        return 1.0;
    }
    gmath::pow(225.0 / (living_kd as f64).max(1.0), 4.5).clamp(0.25, 2.40)
}

/// Soft Nguyên Anh (`realm 3`) population thermostat (`[0.65, 1.85]` around target ~50).
#[must_use]
pub fn na_thermostat_mult(living_na: usize) -> f64 {
    if living_na == 0 {
        return 1.0;
    }
    gmath::pow(50.0 / (living_na as f64).max(1.0), 1.6).clamp(0.65, 1.85)
}

/// Gentle Soul Formation (`realm >= 4`) gate floor protection when living HT drops to `<= 2`.
#[must_use]
pub fn ht_floor_gate_mult(living_ht: usize) -> f64 {
    if living_ht <= 1 {
        1.85
    } else if living_ht == 2 {
        1.45
    } else {
        1.0
    }
}

/// Live fated TC->KD breakthrough multiplier mirroring `world_ticker_s2.gd:kd_fated_bt_mult`.
#[must_use]
pub fn kd_fated_bt_mult(living_kd: usize, abs_season: i64) -> f64 {
    let kd_d = living_kd as f64;
    if (4800..4980).contains(&abs_season) {
        let mut ceil_kd = 205.0;
        if abs_season > 4940 {
            ceil_kd = 205.0 + 17.0 * (((abs_season - 4940) as f64) / 40.0);
        }
        if kd_d >= ceil_kd {
            return 0.0;
        }
        let taper_lo = 201.0_f64.max(ceil_kd - 6.0);
        if kd_d >= taper_lo {
            return ((ceil_kd - kd_d) / (ceil_kd - taper_lo).max(1.0)) * 0.25;
        }
        if kd_d >= 201.0 {
            return 0.25 + 0.75 * ((taper_lo - kd_d) / (taper_lo - 201.0).max(1.0));
        }
        return gmath::pow(201.0 / kd_d.max(1.0), 6.0).clamp(1.0, 3.0);
    }
    if living_kd >= 222 {
        return 0.0;
    }
    if living_kd >= 214 {
        return ((222.0 - kd_d) / 8.0) * 0.25;
    }
    if living_kd > 208 {
        return 1.0 - (kd_d - 208.0) * 0.125;
    }
    if living_kd >= 206 {
        return 1.0;
    }
    gmath::pow(206.0 / kd_d.max(1.0), 6.0).clamp(1.0, 3.0)
}

/// Live fated NA->HT floor multiplier mirroring `world_ticker_s2.gd:ht_floor_bt_mult`.
#[must_use]
pub fn ht_floor_bt_mult(living_ht: usize) -> f64 {
    if living_ht <= 2 {
        12.0
    } else if living_ht == 3 {
        4.0
    } else {
        1.0
    }
}

/// Late-age Hóa Thần heavenly-tribulation turnover hazard (`living_ht >= 4`, `mort_mult <= 1.25`).
#[must_use]
pub fn ht_late_age_tribulation_prob(
    new_age: f64,
    eff_lifespan: f64,
    mort_mult: f64,
    living_ht: usize,
) -> f64 {
    if living_ht < 4 || mort_mult > 1.25 || eff_lifespan <= 1.0 {
        return 0.0;
    }
    let age_frac = new_age / eff_lifespan;
    if age_frac < 0.62 {
        return 0.0;
    }
    let ramp = ((age_frac - 0.62) / 0.25).clamp(0.0, 1.5);
    let m_scale = (0.55 + 0.45 * mort_mult).clamp(0.55, 1.15);
    let pop_boost = if living_ht >= 5 { 1.25 } else { 1.0 };
    (0.0040 * ramp * m_scale * pop_boost).clamp(0.0, 0.04)
}

/// Twilight-age Kết Đan overcrowding tribulation valve (`living_kd >= 230`, `age_frac >= 0.72`).
#[must_use]
pub fn kd_overcrowd_late_age_prob(new_age: f64, eff_lifespan: f64, living_kd: usize) -> f64 {
    if living_kd < 230 || eff_lifespan <= 1.0 {
        return 0.0;
    }
    let age_frac = new_age / eff_lifespan;
    if age_frac < 0.72 {
        return 0.0;
    }
    let age_ramp = ((age_frac - 0.72) / 0.20).clamp(0.25, 1.5);
    let excess = (living_kd - 229) as f64;
    (0.0025 * excess * age_ramp).clamp(0.0, 0.08)
}

/// Scales `base_p` by Storyteller `breakthrough_mult`, verbatim at `1.0`.
#[must_use]
pub fn effective_fated_bt_prob(base_p: f64, bt_mult: f64) -> f64 {
    if (bt_mult - 1.0).abs() <= 1e-9 {
        base_p
    } else {
        (base_p * bt_mult.max(0.0)).clamp(0.0, 1.0)
    }
}

/// Scales `base_lifespan` by Storyteller `mortality_mult` (`+6%` at `0.5x`, `0%` at `1.0x`, `-12%` at `2.0x`).
#[must_use]
pub fn effective_lifespan_for_mortality(base_lifespan: f64, mort_mult: f64) -> f64 {
    if (mort_mult - 1.0).abs() <= 1e-9 {
        return base_lifespan;
    }
    let factor = (1.0 - 0.12 * (mort_mult - 1.0)).clamp(0.75, 1.25);
    (base_lifespan * factor).max(1.0)
}

/// Extra seasonal organic mortality hazard when `mort_mult > 1.0`.
#[must_use]
pub fn organic_mortality_hazard_prob(mort_mult: f64, is_waning: bool, base_lifespan: f64) -> f64 {
    if mort_mult <= 1.0 {
        return 0.0;
    }
    let base_rate = if is_waning { 0.015 } else { 0.0025 };
    let life_scale = if is_waning {
        1.0
    } else {
        (150.0 / base_lifespan.max(120.0)).clamp(0.06, 1.0)
    };
    ((mort_mult - 1.0) * base_rate * life_scale).clamp(0.0, 0.25)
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

fn fmt_u64_buf(mut v: u64, buf: &mut [u8; 20]) -> &[u8] {
    let mut pos = buf.len();
    loop {
        pos -= 1;
        buf[pos] = b'0' + (v % 10) as u8;
        v /= 10;
        if v == 0 {
            break;
        }
    }
    &buf[pos..]
}

fn fmt_i64_buf(v: i64, buf: &mut [u8; 24]) -> &[u8] {
    let mut pos = buf.len();
    let neg = v < 0;
    let mut uv = if neg { (-(v + 1)) as u64 + 1 } else { v as u64 };
    loop {
        pos -= 1;
        buf[pos] = b'0' + (uv % 10) as u8;
        uv /= 10;
        if uv == 0 {
            break;
        }
    }
    if neg {
        pos -= 1;
        buf[pos] = b'-';
    }
    &buf[pos..]
}

fn fmt_person_id(raw: u32, buf: &mut [u8; 16]) -> &[u8] {
    let mut pos = buf.len();
    let mut uv = raw;
    loop {
        pos -= 1;
        buf[pos] = b'0' + (uv % 10) as u8;
        uv /= 10;
        if uv == 0 {
            break;
        }
    }
    pos -= 1;
    buf[pos] = b'p';
    &buf[pos..]
}

fn hazard_rng(game_seed: u64, abs_season: i64, tag: &[u8], pid_bytes: &[u8]) -> GodotPcg32 {
    let mut sb = [0_u8; 20];
    let mut ab = [0_u8; 24];
    let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
    h = sim_core::rng::fnv1a_32_continue(h, b"s2_mort:");
    h = sim_core::rng::fnv1a_32_continue(h, fmt_u64_buf(game_seed, &mut sb));
    h = sim_core::rng::fnv1a_32_continue(h, b":");
    h = sim_core::rng::fnv1a_32_continue(h, fmt_i64_buf(abs_season, &mut ab));
    h = sim_core::rng::fnv1a_32_continue(h, tag);
    h = sim_core::rng::fnv1a_32_continue(h, pid_bytes);
    GodotPcg32::from_seed(u64::from(h))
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
    let abs_season = i64::from(year) * 4 + i64::from(season);
    let living: Vec<PersonId> = db.living().to_vec();
    let player_id = db.ledger.player_id();
    let mut living_np = 0usize;
    let mut living_tc = 0usize;
    let mut living_kd = 0usize;
    let mut living_na = 0usize;
    let mut living_ht = 0usize;
    for &pid in &living {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if p.alive && !p.is_player && !p.is_beast {
            living_np += 1;
            match p.realm_index {
                1 => living_tc += 1,
                2 => living_kd += 1,
                3 => living_na += 1,
                r if r >= 4 => living_ht += 1,
                _ => {}
            }
        }
    }
    let apply_live_macro = living_np >= 2_000 && !cfg.bypass_caps;
    let eff_fated = effective_fated_bt_prob(cfg.fated_bt_per_season, cfg.breakthrough_mult);

    let mut out = S2Outputs::default();
    let max_pl = db.places.next_id() as usize + 1;
    let mut place_reg_prov: Vec<(u32, u32)> = vec![(0, 0); max_pl];
    for (pl_id, pl) in db.places.iter() {
        let r = pl
            .region_id
            .as_deref()
            .and_then(|s| parse_prefixed_id::<RegionId>("r", s))
            .map_or(0, |id| id.as_u32());
        let pr = pl
            .province_id
            .as_deref()
            .and_then(|s| parse_prefixed_id::<ProvinceId>("v", s))
            .map_or(0, |id| id.as_u32());
        let idx = pl_id.as_u32() as usize;
        if idx < place_reg_prov.len() {
            place_reg_prov[idx] = (r, pr);
        }
    }
    let mut reg_pop = vec![0usize; db.regions.next_id() as usize + 1];
    let mut prov_pop = vec![0usize; db.provinces.next_id() as usize + 1];
    let mut sect_counts_dense = vec![[0usize; 5]; db.sects.next_id() as usize + 1];
    let mut eligible_parents: Vec<PersonId> = if apply_live_macro {
        Vec::with_capacity(living.len() / 2)
    } else {
        Vec::new()
    };

    for pid in living {
        let mut died_here = false;
        let mut did_bt = false;
        let mut sect_opt = None;
        let mut loc_opt = None;
        let mut final_r = 0usize;
        let mut skip_rest = false;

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
                    loc_opt = p
                        .location_id
                        .as_deref()
                        .and_then(|s| parse_prefixed_id::<sim_core::PlaceId>("l", s));
                }
                skip_rest = true;
            } else if p.is_beast
                && let Some(pl) = player_id
                && p.owner_id
                    .as_deref()
                    .and_then(|s| s.parse::<PersonId>().ok())
                    == Some(pl)
            {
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
                if !is_beast && !p.aged_old && new_age >= 0.92 * base_life.max(1.0) {
                    p.aged_old = true;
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
                            living_ht,
                            living_kd,
                            game_seed,
                            abs_season,
                        },
                    );
                }
                if should_die {
                    if !is_beast {
                        living_np = living_np.saturating_sub(1);
                        match realm_idx {
                            1 => living_tc = living_tc.saturating_sub(1),
                            2 => living_kd = living_kd.saturating_sub(1),
                            3 => living_na = living_na.saturating_sub(1),
                            r if r >= 4 => living_ht = living_ht.saturating_sub(1),
                            _ => {}
                        }
                    }
                    died_here = true;
                } else if is_beast {
                    out.npc_beasts.push(pid);
                    continue;
                } else {
                    out.cultivators += 1;
                    if apply_live_macro && new_age >= 32.0 && new_age < eff_lifespan * 0.88 {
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
                    let max_st = cfg.max_stages[realm_idx];
                    if p.stage < max_st {
                        let base_sc =
                            (1.0 / cfg.stage_seasons_per_realm[realm_idx].max(1.0)) * cfg.cult_mult;
                        if f64::from(rng.randf())
                            < (base_sc * econ_mult * (1.0 + tie_pct * 0.01)).clamp(0.0, 1.0)
                        {
                            p.stage += 1;
                            p.level += 1;
                            p.level_peak = p.level_peak.max(p.level);
                            maybe_stamp_life_memory(p, "stage_advancement", year, season);
                            out.stage_ups.push(pid);
                        }
                    } else if realm_idx < 4 {
                        let eff_bt = if apply_live_macro {
                            match realm_idx {
                                0 if living_tc >= 920 => 0.0,
                                0 => (eff_fated * 0.015 * tc_thermostat_mult(living_tc))
                                    .clamp(0.0, 1.0),
                                1 => (eff_fated
                                    * 0.012
                                    * kd_thermostat_mult(living_kd)
                                    * kd_fated_bt_mult(living_kd, abs_season))
                                .clamp(0.0, 1.0),
                                2 if living_na >= 58 => 0.0,
                                2 => {
                                    let taper = if living_na >= 48 {
                                        ((58 - living_na) as f64) / 10.0
                                    } else {
                                        1.0
                                    };
                                    (eff_fated * 0.010 * na_thermostat_mult(living_na) * taper)
                                        .clamp(0.0, 1.0)
                                }
                                3 if living_ht >= 9 => 0.0,
                                3 => (eff_fated
                                    * 0.08
                                    * ht_breakthrough_dampener(
                                        living_ht,
                                        cfg.bypass_caps,
                                        cfg.ht_damp_at_5,
                                        cfg.ht_damp_at_6,
                                    )
                                    * ht_floor_bt_mult(living_ht))
                                .clamp(0.0, 1.0),
                                _ => eff_fated,
                            }
                        } else if realm_idx == 3 {
                            (eff_fated
                                * ht_breakthrough_dampener(
                                    living_ht,
                                    cfg.bypass_caps,
                                    cfg.ht_damp_at_5,
                                    cfg.ht_damp_at_6,
                                ))
                            .clamp(0.0, 1.0)
                        } else {
                            eff_fated
                        };
                        if f64::from(rng.randf()) < eff_bt {
                            did_bt = true;
                            final_r = realm_idx + 1;
                            match realm_idx {
                                0 => living_tc += 1,
                                1 => {
                                    living_tc = living_tc.saturating_sub(1);
                                    living_kd += 1;
                                }
                                2 => {
                                    living_kd = living_kd.saturating_sub(1);
                                    living_na += 1;
                                }
                                3 => {
                                    living_na = living_na.saturating_sub(1);
                                    living_ht += 1;
                                }
                                _ => {}
                            }
                            p.realm_index = final_r as i64;
                            p.stage = 0;
                            p.level += 1;
                            p.level_peak = p.level_peak.max(p.level);
                            maybe_stamp_life_memory(p, "breakthrough", year, season);
                            out.breakthroughs.push(pid);
                        }
                    }
                    if apply_live_macro && realm_idx >= 2 {
                        let age_frac = new_age / eff_lifespan.max(1.0);
                        stamp_life_memories_batch(p, realm_idx, age_frac, season, year);
                    }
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
            let _ = old_age_death(db, pid, year, season, None, None);
            out.deaths.push(pid);
            continue;
        }
        if did_bt {
            db.mark_hook_dirty(pid);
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
    if apply_live_macro && living_np < TARGET_LIVING_CULTIVATORS {
        let spawns = (TARGET_LIVING_CULTIVATORS - living_np).min(MAX_INTAKE_PER_SEASON);
        out.births = spawn_intake_cultivators(
            db,
            spawns,
            &eligible_parents,
            year,
            season,
            game_seed,
            abs_season,
        );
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

fn record_spatial_id(
    pl_opt: Option<sim_core::PlaceId>,
    place_reg_prov: &[(u32, u32)],
    reg_pop: &mut [usize],
    prov_pop: &mut [usize],
) {
    let Some(pl_id) = pl_opt else {
        return;
    };
    let Some(&(r, pr)) = place_reg_prov.get(pl_id.as_u32() as usize) else {
        return;
    };
    if r > 0 && (r as usize) < reg_pop.len() {
        reg_pop[r as usize] += 1;
    }
    if pr > 0 && (pr as usize) < prov_pop.len() {
        prov_pop[pr as usize] += 1;
    }
}

fn fast_parse_place_id(s: &str) -> Option<sim_core::PlaceId> {
    let bytes = s.as_bytes();
    let rest = if bytes.first() == Some(&b'l') {
        &bytes[1..]
    } else {
        return parse_prefixed_id::<sim_core::PlaceId>("l", s);
    };
    if rest.is_empty() {
        return None;
    }
    let mut n: u32 = 0;
    for &b in rest {
        let d = b.wrapping_sub(b'0');
        if d > 9 {
            return parse_prefixed_id::<sim_core::PlaceId>("l", s);
        }
        n = n.checked_mul(10)?.checked_add(u32::from(d))?;
    }
    sim_core::PlaceId::from_u32(n)
}

fn stamp_life_memories_batch(
    p: &mut PersonRecord,
    realm_idx: usize,
    age_frac: f64,
    season: u32,
    year: i32,
) {
    if p.memories.len() >= 18 {
        return;
    }
    let mut want = 0_u8;
    if age_frac >= 0.30 {
        want |= 1 << 0;
    }
    if age_frac >= 0.45 {
        want |= 1 << 1;
    }
    if age_frac >= 0.60 {
        want |= 1 << 2;
    }
    if season == 0 && year % 12 == 0 {
        want |= 1 << 3;
    }
    if realm_idx >= 3 && season == 2 && year % 20 == 0 {
        want |= 1 << 4;
    }
    if want == 0 {
        return;
    }
    let mut seen = 0_u8;
    for m in &p.memories {
        if let Some(k) = m.get("kind").and_then(Value::as_str) {
            match k {
                "seclusion_insight" => seen |= 1 << 0,
                "dao_comprehension" => seen |= 1 << 1,
                "elder_vigil" => seen |= 1 << 2,
                "spirit_gathering" => seen |= 1 << 3,
                "holy_pilgrimage" => seen |= 1 << 4,
                _ => {}
            }
        }
    }
    let mut missing = want & !seen;
    if missing == 0 {
        return;
    }
    const KINDS: [&str; 5] = [
        "seclusion_insight",
        "dao_comprehension",
        "elder_vigil",
        "spirit_gathering",
        "holy_pilgrimage",
    ];
    for (i, &kind) in KINDS.iter().enumerate() {
        if (missing & (1 << i)) != 0 {
            if p.memories.len() >= 18 {
                break;
            }
            p.memories
                .push(json!({ "yr": year, "s": season, "kind": kind }));
            missing &= !(1 << i);
            if missing == 0 {
                break;
            }
        }
    }
}

fn maybe_stamp_life_memory(p: &mut PersonRecord, kind: &str, year: i32, season: u32) {
    if p.memories.len() >= 18 {
        return;
    }
    let already = p
        .memories
        .iter()
        .any(|m| m.get("kind").and_then(Value::as_str) == Some(kind));
    if !already {
        p.memories
            .push(json!({ "yr": year, "s": season, "kind": kind }));
    }
}
