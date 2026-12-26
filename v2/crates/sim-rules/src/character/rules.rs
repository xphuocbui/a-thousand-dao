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

/// Unscaled `Thần thức` before `than_thuc_pct` (`Thần hồn(eff) * per_point * realm_mult * stage_mult`).
#[must_use]
pub fn than_thuc_unscaled(person: &PersonRecord, gd: &GameData, sheet: &StatSheet) -> f64 {
    effective_talent(gd, person, sheet, "than_hon")
        * derived_f64(gd, "than_thuc_per_than_hon", 1.0)
        * realm_mult(gd, person.realm_index, "than_thuc_mult", 1.0)
        * ladder::stage_mult(gd, person.stage)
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

/// `amount` of heart demon after `tam_ma_resist_pct` (losses are not resisted).
#[must_use]
pub fn resisted_tam_ma(gd: &GameData, sheet: &StatSheet, amount: f64) -> f64 {
    if amount > 0.0 {
        amount * resist_factor(gd, sheet.total("tam_ma_resist_pct"))
    } else {
        amount
    }
}

/// `Linh lực = realm_base * stage_mult * tech_power * (1 + linh_luc_pct)`,
/// plus Capability #4's `linh_luc_conversion * khi_huyet_max` when held (`character_rules.gd:34-43`).
#[must_use]
pub fn linh_luc(person: &PersonRecord, gd: &GameData, sheet: &StatSheet) -> Breakdown {
    let mut b = Breakdown::new("linh_luc");
    let idx = person.realm_index.max(0) as usize;
    const DEFAULT_LL_BASE: [f64; 5] = [100.0, 800.0, 6_000.0, 50_000.0, 400_000.0];
    let ll_base = if !gd.realms.is_empty() {
        let clamped = idx.min(gd.realms.len() - 1);
        gd.realms
            .iter()
            .nth(clamped)
            .map(|(_, _, r)| r.linh_luc_base)
            .filter(|&v| v > 0.0)
            .unwrap_or_else(|| DEFAULT_LL_BASE[idx.min(DEFAULT_LL_BASE.len() - 1)])
    } else {
        DEFAULT_LL_BASE[idx.min(DEFAULT_LL_BASE.len() - 1)]
    };
    b.base("realm_linh_luc_base", ll_base);
    b.mul("stage_mult", ladder::stage_mult(gd, person.stage));
    let ngo = effective_talent(gd, person, sheet, "ngo_tinh");
    let cp_cfg = crate::cultivation::cong_phap::CongPhapConfig::from_game_data(gd);
    let lc = LinhCan::from_person(person);
    let tp = crate::cultivation::cong_phap::tech_power_with_gd(person, &lc, &cp_cfg, ngo, gd);
    b.mul("tech_power", tp);
    b.mul("linh_luc_pct", sheet.mult("linh_luc_pct"));
    let has_cap4 = person.capabilities.as_ref().is_some_and(|raw| {
        let v = DataVal::from_json(raw);
        match v {
            DataVal::List(list) => list.iter().any(|x| x.as_i64() == Some(4)),
            DataVal::Map(m) => m.get("4").and_then(DataVal::as_bool).unwrap_or(false),
            _ => false,
        }
    });
    if has_cap4 {
        let conv = derived_f64(gd, "linh_luc_conversion", 0.20);
        b.add(
            "huyet_ngu_linh",
            conv * khi_huyet_max(person, gd, sheet).total,
        );
    }
    b
}

/// Adds pill toxicity (`dan_doc`), reduced by `dan_doc_resist_pct` on positive gains,
/// clamped to `[0, dan_doc_max]` (default `100.0`). Returns the resisted delta.
pub fn add_dan_doc(
    person: &mut PersonRecord,
    gd: &GameData,
    sheet: &StatSheet,
    amount: f64,
) -> f64 {
    let applied = if amount > 0.0 {
        amount * resist_factor(gd, sheet.total("dan_doc_resist_pct"))
    } else {
        amount
    };
    let max = derived_f64(gd, "dan_doc_max", 100.0);
    person.dan_doc = gmath::clamp_f64(person.dan_doc + applied, 0.0, max);
    applied
}

/// Adds heart demon after resistance, clamped to `[0, tam_ma_max]`. Returns the resisted amount.
pub fn add_tam_ma(person: &mut PersonRecord, gd: &GameData, sheet: &StatSheet, amount: f64) -> f64 {
    let applied = resisted_tam_ma(gd, sheet, amount);
    let max = derived_f64(gd, "tam_ma_max", 100.0);
    person.tam_ma = gmath::clamp_f64(person.tam_ma + applied, 0.0, max);
    applied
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
        .get(key)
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
    if !gd.realms.is_empty() {
        let clamped = idx.min(gd.realms.len() - 1);
        if let Some((_, _, r)) = gd.realms.iter().nth(clamped) {
            if field == "than_thuc_mult" && r.than_thuc_mult > 0.0 {
                return r.than_thuc_mult;
            }
            if field == "khi_huyet_mult" && r.khi_huyet_mult > 0.0 {
                return r.khi_huyet_mult;
            }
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
