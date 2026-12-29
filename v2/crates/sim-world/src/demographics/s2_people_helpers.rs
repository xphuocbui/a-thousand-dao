//! Memory stamping, thermostat/hazard formulas, fast ID parsing, and keyed mortality RNG helpers for `S2_people`.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, PersonId, PlaceId, ProvinceId, RegionId, gmath};
use sim_data::PersonRecord;
use sim_state::parse_prefixed_id;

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

/// Late-age Hóa Thần heavenly-tribulation turnover hazard (`living_ht >= 4`).
///
/// Bit-identical to the legacy curve for `mort_mult <= 1.25 && living_ht <= 5`, while smoothing
/// the old `mort_mult > 1.25` cliff so `cataclysmic_chaos` (`1.75x`) and crowded skies
/// (`living_ht >= 6`) keep driving Deity-tier turnover rather than freezing.
#[must_use]
pub fn ht_late_age_tribulation_prob(
    new_age: f64,
    eff_lifespan: f64,
    mort_mult: f64,
    living_ht: usize,
) -> f64 {
    if living_ht < 4
        || !new_age.is_finite()
        || !eff_lifespan.is_finite()
        || !mort_mult.is_finite()
        || eff_lifespan <= 1.0
    {
        return 0.0;
    }
    let age_frac = new_age / eff_lifespan;
    if age_frac < 0.62 {
        return 0.0;
    }
    let ramp = ((age_frac - 0.62) / 0.25).clamp(0.0, 1.5);
    let m_scale = if mort_mult <= 1.25 {
        (0.55 + 0.45 * mort_mult).clamp(0.55, 1.15)
    } else {
        (0.55 + 0.45 * mort_mult).clamp(0.55, 1.75)
    };
    let pop_boost = if living_ht >= 6 {
        1.25 + 0.25 * ((living_ht - 5) as f64)
    } else if living_ht == 5 {
        1.25
    } else {
        1.0
    };
    let cap = if mort_mult > 1.25 || living_ht >= 6 {
        0.08
    } else {
        0.04
    };
    (0.0040 * ramp * m_scale * pop_boost).clamp(0.0, cap)
}

/// Deity-tier heavenly tribulation turnover hazard active when `bypass_caps == true` (Sandbox /
/// uncapped storyteller rules).
///
/// Lifts the hard population freeze while applying gentle logarithmic crowding pressure with no
/// ceiling (`scale-without-caps.md`), ensuring aging Hóa Thần immortals still turn over.
#[must_use]
pub fn ht_bypass_tribulation_prob(
    new_age: f64,
    eff_lifespan: f64,
    mort_mult: f64,
    living_ht: usize,
) -> f64 {
    if !new_age.is_finite()
        || !eff_lifespan.is_finite()
        || !mort_mult.is_finite()
        || eff_lifespan <= 1.0
        || living_ht == 0
    {
        return 0.0;
    }
    let age_frac = new_age / eff_lifespan;
    if age_frac < 0.45 {
        return 0.0;
    }
    let ramp = ((age_frac - 0.45) / 0.30).clamp(0.0, 2.0);
    let m_scale = (0.60 + 0.50 * mort_mult.max(0.1)).clamp(0.60, 2.0);
    let excess = living_ht.saturating_sub(3) as f64;
    let crowding = 1.0 + 0.18 * gmath::ln(1.0 + excess);
    (0.0085 * ramp * m_scale * crowding).clamp(0.0, 0.08)
}

/// Sandbox top-of-ladder volatility scalar relative to `difficulty-targets.md` (~3 HT, ~27 NA).
///
/// Uncapped and strictly positive/monotone in `mort_mult`, `bt_mult`, and top-tier population
/// pressure so observers can gauge how volatile an uncapped run is without introducing hard caps.
#[must_use]
pub fn sandbox_thermostat_volatility(
    living_ht: usize,
    living_na: usize,
    mort_mult: f64,
    bt_mult: f64,
) -> f64 {
    let m = if mort_mult.is_finite() {
        mort_mult.clamp(0.1, 1e100)
    } else {
        1.0
    };
    let b = if bt_mult.is_finite() {
        bt_mult.clamp(0.1, 1e100)
    } else {
        1.0
    };
    let ht_pressure = 1.0 + 0.15 * gmath::ln(1.0 + living_ht.saturating_sub(3) as f64);
    let na_pressure = 1.0 + 0.08 * gmath::ln(1.0 + (living_na.saturating_sub(27) as f64) / 9.0);
    (m * b * ht_pressure * na_pressure).max(0.1)
}

/// Reads `db.world.w_storyteller_rules["bypass_caps"]` as a boolean flag.
#[must_use]
pub(crate) fn db_bypass_caps(db: &sim_state::WorldDb) -> bool {
    db.world
        .w_storyteller_rules
        .as_ref()
        .and_then(|r| r.get("bypass_caps"))
        .and_then(Value::as_bool)
        .unwrap_or(false)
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

pub(super) fn fmt_person_id(raw: u32, buf: &mut [u8; 16]) -> &[u8] {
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

pub(super) fn hazard_rng(
    game_seed: u64,
    abs_season: i64,
    tag: &[u8],
    pid_bytes: &[u8],
) -> GodotPcg32 {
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

pub(super) fn record_spatial_id(
    pl_opt: Option<PlaceId>,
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

fn fast_parse_prefixed_u32(s: &str, prefix: u8) -> Option<u32> {
    let bytes = s.as_bytes();
    if bytes.first() != Some(&prefix) || bytes.len() < 2 {
        return None;
    }
    let mut n: u32 = 0;
    for &b in &bytes[1..] {
        let d = b.wrapping_sub(b'0');
        if d > 9 {
            return None;
        }
        n = n.checked_mul(10)?.checked_add(u32::from(d))?;
    }
    Some(n)
}

pub(crate) fn fast_parse_place_id(s: &str) -> Option<PlaceId> {
    fast_parse_prefixed_u32(s, b'l')
        .and_then(PlaceId::from_u32)
        .or_else(|| parse_prefixed_id::<PlaceId>("l", s))
}

pub(crate) fn fast_parse_region_id(s: &str) -> Option<RegionId> {
    fast_parse_prefixed_u32(s, b'r')
        .and_then(RegionId::from_u32)
        .or_else(|| parse_prefixed_id::<RegionId>("r", s))
}

pub(crate) fn fast_parse_province_id(s: &str) -> Option<ProvinceId> {
    fast_parse_prefixed_u32(s, b'v')
        .and_then(ProvinceId::from_u32)
        .or_else(|| parse_prefixed_id::<ProvinceId>("v", s))
}

pub(crate) fn fast_parse_person_id(s: &str) -> Option<PersonId> {
    fast_parse_prefixed_u32(s, b'p')
        .and_then(PersonId::from_u32)
        .or_else(|| s.parse::<PersonId>().ok())
}

pub(super) fn stamp_life_memories_batch(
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

pub(super) fn maybe_stamp_life_memory(p: &mut PersonRecord, kind: &str, year: i32, season: u32) {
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
