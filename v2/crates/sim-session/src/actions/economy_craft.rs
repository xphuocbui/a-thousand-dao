//! Alchemy crafting and tier-raise helpers (`RC5A-P0-01`, `RC5A-P1-03`, `RC5A-P1-18`).

use std::collections::BTreeMap;

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::IdKey;
use sim_data::DataVal;
use sim_rules::crafting::alchemy::{
    AlchemyCraftGdInput, AlchemyOddsInput, KilnTerms, RecipeIngredient, alchemy_config_from_gd,
    plan_craft_gd, quote_batch, recipe_from_gd, success_chance as alchemy_success_chance,
};
use sim_rules::crafting::herbs::{
    herb_def_from_gd, herb_equiv_params_from_gd, is_basic_herb, value_at,
};
use sim_rules::crafting::refinery::KilnQuote;

use crate::actions::{ActionCtx, err, parse_item_id};

pub(super) fn handle_craft(
    pid: sim_core::PersonId,
    recipe_id: &str,
    qty: u32,
    herb_picks: Option<&[String]>,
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
    let (skill_lv, hoa_purity, ngo_tinh, khi_van, sheet_alchemy_ok, yield_bonus, has_cap11) = ctx
        .db
        .people
        .get(pid)
        .map_or((0_i64, 0.0, 50.0, 50.0, 0.0, 0_u32, false), |p| {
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
            // RC15-5A-42 / RC16-5A-22: canonical root purity directly (zero dead StatSheet keys).
            let hoa = sim_rules::character::linh_can::LinhCan::from_person(p).purity("hoa");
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
    let next_season = match crate::actions::refining::check_refining_season_budget(
        ctx,
        pid,
        brew_cost * f64::from(qty),
    ) {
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
            let tpl_str = crate::views::item_template_id(it).unwrap_or("");
            if tpl_str.is_empty() || sim_world::economy::outbound::is_planted_herb(it) {
                return None;
            }
            let tpl = tpl_str.to_owned();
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
    let unit_val_by_id: BTreeMap<u32, f64> = pool.iter().map(|r| (r.0.get(), r.4)).collect();

    // T-049: Validate explicit `herb_picks` quality targeting (`rho > 1.0`) before planning brews.
    let herb_matches_element = |tpl: &str, element: &str| -> bool {
        gd.items_herbs
            .herbs
            .get_by_key(tpl)
            .is_some_and(|h| h.element == element || h.elements.iter().any(|e| e == element))
    };
    let herb_matches_recipe = |tpl: &str, age: f64| -> bool {
        recipe.ingredients.iter().any(|ing| match ing {
            RecipeIngredient::MainHerb {
                herb_id, min_age, ..
            } => tpl == herb_id && age + 1e-6 >= *min_age,
            RecipeIngredient::ElementValue { element, .. } => herb_matches_element(tpl, element),
        })
    };
    let mut picked_pool: Vec<(sim_core::ItemId, String, f64, f64, f64, bool)> = Vec::new();
    if let Some(picks) = herb_picks.filter(|p| !p.is_empty()) {
        let mut pick_counts: BTreeMap<u32, u32> = BTreeMap::new();
        for raw in picks {
            let Some(iid) = parse_item_id(raw) else {
                return err("invalid_item", format!("Invalid herb item '{raw}'."));
            };
            let Some(it) = ctx.db.items.get(iid) else {
                return err("not_owned", format!("Herb '{raw}' is not available."));
            };
            if it.owner_id.as_deref() != Some(p_str.as_str())
                || it.bound == Some(true)
                || it.reserved == Some(true)
                || it.consigned == Some(true)
                || it.lost == Some(true)
                || it
                    .extras
                    .get("destroyed_year")
                    .is_some_and(|v| !v.is_null())
            {
                return err("not_owned", format!("Herb '{raw}' is not available."));
            }
            if it.kind.as_deref() != Some("herb") {
                return err(
                    "invalid_herb",
                    format!("Item '{raw}' is not a spirit herb."),
                );
            }
            if sim_world::economy::outbound::is_planted_herb(it) {
                return err("planted_herb", format!("Harvest '{raw}' before brewing."));
            }
            let Some(row) = pool.iter().find(|r| r.0 == iid).cloned() else {
                return err("not_owned", format!("Herb '{raw}' has no available stack."));
            };
            let next_cnt = pick_counts.get(&iid.get()).copied().unwrap_or(0) + 1;
            if f64::from(next_cnt) > row.2 + 1e-6 {
                return err(
                    "qty_exceeds_stack",
                    format!("Picked count exceeds stack for '{raw}'."),
                );
            }
            if !herb_matches_recipe(&row.1, row.3) {
                return err(
                    "herb_mismatch",
                    format!(
                        "Herb '{raw}' ({}, age {:.0}y) does not match any ingredient of {}.",
                        row.1, row.3, recipe.name
                    ),
                );
            }
            pick_counts.insert(iid.get(), next_cnt);
            picked_pool.push((row.0, row.1, 1.0, row.3, row.4, row.5));
        }
        // Reserve picked units out of auto-pick pool so they are never double-counted.
        for row in &mut pool {
            if let Some(&cnt) = pick_counts.get(&row.0.get()) {
                row.2 = (row.2 - f64::from(cnt)).max(0.0);
            }
        }
    }

    // RC16-5A-22 (`game_session.gd:4177`): Cap #10 `qty == 2` plans & resolves each brew
    // independently instead of pooling herb potency across both brews.
    type BrewPlan = (Vec<(sim_core::ItemId, f64)>, f64, f64);
    let mut brew_plans: Vec<BrewPlan> = Vec::with_capacity(qty as usize);
    let mut consumed_units = 0_i64;
    for _ in 0..qty {
        let mut plan_take: Vec<(sim_core::ItemId, f64)> = Vec::new();
        let mut need_tot = 0.0_f64;
        let mut put_tot = 0.0_f64;
        for ing in &recipe.ingredients {
            match ing {
                RecipeIngredient::MainHerb {
                    herb_id,
                    min_age,
                    qty: need_each,
                } => {
                    let req_cnt = *need_each;
                    if let Some(hd) = herb_def_from_gd(gd, herb_id) {
                        need_tot += f64::from(req_cnt) * value_at(&hd, *min_age, eq_params);
                    } else {
                        need_tot += f64::from(req_cnt) * 10.0;
                    }
                    let mut need = f64::from(req_cnt);
                    for src in [&mut picked_pool, &mut pool] {
                        for row in src.iter_mut() {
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
                    }
                    if need > 1e-6 {
                        return err(
                            "missing_ingredients",
                            format!("Missing {need:.0}x {herb_id} (age >= {min_age:.0}y)."),
                        );
                    }
                }
                RecipeIngredient::ElementValue { element, value } => {
                    let need_val_total = *value;
                    need_tot += need_val_total;
                    let mut need_val = need_val_total;
                    for row in &mut picked_pool {
                        if need_val <= 1e-6 {
                            break;
                        }
                        if row.2 <= 1e-6 || !herb_matches_element(&row.1, element) {
                            continue;
                        }
                        let take = row.2.min((need_val / row.4).ceil().max(1.0));
                        row.2 -= take;
                        need_val -= take * row.4;
                        put_tot += take * row.4;
                        consumed_units += take.ceil().max(1.0) as i64;
                        plan_take.push((row.0, take));
                    }
                    for pass_basic in [true, false] {
                        for row in &mut pool {
                            if need_val <= 1e-6 {
                                break;
                            }
                            if row.5 != pass_basic
                                || row.2 <= 1e-6
                                || !herb_matches_element(&row.1, element)
                            {
                                continue;
                            }
                            let take = row.2.min((need_val / row.4).ceil().max(1.0));
                            row.2 -= take;
                            need_val -= take * row.4;
                            put_tot += take * row.4;
                            consumed_units += take.ceil().max(1.0) as i64;
                            plan_take.push((row.0, take));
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
        brew_plans.push((plan_take, need_tot, put_tot));
    }
    // T-049: Any remaining explicitly picked recipe-matching herbs boost cauldron potency (`rho > 1.0`).
    let mut extra_idx = 0_usize;
    for row in &mut picked_pool {
        if row.2 <= 1e-6 {
            continue;
        }
        let target = extra_idx % brew_plans.len().max(1);
        extra_idx += 1;
        let take = row.2;
        row.2 = 0.0;
        consumed_units += take.ceil().max(1.0) as i64;
        if let Some(plan) = brew_plans.get_mut(target) {
            plan.0.push((row.0, take));
            plan.2 += take * row.4;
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
    // RC19-5A-02 (`IC-W19-DANLO`): any standing Stage 1..3 `dan_lo` activates F5 fee; Stage-3
    // completion perks (`fuel_mult`, `alchemy_rho_bonus`) are already neutral when `!dl.complete`.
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
            alchemy_success_stat: sheet_alchemy_ok,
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
    // RC15-5A-63 / RC16-5A-22: independent Cap #10 brews + mutated batch may need up to `qty + 1` IDs.
    if !crate::actions::can_alloc_table_ids(ctx.db, "items", qty.saturating_add(1)) {
        return err("alloc_failed", "item ID allocation failed");
    }
    if let Some(reply) =
        crate::actions::refining::debit_kiln_quote(pid, kiln_quote, "burn_craft", ctx)
    {
        return reply;
    }
    let mut brew_origins: Vec<Option<String>> = Vec::with_capacity(brew_plans.len());
    for (plan_take, _, _) in &brew_plans {
        let herb_values: Vec<(sim_core::ItemId, f64, f64)> = plan_take
            .iter()
            .map(|&(iid, take)| {
                let unit = unit_val_by_id.get(&iid.get()).copied().unwrap_or(1.0);
                (iid, 0.0, take * unit)
            })
            .collect();
        brew_origins.push(crate::actions::refining::origin_market_of_materials(
            ctx.db,
            &herb_values,
        ));
    }
    for (plan_take, _, _) in &brew_plans {
        for &(iid, take_qty) in plan_take {
            let left = ctx.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0) - take_qty;
            if left <= 1e-6 {
                let _ = ctx.db.remove_item(iid);
            } else if let Some(it) = ctx.db.items.get_mut(iid) {
                it.qty = Some(left);
            }
        }
    }
    crate::actions::commit_season_budget(ctx, pid, next_season);

    // RC16-5A-22 (`IC-W16-M1-06`): any standing `dan_lo` (stage >= 1) grants `craft_divider_pts`,
    // decoupled from completed paid kiln usage (`use_gp_kiln`).
    let gp_div_pts = kiln_terms.craft_divider_pts.max(0.0);
    let odds = alchemy_success_chance(
        &cfg,
        gd,
        AlchemyOddsInput {
            difficulty: recipe.difficulty,
            skill_level: skill_lv,
            hoa_purity,
            ngo_tinh,
            alchemy_success_stat: sheet_alchemy_ok,
            seat_craft_divider_pts: gp_div_pts,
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
    let mut best_success_quality: Option<usize> = None;
    let mut any_crit = false;
    let mut last_item_id: Option<String> = None;
    let mut outputs_by_quality: std::collections::BTreeMap<usize, (u32, Option<String>)> =
        std::collections::BTreeMap::new();
    for (idx, (_, need_tot, put_tot)) in brew_plans.iter().enumerate() {
        let use_kiln_i = quotes.get(idx).is_some_and(|q| q.use_gp_kiln);
        let rho_bonus_i = if use_kiln_i {
            kiln_terms.alchemy_rho_bonus
        } else {
            0.0
        };
        let potency = put_tot / need_tot.max(1e-9) + rho_bonus_i;
        let mut pill_quality = 0_usize;
        for (q, &thr) in cfg.quality_grade_thresholds.iter().enumerate() {
            if potency + 1e-9 >= thr {
                pill_quality = q;
            }
        }
        pill_quality = pill_quality.min(3);
        let roll = f64::from(ctx.rng.randf()) * 100.0;
        if roll < odds {
            succeeded += 1;
            best_success_quality =
                Some(best_success_quality.map_or(pill_quality, |prev| prev.max(pill_quality)));
            let mut amount = base_yield_each;
            if crit_prob > 0.0 && f64::from(ctx.rng.randf()) < crit_prob {
                amount = amount.saturating_add(cfg.crit_extra_yield);
                any_crit = true;
            }
            total_pills = total_pills.saturating_add(amount);
            let om = brew_origins.get(idx).cloned().flatten();
            let entry = outputs_by_quality.entry(pill_quality).or_insert((0, om));
            entry.0 = entry.0.saturating_add(amount);
        } else if has_cap11 && f64::from(ctx.rng.randf()) < cap11_chance {
            mutated_count = mutated_count.saturating_add(1);
        }
    }
    for (pill_quality, (amount, origin_market)) in outputs_by_quality {
        if amount == 0 {
            continue;
        }
        let unit_val = (r_def.price.max(1.0) * (1.0 + 0.5 * (pill_quality as f64))).round();
        if let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items")) {
            last_item_id = Some(iid.to_string());
            ctx.db.upsert_item(
                iid,
                sim_data::ItemRecord {
                    id: iid.to_string(),
                    template_id: Some(recipe_id.to_owned()),
                    name: Some(r_def.name.clone()),
                    kind: Some("pill".to_owned()),
                    owner_id: Some(p_str.clone()),
                    qty: Some(f64::from(amount)),
                    value: Some(unit_val),
                    tier: Some(i64::from(recipe.tier.max(1))),
                    quality: Some(json!(pill_quality)),
                    origin_market,
                    ..sim_data::ItemRecord::default()
                },
            );
            let _ = sim_story::quests::stages::on_item_crafted(ctx.db, pid, iid, ctx.abs_season());
        }
        crate::codex_discovery::note_recipe(ctx.session, ctx.db, recipe_id);
    }
    let mutated_origin = brew_origins.into_iter().flatten().next();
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
                origin_market: mutated_origin,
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
    let old_lv = skill_lv as i32;
    if let Some(p) = ctx.db.people.get_mut(pid) {
        crate::actions::refining::add_skill_xp(p, "dan_dao", xp_gain, xp_per_lv, max_lv);
    }
    let new_lv =
        crate::actions::refining::refining_outcomes::skill_level_of(ctx.db, pid, "dan_dao");
    let mut rolled_stats = Vec::new();
    if let Some(q) = best_success_quality {
        rolled_stats.push(format!("Quality Q{q}"));
        rolled_stats.push(format!("Yield {total_pills} pill(s)"));
    }
    if mutated_count > 0 {
        rolled_stats.push(format!("Mutated: {mutated_count}x {mutated_id}"));
    }
    let outcome = crate::actions::refining::refining_outcomes::make_craft_outcome(
        crate::actions::refining::refining_outcomes::CraftOutcomeSpec {
            outcome: if succeeded == 0 {
                "cracked_billet"
            } else if any_crit {
                "crit"
            } else {
                "success"
            },
            succeeded: succeeded > 0,
            crit: any_crit,
            safe_fail: false,
            op: "alchemy_craft",
            item_id: last_item_id,
            item_name: Some(r_def.name.clone()),
            tier: Some(recipe.tier.saturating_sub(1) as i32),
            grade: best_success_quality.map(|q| q as i32),
            qty: total_pills,
            odds_pct: odds,
            fuel_lt: total_fuel as f64,
            fee_lt: total_gp_fee as f64,
            refund_lt: 0.0,
            xp_gained: xp_gain,
            old_skill_level: old_lv,
            new_skill_level: new_lv,
            rolled_stats,
            exhaustion_seasons: 0,
        },
    );
    let msg_q = best_success_quality.unwrap_or(0);
    crate::actions::refining::refining_outcomes::ack_with_craft(
        "craft",
        format!(
            "crafted {succeeded}/{qty}x {} ({total_pills} pills q={msg_q}, odds {odds:.1}%, paid {} LT)",
            r_def.name, kiln_quote.total_lt
        ),
        outcome,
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
