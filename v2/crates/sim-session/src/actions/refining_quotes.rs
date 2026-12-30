//! Kiln fee quoting, debiting, commission seat checks, refiner stats, grade/affix, and stat helpers.

use serde_json::Value;
use sim_api::Reply;
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, SectId, gmath};
use sim_data::{DataVal, GameData, NamedItemDef, PersonRecord};
use sim_rules::character::stat_sheet::StatSheet;
use sim_rules::crafting::refinery::{
    KilnQuote, OP_NAMED, RefineRequest, grade_power_mult, grade_power_mults_from_gd,
    quote_gp_kiln_strict, recipe_quote_gd, required_min_level, tier_value_scales_from_gd,
};
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};
use sim_world::provinces::great_projects::paying_sect;
use sim_world::provinces::{
    check_gp_access, compute_gp_use_fee, effective_stage, is_gp_complete_active,
};

use crate::actions::{ActionCtx, err, item_template_id};

pub(super) const ELEMENT_TIE_ORDER: &[&str] = &["kim", "moc", "thuy", "hoa", "tho"];

/// Resolved local Great Project `dan_lo` Master Kiln bonuses from `great_projects.json`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub(crate) struct DanLoTerms {
    pub(crate) complete: bool,
    pub(crate) fee: i64,
    pub(crate) fuel_mult: f64,
    pub(crate) craft_divider_pts: f64,
    pub(crate) alchemy_rho_bonus: f64,
    pub(crate) grade_heat_bonus: f64,
    pub(crate) unbound_fuel_cut_bonus: f64,
    pub(crate) holding_sect: Option<SectId>,
}

/// Builds a full [`StatSheet`] for `p` using session graphs.
pub(super) fn build_sheet_for(ctx: &ActionCtx<'_>, gd: &GameData, p: &PersonRecord) -> StatSheet {
    crate::views::fight::fight_compile::build_full_sheet(
        p,
        ctx.db,
        gd,
        crate::views::fight::fight_compile::CompileGraphs {
            dao_graph: ctx.dao_graph,
            mastery_idx: ctx.mastery_idx,
            way_catalog: ctx.way_catalog,
            ..crate::views::fight::fight_compile::CompileGraphs::default()
        },
    )
}

/// Resolves active local `dan_lo` Master Kiln terms from `(db, gd, pid)` (`IC-W14-M2-06`,
/// `RC14-5A-16`, `RC-W6AR6-06`).
pub(crate) fn active_dan_lo_terms_from_db(
    db: &sim_state::WorldDb,
    gd: Option<&sim_data::GameData>,
    pid: PersonId,
) -> Option<DanLoTerms> {
    let loc_id = db.people.get(pid)?.location_id.as_deref().unwrap_or("");
    if loc_id.is_empty() {
        return None;
    }
    let rec = db.great_projects.get(loc_id)?;
    if rec.kind != "dan_lo" {
        return None;
    }
    // RC15-5A-43: any standing stage grants the seat divider; the perk needs a complete furnace.
    let eff_stage = effective_stage(rec).min(rec.stage - rec.damaged_stage.max(0));
    if eff_stage <= 0 {
        return None;
    }
    let complete = is_gp_complete_active(rec);
    let access_ok = if complete {
        check_gp_access(db, rec, pid).is_ok()
    } else {
        // `check_gp_access` refuses unfinished monuments outright, so evaluate its owner,
        // openness, and standing rules against a completed copy.
        let mut finished = rec.clone();
        finished.stage = i64::from(i32::MAX);
        finished.damaged_stage = 0;
        finished.standing_state = "intact".to_owned();
        check_gp_access(db, &finished, pid).is_ok()
    };
    if !access_ok {
        return None;
    }
    let fee = compute_gp_use_fee(db, gd, rec, pid).max(0);
    let holding_sect = paying_sect(db, rec);
    let r_eff = rec.refinement.max(0) as f64;
    let eff_n = 1.0 + r_eff;
    let kd = gd.and_then(|d| d.great_projects.kinds.get_by_key("dan_lo"));
    let perk = kd.and_then(|k| k.perk.as_map());
    let per_stage = kd
        .and_then(|k| k.fields.get("per_stage"))
        .and_then(DataVal::as_map);
    let fuel_floor = perk
        .and_then(|p| p.get("fuel_floor"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.70)
        .clamp(0.1, 1.0);
    let fuel_c = perk
        .and_then(|p| p.get("fuel_c"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25)
        .max(0.0);
    let fuel_mult = rec
        .extras
        .get("fuel_mult")
        .and_then(Value::as_f64)
        .unwrap_or_else(|| fuel_floor + (1.0 - fuel_floor) / (1.0 + fuel_c * eff_n))
        .clamp(fuel_floor, 1.0);
    let seat_div = per_stage
        .and_then(|ps| ps.get("seat_craft_divider"))
        .and_then(DataVal::as_f64)
        .unwrap_or(4.0);
    let a_cap = |mk: &str, md: f64, ck: &str, cd: f64| -> f64 {
        let m = perk
            .and_then(|p| p.get(mk))
            .and_then(DataVal::as_f64)
            .unwrap_or(md);
        let c = perk
            .and_then(|p| p.get(ck))
            .and_then(DataVal::as_f64)
            .unwrap_or(cd);
        let z = c * eff_n;
        if m <= 0.0 || z <= 0.0 {
            0.0
        } else {
            m * z / (1.0 + z)
        }
    };
    let perk_or_zero = |v: f64| if complete { v } else { 0.0 };
    Some(DanLoTerms {
        complete,
        fee,
        fuel_mult: if complete { fuel_mult } else { 1.0 },
        craft_divider_pts: seat_div * (eff_stage as f64 + gmath::ln(1.0 + r_eff)),
        alchemy_rho_bonus: perk_or_zero(a_cap("alchemy_rho_m", 0.05, "alchemy_rho_c", 0.5)),
        grade_heat_bonus: perk_or_zero(a_cap("grade_heat_m", 0.08, "grade_heat_c", 0.5)),
        unbound_fuel_cut_bonus: perk_or_zero(a_cap(
            "unbound_fuel_cut_m",
            0.12,
            "unbound_fuel_cut_c",
            0.5,
        )),
        holding_sect,
    })
}

/// Resolves active local `dan_lo` Master Kiln terms via M2 SSOT (`IC-W14-M2-06`, `RC14-5A-16`).
pub(crate) fn active_dan_lo_terms(pid: PersonId, ctx: &ActionCtx<'_>) -> Option<DanLoTerms> {
    active_dan_lo_terms_from_db(ctx.db, ctx.game_data, pid)
}

/// Parameters for constructing a [`RefineRequest`].
pub(super) struct RefineReqInput<'a> {
    pub(super) op: &'a str,
    pub(super) base_id: &'a str,
    pub(super) tier_idx: usize,
    pub(super) from_tier: usize,
    pub(super) grade: usize,
    pub(super) bound: bool,
    pub(super) locked: bool,
    pub(super) rho: f64,
    pub(super) avg_rarity: f64,
    pub(super) furn_lv: i64,
}

/// Constructs a populated [`RefineRequest`] from refiner stats and op parameters.
pub(super) fn make_refine_req(
    gd: Option<&GameData>,
    info: &RefinerInfo,
    inp: &RefineReqInput<'_>,
) -> RefineRequest {
    RefineRequest {
        op: inp.op.to_owned(),
        base_id: inp.base_id.to_owned(),
        base_value: gd.map_or(20.0, |d| artifact_base_value(d, inp.base_id)),
        tier: inp.tier_idx.min(4),
        from_tier: inp.from_tier.min(3),
        grade: inp.grade.min(4),
        bound: inp.bound,
        locked: inp.locked,
        rho: inp.rho,
        avg_rarity: inp.avg_rarity,
        skill_level: info.skill_lv,
        hoa_purity: info.hoa,
        kim_purity: info.kim,
        ngo_tinh: info.ngo,
        furnace_level_eff: inp.furn_lv,
        refining_success: info.ref_bonus,
        refine_grade_chance: info.rgc,
        forge_scarred: info.forge_scarred,
        tier_value_scales: gd.map_or([1.0, 8.0, 60.0, 400.0, 3000.0], tier_value_scales_from_gd),
        grade_power_mults: gd.map_or([1.0, 1.3, 1.7, 2.2], grade_power_mults_from_gd),
        ..RefineRequest::default()
    }
}

/// Evaluates canonical odds & strict kiln quote for a [`RefineRequest`] (`RC14-5A-42`):
/// `fuel_mult` applies only to bound forging/ops; unbound custom forging applies
/// `unbound_fuel_cut_bonus` strictly inside the 40% `fuel_cut_asym` cap.
pub(super) fn quote_refine_req(
    pid: PersonId,
    req: &mut RefineRequest,
    ctx: &ActionCtx<'_>,
) -> (f64, KilnQuote, f64) {
    let purse_lt = ctx.db.ledger.balance(&ctx.holder_of(pid)).floor().max(0.0) as i64;
    req.purse_lt = purse_lt;
    let dl = active_dan_lo_terms(pid, ctx);
    if let Some(d) = dl {
        req.gp_active = true;
        req.gp_fee = d.fee;
        req.gp_fuel_mult = d.fuel_mult;
        req.gp_grade_heat_bonus = d.grade_heat_bonus;
        req.gp_unbound_raw_bonus = d.unbound_fuel_cut_bonus;
        req.gp_craft_divider_pts = d.craft_divider_pts;
    } else {
        req.gp_active = false;
        req.gp_fee = 0;
        req.gp_fuel_mult = 1.0;
        req.gp_grade_heat_bonus = 0.0;
        req.gp_unbound_raw_bonus = 0.0;
        req.gp_craft_divider_pts = 0.0;
    }
    if let Some(gd) = ctx.game_data {
        let (odds_bd, quote) = recipe_quote_gd(gd, req);
        let heat_b = if quote.use_gp_kiln {
            dl.map_or(0.0, |d| d.grade_heat_bonus)
        } else {
            0.0
        };
        return (odds_bd.total, quote, heat_b);
    }
    let fb = 40_i64 * (req.tier as i64 + 1);
    let q = quote_gp_kiln_strict(purse_lt, false, 0, fb, fb);
    let od = (55.0 + req.skill_level as f64 * 4.0 + (req.ngo_tinh - 45.0) * 0.6).clamp(20.0, 95.0);
    (od, q, 0.0)
}

/// Atomically debits fuel (burned) and `dan_lo` GP fee (transferred to holding sect treasury,
/// never burned — `RC14-5A-16`).
pub(crate) fn debit_kiln_quote(
    pid: PersonId,
    quote: KilnQuote,
    cause_tag: &str,
    ctx: &mut ActionCtx<'_>,
) -> Option<Reply> {
    if !quote.ok {
        return Some(err(
            "insufficient_stones",
            format!(
                "Need {} LT (fuel {} + kiln fee {}).",
                quote.total_lt, quote.fuel, quote.gp_fee
            ),
        ));
    }
    let holder = ctx.holder_of(pid);
    let fuel_need = quote.fuel.max(0);
    let fee_need = if quote.use_gp_kiln {
        quote.gp_fee.max(0)
    } else {
        0
    };
    let holding_sect = if fee_need > 0 {
        active_dan_lo_terms(pid, ctx).and_then(|d| d.holding_sect)
    } else {
        None
    };
    let total_need = fuel_need.saturating_add(fee_need);
    if total_need > 0 && ctx.db.ledger.balance(&holder) + 1e-9 < (total_need as f64) {
        return Some(err(
            "insufficient_stones",
            format!("Need {total_need} LT (fuel {fuel_need} + kiln fee {fee_need})."),
        ));
    }
    if fuel_need > 0
        && let Err(e) = ctx.db.ledger.burn(
            &holder,
            fuel_need as f64,
            &MoneyCause::Custom(cause_tag.to_owned()),
        )
    {
        return Some(err("insufficient_stones", e.to_string()));
    }
    let fee_result = match holding_sect {
        _ if fee_need <= 0 => Ok(()),
        Some(sid) => ctx
            .db
            .ledger
            .transfer(
                &holder,
                &Holder::Sect(sid),
                fee_need as f64,
                &MoneyCause::Moved("great_project_fee".to_owned()),
            )
            .map(|_| ()),
        // RC15-5A-31: an unheld furnace still charges its quoted fee.
        None => ctx
            .db
            .ledger
            .burn(
                &holder,
                fee_need as f64,
                &MoneyCause::Custom("dan_lo_fee".to_owned()),
            )
            .map(|_| ()),
    };
    if let Err(e) = fee_result {
        if fuel_need > 0 {
            let _ = ctx.db.ledger.mint(
                &holder,
                fuel_need as f64,
                &MoneyCause::Custom(format!("{cause_tag}_rollback")),
            );
        }
        return Some(err("insufficient_stones", e.to_string()));
    }
    None
}

/// Value-weighted average rarity (`rarity_val_sum / v_struct`, `refinery.gd:1032`, `RC14-5A-56`).
pub(super) fn weighted_avg_rarity(mats: &[(ItemId, f64, f64)]) -> f64 {
    let (mut r_sum, mut v_sum) = (0.0_f64, 0.0_f64);
    for &(_, rar, val) in mats {
        let v = val.max(0.0);
        v_sum += v;
        r_sum += v * rar;
    }
    if v_sum > 0.0 { r_sum / v_sum } else { 0.0 }
}

pub(super) fn artifact_base_def<'a>(gd: &'a GameData, base_id: &str) -> Option<&'a DataVal> {
    (!base_id.is_empty())
        .then(|| {
            gd.items_artifacts
                .bases
                .iter()
                .find(|b| b.get("id").and_then(DataVal::as_str) == Some(base_id))
        })
        .flatten()
}

pub(super) fn artifact_base_value(gd: &GameData, base_id: &str) -> f64 {
    artifact_base_def(gd, base_id)
        .and_then(|b| {
            b.get("base_value")
                .or_else(|| b.get("value"))
                .and_then(DataVal::as_f64)
        })
        .unwrap_or(20.0)
}

pub(super) fn artifact_base_roles(gd: &GameData, base_id: &str) -> Vec<String> {
    artifact_base_def(gd, base_id)
        .and_then(|b| b.get("roles").and_then(DataVal::as_list))
        .map(|l| {
            l.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

/// Computes canonical `(attack, defense, value)` matching `item_factory.gd` Formula D.
pub(super) fn artifact_stats_and_value(
    gd: &GameData,
    base_id: &str,
    tier_idx: usize,
    grade: usize,
) -> (f64, f64, f64) {
    let base = artifact_base_def(gd, base_id);
    let base_atk = base
        .and_then(|b| b.get("attack").and_then(DataVal::as_f64))
        .unwrap_or(0.0);
    let base_def = base
        .and_then(|b| b.get("defense").and_then(DataVal::as_f64))
        .unwrap_or(0.0);
    let base_val = base
        .and_then(|b| {
            b.get("base_value")
                .or_else(|| b.get("value"))
                .and_then(DataVal::as_f64)
        })
        .unwrap_or(20.0);
    const DEF_POW: [f64; 5] = [1.0, 10.0, 100.0, 1000.0, 10_000.0];
    const DEF_VAL: [f64; 5] = [1.0, 1.35, 1.9, 2.8, 4.0];
    let t = tier_idx.min(4);
    let pow_sc = gd
        .items_artifacts
        .tiers
        .get(t)
        .and_then(|td| td.get("power_scale").and_then(DataVal::as_f64))
        .unwrap_or(DEF_POW[t]);
    let val_sc = tier_value_scales_from_gd(gd)[t];
    let g_mults = grade_power_mults_from_gd(gd);
    let pow_m = grade_power_mult(gd, &g_mults, grade);
    let val_m = gd
        .items_artifacts
        .grades
        .get(grade)
        .or_else(|| gd.items_artifacts.grades.last())
        .and_then(|g| g.get("value_mult").and_then(DataVal::as_f64))
        .unwrap_or(DEF_VAL[grade.min(4)]);
    let scale = pow_m * pow_sc;
    let value = gmath::floori(base_val * val_m * val_sc + 0.5).max(1) as f64;
    (base_atk * scale, base_def * scale, value)
}

pub(crate) fn is_named_unique(gd: &GameData, ndef: &NamedItemDef) -> bool {
    if ndef.unique {
        return true;
    }
    let off = gd
        .items_artifacts
        .named
        .get("rarity_offset")
        .and_then(DataVal::as_i64)
        .unwrap_or(1);
    let min_u = gd
        .items_artifacts
        .named
        .get("unique_rarity_min")
        .and_then(DataVal::as_i64)
        .unwrap_or(5);
    i64::from(ndef.grade) + off >= min_u
}

pub(crate) fn is_craftable_named(gd: &GameData, ndef: &NamedItemDef) -> bool {
    !is_named_unique(gd, ndef) && ndef.sources.iter().any(|s| s.as_str() == Some("craft"))
}

pub(crate) fn person_has_trait_hook(
    gd: Option<&GameData>,
    p: &PersonRecord,
    trait_id: &str,
    hook: &str,
) -> bool {
    for (tid, _) in sim_rules::character::traits::held_traits(p) {
        if tid == trait_id {
            return true;
        }
        if let Some(d) = gd
            && let Some(td) = d.traits.get_by_key(&tid)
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

/// Effective level of the layer-1 home work `work_id` owned by `pid` (`IC-W15-M3-INT-02`,
/// `RC15-5A-14`, `CaveAbode.eff_level`): `0` unless `pid` stands at home, the work entry in
/// `qi.layer1[pid][work_id]` is not `left`, and neither `work_id` nor `w:{work_id}` is listed
/// as dormant (`qi.abode.dormant`, or the person-level `dormant_works` fallback).
pub(crate) fn home_work_eff_level(db: &WorldDb, pid: PersonId, work_id: &str) -> i64 {
    let Some(p) = db.people.get(pid) else {
        return 0;
    };
    let Some(home) = p
        .home_id
        .as_deref()
        .filter(|h| !h.is_empty() && p.location_id.as_deref() == Some(*h))
    else {
        return 0;
    };
    let Some(qi) = parse_prefixed_id::<PlaceId>("l", home)
        .and_then(|lid| db.places.get(lid))
        .and_then(|pl| pl.qi.as_ref())
    else {
        return 0;
    };
    let pid_str = pid.to_string();
    if sim_world::provinces::is_layer1_work_dormant(
        Some(qi),
        &pid_str,
        p.extras.get("dormant_works"),
        work_id,
    ) {
        return 0;
    }
    qi.get("layer1")
        .and_then(|l1| l1.get(&pid_str))
        .and_then(|m| m.get(work_id))
        .filter(|e| e.get("left").and_then(Value::as_bool) != Some(true))
        .and_then(|e| e.get("level").and_then(Value::as_i64))
        .unwrap_or(0)
        .max(0)
}

/// Effective home Earth-Fire Furnace level (`RC14-5A-47`, `RC15-5A-14`): only the layer-1
/// `earth_fire_furnace` work counts (the `dia_hoa_dan` formation is an alchemy formation).
pub(super) fn furnace_level_for(ctx: &ActionCtx<'_>, pid: PersonId) -> i64 {
    home_work_eff_level(ctx.db, pid, "earth_fire_furnace")
}

/// Full refiner stats snapshot evaluated once from `StatSheet` (`RC14-5A-50`).
#[derive(Debug, Clone, Copy)]
pub(super) struct RefinerInfo {
    pub(super) realm_idx: i64,
    pub(super) skill_lv: i64,
    pub(super) hoa: f64,
    pub(super) kim: f64,
    pub(super) ngo: f64,
    pub(super) rgc: f64,
    pub(super) khi_van: f64,
    pub(super) ref_bonus: f64,
    pub(super) forge_scarred: bool,
    pub(super) heavens_craft: bool,
}

pub(super) fn refiner_info(ctx: &ActionCtx<'_>, pid: PersonId) -> RefinerInfo {
    let Some(p) = ctx.db.people.get(pid) else {
        return RefinerInfo {
            realm_idx: 0,
            skill_lv: 0,
            hoa: 0.0,
            kim: 0.0,
            ngo: 50.0,
            rgc: 0.0,
            khi_van: 50.0,
            ref_bonus: 0.0,
            forge_scarred: false,
            heavens_craft: false,
        };
    };
    let sk_key = ctx
        .game_data
        .and_then(|gd| gd.crafting_refining.config.get("skill"))
        .and_then(DataVal::as_str)
        .unwrap_or("luyen_khi");
    let skill_lv = p
        .skills
        .as_ref()
        .and_then(|m| m.get(sk_key))
        .map_or(0, |s| s.level);
    // RC15-5A-42: canonical root purity (elements, variants, and tempered road).
    let lc = sim_rules::character::linh_can::LinhCan::from_person(p);
    let (hoa, kim) = (lc.purity("hoa"), lc.purity("kim"));
    let (ngo, rgc, khi_van, ref_bonus, forge_scarred, heavens_craft) = match ctx.game_data {
        Some(gd) => {
            let sh = build_sheet_for(ctx, gd, p);
            (
                sh.effective("ngo_tinh", p).max(0.0),
                sh.total("refine_grade_chance"),
                sh.effective("khi_van", p).max(0.0),
                sh.total("refining_success"),
                person_has_trait_hook(Some(gd), p, "forge_scarred", "craft:refining"),
                sh.has_held_effect("Heaven's Craftsmanship"),
            )
        }
        None => (
            p.thien_phu.as_ref().map_or(50.0, |tp| tp.ngo_tinh),
            0.0,
            p.thien_phu.as_ref().map_or(50.0, |tp| tp.khi_van),
            0.0,
            false,
            false,
        ),
    };
    RefinerInfo {
        realm_idx: p.realm_index.max(0),
        skill_lv: skill_lv.max(0),
        hoa,
        kim,
        ngo,
        rgc,
        khi_van,
        ref_bonus,
        forge_scarred,
        heavens_craft,
    }
}

pub(super) fn required_khi_dao_level(
    gd: Option<&GameData>,
    tier_idx: usize,
    op: &str,
    grade: usize,
) -> i64 {
    gd.map_or(
        (tier_idx as i64 * 2) + if op == OP_NAMED { grade as i64 } else { 0 },
        |d| required_min_level(d, tier_idx, op, grade),
    )
}

/// Resolves the forged element and per-affix weights (`refinery.gd` F4). `element_override` is the
/// existing item's own element on temper/elevate (`RC15-5A-44`); fresh forging passes `None` and
/// takes the dominant material element.
pub(super) fn resolve_custom_element_and_weights(
    ctx: &ActionCtx<'_>,
    gd: &GameData,
    base_id: &str,
    mats: &[(ItemId, f64, f64)],
    element_override: Option<&str>,
) -> (String, OrdMap<String, f64>) {
    let mut elem_vals: std::collections::BTreeMap<String, f64> = std::collections::BTreeMap::new();
    let mut kind_vals: std::collections::BTreeMap<String, f64> = std::collections::BTreeMap::new();
    let mut entries: Vec<(String, String, f64)> = Vec::with_capacity(mats.len());
    let mut v_struct = 0.0_f64;
    for &(iid, _, val) in mats {
        let Some(it) = ctx.db.items.get(iid) else {
            continue;
        };
        let mdef = gd.items_materials.get_by_key(item_template_id(it));
        let el = it
            .element
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| mdef.map(|m| m.element.as_str()).filter(|s| !s.is_empty()))
            .unwrap_or("")
            .to_owned();
        let rk = mdef
            .map(|m| m.resource_kind.as_str())
            .filter(|s| !s.is_empty())
            .or(it.kind.as_deref())
            .unwrap_or("ore")
            .to_owned();
        let v = val.max(1.0);
        v_struct += v;
        if !el.is_empty() {
            *elem_vals.entry(el.clone()).or_insert(0.0) += v;
        }
        *kind_vals.entry(rk.clone()).or_insert(0.0) += v;
        entries.push((el, rk, v));
    }
    let (mut chosen_el, mut best_v) = (String::new(), 0.0_f64);
    for &e in ELEMENT_TIE_ORDER {
        let v = elem_vals.get(e).copied().unwrap_or(0.0);
        if v > best_v {
            best_v = v;
            chosen_el = e.to_owned();
        }
    }
    if let Some(own) = element_override {
        chosen_el = own.to_owned();
    }
    let bias_k = gd
        .crafting_refining
        .config
        .get("affix_bias_k")
        .and_then(DataVal::as_f64)
        .unwrap_or(2.0);
    let share_min = gd
        .crafting_refining
        .config
        .get("affix_elem_share_min")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let el_aff = gd
        .crafting_refining
        .config
        .get("f4_element_affixes")
        .and_then(DataVal::as_map);
    let kind_aff = gd
        .crafting_refining
        .config
        .get("f4_kind_affixes")
        .and_then(DataVal::as_map);
    let roles = artifact_base_roles(gd, base_id);
    let mut weights = OrdMap::new();
    for aff in &gd.items_artifacts.affixes {
        let Some(aid) = aff.get("id").and_then(DataVal::as_str) else {
            continue;
        };
        let excl = aff
            .get("exclude_roles")
            .and_then(DataVal::as_list)
            .is_some_and(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .any(|ex| roles.iter().any(|r| r == ex))
            });
        let el_b = aff
            .get("element_bound")
            .and_then(DataVal::as_bool)
            .unwrap_or(false);
        if excl || (el_b && chosen_el.is_empty()) {
            weights.insert(aid.to_owned(), 0.0);
            continue;
        }
        let base_w = aff.get("weight").and_then(DataVal::as_f64).unwrap_or(1.0);
        let mut match_val = 0.0_f64;
        if v_struct > 0.0 {
            for (el, rk, v) in &entries {
                let matched = if aid == "nguyen_to" {
                    !chosen_el.is_empty() && el == &chosen_el
                } else {
                    let el_ok = !el.is_empty()
                        && elem_vals.get(el).copied().unwrap_or(0.0) / v_struct + 1e-9 >= share_min
                        && el_aff
                            .and_then(|m| m.get(el))
                            .and_then(DataVal::as_list)
                            .is_some_and(|l| l.iter().any(|x| x.as_str() == Some(aid)));
                    let rk_ok = kind_vals.get(rk).copied().unwrap_or(0.0) / v_struct + 1e-9
                        >= share_min
                        && kind_aff
                            .and_then(|m| m.get(rk))
                            .and_then(DataVal::as_list)
                            .is_some_and(|l| l.iter().any(|x| x.as_str() == Some(aid)));
                    el_ok || rk_ok
                };
                if matched {
                    match_val += *v;
                }
            }
        }
        let share = if v_struct > 0.0 {
            (match_val / v_struct).clamp(0.0, 1.0)
        } else {
            0.0
        };
        weights.insert(aid.to_owned(), base_w * (1.0 + bias_k * share));
    }
    (chosen_el, weights)
}

/// Grants crafting skill XP with oracle quadratic rollover `xp_per_lv * (level + 1)`
/// and max-level zeroing (`character.gd:360-367`, `RC16-5A-12`).
pub fn add_skill_xp(
    p: &mut PersonRecord,
    skill_key: &str,
    amount: f64,
    xp_per_lv: f64,
    max_lv: i64,
) {
    if amount <= 0.0 || !amount.is_finite() {
        return;
    }
    let sk_map = p.skills.get_or_insert_with(OrdMap::new);
    if !sk_map.contains_key(skill_key) {
        sk_map.insert(
            skill_key.to_owned(),
            sim_data::records_entities::SkillEntryRecord { level: 0, xp: 0.0 },
        );
    }
    if let Some(entry) = sk_map.get_mut(skill_key) {
        if entry.level >= max_lv {
            entry.xp = 0.0;
            return;
        }
        entry.xp += amount;
        let base = xp_per_lv.max(1.0);
        while entry.level < max_lv {
            let req = base * ((entry.level + 1) as f64);
            if entry.xp + 1e-6 < req {
                break;
            }
            entry.xp = (entry.xp - req).max(0.0);
            entry.level += 1;
        }
        if entry.level >= max_lv {
            entry.xp = 0.0;
        }
    }
}
