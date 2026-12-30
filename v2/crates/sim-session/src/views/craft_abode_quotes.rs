//! Authoritative craft, alchemy, talisman, Phù Bảo, and venue quote builders (`T-048`, `RC24-001`).
//! Split from `craft_abode_workshop.rs` and `craft_abode_talisman.rs` to keep every file `<= 780` LOC.

use serde_json::Value;
use sim_api::{CrafterVenueQuoteDto, RefiningTierQuoteDto};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::{effective_talent, stat_sheet::StatSheet};
use sim_rules::crafting::alchemy::{AlchemyRecipe, KilnTerms, RecipeIngredient};
use sim_rules::crafting::herbs::{
    herb_def_from_gd, herb_equiv_params_from_gd, is_basic_herb, value_at,
};
use sim_rules::crafting::refinery::{
    OP_CUSTOM, RefineRequest, grade_cap, grade_heat, grade_power_mults_from_gd,
    grade_probs_pre_crit, recipe_quote_gd, required_min_level, required_v_struct,
    tier_value_scales_from_gd,
};
use sim_state::{SessionState, WorldDb};

use crate::views::fight::fight_compile::fight_compile_sheet::{
    build_hall_defs, collect_sect_halls, collect_sheet_env_and_injuries,
};
use crate::views::is_item_not_lost_or_destroyed;

#[path = "craft_abode_talisman_quotes.rs"]
mod craft_abode_talisman_quotes;
pub(super) use craft_abode_talisman_quotes::{TalismanQuoteCtx, build_talisman_quotes};

fn has_trait_hook(gd: &GameData, p: &PersonRecord, trait_id: &str, hook: &str) -> bool {
    for (tid, _) in sim_rules::character::traits::held_traits(p) {
        if tid == trait_id {
            return true;
        }
        if let Some(td) = gd.traits.get_by_key(&tid)
            && td
                .fields
                .get("opens")
                .and_then(DataVal::as_list)
                .is_some_and(|l| l.iter().any(|v| v.as_str() == Some(hook)))
        {
            return true;
        }
    }
    false
}

fn fire_fuel_cut_pct(gd: &GameData, hoa_p: f64, furnace_lv: i64) -> f64 {
    let c = &gd.crafting_refining.config;
    let hk = c
        .get("hoa_fuel_cut_per_purity")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.003);
    let fk = c
        .get("furnace_fuel_cut_per_level")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.03);
    let asym = c
        .get("fuel_cut_asym")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.4)
        .clamp(0.0, 0.9);
    let half = c
        .get("fuel_cut_half")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.3)
        .max(1e-6);
    let raw = (hoa_p.max(0.0) * hk + (furnace_lv.max(0) as f64) * fk).max(0.0);
    if raw <= 0.0 {
        0.0
    } else {
        (asym * raw / (raw + half) * 100.0).clamp(0.0, asym * 100.0)
    }
}

fn water_ink_cut_pct(gd: &GameData, thuy_p: f64, altar_lv: i64, talisman_ink_pct: f64) -> f64 {
    let c = &gd.crafting_talismans.config;
    let tk = c
        .get("thuy_ink_cut_per_purity")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0025);
    let ak = c
        .get("altar_ink_cut_per_level")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.03);
    let max_cut = c
        .get("max_ink_cut")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5)
        .max(1e-6);
    let min_mult = c
        .get("min_ink_mult")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5)
        .clamp(0.0, 1.0);
    let neg_pct = (-talisman_ink_pct.min(0.0)) / 100.0;
    let d_raw = (thuy_p.max(0.0) * tk + (altar_lv.max(0) as f64) * ak + neg_pct).max(0.0);
    let discount = if d_raw > 0.0 {
        max_cut * d_raw / (d_raw + max_cut)
    } else {
        0.0
    };
    let mult = (1.0 - discount).max(min_mult);
    ((1.0 - mult) * 100.0).clamp(0.0, 100.0)
}

fn sect_hall_level_and_bonus(
    db: &WorldDb,
    gd: &GameData,
    p: &PersonRecord,
    hall_key: &str,
    stat_key: &str,
    fallback_per_lv: f64,
) -> (i32, f64) {
    if !collect_sheet_env_and_injuries(p, db).3 {
        return (0, 0.0);
    }
    let defs = build_hall_defs(gd);
    let lv = collect_sect_halls(p, db, gd, &defs)
        .get(hall_key)
        .copied()
        .unwrap_or(0.0)
        .max(0.0);
    let per_lv = defs
        .get(hall_key)
        .and_then(|d| d.seat_stats.get(stat_key).copied())
        .unwrap_or(fallback_per_lv);
    (lv.round() as i32, lv * per_lv)
}

/// Inputs for [`build_refining_venue_and_tier_quotes`].
pub(super) struct RefiningQuoteCtx<'a> {
    pub(super) db: &'a WorldDb,
    pub(super) gd: &'a GameData,
    pub(super) session: &'a SessionState,
    pub(super) person: Option<&'a PersonRecord>,
    pub(super) sheet: Option<&'a StatSheet>,
    pub(super) kiln_terms: KilnTerms,
    pub(super) kiln_complete: bool,
    pub(super) gp_grade_heat_bonus: f64,
    pub(super) gp_unbound_raw_bonus: f64,
    pub(super) furnace_lv: i64,
    pub(super) khi_lv: i64,
    pub(super) khi_xp: f64,
    pub(super) kim_p: f64,
    pub(super) hoa_p: f64,
    pub(super) thuy_p: f64,
    pub(super) ngo_tinh: f64,
    pub(super) ref_stat: f64,
    pub(super) grade_stat: f64,
    pub(super) purse_lt: i64,
}

/// Builds authoritative [`CrafterVenueQuoteDto`] and 5 per-tier [`RefiningTierQuoteDto`] entries
/// for `RefiningDetailView` (`T-048`, `RC24-001`, `U12-P1-05`).
pub(super) fn build_refining_venue_and_tier_quotes(
    q: &RefiningQuoteCtx<'_>,
) -> (CrafterVenueQuoteDto, Vec<RefiningTierQuoteDto>) {
    let c = &q.gd.crafting_refining.config;
    let max_lv = c.get("max_level").and_then(DataVal::as_i64).unwrap_or(9);
    let xp_per_lv = c
        .get("xp_per_level")
        .and_then(DataVal::as_f64)
        .unwrap_or(100.0)
        .max(1.0);
    let fail_frac = c
        .get("fail_xp_fraction")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5);
    let furn_per_lv = c
        .get("furnace_success_per_level")
        .and_then(DataVal::as_f64)
        .unwrap_or(4.0);
    let crit_k = c
        .get("crit_per_khi_van")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0015);
    let crit_cap = c.get("crit_cap").and_then(DataVal::as_f64).unwrap_or(0.5);

    let (at_home, than_hon, khi_van, tal_ink_pct, has_fs, has_cal, hall_lv, hall_pts) =
        match (q.person, q.sheet) {
            (Some(p), Some(sh)) => {
                let at_h = p
                    .home_id
                    .as_deref()
                    .is_some_and(|h| !h.is_empty() && p.location_id.as_deref() == Some(h));
                let (hlv, hpts) = sect_hall_level_and_bonus(
                    q.db,
                    q.gd,
                    p,
                    "artifact_forge",
                    "refining_success",
                    3.0,
                );
                (
                    at_h,
                    effective_talent(q.gd, p, sh, "than_hon"),
                    effective_talent(q.gd, p, sh, "khi_van"),
                    sh.total("talisman_ink_pct"),
                    has_trait_hook(q.gd, p, "forge_scarred", "craft:refining"),
                    has_trait_hook(q.gd, p, "calligrapher", "craft:talismans"),
                    hlv,
                    hpts,
                )
            }
            _ => (false, 50.0, 50.0, 0.0, false, false, 0, 0.0),
        };
    let spent = q
        .person
        .and_then(|p| p.season_time_used)
        .unwrap_or(q.session.season_time_used);
    let focus_rem = ((1.0 - spent).clamp(0.0, 1.0)) * 100.0;
    let (facility_kind, facility_label) = if q.kiln_terms.active {
        (
            "seat_kiln".to_owned(),
            if q.kiln_complete {
                "Great Kiln (Đan Lô)".to_owned()
            } else {
                "Great Kiln (Standing)".to_owned()
            },
        )
    } else if q.furnace_lv > 0 {
        (
            "home_furnace".to_owned(),
            format!("Home Earth-Fire Furnace Lv.{}", q.furnace_lv),
        )
    } else if hall_lv > 0 {
        (
            "sect_hall".to_owned(),
            format!("Sect Refining Hall Lv.{hall_lv}"),
        )
    } else {
        ("portable".to_owned(), "Portable Furnace".to_owned())
    };
    let skill_next_xp = if q.khi_lv >= max_lv {
        0.0
    } else {
        xp_per_lv * ((q.khi_lv.max(0) + 1) as f64)
    };
    let venue = CrafterVenueQuoteDto {
        facility_kind,
        facility_label,
        at_home,
        home_work_level: q.furnace_lv as i32,
        sect_hall_level: hall_lv,
        sect_hall_success_pts: hall_pts,
        home_work_success_pts: (q.furnace_lv.max(0) as f64) * furn_per_lv,
        kiln_active: q.kiln_terms.active,
        kiln_complete: q.kiln_complete,
        kiln_fee_lt: q.kiln_terms.fee as f64,
        kiln_fuel_mult: q.kiln_terms.fuel_mult_gp,
        kiln_divider_pts: q.kiln_terms.craft_divider_pts,
        kiln_alchemy_rho_bonus: q.kiln_terms.alchemy_rho_bonus,
        kiln_grade_heat_bonus: q.gp_grade_heat_bonus,
        fire_fuel_cut_pct: fire_fuel_cut_pct(q.gd, q.hoa_p, q.furnace_lv),
        water_ink_cut_pct: water_ink_cut_pct(q.gd, q.thuy_p, 0, tal_ink_pct),
        kim_purity: q.kim_p,
        hoa_purity: q.hoa_p,
        thuy_purity: q.thuy_p,
        than_hon,
        ngo_tinh: q.ngo_tinh,
        khi_van,
        focus_remaining_pct: focus_rem,
        skill_level: q.khi_lv as i32,
        skill_max_level: max_lv as i32,
        skill_xp: q.khi_xp,
        skill_next_xp,
        has_forge_scarred: has_fs,
        has_calligrapher: has_cal,
        p_crit_pct: (khi_van.max(0.0) * crit_k).clamp(0.0, crit_cap) * 100.0,
    };

    let tier_scales = tier_value_scales_from_gd(q.gd);
    let grade_mults = grade_power_mults_from_gd(q.gd);
    let base_val =
        q.gd.items_artifacts
            .bases
            .first()
            .and_then(|b| {
                b.get("base_value")
                    .or_else(|| b.get("value"))
                    .and_then(DataVal::as_f64)
            })
            .unwrap_or(20.0);
    let realm_idx = q.person.map_or(0, |p| p.realm_index.max(0));
    let mut tier_quotes = Vec::with_capacity(5);
    for t in 0..5_usize {
        let v_mat_req = required_v_struct(q.gd, t, OP_CUSTOM, 0) as f64;
        let min_rarity = c
            .get("min_rarity")
            .and_then(DataVal::as_list)
            .and_then(|l| l.get(t))
            .and_then(DataVal::as_i64)
            .unwrap_or((t as i64 + 1).min(4)) as i32;
        let min_lv = required_min_level(q.gd, t, OP_CUSTOM, 0);
        let mk_req = |bound: bool| RefineRequest {
            op: OP_CUSTOM.to_owned(),
            base_id: "phi_kiem".to_owned(),
            base_value: base_val,
            tier: t,
            grade: 0,
            bound,
            rho: 1.0,
            avg_rarity: f64::from(min_rarity),
            skill_level: q.khi_lv,
            hoa_purity: q.hoa_p,
            kim_purity: q.kim_p,
            ngo_tinh: q.ngo_tinh,
            furnace_level_eff: q.furnace_lv,
            refining_success: q.ref_stat,
            refine_grade_chance: q.grade_stat,
            forge_scarred: has_fs,
            purse_lt: q.purse_lt,
            gp_active: q.kiln_terms.active,
            gp_fee: q.kiln_terms.fee,
            gp_fuel_mult: q.kiln_terms.fuel_mult_gp,
            gp_grade_heat_bonus: q.gp_grade_heat_bonus,
            gp_unbound_raw_bonus: q.gp_unbound_raw_bonus,
            gp_craft_divider_pts: q.kiln_terms.craft_divider_pts,
            tier_value_scales: tier_scales,
            grade_power_mults: grade_mults,
            ..RefineRequest::default()
        };
        let (odds_bd, unbound_q) = recipe_quote_gd(q.gd, &mk_req(false));
        let (_, personal_q) = recipe_quote_gd(q.gd, &mk_req(true));
        let cap = grade_cap(q.gd, t, q.khi_lv, f64::from(min_rarity), q.grade_stat);
        let heat = grade_heat(
            q.gd,
            t,
            1.0,
            f64::from(min_rarity),
            q.grade_stat,
            q.furnace_lv,
            if unbound_q.use_gp_kiln {
                q.gp_grade_heat_bonus
            } else {
                0.0
            },
        );
        let probs = grade_probs_pre_crit(q.gd, cap, heat, has_fs);
        let xp_base = c
            .get("xp_base")
            .and_then(DataVal::as_list)
            .and_then(|l| l.get(t))
            .and_then(DataVal::as_f64)
            .unwrap_or([40.0, 80.0, 140.0, 220.0, 320.0][t]);
        let unbound_lt = unbound_q.total_lt as f64;
        let personal_lt = personal_q.total_lt as f64;
        tier_quotes.push(RefiningTierQuoteDto {
            tier: t as u32,
            v_mat_req,
            min_rarity,
            min_skill_level: min_lv as i32,
            unbound_fuel_lt: unbound_lt,
            personal_fuel_lt: personal_lt,
            personal_savings_lt: (unbound_lt - personal_lt).max(0.0),
            base_odds_pct: odds_bd.total,
            grade_cap: cap as u32,
            grade_probs: probs.to_vec(),
            xp_success: xp_base,
            xp_fail: xp_base * fail_frac,
            realm_ok: realm_idx >= t as i64,
            skill_ok: q.khi_lv >= (min_lv - 1).max(0),
        });
    }
    (venue, tier_quotes)
}

/// Evaluates Formula B herb element-value & age-gated main-herb readiness for 1 batch (`U12-P0-03`).
pub(super) fn alchemy_recipe_ingredients_ready(
    db: &WorldDb,
    gd: &GameData,
    owner_key: &str,
    recipe: &AlchemyRecipe,
) -> bool {
    if owner_key.is_empty() {
        return false;
    }
    let eq = herb_equiv_params_from_gd(gd);
    let mut pool: Vec<(u32, String, f64, f64, f64, bool)> = db
        .items_by_owner(owner_key)
        .iter()
        .copied()
        .filter_map(|iid| {
            let it = db.items.get(iid)?;
            if it.owner_id.as_deref() != Some(owner_key)
                || it.kind.as_deref() != Some("herb")
                || it.bound == Some(true)
                || it.reserved == Some(true)
                || it.consigned == Some(true)
                || !is_item_not_lost_or_destroyed(it)
            {
                return None;
            }
            if it
                .plot
                .as_ref()
                .and_then(Value::as_f64)
                .is_some_and(|p| p >= 0.0)
            {
                return None;
            }
            let tpl = it.template_id.clone()?;
            let stack = it.qty.unwrap_or(1.0).max(0.0);
            if stack <= 1e-6 {
                return None;
            }
            let age = it
                .age
                .or_else(|| it.extras.get("age").and_then(Value::as_f64))
                .unwrap_or(1.0);
            let hd = herb_def_from_gd(gd, &tpl);
            let unit_v = hd.as_ref().map_or(it.value.unwrap_or(10.0).max(1.0), |h| {
                value_at(h, age, eq).max(1.0)
            });
            let basic = hd.as_ref().is_none_or(is_basic_herb);
            Some((iid.as_u32(), tpl, stack, age, unit_v, basic))
        })
        .collect();
    pool.sort_by(|a, b| a.3.total_cmp(&b.3).then_with(|| a.0.cmp(&b.0)));

    for ing in &recipe.ingredients {
        match ing {
            RecipeIngredient::MainHerb {
                herb_id,
                min_age,
                qty: req_cnt,
            } => {
                let mut need = f64::from(*req_cnt);
                for row in &mut pool {
                    if need <= 1e-6 {
                        break;
                    }
                    if row.1 == *herb_id && row.3 + 1e-6 >= *min_age && row.2 > 1e-6 {
                        let take = row.2.min(need);
                        row.2 -= take;
                        need -= take;
                    }
                }
                if need > 1e-6 {
                    return false;
                }
            }
            RecipeIngredient::ElementValue { element, value } => {
                let mut need_val = *value;
                for pass_basic in [true, false] {
                    for row in &mut pool {
                        if need_val <= 1e-6 {
                            break;
                        }
                        if row.5 != pass_basic || row.2 <= 1e-6 {
                            continue;
                        }
                        let Some(h) = gd.items_herbs.herbs.get_by_key(&row.1) else {
                            continue;
                        };
                        if h.element == *element || h.elements.iter().any(|e| e == element) {
                            let take = row.2.min((need_val / row.4).ceil().max(1.0));
                            row.2 -= take;
                            need_val -= take * row.4;
                        }
                    }
                }
                if need_val > 1e-6 {
                    return false;
                }
            }
        }
    }
    true
}
