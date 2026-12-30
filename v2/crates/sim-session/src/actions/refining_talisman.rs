//! Artifact upgrades, commissions, masterwork art re-attunement, natal attunement, and helpers.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{OrdMap, PersonId};
use sim_data::DataVal;
use sim_rules::crafting::refinery::{
    OP_COMMISSION, OP_REATTUNE_ART, OP_TEMPER_A, OP_TEMPER_B, OP_TIER_RAISE, RefineRequest,
    commission_success_chance, compute_fuel, grade_cap, grade_power_mults_from_gd,
    required_v_struct, tier_raise_fuel_base, tier_value_scales_from_gd,
};

#[path = "refining_talisman_guards.rs"]
mod refining_talisman_guards;
#[path = "refining_talisman_ops.rs"]
mod refining_talisman_ops;
use refining_talisman_guards::require_owned_item;
pub(crate) use refining_talisman_guards::{clear_slotted_talismans, remove_slotted_talisman_at};
pub(super) use refining_talisman_guards::{
    is_item_equipped, op_attune_natal, op_learn_scroll, op_set_phu_bao_flag, op_set_talisman_guard,
    op_toggle_utility_talisman, op_unslot_talisman,
};
pub(crate) use refining_talisman_ops::auto_pick_tier_raise_materials;
pub(super) use refining_talisman_ops::{
    auto_pick_structural_materials, catalyst_elements_for, consume_material_units,
    grant_refining_xp_for_op, is_material_kind, material_rarity_val_elem, resolve_temper_lock,
    roll_weighted_affixes_count_json, roll_weighted_affixes_json, validate_materials,
};

use crate::actions::{ActionCtx, err};

use super::artifact_rarity;
use super::refining_commission::{
    debit_commission_fee, masterwork_art_pool, masterwork_art_tag, masterwork_authored_art,
    validate_commission_seat,
};
use super::refining_outcomes::{RefiningAckArgs, ack_refining_result, rolled_stats_from_item};
use super::refining_quotes::{
    RefineReqInput, artifact_base_def, artifact_base_value, artifact_stats_and_value,
    debit_kiln_quote, furnace_level_for, make_refine_req, quote_refine_req, refiner_info,
    required_khi_dao_level, resolve_custom_element_and_weights, weighted_avg_rarity,
};

/// Handles personal `tier_raise`, commissioned `commission_tier_raise`, `temper_affixes`, and
/// `elevate_grade` (`RC14-5A-04`, `RC14-5A-28`, `RC14-5A-42`, `RC14-5A-56`).
pub(crate) fn op_artifact_upgrade(
    pid: PersonId,
    item_opt: Option<&str>,
    action: &str,
    commission: bool,
    material_ids: &[String],
    extra_key: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (iid, raw, cur_tier, cur_grade) = match require_owned_item(ctx, pid, item_opt, true) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let info = refiner_info(ctx, pid);
    let is_tier = matches!(action, "tier_raise" | "commission_tier_raise");
    let is_grade = action == "elevate_grade";
    let is_temper = !is_tier && !is_grade;

    let (item_base, item_elem, old_affixes, temper_count) = match ctx.db.items.get(iid) {
        Some(it) => {
            if (is_temper || is_grade)
                && (it.named.as_deref().is_some_and(|s| !s.is_empty())
                    || it.unique == Some(true)
                    || it.extras.get("unique").and_then(Value::as_bool) == Some(true))
            {
                return err(
                    "named_item",
                    "Named or unique artifacts cannot be tempered or elevated.",
                );
            }
            let base = it.base.as_deref().unwrap_or("").trim().to_owned();
            if base.is_empty() {
                return err("invalid_base", "Artifact has no valid base.");
            }
            if let Some(gd) = ctx.game_data {
                let Some(bdef) = artifact_base_def(gd, &base) else {
                    return err(
                        "invalid_base",
                        format!("Artifact has unknown base '{base}'."),
                    );
                };
                if is_tier
                    && bdef.get("attack").and_then(DataVal::as_f64).unwrap_or(0.0) <= 0.0
                    && bdef.get("defense").and_then(DataVal::as_f64).unwrap_or(0.0) <= 0.0
                {
                    return err(
                        "zero_stat_jewellery",
                        "This artifact has no base attack or defense to scale by tier.",
                    );
                }
            }
            let affs = it
                .affixes
                .as_ref()
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            let cnt = it
                .extras
                .get("temper_count")
                .and_then(Value::as_i64)
                .unwrap_or(0);
            (base, it.element.clone().unwrap_or_default(), affs, cnt)
        }
        None => return err("not_owned", format!("artifact '{raw}' is not owned")),
    };
    if is_tier && cur_tier >= 4 {
        return err("max_tier", "Artifact is already at maximum tier.");
    }
    let op_slug = if commission {
        OP_COMMISSION
    } else if is_tier {
        OP_TIER_RAISE
    } else if is_grade {
        OP_TEMPER_B
    } else {
        OP_TEMPER_A
    };
    let target_tier_idx = if is_tier {
        (cur_tier.max(0) + 1).min(4) as usize
    } else {
        cur_tier.clamp(0, 4) as usize
    };
    let grade_idx = cur_grade.max(0) as usize;
    if (target_tier_idx as i64) > info.realm_idx {
        return err(
            "realm_too_low",
            format!("Tier {target_tier_idx} refining requires realm {target_tier_idx}."),
        );
    }
    let seat_opt = if commission {
        match validate_commission_seat(ctx.db, ctx.game_data, pid, target_tier_idx as i64) {
            Ok(s) => Some(s),
            Err(r) => return *r,
        }
    } else {
        let nom_lv = required_khi_dao_level(ctx.game_data, target_tier_idx, op_slug, grade_idx);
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
        None
    };
    let grades_max = ctx.game_data.map_or(4_i64, |gd| {
        gd.items_artifacts.grades.len().saturating_sub(1).min(4) as i64
    });
    let tier_grade_ceil = grades_max.min(cur_tier.max(0) + 2);
    if is_grade {
        if cur_grade >= grades_max {
            return err(
                "max_grade",
                format!("Artifact is already at maximum grade {grades_max}."),
            );
        }
        if cur_grade >= tier_grade_ceil {
            return err(
                "grade_cap_reached",
                format!("Grade cap for tier {cur_tier} is {tier_grade_ceil}."),
            );
        }
    }
    let lock_info = if is_temper {
        if old_affixes.is_empty() {
            return err("no_affixes", "No affixes to temper — elevate grade first.");
        }
        match resolve_temper_lock(&old_affixes, extra_key) {
            Ok(v) => v,
            Err(r) => return *r,
        }
    } else {
        None
    };
    let next_season = match crate::actions::refining::check_refining_season_budget(ctx, pid, 1.0) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let vm = match validate_materials(
        ctx,
        pid,
        material_ids,
        target_tier_idx,
        op_slug,
        grade_idx,
        if is_tier { item_elem.as_str() } else { "" },
    ) {
        Ok(m) => m,
        Err(r) => return *r,
    };
    let avg_rarity = weighted_avg_rarity(&vm.structural);
    let v_req = ctx.game_data.map_or(30.0, |gd| {
        required_v_struct(gd, target_tier_idx, op_slug, grade_idx).max(1) as f64
    });
    let rho = (vm.v_struct / v_req).max(1.0);
    if is_grade && let Some(gd) = ctx.game_data {
        let cap = grade_cap(gd, target_tier_idx, info.skill_lv, avg_rarity, info.rgc) as i64;
        if cur_grade >= cap {
            return err(
                "grade_cap_reached",
                format!("Grade cap for this tier/skill is {cap}."),
            );
        }
    }
    let furn_lv = furnace_level_for(ctx, pid);
    let (_, mut affix_weights) = ctx.game_data.map_or_else(
        || (String::new(), OrdMap::new()),
        |gd| {
            resolve_custom_element_and_weights(
                ctx,
                gd,
                &item_base,
                &vm.structural,
                Some(&item_elem),
            )
        },
    );
    let (odds, fuel_lt, fee_lt, paid_total_lt) = if let Some(seat) = seat_opt {
        let (fuel_base, fuel_total) = match ctx.game_data {
            Some(gd) => {
                let scales = tier_value_scales_from_gd(gd);
                let mults = grade_power_mults_from_gd(gd);
                let bv = artifact_base_value(gd, &item_base);
                let from_t = cur_tier.clamp(0, 3) as usize;
                let fb = tier_raise_fuel_base(gd, bv, from_t, grade_idx.min(4), &scales, &mults);
                let req = RefineRequest {
                    op: OP_COMMISSION.to_owned(),
                    base_id: item_base.clone(),
                    base_value: bv,
                    tier: target_tier_idx.min(4),
                    from_tier: from_t,
                    grade: grade_idx.min(4),
                    rho,
                    tier_value_scales: scales,
                    grade_power_mults: mults,
                    ..RefineRequest::default()
                };
                (fb, compute_fuel(gd, &req, 1.0).max(fb))
            }
            None => (100 * (cur_tier.max(0) + 1), 150 * (cur_tier.max(0) + 1)),
        };
        let comm_fee = (fuel_total - fuel_base).max(0);
        if let Some(reply) = debit_commission_fee(ctx, pid, fuel_base, comm_fee, seat.payee) {
            return reply;
        }
        let od = ctx.game_data.map_or(65.0, |gd| {
            commission_success_chance(gd, target_tier_idx, seat.forge_level, rho).total
        });
        (od, fuel_base as f64, comm_fee as f64, fuel_total)
    } else {
        let mut req = make_refine_req(
            ctx.game_data,
            &info,
            &RefineReqInput {
                op: op_slug,
                base_id: &item_base,
                tier_idx: target_tier_idx,
                from_tier: cur_tier.clamp(0, 3) as usize,
                grade: grade_idx,
                bound: is_tier || is_grade,
                locked: lock_info.is_some(),
                rho,
                avg_rarity,
                furn_lv,
            },
        );
        let (od, quote, _) = quote_refine_req(pid, &mut req, ctx);
        if let Some(reply) = debit_kiln_quote(pid, quote, action, ctx) {
            return reply;
        }
        (od, quote.fuel as f64, quote.gp_fee as f64, quote.total_lt)
    };
    let old_lv = info.skill_lv as i32;
    let item_name_snap = ctx.db.items.get(iid).and_then(|it| it.name.clone());
    consume_material_units(ctx, &vm.all_units);
    crate::actions::commit_season_budget(ctx, pid, next_season);
    if f64::from(ctx.rng.randf()) * 100.0 >= odds {
        let xp_gained = if commission {
            0.0
        } else {
            grant_refining_xp_for_op(ctx, pid, target_tier_idx, op_slug, false)
        };
        return ack_refining_result(
            ctx.db,
            ctx.game_data,
            pid,
            RefiningAckArgs {
                action,
                message: format!(
                    "{action} on {raw} failed (odds {odds:.1}%, paid {paid_total_lt} LT)"
                ),
                succeeded: false,
                crit: false,
                safe_fail: true,
                item_id: Some(raw),
                item_name: item_name_snap,
                tier: cur_tier as i32,
                grade: Some(cur_grade as i32),
                odds_pct: odds,
                fuel_lt,
                fee_lt,
                xp_gained,
                old_skill_level: old_lv,
                rolled_stats: Vec::new(),
            },
        );
    }
    if is_temper {
        let lock_idx = lock_info.as_ref().map(|(i, _)| *i);
        if let Some((_, ref lock_id)) = lock_info
            && !lock_id.is_empty()
        {
            affix_weights.insert(lock_id.clone(), 0.0);
        }
        let roll_cnt = old_affixes
            .len()
            .saturating_sub(usize::from(lock_idx.is_some()));
        let rolled = roll_weighted_affixes_count_json(
            ctx,
            &item_base,
            target_tier_idx,
            roll_cnt,
            &item_elem,
            &affix_weights,
        );
        let mut next_affs = Vec::with_capacity(old_affixes.len());
        let mut r_iter = rolled.into_iter();
        for (i, orig) in old_affixes.iter().enumerate() {
            if Some(i) == lock_idx {
                next_affs.push(orig.clone());
            } else {
                // RC15-5A-62: a short reroll keeps the original affix instead of dropping it.
                next_affs.push(r_iter.next().unwrap_or_else(|| orig.clone()));
            }
        }
        if let Some(it) = ctx.db.items.get_mut(iid) {
            if !next_affs.is_empty() {
                it.affixes = Some(Value::Array(next_affs));
            }
            it.extras
                .insert("temper_count".to_owned(), json!(temper_count + 1));
        }
        let xp_gained = grant_refining_xp_for_op(ctx, pid, target_tier_idx, op_slug, true);
        let rolled = ctx
            .db
            .items
            .get(iid)
            .map_or_else(Vec::new, rolled_stats_from_item);
        return ack_refining_result(
            ctx.db,
            ctx.game_data,
            pid,
            RefiningAckArgs {
                action,
                message: format!(
                    "{action} re-tempered {raw} (paid {paid_total_lt} LT, odds {odds:.1}%)"
                ),
                succeeded: true,
                crit: false,
                safe_fail: false,
                item_id: Some(raw),
                item_name: item_name_snap,
                tier: target_tier_idx as i32,
                grade: Some(grade_idx as i32),
                odds_pct: odds,
                fuel_lt,
                fee_lt,
                xp_gained,
                old_skill_level: old_lv,
                rolled_stats: rolled,
            },
        );
    }
    let next_grade = (cur_grade + 1).min(tier_grade_ceil) as usize;
    let added = if is_grade {
        for a in &old_affixes {
            if let Some(aid) = a
                .get("id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                affix_weights.insert(aid.to_owned(), 0.0);
            }
        }
        roll_weighted_affixes_count_json(
            ctx,
            &item_base,
            target_tier_idx,
            1,
            &item_elem,
            &affix_weights,
        )
        .into_iter()
        .next()
    } else {
        None
    };
    let final_tier = if is_tier {
        target_tier_idx
    } else {
        cur_tier.clamp(0, 4) as usize
    };
    let final_grade = if is_grade { next_grade } else { grade_idx };
    let recomputed = ctx
        .game_data
        .map(|gd| artifact_stats_and_value(gd, &item_base, final_tier, final_grade));
    let next_rarity = is_grade.then(|| artifact_rarity(ctx.game_data, final_grade));
    if let Some(it) = ctx.db.items.get_mut(iid) {
        if is_tier {
            it.tier = Some(final_tier as i64);
            it.bound = Some(true);
        } else {
            it.grade = Some(final_grade as i64);
            it.bound = Some(true);
            if let Some(r) = next_rarity {
                it.rarity = Some(r);
            }
            if let Some(aff) = added {
                let mut affs = old_affixes;
                affs.push(aff);
                it.affixes = Some(Value::Array(affs));
            }
        }
        if let Some((atk, def, val)) = recomputed {
            it.attack = (atk > 0.0).then_some(atk);
            it.defense = (def > 0.0).then_some(def);
            it.value = Some(val);
            if is_grade
                && final_grade >= 3
                && (atk > 0.0 || def > 0.0)
                && let Some(gd) = ctx.game_data
            {
                let cur_affs = it
                    .affixes
                    .as_ref()
                    .and_then(Value::as_array)
                    .map(Vec::as_slice)
                    .unwrap_or(&[]);
                let tag =
                    masterwork_art_tag(&item_base, final_tier, final_grade, &item_elem, cur_affs);
                let cur_arts = it
                    .arts
                    .as_ref()
                    .and_then(Value::as_array)
                    .cloned()
                    .unwrap_or_default();
                if cur_arts.is_empty() {
                    if let Some(mw) = masterwork_authored_art(
                        gd,
                        &item_base,
                        &item_elem,
                        final_tier,
                        final_grade,
                        &tag,
                    ) {
                        it.arts = Some(Value::Array(vec![Value::String(mw)]));
                    }
                } else if final_grade >= 4 {
                    let upgraded: Vec<Value> = cur_arts
                        .iter()
                        .enumerate()
                        .map(|(ai, v)| {
                            let aid = v.as_str().unwrap_or("");
                            let is_common = gd
                                .combat_arts
                                .get_by_key(aid)
                                .and_then(|a| a.fields.get("source"))
                                .and_then(DataVal::as_str)
                                == Some("part_common");
                            if is_common {
                                Value::String(
                                    masterwork_authored_art(
                                        gd,
                                        &item_base,
                                        &item_elem,
                                        final_tier,
                                        4,
                                        &format!("{tag}:elev4:{ai}"),
                                    )
                                    .unwrap_or_else(|| aid.to_owned()),
                                )
                            } else {
                                v.clone()
                            }
                        })
                        .collect();
                    it.arts = Some(Value::Array(upgraded));
                }
            }
        }
    }
    let xp_gained = if commission {
        0.0
    } else {
        grant_refining_xp_for_op(ctx, pid, target_tier_idx, op_slug, true)
    };
    let rolled = ctx
        .db
        .items
        .get(iid)
        .map_or_else(Vec::new, rolled_stats_from_item);
    ack_refining_result(
        ctx.db,
        ctx.game_data,
        pid,
        RefiningAckArgs {
            action,
            message: format!(
                "{action} applied to {raw} (paid {paid_total_lt} LT, odds {odds:.1}%)"
            ),
            succeeded: true,
            crit: false,
            safe_fail: false,
            item_id: Some(raw),
            item_name: item_name_snap,
            tier: final_tier as i32,
            grade: Some(final_grade as i32),
            odds_pct: odds,
            fuel_lt,
            fee_lt,
            xp_gained,
            old_skill_level: old_lv,
            rolled_stats: rolled,
        },
    )
}

/// Mode-A Masterwork Art Re-Attunement (`RC14-5A-05`, `RC14-5A-56`): validates `masterwork_art_pool`
/// and ALL season/material/fuel gates BEFORE any RNG draw; the art itself is always rolled.
pub(super) fn op_reattune_masterwork_art(
    pid: PersonId,
    item_opt: Option<&str>,
    material_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (iid, raw, cur_tier, cur_grade) = match require_owned_item(ctx, pid, item_opt, true) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let (base_id, cur_art, item_elem) = match ctx.db.items.get(iid) {
        Some(it) => {
            if it.named.as_deref().is_some_and(|s| !s.is_empty())
                || it.unique == Some(true)
                || it.extras.get("unique").and_then(Value::as_bool) == Some(true)
            {
                return err(
                    "named_item",
                    "Named or unique artifacts cannot re-attune their masterwork art.",
                );
            }
            let base = it.base.as_deref().unwrap_or("").trim().to_owned();
            let Some(bdef) = artifact_base_def(gd, &base) else {
                return err("invalid_base", "Artifact has no valid base.");
            };
            if bdef.get("attack").and_then(DataVal::as_f64).unwrap_or(0.0) <= 0.0
                && bdef.get("defense").and_then(DataVal::as_f64).unwrap_or(0.0) <= 0.0
            {
                return err(
                    "zero_stat_jewellery",
                    "Only combat-statted masterwork artifacts carry a masterwork art.",
                );
            }
            let ca = it
                .arts
                .as_ref()
                .and_then(Value::as_array)
                .and_then(|a| a.first())
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            (base, ca, it.element.clone().unwrap_or_default())
        }
        None => return err("not_owned", format!("artifact '{raw}' is not owned")),
    };
    if cur_grade < 3 {
        return err(
            "grade_too_low",
            "Masterwork art re-attunement requires Grade 3 (Thượng phẩm) or higher.",
        );
    }
    let (grade_idx, tier_idx) = (cur_grade.min(4) as usize, cur_tier.clamp(0, 4) as usize);
    let info = refiner_info(ctx, pid);
    if (tier_idx as i64) > info.realm_idx {
        return err(
            "realm_too_low",
            format!(
                "Tier {} re-attunement requires realm {tier_idx}.",
                tier_idx + 1
            ),
        );
    }
    let nom_lv = required_khi_dao_level(Some(gd), tier_idx, OP_REATTUNE_ART, grade_idx);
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
    let mut pool = masterwork_art_pool(gd, &base_id, &item_elem, grade_idx);
    if pool.is_empty() {
        return err(
            "no_masterwork_arts",
            "No eligible masterwork arts for this artifact.",
        );
    }
    if pool.len() > 1 && !cur_art.is_empty() {
        pool.retain(|a| a != &cur_art);
    }
    let next_season = match crate::actions::refining::check_refining_season_budget(ctx, pid, 1.0) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let vm = if material_ids.is_empty() {
        match auto_pick_structural_materials(ctx, pid, tier_idx, OP_REATTUNE_ART, grade_idx) {
            Ok(m) => m,
            Err(r) => return *r,
        }
    } else {
        match validate_materials(
            ctx,
            pid,
            material_ids,
            tier_idx,
            OP_REATTUNE_ART,
            grade_idx,
            "",
        ) {
            Ok(m) => m,
            Err(r) => return *r,
        }
    };
    let avg_rarity = weighted_avg_rarity(&vm.structural);
    let v_req = required_v_struct(gd, tier_idx, OP_REATTUNE_ART, grade_idx).max(1) as f64;
    let rho = (vm.v_struct / v_req).max(1.0);
    let furn_lv = furnace_level_for(ctx, pid);
    let mut req = make_refine_req(
        Some(gd),
        &info,
        &RefineReqInput {
            op: OP_REATTUNE_ART,
            base_id: &base_id,
            tier_idx,
            from_tier: 0,
            grade: grade_idx,
            bound: true,
            locked: false,
            rho,
            avg_rarity,
            furn_lv,
        },
    );
    let (odds, quote, _) = quote_refine_req(pid, &mut req, ctx);
    if let Some(reply) = debit_kiln_quote(pid, quote, "reattune_masterwork_art", ctx) {
        return reply;
    }
    let old_lv = info.skill_lv as i32;
    let item_name_snap = ctx.db.items.get(iid).and_then(|it| it.name.clone());
    consume_material_units(ctx, &vm.all_units);
    crate::actions::commit_season_budget(ctx, pid, next_season);
    if f64::from(ctx.rng.randf()) * 100.0 >= odds {
        let xp_gained = grant_refining_xp_for_op(ctx, pid, tier_idx, OP_REATTUNE_ART, false);
        return ack_refining_result(
            ctx.db,
            Some(gd),
            pid,
            RefiningAckArgs {
                action: "reattune_masterwork_art",
                message: format!(
                    "reattune on {raw} failed (odds {odds:.1}%, paid {} LT)",
                    quote.total_lt
                ),
                succeeded: false,
                crit: false,
                safe_fail: true,
                item_id: Some(raw),
                item_name: item_name_snap,
                tier: tier_idx as i32,
                grade: Some(grade_idx as i32),
                odds_pct: odds,
                fuel_lt: quote.fuel as f64,
                fee_lt: quote.gp_fee as f64,
                xp_gained,
                old_skill_level: old_lv,
                rolled_stats: Vec::new(),
            },
        );
    }
    // RC15-5A-46: the new art is always rolled; it can never be chosen.
    let pick_i = ctx.rng.randi_range(0, (pool.len() - 1) as i32) as usize;
    let art_id = pool[pick_i].clone();
    if let Some(it) = ctx.db.items.get_mut(iid) {
        let mut arts = it
            .arts
            .as_ref()
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        if arts.is_empty() {
            arts.push(Value::String(art_id.clone()));
        } else {
            arts[0] = Value::String(art_id.clone());
        }
        it.arts = Some(Value::Array(arts));
    }
    let xp_gained = grant_refining_xp_for_op(ctx, pid, tier_idx, OP_REATTUNE_ART, true);
    ack_refining_result(
        ctx.db,
        Some(gd),
        pid,
        RefiningAckArgs {
            action: "reattune_masterwork_art",
            message: format!(
                "reattuned {raw} to {art_id} (odds {odds:.1}%, paid {} LT)",
                quote.total_lt
            ),
            succeeded: true,
            crit: false,
            safe_fail: false,
            item_id: Some(raw),
            item_name: item_name_snap,
            tier: tier_idx as i32,
            grade: Some(grade_idx as i32),
            odds_pct: odds,
            fuel_lt: quote.fuel as f64,
            fee_lt: quote.gp_fee as f64,
            xp_gained,
            old_skill_level: old_lv,
            rolled_stats: vec![format!("Art: {art_id}")],
        },
    )
}
