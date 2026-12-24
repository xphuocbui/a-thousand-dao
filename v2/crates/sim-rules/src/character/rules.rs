//! Pure derived character rules (effective talent, lifespan, vitality floor, economy curves).

use sim_core::{Breakdown, gmath};
use sim_data::{DataVal, GameData, PersonRecord};

use super::linh_can::LinhCan;
use super::stat_sheet::StatSheet;
use crate::cultivation::ladder;

/// Base innate talent value (`thien_phu[id]`) from a [`PersonRecord`].
#[must_use]
pub fn base_thien_phu(person: &PersonRecord, id: &str) -> f64 {
    person
        .thien_phu
        .as_ref()
        .and_then(|tp| tp.get(id))
        .unwrap_or(0.0)
}

/// Effective thiên phú clamped to `[effective_talent_min, effective_talent_max]`.
#[must_use]
pub fn effective_talent(gd: &GameData, person: &PersonRecord, sheet: &StatSheet, id: &str) -> f64 {
    let lo = derived_f64(gd, "effective_talent_min", 1.0);
    let hi = derived_f64(gd, "effective_talent_max", 150.0);
    gmath::clamp_f64(base_thien_phu(person, id) + sheet.total(id), lo, hi)
}

/// Curved lifespan bonus (`k * ln(1 + positive / k)` where `k = lifespan_frac * base_lifespan`).
#[must_use]
pub fn lifespan_bonus_curved(gd: &GameData, realm_index: i64, positive: f64) -> f64 {
    if positive <= 0.0 {
        return 0.0;
    }
    let frac = gd
        .character_attributes
        .bonus_curves
        .get("lifespan_frac")
        .copied()
        .unwrap_or(0.15);
    let base_life = realm_lifespan(gd, realm_index);
    let k = frac * base_life;
    if k > 0.0 {
        k * gmath::ln(1.0 + positive / k)
    } else {
        positive
    }
}

/// Maximum lifespan [`Breakdown`] combining realm base, curved positive bonus, negative penalties,
/// and `lifespan_pct`.
#[must_use]
pub fn lifespan_max(person: &PersonRecord, gd: &GameData, sheet: &StatSheet) -> Breakdown {
    let mut b = Breakdown::new("lifespan_max");
    let base_life = realm_lifespan(gd, person.realm_index);
    b.base("realm_lifespan", base_life);
    let positive = person.lifespan_bonus + sheet.positive("lifespan_years");
    if positive > 0.0 {
        let curved = lifespan_bonus_curved(gd, person.realm_index, positive);
        b.add("lifespan_bonus_curved", curved);
    }
    let neg = sheet.negative("lifespan_years");
    if neg != 0.0 {
        b.add("lifespan_years_penalties", neg);
    }
    b.add_pct("lifespan_pct", sheet.total("lifespan_pct"));
    b
}

/// Vitality floor fraction from `cultivation_realms.breakthrough.vitality_floor` (default `0.05`).
#[must_use]
pub fn vitality_floor(gd: &GameData) -> f64 {
    gd.cultivation_realms_meta
        .sections
        .get("breakthrough")
        .and_then(|s| s.get("vitality_floor"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.05)
}

/// `Thần thức = Thần hồn(eff) * per_point * realm_mult * stage_mult * (1 + than_thuc_pct / 100)`.
#[must_use]
pub fn than_thuc(person: &PersonRecord, gd: &GameData, sheet: &StatSheet) -> Breakdown {
    let mut b = Breakdown::new("than_thuc");
    b.base(
        "than_hon_effective",
        effective_talent(gd, person, sheet, "than_hon"),
    );
    b.mul("per_point", derived_f64(gd, "than_thuc_per_than_hon", 1.0));
    b.mul(
        "realm_mult",
        realm_mult(gd, person.realm_index, "than_thuc_mult", 1.0),
    );
    b.mul("stage_mult", ladder::stage_mult(gd, person.stage));
    b.mul("than_thuc_pct", sheet.mult("than_thuc_pct"));
    b
}

/// `Khí huyết max = Căn cốt(eff) * per_point * realm_mult * stage_mult * (1 + khi_huyet_pct / 100)`.
#[must_use]
pub fn khi_huyet_max(person: &PersonRecord, gd: &GameData, sheet: &StatSheet) -> Breakdown {
    let mut b = Breakdown::new("khi_huyet_max");
    b.base(
        "can_cot_effective",
        effective_talent(gd, person, sheet, "can_cot"),
    );
    b.mul("per_point", derived_f64(gd, "khi_huyet_per_can_cot", 10.0));
    b.mul(
        "realm_mult",
        realm_mult(gd, person.realm_index, "khi_huyet_mult", 1.0),
    );
    b.mul("stage_mult", ladder::stage_mult(gd, person.stage));
    b.mul("khi_huyet_pct", sheet.mult("khi_huyet_pct"));
    b.floor_to(1.0, "min_khi_huyet");
    b
}

/// Herb growth multiplier per season.
#[must_use]
pub fn herb_growth(lc: &LinhCan, gd: &GameData, sheet: &StatSheet) -> Breakdown {
    let k = element_fx_f64(gd, "herb_growth_pct_per_purity", 0.8);
    let mut b = Breakdown::new("herb_growth");
    b.base("base", 1.0);
    b.add_pct("moc_purity", lc.purity("moc") * k);
    b.mul("herb_growth_pct", sheet.mult("herb_growth_pct"));
    b
}

/// Available linh điền plots (`base + floor(Tho purity * k) + floor(field_plots)`, min `1`).
#[must_use]
pub fn field_plots(lc: &LinhCan, gd: &GameData, sheet: &StatSheet, base_plots: i64) -> Breakdown {
    let k = element_fx_f64(gd, "field_plots_per_purity", 0.04);
    let mut b = Breakdown::new("field_plots");
    b.base("base", base_plots as f64);
    b.add("tho_purity", gmath::floor(lc.purity("tho") * k));
    b.add("field_plots", gmath::floor(sheet.total("field_plots")));
    b.floor_to(1.0, "min_plots");
    b
}

/// Đan độc decay per season (`natural + Thuy purity * k + dan_doc_decay`, times `alchemists_heart` mult).
#[must_use]
pub fn dan_doc_decay(lc: &LinhCan, gd: &GameData, sheet: &StatSheet) -> Breakdown {
    let natural = derived_f64(gd, "dan_doc_natural_decay", 1.0);
    let k = element_fx_f64(gd, "dan_doc_decay_per_purity", 0.05);
    let mut b = Breakdown::new("dan_doc_decay");
    b.base("natural", natural);
    b.add("thuy_purity", lc.purity("thuy") * k);
    b.add("dan_doc_decay", sheet.total("dan_doc_decay"));
    if sheet.has_held_effect("Alchemist's Heart") {
        let mult = derived_f64(gd, "alchemists_heart_dan_doc_mult", 0.5);
        b.mul("alchemists_heart", mult);
    }
    b.floor_to(0.0, "min_decay");
    b
}

/// Mission income multiplier (`(1 + Kim purity * k / 100) * mission_income_pct`).
#[must_use]
pub fn mission_income(lc: &LinhCan, gd: &GameData, sheet: &StatSheet) -> Breakdown {
    let k = element_fx_f64(gd, "mission_income_pct_per_purity", 0.8);
    let mut b = Breakdown::new("mission_income");
    b.base("base", 1.0);
    b.add_pct("kim_purity", lc.purity("kim") * k);
    b.mul("mission_income_pct", sheet.mult("mission_income_pct"));
    b
}

/// Clamped resistance multiplier `clamp(1 - resist_pct / 100, min, max)`.
#[must_use]
pub fn resist_factor(gd: &GameData, resist_pct: f64) -> f64 {
    let lo = derived_f64(gd, "resist_factor_min", 0.1);
    let hi = derived_f64(gd, "resist_factor_max", 2.0);
    gmath::clamp_f64(1.0 - resist_pct / 100.0, lo, hi)
}

fn derived_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    gd.character_attributes
        .sections
        .get("derived")
        .and_then(|d| d.get(key))
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}

fn element_fx_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    gd.character_elements
        .element_effects
        .get(&key.to_owned())
        .copied()
        .unwrap_or(default)
}

fn realm_lifespan(gd: &GameData, realm_index: i64) -> f64 {
    const DEFAULTS: [f64; 5] = [120.0, 200.0, 500.0, 1000.0, 2000.0];
    let idx = realm_index.max(0) as usize;
    if gd.realms.is_empty() {
        return DEFAULTS[idx.min(DEFAULTS.len() - 1)];
    }
    let clamped = idx.min(gd.realms.len() - 1);
    if let Some((_, _, r)) = gd.realms.iter().nth(clamped) {
        return f64::from(r.lifespan);
    }
    DEFAULTS[idx.min(DEFAULTS.len() - 1)]
}

fn realm_mult(gd: &GameData, realm_index: i64, field: &str, default: f64) -> f64 {
    let idx = realm_index.max(0) as usize;
    if let Some((_, _, r)) = gd.realms.iter().nth(idx) {
        if field == "than_thuc_mult" && r.than_thuc_mult > 0.0 {
            return r.than_thuc_mult;
        }
        if field == "khi_huyet_mult" && r.khi_huyet_mult > 0.0 {
            return r.khi_huyet_mult;
        }
    }
    if field == "than_thuc_mult" {
        const DEFAULTS: [f64; 5] = [1.0, 3.0, 10.0, 30.0, 100.0];
        return DEFAULTS.get(idx.min(4)).copied().unwrap_or(default);
    }
    if field == "khi_huyet_mult" {
        const DEFAULTS: [f64; 5] = [1.0, 4.0, 15.0, 50.0, 150.0];
        return DEFAULTS.get(idx.min(4)).copied().unwrap_or(default);
    }
    default
}
