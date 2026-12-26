//! Alchemy crafting and tier-raise helpers (`RC5A-P0-01`, `RC5A-P1-03`, `RC5A-P1-18`).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_data::DataVal;
use sim_rules::crafting::alchemy::{
    AlchemyCraftGdInput, AlchemyOddsInput, KilnTerms, RecipeIngredient, alchemy_config_from_gd,
    plan_craft_gd, quote_batch, recipe_from_gd, success_chance as alchemy_success_chance,
};
use sim_rules::crafting::herbs::{
    herb_def_from_gd, herb_equiv_params_from_gd, is_basic_herb, value_at,
};
use sim_rules::crafting::refinery::KilnQuote;

use crate::actions::{ActionCtx, ack, err, parse_item_id};

pub(super) fn handle_craft(
    pid: sim_core::PersonId,
    recipe_id: &str,
    qty: u32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if qty == 0 {
        return err("invalid_qty", "Craft quantity must be at least 1.");
    }
    let Some(gd) = ctx.game_data else {
        return err("unknown_recipe", format!("Unknown recipe '{recipe_id}'."));
    };
    let Some(r_def) = gd.items_recipes.recipes.get_by_key(recipe_id) else {
        return err(
            "unknown_recipe",
            format!("Unknown alchemy recipe '{recipe_id}'."),
        );
    };
    let Some(recipe) = recipe_from_gd(gd, recipe_id) else {
        return err(
            "unknown_recipe",
            format!("Unknown alchemy recipe '{recipe_id}'."),
        );
    };
    let cfg = alchemy_config_from_gd(gd);
    let (
        skill_lv,
        hoa_purity,
        ngo_tinh,
        khi_van,
        sheet_alchemy_ok,
        sheet_alchemy_div,
        yield_bonus,
        has_cap11,
    ) = ctx
        .db
        .people
        .get(pid)
        .map_or((0_i64, 0.0, 50.0, 50.0, 0.0, 0.0, 0_u32, false), |p| {
            let sk = p
                .skills
                .as_ref()
                .and_then(|m| m.get("dan_dao"))
                .map_or(0, |s| s.level);
            let sh = crate::views::fight::fight_compile::build_full_sheet(
                p,
                ctx.db,
                gd,
                crate::views::fight::fight_compile::CompileGraphs {
                    dao_graph: ctx.dao_graph,
                    mastery_idx: ctx.mastery_idx,
                    way_catalog: ctx.way_catalog,
                    ..crate::views::fight::fight_compile::CompileGraphs::default()
                },
            );
            // RC15-5A-42: canonical root purity (elements, variants, and tempered road).
            let hoa = sim_rules::character::linh_can::LinhCan::from_person(p).purity("hoa")
                + sh.total("hoa_purity");
            let ngo = sh.effective("ngo_tinh", p).max(0.0);
            let kv = sh.effective("khi_van", p).max(0.0);
            let yb = sh.total("alchemy_yield").floor().max(0.0) as u32;
            let cap11 = sim_rules::dao::person_capabilities(p).contains(&11);
            (
                sk,
                hoa.max(0.0),
                ngo,
                kv,
                sh.total("alchemy_success"),
                sh.total("craft_divider_pts") + sh.total("seat_craft_divider_pts"),
                yb,
                cap11,
            )
        });
    // RC5A-P0-01: Lv.0 alchemist can attempt `min_level == 1` recipes (`skill_lv + 1 < min_level`).
    if skill_lv + 1 < recipe.min_level {
        return err(
            "skill_too_low",
            format!(
                "{} needs Đan Đạo level {} (you have {skill_lv}; level 0 can attempt level-1 recipes).",
                recipe.name, recipe.min_level
            ),
        );
    }
    // RC15-5A-20: one brew takes the full season; Capability #10 fits two brews into it.
    let has_cap10 = ctx
        .db
        .people
        .get(pid)
        .is_some_and(|p| sim_rules::dao::person_capabilities(p).contains(&10));
    let (max_brews, brew_cost) = if has_cap10 { (2_u32, 0.5) } else { (1, 1.0) };
    if qty > max_brews {
        return err(
            "invalid_qty",
            format!("You can brew at most {max_brews} batch(es) per season."),
        );
    }
    let next_season =
        match crate::actions::check_season_budget(ctx, pid, brew_cost * f64::from(qty)) {
            Ok(v) => v,
            Err(r) => return *r,
        };
    let eq_params = herb_equiv_params_from_gd(gd);
    let p_str = pid.to_string();
    // Collect unplanted, unlocked, non-lost herbs sorted youngest-first (deterministic `alchemy.gd` order).
    let mut pool: Vec<(sim_core::ItemId, String, f64, f64, f64, bool)> = ctx
        .db
        .items_by_owner(&p_str)
        .iter()
        .copied()
        .filter_map(|iid| {
            let it = ctx.db.items.get(iid)?;
            if it.owner_id.as_deref() != Some(p_str.as_str())
                || it.kind.as_deref() != Some("herb")
                || it.bound == Some(true)
                || it.reserved == Some(true)
                || it.consigned == Some(true)
                || it.lost == Some(true)
                || it
                    .extras
                    .get("destroyed_year")
                    .is_some_and(|v| !v.is_null())
            {
                return None;
            }
            let tpl = it.template_id.clone()?;
            if it
                .plot
                .as_ref()
                .and_then(Value::as_f64)
                .is_some_and(|p| p >= 0.0)
            {
                return None;
            }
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
                value_at(h, age, eq_params).max(1.0)
            });
            let basic = hd.as_ref().is_none_or(is_basic_herb);
            Some((iid, tpl, stack, age, unit_v, basic))
        })
        .collect();
    pool.sort_by(|a, b| {
        a.3.total_cmp(&b.3)
            .then_with(|| a.0.as_u32().cmp(&b.0.as_u32()))
    });

    let mut plan_take: Vec<(sim_core::ItemId, f64)> = Vec::new();
    let mut need_tot = 0.0_f64;
    let mut put_tot = 0.0_f64;
    let mut consumed_units = 0_i64;
    for ing in &recipe.ingredients {
        match ing {
            RecipeIngredient::MainHerb {
                herb_id,
                min_age,
                qty: need_each,
            } => {
                let req_cnt = (*need_each).saturating_mul(qty);
                if let Some(hd) = herb_def_from_gd(gd, herb_id) {
                    need_tot += f64::from(req_cnt) * value_at(&hd, *min_age, eq_params);
                } else {
                    need_tot += f64::from(req_cnt) * 10.0;
                }
                let mut need = f64::from(req_cnt);
                for row in &mut pool {
                    if need <= 1e-6 {
                        break;
                    }
                    if row.1 == *herb_id && row.3 + 1e-6 >= *min_age && row.2 > 1e-6 {
                        let take = row.2.min(need);
                        row.2 -= take;
                        need -= take;
                        put_tot += take * row.4;
                        consumed_units += take.ceil().max(1.0) as i64;
                        plan_take.push((row.0, take));
                    }
                }
                if need > 1e-6 {
                    return err(
                        "missing_ingredients",
                        format!("Missing {need:.0}x {herb_id} (age >= {min_age:.0}y)."),
                    );
                }
            }
            RecipeIngredient::ElementValue { element, value } => {
                let need_val_total = (*value) * f64::from(qty);
                need_tot += need_val_total;
                let mut need_val = need_val_total;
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
                        let matches_el =
                            h.element == *element || h.elements.iter().any(|e| e == element);
                        if matches_el {
                            let take = row.2.min((need_val / row.4).ceil().max(1.0));
                            row.2 -= take;
                            need_val -= take * row.4;
                            put_tot += take * row.4;
                            consumed_units += take.ceil().max(1.0) as i64;
                            plan_take.push((row.0, take));
                        }
                    }
                }
                if need_val > 1e-6 {
                    return err(
                        "missing_ingredients",
                        format!("Missing {element}-element herbs (short {need_val:.0} value)."),
                    );
                }
            }
        }
    }

    let base_yield_each = recipe.base_yield.saturating_add(yield_bonus);
    let max_yield_each = base_yield_each.saturating_add(cfg.crit_extra_yield);
    let max_add_wt = i64::from(qty.saturating_mul(max_yield_each));
    let cur_wt = sim_world::economy::market_eval::cargo_weight(ctx.db, pid);
    let cap_wt = sim_world::economy::market_eval::cargo_capacity(ctx.db, pid);
    if cap_wt > 0 && cur_wt.saturating_sub(consumed_units).max(0) + max_add_wt > cap_wt {
        return err(
            "cargo_full",
            format!("Not enough cargo space ({cur_wt}/{cap_wt}) for crafted pills."),
        );
    }

    let holder = ctx.holder_of(pid);
    let purse_lt = ctx.db.ledger.balance(&holder).floor().max(0.0) as i64;
    let dan_lo = crate::actions::refining::active_dan_lo_terms(pid, ctx);
    let kiln_terms = dan_lo.map_or_else(KilnTerms::default, |dl| KilnTerms {
        active: true,
        fee: dl.fee,
        fuel_mult_gp: dl.fuel_mult,
        craft_divider_pts: dl.craft_divider_pts,
        alchemy_rho_bonus: dl.alchemy_rho_bonus,
    });
    // Route single-brew validation through `sim_rules::crafting::alchemy::plan_craft_gd`.
    let single_plan = plan_craft_gd(
        gd,
        &AlchemyCraftGdInput {
            recipe_id,
            skill_level: skill_lv,
            hoa_purity,
            ngo_tinh,
            alchemy_success_stat: sheet_alchemy_ok + sheet_alchemy_div,
            alchemy_yield_bonus: yield_bonus,
            purse_lt,
            kiln: kiln_terms,
        },
    );
    if !single_plan.ok {
        return err(
            single_plan.refusal_code.as_str(),
            single_plan.refusal_reason,
        );
    }
    let batch_recipes = vec![recipe.clone(); qty as usize];
    let (batch_ok, batch_total_lt, quotes) =
        quote_batch(&cfg, &batch_recipes, purse_lt, kiln_terms);
    let total_fuel: i64 = quotes.iter().map(|q| q.fuel).sum();
    let total_gp_fee: i64 = quotes.iter().map(|q| q.gp_fee).sum();
    let any_gp_kiln = quotes.iter().any(|q| q.use_gp_kiln);
    let kiln_quote = KilnQuote {
        ok: batch_ok,
        use_gp_kiln: any_gp_kiln,
        fuel: total_fuel,
        gp_fee: total_gp_fee,
        total_lt: batch_total_lt,
    };
    // RC15-5A-63: pills plus a possible mutated batch need up to 2 fresh item IDs.
    if !crate::actions::can_alloc_table_ids(ctx.db, "items", 2) {
        return err("alloc_failed", "item ID allocation failed");
    }
    if let Some(reply) =
        crate::actions::refining::debit_kiln_quote(pid, kiln_quote, "burn_craft", ctx)
    {
        return reply;
    }
    // RC15-5A-45: pills inherit the dominant herb stack's origin market.
    let herb_values: Vec<(sim_core::ItemId, f64, f64)> = plan_take
        .iter()
        .map(|&(iid, take)| {
            let unit = pool.iter().find(|r| r.0 == iid).map_or(1.0, |r| r.4);
            (iid, 0.0, take * unit)
        })
        .collect();
    let origin_market = crate::actions::refining::origin_market_of_materials(ctx.db, &herb_values);
    for (iid, take_qty) in plan_take {
        let left = ctx.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0) - take_qty;
        if left <= 1e-6 {
            let _ = ctx.db.remove_item(iid);
        } else if let Some(it) = ctx.db.items.get_mut(iid) {
            it.qty = Some(left);
        }
    }
    crate::actions::commit_season_budget(ctx, pid, next_season);

    let gp_div_pts = if any_gp_kiln {
        kiln_terms.craft_divider_pts
    } else {
        0.0
    };
    let gp_rho_bonus = if any_gp_kiln {
        kiln_terms.alchemy_rho_bonus
    } else {
        0.0
    };
    let potency = put_tot / need_tot.max(1e-9) + gp_rho_bonus;
    let mut pill_quality = 0_usize;
    for (q, &thr) in cfg.quality_grade_thresholds.iter().enumerate() {
        if potency + 1e-9 >= thr {
            pill_quality = q;
        }
    }
    pill_quality = pill_quality.min(3);

    let odds = alchemy_success_chance(
        &cfg,
        gd,
        AlchemyOddsInput {
            difficulty: recipe.difficulty,
            skill_level: skill_lv,
            hoa_purity,
            ngo_tinh,
            alchemy_success_stat: sheet_alchemy_ok,
            seat_craft_divider_pts: sheet_alchemy_div + gp_div_pts,
        },
    )
    .total;
    let crit_prob = (khi_van * cfg.khi_van_crit_per_point / 100.0).clamp(0.0, 1.0);
    let cap11_chance = sim_rules::dao::capability_param_f64(gd, 11, "chance", 0.3);
    let mutated_id = gd
        .items_recipes
        .alchemy
        .get("mutated_pill")
        .and_then(DataVal::as_str)
        .unwrap_or("tu_khi_dan");
    let mut succeeded = 0_u32;
    let mut total_pills = 0_u32;
    let mut mutated_count = 0_u32;
    for _ in 0..qty {
        let roll = f64::from(ctx.rng.randf()) * 100.0;
        if roll < odds {
            succeeded += 1;
            let mut amount = base_yield_each;
            if crit_prob > 0.0 && f64::from(ctx.rng.randf()) < crit_prob {
                amount = amount.saturating_add(cfg.crit_extra_yield);
            }
            total_pills = total_pills.saturating_add(amount);
        } else if has_cap11 && f64::from(ctx.rng.randf()) < cap11_chance {
            mutated_count = mutated_count.saturating_add(1);
        }
    }
    let unit_val = (r_def.price.max(1.0) * (1.0 + 0.5 * (pill_quality as f64))).round();
    if total_pills > 0
        && let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items"))
    {
        ctx.db.upsert_item(
            iid,
            sim_data::ItemRecord {
                id: iid.to_string(),
                template_id: Some(recipe_id.to_owned()),
                name: Some(r_def.name.clone()),
                kind: Some("pill".to_owned()),
                owner_id: Some(p_str.clone()),
                qty: Some(f64::from(total_pills)),
                value: Some(unit_val),
                tier: Some(i64::from(recipe.tier.max(1))),
                quality: Some(json!(pill_quality)),
                origin_market: origin_market.clone(),
                ..sim_data::ItemRecord::default()
            },
        );
        let _ = sim_story::quests::stages::on_item_crafted(ctx.db, pid, iid, ctx.abs_season());
    }
    if mutated_count > 0
        && let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items"))
    {
        let (m_name, m_price) = gd.items_recipes.recipes.get_by_key(mutated_id).map_or_else(
            || (mutated_id.to_owned(), 12.0),
            |r| (r.name.clone(), r.price),
        );
        ctx.db.upsert_item(
            iid,
            sim_data::ItemRecord {
                id: iid.to_string(),
                template_id: Some(mutated_id.to_owned()),
                name: Some(m_name),
                kind: Some("pill".to_owned()),
                owner_id: Some(p_str),
                qty: Some(f64::from(mutated_count)),
                value: Some(m_price.max(1.0)),
                tier: Some(1),
                quality: Some(json!(0)),
                origin_market,
                ..sim_data::ItemRecord::default()
            },
        );
        let _ = sim_story::quests::stages::on_item_crafted(ctx.db, pid, iid, ctx.abs_season());
    }
    // Award real Đan Đạo XP using `r_def.xp`, `fail_xp_fraction`, `xp_per_level`, and `max_level`.
    let fail_frac = gd
        .items_recipes
        .alchemy
        .get("fail_xp_fraction")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5);
    let xp_per_lv = gd
        .items_recipes
        .alchemy
        .get("xp_per_level")
        .and_then(DataVal::as_f64)
        .unwrap_or(100.0)
        .max(1.0);
    let max_lv = gd
        .items_recipes
        .alchemy
        .get("max_level")
        .and_then(DataVal::as_i64)
        .unwrap_or(9);
    let base_xp = r_def.xp.max(1.0);
    let xp_gain = f64::from(succeeded) * base_xp
        + f64::from(qty.saturating_sub(succeeded)) * base_xp * fail_frac;
    if let Some(p) = ctx.db.people.get_mut(pid) {
        crate::actions::refining::add_skill_xp(p, "dan_dao", xp_gain, xp_per_lv, max_lv);
    }
    ack(
        "craft",
        format!(
            "crafted {succeeded}/{qty}x {} ({total_pills} pills q={pill_quality}, odds {odds:.1}%, paid {} LT)",
            r_def.name, kiln_quote.total_lt
        ),
    )
}

pub(super) fn handle_tier_raise(
    pid: sim_core::PersonId,
    item_id: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let p_str = pid.to_string();
    let target_meta = parse_item_id(item_id).and_then(|iid| {
        let it = ctx.db.items.get(iid)?;
        if it.owner_id.as_deref() != Some(p_str.as_str()) || it.kind.as_deref() != Some("artifact")
        {
            return None;
        }
        Some((
            it.tier.unwrap_or(0),
            it.grade.unwrap_or(0).max(0) as usize,
            it.element.clone().unwrap_or_default(),
        ))
    });
    let Some((cur_tier, grade_idx, elem)) = target_meta else {
        return crate::actions::refining::op_artifact_upgrade(
            pid,
            Some(item_id),
            "tier_raise",
            false,
            &[],
            None,
            ctx,
        );
    };
    let realm_idx = ctx.db.people.get(pid).map_or(0, |p| p.realm_index.max(0));
    if cur_tier >= 4 || cur_tier + 1 > realm_idx {
        return crate::actions::refining::op_artifact_upgrade(
            pid,
            Some(item_id),
            "tier_raise",
            false,
            &[],
            None,
            ctx,
        );
    }
    let target_tier_idx = (cur_tier.max(0) + 1).min(4) as usize;
    let mat_ids = crate::actions::refining::auto_pick_tier_raise_materials(
        ctx,
        pid,
        target_tier_idx,
        grade_idx,
        &elem,
    )
    .unwrap_or_default();
    crate::actions::refining::op_artifact_upgrade(
        pid,
        Some(item_id),
        "tier_raise",
        false,
        &mat_ids,
        None,
        ctx,
    )
}
