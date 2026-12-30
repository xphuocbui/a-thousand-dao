//! Authoritative talisman pattern & Phù Bảo sealing quote builders (`T-048`, `RC24-001`).
//! Split from `craft_abode_quotes.rs` to keep every production file `<= 780` LOC.

use serde_json::Value;
use sim_api::{CrafterVenueQuoteDto, PhuBaoTierQuoteDto, SealableArtDto, TalismanPatternDto};
use sim_core::PersonId;
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::{effective_talent, linh_can::LinhCan};
use sim_rules::crafting::talismans::{
    TalismanOddsInput, altar_success_bonus, ink_cost_full, round_half_up, talisman_odds_gd,
    talisman_tier_value_gd,
};
use sim_state::{Holder, SessionState, WorldDb};

use super::super::home_work_eff_level;
use super::{has_trait_hook, sect_hall_level_and_bonus, water_ink_cut_pct};
use crate::views::character::build_full_character_sheet_with_graphs;
use crate::views::fight::fight_compile::CompileGraphs;
use crate::views::is_item_not_lost_or_destroyed;

/// Read-only context for [`build_talisman_quotes`].
pub(crate) struct TalismanQuoteCtx<'a> {
    pub(crate) session: &'a SessionState,
    pub(crate) db: &'a WorldDb,
    pub(crate) gd: &'a GameData,
    pub(crate) pid: Option<PersonId>,
    pub(crate) person: Option<&'a PersonRecord>,
    pub(crate) sealable_arts: &'a [SealableArtDto],
    pub(crate) graphs: CompileGraphs<'a>,
}

/// Populates authoritative per-pattern draw quotes, [`CrafterVenueQuoteDto`], and per-tier
/// [`PhuBaoTierQuoteDto`] entries (`T-048`, `U12-P0-04`, `U12-P1-05`).
pub(crate) fn build_talisman_quotes(
    ctx: &TalismanQuoteCtx<'_>,
    patterns: &mut [TalismanPatternDto],
) -> (CrafterVenueQuoteDto, Vec<PhuBaoTierQuoteDto>, f64, f64) {
    let TalismanQuoteCtx {
        session,
        db,
        gd,
        pid,
        person,
        sealable_arts,
        graphs,
    } = *ctx;
    let cfg = &gd.crafting_talismans.config;
    let skill_key = cfg
        .get("skill")
        .and_then(DataVal::as_str)
        .unwrap_or("phu_luc");
    let max_lv = cfg.get("max_level").and_then(DataVal::as_i64).unwrap_or(9);
    let xp_per_lv = cfg
        .get("xp_per_level")
        .and_then(DataVal::as_f64)
        .unwrap_or(100.0)
        .max(1.0);
    let fail_frac = cfg
        .get("fail_xp_fraction")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5);
    let callig_refund = cfg
        .get("calligrapher_fail_refund")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5)
        .clamp(0.0, 1.0);
    let altar_yield_k = cfg
        .get("altar_yield_k")
        .and_then(DataVal::as_f64)
        .unwrap_or(10.0)
        .max(1e-6);
    let crit_k = cfg
        .get("crit_per_khi_van")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0015);
    let crit_cap = cfg.get("crit_cap").and_then(DataVal::as_f64).unwrap_or(0.5);

    let (skill_lv, skill_xp) = person
        .and_then(|p| p.skills.as_ref())
        .and_then(|m| m.get(skill_key))
        .map_or((0_i64, 0.0_f64), |s| (s.level, s.xp));
    let altar_lv = pid.map_or(0_i64, |id| home_work_eff_level(db, id, "talisman_altar"));
    let owner_key = pid.map(|id| id.to_string()).unwrap_or_default();
    let owned_all: Vec<ItemRecord> = if owner_key.is_empty() {
        Vec::new()
    } else {
        db.items_by_owner(&owner_key)
            .iter()
            .filter_map(|&iid| db.items.get(iid))
            .filter(|it| is_item_not_lost_or_destroyed(it))
            .cloned()
            .collect()
    };
    let (
        at_home,
        lc,
        than_hon,
        ngo_tinh,
        khi_van,
        tal_succ,
        tal_ink_pct,
        tal_power,
        has_fs,
        has_cal,
        hall_lv,
        hall_pts,
    ) = if let Some(p) = person {
        let lc = LinhCan::from_person(p);
        let sh = build_full_character_sheet_with_graphs(p, db, gd, &owned_all, graphs);
        let at_h = p
            .home_id
            .as_deref()
            .is_some_and(|h| !h.is_empty() && p.location_id.as_deref() == Some(h));
        let (hlv, hpts) =
            sect_hall_level_and_bonus(db, gd, p, "talisman_hall", "talisman_success", 3.0);
        (
            at_h,
            lc,
            effective_talent(gd, p, &sh, "than_hon"),
            effective_talent(gd, p, &sh, "ngo_tinh"),
            effective_talent(gd, p, &sh, "khi_van"),
            sh.total("talisman_success"),
            sh.total("talisman_ink_pct"),
            sh.total("talisman_power_pct"),
            has_trait_hook(gd, p, "forge_scarred", "craft:refining"),
            has_trait_hook(gd, p, "calligrapher", "craft:talismans"),
            hlv,
            hpts,
        )
    } else {
        (
            false,
            LinhCan::new(),
            50.0,
            50.0,
            50.0,
            0.0,
            0.0,
            0.0,
            false,
            false,
            0,
            0.0,
        )
    };
    let (kim_p, hoa_p, thuy_p) = (lc.purity("kim"), lc.purity("hoa"), lc.purity("thuy"));
    let altar_bonus_net = altar_success_bonus(gd, altar_lv, hall_pts);
    let p_altar = if altar_lv > 0 {
        (altar_lv as f64) / ((altar_lv as f64) + altar_yield_k)
    } else {
        0.0
    };
    let p_crit = (khi_van.max(0.0) * crit_k).clamp(0.0, crit_cap);
    let (facility_kind, facility_label) = if altar_lv > 0 {
        (
            "home_altar".to_owned(),
            format!("Home Spirit-Brush Altar Lv.{altar_lv}"),
        )
    } else if hall_lv > 0 {
        (
            "sect_hall".to_owned(),
            format!("Sect Talisman Hall Lv.{hall_lv}"),
        )
    } else {
        ("portable".to_owned(), "Portable Brush".to_owned())
    };
    let spent = person
        .and_then(|p| p.season_time_used)
        .unwrap_or(session.season_time_used);
    let focus_rem = ((1.0 - spent).clamp(0.0, 1.0)) * 100.0;
    let skill_next_xp = if skill_lv >= max_lv {
        0.0
    } else {
        xp_per_lv * ((skill_lv.max(0) + 1) as f64)
    };
    let venue = CrafterVenueQuoteDto {
        facility_kind,
        facility_label,
        at_home,
        home_work_level: altar_lv as i32,
        sect_hall_level: hall_lv,
        sect_hall_success_pts: hall_pts,
        home_work_success_pts: altar_bonus_net,
        kiln_active: false,
        kiln_complete: false,
        kiln_fee_lt: 0.0,
        kiln_fuel_mult: 1.0,
        kiln_divider_pts: 0.0,
        kiln_alchemy_rho_bonus: 0.0,
        kiln_grade_heat_bonus: 0.0,
        fire_fuel_cut_pct: 0.0,
        water_ink_cut_pct: water_ink_cut_pct(gd, thuy_p, altar_lv, tal_ink_pct),
        kim_purity: kim_p,
        hoa_purity: hoa_p,
        thuy_purity: thuy_p,
        than_hon,
        ngo_tinh,
        khi_van,
        focus_remaining_pct: focus_rem,
        skill_level: skill_lv as i32,
        skill_max_level: max_lv as i32,
        skill_xp,
        skill_next_xp,
        has_forge_scarred: has_fs,
        has_calligrapher: has_cal,
        p_crit_pct: p_crit * 100.0,
    };

    let list_f = |k: &str, idx: usize, def: f64| -> f64 {
        cfg.get(k)
            .and_then(DataVal::as_list)
            .and_then(|l| l.get(idx).or_else(|| l.last()))
            .and_then(DataVal::as_f64)
            .unwrap_or(def)
    };
    let realm_idx = person.map_or(0_i64, |p| p.realm_index.max(0));
    let mut first_draw_odds: Option<f64> = None;
    for pat in patterns.iter_mut() {
        if pat.is_phu_bao {
            continue;
        }
        let Some(tdef) = gd.crafting_talismans.talismans.get_by_key(&pat.pattern_id) else {
            continue;
        };
        let eval_tier = if pat.is_scaled {
            realm_idx.clamp(0, i64::from(pat.max_tier))
        } else {
            i64::from(pat.tier)
        };
        let tidx = eval_tier.clamp(0, 4) as usize;
        let elem_p =
            crate::ticker::turn_verbs::talisman_inputs::element_match_purity(gd, &lc, &pat.element);
        let odds = talisman_odds_gd(
            gd,
            &TalismanOddsInput {
                template_id: &pat.pattern_id,
                tier: eval_tier,
                is_phu_bao: false,
                skill_lv,
                than_hon,
                thuy_purity: thuy_p,
                elem_match_purity: elem_p,
                altar_level_eff: altar_lv,
                talisman_success_total: tal_succ,
                seat_hall_success: hall_pts,
            },
        )
        .map_or(50.0, |b| b.total);
        if first_draw_odds.is_none() {
            first_draw_odds = Some(odds);
        }
        let y_base = tdef
            .fields
            .get("yield_base")
            .and_then(DataVal::as_i64)
            .unwrap_or(1)
            .max(1) as u32;
        let allow_bonus = tdef
            .fields
            .get("allow_bonus_yield")
            .and_then(DataVal::as_bool)
            .unwrap_or(true);
        let unit_v = talisman_tier_value_gd(gd, &pat.pattern_id, eval_tier, false).unwrap_or(1);
        let ink = ink_cost_full(
            gd,
            unit_v,
            thuy_p,
            altar_lv,
            false,
            f64::from(y_base),
            tal_ink_pct,
        ) as f64;
        let fail_refund = if has_cal && ink > 1.0 {
            (ink * callig_refund).floor().min(ink - 1.0).max(0.0)
        } else {
            0.0
        };
        let v_mat = list_f(
            "V_mat_talisman",
            tidx,
            [10.0, 55.0, 300.0, 1600.0, 9000.0][tidx],
        );
        let min_r = list_f("min_rarity", tidx, [1.0, 2.0, 3.0, 4.0, 4.0][tidx]).round() as i32;
        let xp_ok = tdef
            .fields
            .get("xp_override")
            .and_then(DataVal::as_f64)
            .unwrap_or_else(|| list_f("xp_base", tidx, [25.0, 50.0, 100.0, 180.0, 280.0][tidx]));
        let exp_yield = if allow_bonus {
            f64::from(y_base) + f64::from(u8::from(has_cal)) + p_altar + p_crit
        } else {
            f64::from(y_base)
        };
        pat.draw_odds_pct = Some(odds);
        pat.ink_cost_lt = Some(ink);
        pat.ink_fail_refund_lt = Some(fail_refund);
        pat.v_mat_req = Some(v_mat);
        pat.min_rarity = Some(min_r);
        pat.yield_base = Some(y_base);
        pat.expected_yield = Some(exp_yield);
        pat.xp_success = Some(xp_ok);
        pat.xp_fail = Some((xp_ok * fail_frac + 0.5).floor());
    }

    // Build authoritative per-tier Phù Bảo sealing quotes (tiers 2..=4).
    let pb = cfg.get("phu_bao");
    let pb_f = |k: &str, d: f64| pb.and_then(|c| c.get(k)?.as_f64()).unwrap_or(d);
    let min_realm = pb_f("min_realm", 2.0) as i64;
    let pb_min_lv = pb_f("min_level", 5.0) as i64;
    let charges = pb_f("charges", 3.0).max(1.0);
    let uses_per_fight = pb_f("uses_per_fight", 1.0).max(1.0) as u32;
    let mat_mult = pb_f("mat_mult", 4.0);
    let pb_base_val = pb_f("base_value", 60.0);
    let pb_xp_mult = cfg
        .get("phu_bao_xp_mult")
        .and_then(DataVal::as_f64)
        .unwrap_or(1.5);
    let ex_list = pb.and_then(|c| c.get("exhaustion_seasons")?.as_list());
    let ex_ok = ex_list.and_then(|l| l.first()?.as_i64()).unwrap_or(4) as i32;
    let ex_fail = ex_list.and_then(|l| l.get(1)?.as_i64()).unwrap_or(2) as i32;
    let ex_pen = pb_f("exhaustion_cultivation_speed_pct", -30.0);
    let c_pb_min = pb_f("c_pb_min", 3.0);
    let c_pb_max = pb_f("c_pb_max", 4.5);
    let l4_raw = (skill_lv.max(0) as f64) * pb_f("sealer_l4_per_level", 2.0)
        + tal_power.max(0.0) * pb_f("sealer_l4_per_tp", 0.25);
    let sealed_l4_pts = if l4_raw <= 0.0 {
        0
    } else {
        round_half_up(
            pb_f("sealer_l4_asym", 40.0) * l4_raw
                / (l4_raw + pb_f("sealer_l4_half_k", 28.0).max(1e-6)),
        )
        .max(0) as i32
    };
    let sample_art = sealable_arts
        .first()
        .map(|a| a.id.as_str())
        .or_else(|| {
            gd.combat_arts
                .iter()
                .find(|(_, _, a)| sim_rules::crafting::talismans::is_sealable_art(a).is_ok())
                .map(|(_, k, _)| k)
        })
        .unwrap_or("");
    let balance = db.ledger.balance(&Holder::Player);
    let exhausted = person.is_some_and(|p| p.sealing_exhaustion_seasons > 0);
    let has_job = person.is_some_and(|p| {
        p.sealing_job
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty())
            || p.extras
                .get("multi_job")
                .and_then(Value::as_object)
                .is_some_and(|m| !m.is_empty())
    });
    let mut pb_quotes = Vec::with_capacity(3);
    for t in (min_realm.clamp(0, 4) as usize)..=4 {
        let off = t.saturating_sub(min_realm.max(0) as usize);
        let seasons = pb
            .and_then(|c| c.get("seasons")?.as_list())
            .and_then(|l| l.get(off).or_else(|| l.last())?.as_i64())
            .unwrap_or(2 + off as i64)
            .max(1) as u32;
        let base_m_pb = pb
            .and_then(|c| c.get("base_M")?.as_list())
            .and_then(|l| l.get(off).or_else(|| l.last())?.as_f64())
            .unwrap_or([45.0, 62.0, 80.0][off.min(2)]);
        let scale = list_f(
            "talisman_value_scale",
            t,
            [1.0, 6.0, 35.0, 200.0, 1200.0][t],
        );
        let unit_val = round_half_up(pb_base_val * scale).max(1);
        let appraised = (unit_val as f64) * charges;
        let ink_escrow = ink_cost_full(gd, unit_val, 0.0, 0, true, charges, 0.0).max(1) as f64;
        let fail_refund = if has_cal && ink_escrow > 1.0 {
            (ink_escrow * callig_refund)
                .floor()
                .min(ink_escrow - 1.0)
                .max(0.0)
        } else {
            0.0
        };
        let v_mat_base = list_f("V_mat_talisman", t, [10.0, 55.0, 300.0, 1600.0, 9000.0][t]);
        let v_mat_req = round_half_up(v_mat_base * mat_mult).max(1) as f64;
        let min_r = list_f("min_rarity", t, [1.0, 2.0, 3.0, 4.0, 4.0][t]).round() as i32;
        let tier_min_lv =
            list_f("min_level_by_tier", t, [0.0, 2.0, 4.0, 6.0, 8.0][t]).round() as i64;
        let req_lv = pb_min_lv.max(tier_min_lv);
        let base_odds = if !sample_art.is_empty() {
            talisman_odds_gd(
                gd,
                &TalismanOddsInput {
                    template_id: sample_art,
                    tier: t as i64,
                    is_phu_bao: true,
                    skill_lv,
                    than_hon,
                    thuy_purity: thuy_p,
                    elem_match_purity: 0.0,
                    altar_level_eff: altar_lv,
                    talisman_success_total: tal_succ,
                    seat_hall_success: hall_pts,
                },
            )
            .map_or(50.0, |b| b.total)
        } else {
            50.0
        };
        let xp_base = list_f("xp_base", t, [25.0, 50.0, 100.0, 180.0, 280.0][t]);
        let xp_ok = xp_base * pb_xp_mult;
        let xp_fail = xp_ok * fail_frac;
        let realm_ok = realm_idx >= t as i64 && realm_idx >= min_realm;
        let want_t = format!("phu_bao_t{t}");
        let alt_t = format!("pb_t{t}");
        let pattern_known = person.is_some_and(|p| {
            p.known_talisman_patterns.iter().any(|v| {
                v.as_str()
                    .is_some_and(|s| s == want_t || s == alt_t || s == "phu_bao")
            })
        });
        let skill_ok = skill_lv >= req_lv;
        let stones_ok = balance + 1e-9 >= ink_escrow;
        let can_seal = realm_ok
            && pattern_known
            && skill_ok
            && stones_ok
            && !exhausted
            && !has_job
            && !sealable_arts.is_empty();
        pb_quotes.push(PhuBaoTierQuoteDto {
            tier: t as u32,
            seasons,
            max_charges: charges as u32,
            uses_per_fight,
            v_mat_req,
            min_rarity: min_r,
            appraised_value_lt: appraised,
            ink_escrow_lt: ink_escrow,
            ink_fail_refund_lt: fail_refund,
            base_odds_pct: base_odds,
            base_m_pb,
            sealed_l4_pts,
            c_pb_min,
            c_pb_max,
            min_skill_level: req_lv as i32,
            xp_success: xp_ok,
            xp_fail,
            exhaustion_success_seasons: ex_ok,
            exhaustion_fail_seasons: ex_fail,
            exhaustion_cult_penalty_pct: ex_pen,
            realm_ok,
            pattern_known,
            skill_ok,
            stones_ok,
            can_seal,
        });
    }
    let draw_base_odds = first_draw_odds.unwrap_or(50.0);
    (venue, pb_quotes, draw_base_odds, focus_rem)
}
