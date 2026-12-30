//! Refining, forging, multi-step kiln, and talisman / Phù Bảo workshop operations.

use serde_json::Value;
use sim_api::Reply;
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, GameData, ItemRecord};
use sim_rules::crafting::refinery::{OP_CUSTOM, OP_NAMED, required_v_struct};

use crate::actions::{ActionCtx, err};
use crate::views::resolve_person_id;

#[path = "refining_commission.rs"]
mod refining_commission;
#[path = "refining_outcomes.rs"]
pub(crate) mod refining_outcomes;
#[path = "refining_quotes.rs"]
mod refining_quotes;
#[path = "refining_rollover.rs"]
mod refining_rollover;
#[path = "refining_sealing.rs"]
mod refining_sealing;
#[path = "refining_sealing_mats.rs"]
mod refining_sealing_mats;
#[path = "refining_shared.rs"]
mod refining_shared;
#[path = "refining_talisman.rs"]
mod refining_talisman;
use refining_commission::{masterwork_art_tag, masterwork_authored_art};
use refining_outcomes::{CustomGradeInput, roll_custom_grade};
pub(crate) use refining_quotes::active_dan_lo_terms_from_db;
pub use refining_quotes::add_skill_xp;
use refining_quotes::{
    RefineReqInput, artifact_base_def, artifact_stats_and_value, furnace_level_for,
    is_craftable_named, make_refine_req, quote_refine_req, refiner_info, required_khi_dao_level,
    resolve_custom_element_and_weights, weighted_avg_rarity,
};
pub(crate) use refining_quotes::{active_dan_lo_terms, debit_kiln_quote, home_work_eff_level};
pub(crate) use refining_rollover::check_refining_season_budget;
pub(crate) use refining_sealing::cancel_sealing_job_inner;
use refining_sealing::{op_cancel_sealing_job, op_multi_begin, op_multi_end, op_multi_step};
pub(crate) use refining_sealing_mats::collect_known_art_ids;
use refining_sealing_mats::op_multi_continue;
use refining_shared::{can_converge_variant, structural_element_shares};
pub(crate) use refining_shared::{hydrate_named_item_fields, origin_market_of_materials};
pub(crate) use refining_talisman::{
    auto_pick_tier_raise_materials, clear_slotted_talismans, op_artifact_upgrade,
    remove_slotted_talisman_at,
};
use refining_talisman::{
    consume_material_units, grant_refining_xp_for_op, op_attune_natal, op_learn_scroll,
    op_reattune_masterwork_art, op_set_phu_bao_flag, op_set_talisman_guard,
    op_toggle_utility_talisman, op_unslot_talisman, roll_weighted_affixes_json, validate_materials,
};

const VALID_ARTIFACT_BASES: &[&str] = &[
    "phi_kiem",
    "an",
    "chuong",
    "ho_lo",
    "thuan",
    "giap",
    "phien",
    "cham",
    "ky",
    "phu",
    "tien_tieu",
    "cam",
    "mao",
    "co",
    "kinh",
    "huong_lo",
    "dang",
    "lac_thiet",
    "loi_truong",
    "nhan",
    "ngoc_boi",
    "dao_bao",
    "cung",
    "thuong",
    "con",
    "ban_tinh",
    "but_long",
    "quat_so",
    "chuong_rong",
    "bua_ren",
    "keo_cat",
    "sao_do",
];
pub(super) const VALID_UTILITY_CONTEXTS: &[&str] =
    &["breakthrough", "event", "travel", "evade", "conceal"];
pub(super) const VALID_MULTI_KINDS: &[&str] = &["seal_phu_bao"];

/// Converts a 1-based wire tier (`1..=5`) to 0-based realm/tier index (`0..=4`) (`RC14-5A-12`).
pub(super) fn wire_tier_to_idx(tier: u8) -> Result<i64, Box<Reply>> {
    if (1..=5).contains(&tier) {
        Ok(i64::from(tier - 1))
    } else {
        Err(Box::new(err(
            "invalid_tier",
            format!("Artifact tier {tier} must be 1..=5."),
        )))
    }
}

/// Input parameters for [`handle_refining_op`].
pub struct RefiningArgs<'a> {
    pub op: &'a str,
    pub item_id: Option<&'a str>,
    pub recipe_id: Option<&'a str>,
    pub tier: Option<u32>,
    pub material_ids: &'a [String],
    pub extra_key: Option<&'a str>,
    /// Optional variant element for custom-forge convergence (`IC-W15-M1-C02C`).
    pub variant_elem: Option<&'a str>,
    /// Optional personal soul-imprint binding toggle (avoids overloading `extra_key`).
    pub bound: Option<bool>,
}

/// Dispatches all 14 `Command::RefiningOp` verbs.
pub fn handle_refining_op(args: &RefiningArgs<'_>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let tier = args.tier.unwrap_or(1);
    let (item, mats, xk) = (args.item_id, args.material_ids, args.extra_key);
    match args.op.trim() {
        "custom_forge" => op_custom_forge(pid, args, tier, ctx),
        "named_forge" => op_named_forge(pid, args.recipe_id, tier, mats, ctx),
        "tier_raise" => op_artifact_upgrade(pid, item, "tier_raise", false, mats, xk, ctx),
        "commission_tier_raise" => {
            op_artifact_upgrade(pid, item, "commission_tier_raise", true, mats, xk, ctx)
        }
        "temper_affixes" => op_artifact_upgrade(pid, item, "temper_affixes", false, mats, xk, ctx),
        "elevate_grade" => op_artifact_upgrade(pid, item, "elevate_grade", false, mats, xk, ctx),
        "reattune_masterwork_art" => op_reattune_masterwork_art(pid, item, mats, ctx),
        "attune_natal" => op_attune_natal(pid, item, "attune_natal", ctx),
        "nurture" => op_attune_natal(pid, item, "nurture", ctx),
        "learn_blueprint" => op_learn_scroll(pid, item, false, ctx),
        "multi_begin" => op_multi_begin(pid, args, ctx),
        "multi_step" => op_multi_step(pid, ctx),
        "multi_continue" => op_multi_continue(pid, ctx),
        "multi_end" => op_multi_end(pid, ctx),
        other => err(
            "unknown_refining_op",
            format!("Unknown refining op '{other}'."),
        ),
    }
}

/// Dispatches all 7 `Command::TalismanOp` verbs (`IC-15`).
pub fn handle_talisman_op(
    op: &str,
    pattern_id: Option<&str>,
    item_id: Option<&str>,
    slot_index: Option<u32>,
    flag: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    match op.trim() {
        "learn_talisman_pattern" => op_learn_scroll(pid, item_id, true, ctx),
        "cancel_sealing_job" => op_cancel_sealing_job(pid, ctx),
        "set_talisman_guard" => op_set_talisman_guard(pid, item_id, pattern_id, slot_index, ctx),
        "toggle_utility_talisman" => {
            op_toggle_utility_talisman(pid, pattern_id, item_id, flag, ctx)
        }
        "slot_talisman" => {
            let resolved_tpl = pattern_id
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| {
                    if flag == Some(true) {
                        Some("phu_bao".to_owned())
                    } else {
                        item_id
                            .and_then(crate::actions::parse_item_id)
                            .and_then(|iid| ctx.db.items.get(iid))
                            .map(|it| {
                                if it.is_phu_bao == Some(true) {
                                    "phu_bao".to_owned()
                                } else {
                                    crate::actions::item_template_id(it).to_owned()
                                }
                            })
                            .filter(|s| !s.is_empty())
                    }
                })
                .unwrap_or_default();
            crate::actions::economy::handle_slot_talisman(pid, &resolved_tpl, item_id, ctx)
        }
        "unslot_talisman" => op_unslot_talisman(pid, pattern_id, item_id, slot_index, ctx),
        "set_phu_bao_safety_latch" => op_set_phu_bao_flag(pid, "phu_bao_safety_latch", flag, ctx),
        "set_phu_bao_blind_auto_arm" => {
            op_set_phu_bao_flag(pid, "phu_bao_blind_auto_arm", flag, ctx)
        }
        other => err(
            "unknown_talisman_op",
            format!("Unknown talisman op '{other}'."),
        ),
    }
}

pub(super) fn artifact_rarity(gd: Option<&GameData>, grade: usize) -> i64 {
    let (offset, max_r) = gd.map_or((1_i64, 6_i64), |d| {
        let off = d
            .items_rarity
            .kind_offset
            .get("artifact")
            .copied()
            .map_or(1, i64::from);
        (off, i64::from(d.items_rarity.rarity_max.max(1)))
    });
    (grade as i64 + offset).clamp(1, max_r)
}

fn op_custom_forge(
    pid: PersonId,
    args: &RefiningArgs<'_>,
    tier: u32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (base_opt, material_ids, custom_name, variant_elem, bound_opt) = (
        args.recipe_id,
        args.material_ids,
        args.extra_key,
        args.variant_elem,
        args.bound,
    );
    let base_id = base_opt.map(str::trim).unwrap_or("");
    let valid_base = VALID_ARTIFACT_BASES.contains(&base_id)
        || ctx
            .game_data
            .is_some_and(|gd| artifact_base_def(gd, base_id).is_some());
    if !valid_base {
        return err(
            "unknown_base",
            format!("unknown pháp bảo design '{base_id}'"),
        );
    }
    let tier_idx = match wire_tier_to_idx(u8::try_from(tier).unwrap_or(0)) {
        Ok(t) => t as usize,
        Err(r) => return *r,
    };
    let info = refiner_info(ctx, pid);
    if (tier_idx as i64) > info.realm_idx {
        return err(
            "realm_too_low",
            format!("Tier {tier} requires realm {tier_idx}."),
        );
    }
    let nom_lv = required_khi_dao_level(ctx.game_data, tier_idx, OP_CUSTOM, 0);
    let stretch_min = (nom_lv - 1).max(0);
    if info.skill_lv < stretch_min {
        return err(
            "skill_too_low",
            format!(
                "Needs Khí Đạo level {nom_lv} (stretch min {stretch_min}, have {}).",
                info.skill_lv
            ),
        );
    }
    let next_season = match check_refining_season_budget(ctx, pid, 1.0) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let vm = match validate_materials(ctx, pid, material_ids, tier_idx, OP_CUSTOM, 0, "") {
        Ok(m) => m,
        Err(r) => return *r,
    };
    let avg_rarity = weighted_avg_rarity(&vm.structural);
    let v_req = ctx.game_data.map_or(30.0, |gd| {
        required_v_struct(gd, tier_idx, OP_CUSTOM, 0).max(1) as f64
    });
    let rho = (vm.v_struct / v_req).max(1.0);
    let furn_lv = furnace_level_for(ctx, pid);
    let (chosen_elem, affix_weights) = ctx.game_data.map_or_else(
        || (String::new(), sim_core::OrdMap::new()),
        |gd| resolve_custom_element_and_weights(ctx, gd, base_id, &vm.structural, None),
    );
    // RC15-5A-69 / IC-W15-M1-C02C: optional variant-root convergence opt-in.
    let chosen_elem = match variant_elem.map(str::trim).filter(|s| !s.is_empty()) {
        None => chosen_elem,
        Some(ve) => {
            let ok = ctx.game_data.is_some_and(|gd| {
                let lc = ctx.db.people.get(pid).map_or_else(
                    sim_rules::character::linh_can::LinhCan::new,
                    sim_rules::character::linh_can::LinhCan::from_person,
                );
                can_converge_variant(&lc, ve, &structural_element_shares(ctx, gd, &vm.structural))
            });
            if !ok {
                return err(
                    "invalid_variant_convergence",
                    format!(
                        "cannot converge variant element '{ve}' with current root and structural materials"
                    ),
                );
            }
            ve.to_owned()
        }
    };
    let legacy_bound_sentinel = custom_name
        .map(str::trim)
        .is_some_and(|s| s == "bound:personal");
    let is_bound = bound_opt.unwrap_or(legacy_bound_sentinel);
    let mut req = make_refine_req(
        ctx.game_data,
        &info,
        &RefineReqInput {
            op: OP_CUSTOM,
            base_id,
            tier_idx,
            from_tier: 0,
            grade: 0,
            bound: is_bound,
            locked: false,
            rho,
            avg_rarity,
            furn_lv,
        },
    );
    let (odds, quote, gp_heat_bonus) = quote_refine_req(pid, &mut req, ctx);
    if !crate::actions::can_alloc_table_ids(ctx.db, "items", 1) {
        return err("alloc_failed", "item ID allocation failed");
    }
    if let Some(reply) = debit_kiln_quote(pid, quote, "burn_custom_forge", ctx) {
        return reply;
    }
    let origin_market = origin_market_of_materials(ctx.db, &vm.structural);
    consume_material_units(ctx, &vm.all_units);
    crate::actions::commit_season_budget(ctx, pid, next_season);
    let old_lv = info.skill_lv as i32;
    if f64::from(ctx.rng.randf()) * 100.0 >= odds {
        let xp_gained = grant_refining_xp_for_op(ctx, pid, tier_idx, OP_CUSTOM, false);
        return refining_outcomes::ack_refining_result(
            ctx.db,
            ctx.game_data,
            pid,
            refining_outcomes::RefiningAckArgs {
                action: "custom_forge",
                message: format!(
                    "forging {base_id} T{tier} failed (odds {odds:.1}%, paid {} LT)",
                    quote.total_lt
                ),
                succeeded: false,
                crit: false,
                safe_fail: false,
                item_id: None,
                item_name: None,
                tier: tier_idx as i32,
                grade: None,
                odds_pct: odds,
                fuel_lt: quote.fuel as f64,
                fee_lt: quote.gp_fee as f64,
                xp_gained,
                old_skill_level: old_lv,
                rolled_stats: Vec::new(),
            },
        );
    }
    let Some(iid) = ItemId::from_u32(ctx.db.alloc_id("items")) else {
        return err("alloc_failed", "item ID allocation failed");
    };
    let (final_grade, crit) = ctx.game_data.map_or((0_usize, false), |gd| {
        roll_custom_grade(
            gd,
            ctx.rng,
            &CustomGradeInput {
                tier_idx,
                skill_lv: info.skill_lv,
                avg_rarity,
                rho,
                refine_grade_chance: info.rgc,
                furn_lv,
                gp_heat_bonus,
                khi_van: info.khi_van,
                forge_scarred: info.forge_scarred,
                heavens_craftsmanship: info.heavens_craft,
            },
        )
    });
    let rolled_mods = roll_weighted_affixes_json(
        ctx,
        base_id,
        tier_idx,
        final_grade,
        &chosen_elem,
        &affix_weights,
    );
    let (atk, def, value) = ctx.game_data.map_or_else(
        || {
            let s = f64::from(tier);
            (
                10.0 * s,
                4.0 * s,
                (vm.v_struct + quote.fuel as f64 * 0.5)
                    .max(30.0 * s)
                    .round(),
            )
        },
        |gd| artifact_stats_and_value(gd, base_id, tier_idx, final_grade),
    );
    let mw_arts = ctx
        .game_data
        .filter(|_| final_grade >= 3 && (atk > 0.0 || def > 0.0))
        .and_then(|gd| {
            let tag =
                masterwork_art_tag(base_id, tier_idx, final_grade, &chosen_elem, &rolled_mods);
            masterwork_authored_art(gd, base_id, &chosen_elem, tier_idx, final_grade, &tag)
        })
        .map(|a| Value::Array(vec![Value::String(a)]));
    let item_name = custom_name
        .map(str::trim)
        .filter(|s| !s.is_empty() && *s != "bound:personal")
        .map(|s| s.chars().take(40).collect::<String>())
        .unwrap_or_else(|| format!("Forged {base_id} T{tier}"));
    let rec = ItemRecord {
        id: iid.to_string(),
        template_id: Some(base_id.to_owned()),
        base: Some(base_id.to_owned()),
        name: Some(item_name.clone()),
        kind: Some("artifact".to_owned()),
        owner_id: Some(pid.to_string()),
        maker_id: Some(pid.to_string()),
        bound: is_bound.then_some(true),
        element: (!chosen_elem.is_empty()).then_some(chosen_elem),
        tier: Some(tier_idx as i64),
        grade: Some(final_grade as i64),
        rarity: Some(artifact_rarity(ctx.game_data, final_grade)),
        attack: (atk > 0.0).then_some(atk),
        defense: (def > 0.0).then_some(def),
        affixes: (!rolled_mods.is_empty()).then_some(Value::Array(rolled_mods)),
        arts: mw_arts,
        qty: Some(1.0),
        value: Some(value),
        origin_market,
        ..ItemRecord::default()
    };
    let rolled_stats = refining_outcomes::rolled_stats_from_item(&rec);
    ctx.db.upsert_item(iid, rec);
    let xp_gained = grant_refining_xp_for_op(ctx, pid, tier_idx, OP_CUSTOM, true);
    let _ = crate::codex_discovery::record_codex_discovery(
        ctx.session,
        ctx.db,
        "recipes",
        base_id,
        "known",
    );
    let _ = sim_story::quests::stages::on_item_crafted(ctx.db, pid, iid, ctx.abs_season());
    refining_outcomes::ack_refining_result(
        ctx.db,
        ctx.game_data,
        pid,
        refining_outcomes::RefiningAckArgs {
            action: "custom_forge",
            message: format!(
                "forged {iid} ({base_id} T{tier} G{final_grade}, paid {} LT, odds {odds:.1}%)",
                quote.total_lt
            ),
            succeeded: true,
            crit,
            safe_fail: false,
            item_id: Some(iid.to_string()),
            item_name: Some(item_name),
            tier: tier_idx as i32,
            grade: Some(final_grade as i32),
            odds_pct: odds,
            fuel_lt: quote.fuel as f64,
            fee_lt: quote.gp_fee as f64,
            xp_gained,
            old_skill_level: old_lv,
            rolled_stats,
        },
    )
}

fn op_named_forge(
    pid: PersonId,
    named_opt: Option<&str>,
    tier: u32,
    material_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let tpl = named_opt.map(str::trim).unwrap_or("");
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let Some(ndef) = (!tpl.is_empty() && !tpl.starts_with("__"))
        .then(|| gd.named_items.get_by_key(tpl))
        .flatten()
    else {
        return err(
            "unknown_named_template",
            format!("unknown named template '{tpl}'"),
        );
    };
    if !is_craftable_named(gd, ndef) {
        return err(
            "not_craftable",
            "unique or non-craftable artifact cannot be forged",
        );
    }
    if !ctx
        .db
        .people
        .get(pid)
        .is_some_and(|p| p.known_blueprints.iter().any(|v| v.as_str() == Some(tpl)))
    {
        return err(
            "unknown_blueprint",
            format!("blueprint '{tpl}' is not known"),
        );
    }
    let grade = ndef.grade.max(1) as usize;
    let tier_idx = match wire_tier_to_idx(u8::try_from(tier).unwrap_or(0)) {
        Ok(t) => t as usize,
        Err(r) => return *r,
    };
    let min_bp_tier = gd
        .crafting_refining
        .config
        .get("blueprint_min_tier")
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(grade.min(l.len().saturating_sub(1))))
        .and_then(DataVal::as_i64)
        .unwrap_or(0) as usize;
    if tier_idx < min_bp_tier {
        return err(
            "tier_below_blueprint_min",
            format!("blueprint requires at least Tier {}", min_bp_tier + 1),
        );
    }
    let info = refiner_info(ctx, pid);
    if (tier_idx as i64) > info.realm_idx {
        return err(
            "realm_too_low",
            format!("Tier {tier} needs realm {tier_idx}."),
        );
    }
    let nom_lv = required_khi_dao_level(Some(gd), tier_idx, OP_NAMED, grade);
    let stretch_min = (nom_lv - 1).max(0);
    if info.skill_lv < stretch_min {
        return err(
            "skill_too_low",
            format!(
                "Needs Khí Đạo level {nom_lv} (stretch min {stretch_min}, have {}).",
                info.skill_lv
            ),
        );
    }
    let next_season = match check_refining_season_budget(ctx, pid, 1.0) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let vm = match validate_materials(
        ctx,
        pid,
        material_ids,
        tier_idx,
        OP_NAMED,
        grade,
        &ndef.element,
    ) {
        Ok(m) => m,
        Err(r) => return *r,
    };
    let avg_rarity = weighted_avg_rarity(&vm.structural);
    let v_req = required_v_struct(gd, tier_idx, OP_NAMED, grade).max(1) as f64;
    let rho = (vm.v_struct / v_req).max(1.0);
    let furn_lv = furnace_level_for(ctx, pid);
    let base_id = if ndef.base.is_empty() {
        "phi_kiem"
    } else {
        ndef.base.as_str()
    };
    let mut req = make_refine_req(
        Some(gd),
        &info,
        &RefineReqInput {
            op: OP_NAMED,
            base_id,
            tier_idx,
            from_tier: 0,
            grade,
            bound: true,
            locked: false,
            rho,
            avg_rarity,
            furn_lv,
        },
    );
    let (odds, quote, _) = quote_refine_req(pid, &mut req, ctx);
    if !crate::actions::can_alloc_table_ids(ctx.db, "items", 1) {
        return err("alloc_failed", "item ID allocation failed");
    }
    if let Some(reply) = debit_kiln_quote(pid, quote, "burn_named_forge", ctx) {
        return reply;
    }
    let origin_market = origin_market_of_materials(ctx.db, &vm.structural);
    consume_material_units(ctx, &vm.all_units);
    crate::actions::commit_season_budget(ctx, pid, next_season);
    let old_lv = info.skill_lv as i32;
    if f64::from(ctx.rng.randf()) * 100.0 >= odds {
        let xp_gained = grant_refining_xp_for_op(ctx, pid, tier_idx, OP_NAMED, false);
        return refining_outcomes::ack_refining_result(
            ctx.db,
            Some(gd),
            pid,
            refining_outcomes::RefiningAckArgs {
                action: "named_forge",
                message: format!(
                    "forging named {tpl} failed (odds {odds:.1}%, paid {} LT)",
                    quote.total_lt
                ),
                succeeded: false,
                crit: false,
                safe_fail: false,
                item_id: None,
                item_name: Some(ndef.name.clone()),
                tier: tier_idx as i32,
                grade: Some(grade as i32),
                odds_pct: odds,
                fuel_lt: quote.fuel as f64,
                fee_lt: quote.gp_fee as f64,
                xp_gained,
                old_skill_level: old_lv,
                rolled_stats: Vec::new(),
            },
        );
    }
    let Some(iid) = ItemId::from_u32(ctx.db.alloc_id("items")) else {
        return err("alloc_failed", "item ID allocation failed");
    };
    let (n_atk, n_def, value) = artifact_stats_and_value(gd, base_id, tier_idx, grade);
    let mut rec = ItemRecord {
        id: iid.to_string(),
        kind: Some("artifact".to_owned()),
        owner_id: Some(pid.to_string()),
        maker_id: Some(pid.to_string()),
        bound: Some(true),
        tier: Some(tier_idx as i64),
        rarity: Some(artifact_rarity(Some(gd), grade)),
        attack: (n_atk > 0.0).then_some(n_atk),
        defense: (n_def > 0.0).then_some(n_def),
        qty: Some(1.0),
        value: Some(value),
        origin_market,
        ..ItemRecord::default()
    };
    hydrate_named_item_fields(&mut rec, ndef);
    rec.base = Some(base_id.to_owned());
    let item_name = rec.name.clone().unwrap_or_else(|| tpl.to_owned());
    let rolled_stats = refining_outcomes::rolled_stats_from_item(&rec);
    ctx.db.upsert_item(iid, rec);
    let _ = crate::codex_discovery::record_codex_discovery(
        ctx.session,
        ctx.db,
        "recipes",
        tpl,
        "known",
    );
    let _ =
        crate::codex_discovery::record_codex_discovery(ctx.session, ctx.db, "items", tpl, "known");
    let xp_gained = grant_refining_xp_for_op(ctx, pid, tier_idx, OP_NAMED, true);
    let _ = sim_story::quests::stages::on_item_crafted(ctx.db, pid, iid, ctx.abs_season());
    refining_outcomes::ack_refining_result(
        ctx.db,
        Some(gd),
        pid,
        refining_outcomes::RefiningAckArgs {
            action: "named_forge",
            message: format!(
                "forged bound named artifact {iid} ({tpl}, consumed {} mat)",
                vm.all_units.len()
            ),
            succeeded: true,
            crit: false,
            safe_fail: false,
            item_id: Some(iid.to_string()),
            item_name: Some(item_name),
            tier: tier_idx as i32,
            grade: Some(grade as i32),
            odds_pct: odds,
            fuel_lt: quote.fuel as f64,
            fee_lt: quote.gp_fee as f64,
            xp_gained,
            old_skill_level: old_lv,
            rolled_stats,
        },
    )
}

#[cfg(test)]
#[path = "craft_econ_tests.rs"]
mod craft_econ_tests;
