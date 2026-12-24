//! Crafting, talisman slotting, tier raise, herb garden, and beast-active helpers.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_state::{Holder, MoneyCause};

use crate::actions::{ActionCtx, ack, err, parse_item_id, parse_person_id};

pub(super) fn handle_craft(
    pid: sim_core::PersonId,
    recipe_id: &str,
    qty: u32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(gd) = ctx.game_data else {
        return err("unknown_recipe", format!("Unknown recipe '{recipe_id}'."));
    };
    let Some(r_def) = gd.items_recipes.recipes.get_by_key(recipe_id) else {
        return err(
            "unknown_recipe",
            format!("Unknown alchemy recipe '{recipe_id}'."),
        );
    };
    let Some(recipe) = sim_rules::crafting::alchemy::recipe_from_gd(gd, recipe_id) else {
        return err(
            "unknown_recipe",
            format!("Unknown alchemy recipe '{recipe_id}'."),
        );
    };
    let cfg = sim_rules::crafting::alchemy::alchemy_config_from_gd(gd);
    let (skill_lv, hoa_purity, ngo_tinh) = ctx.db.people.get(pid).map_or((0_i64, 0.0, 50.0), |p| {
        let sk = p
            .skills
            .as_ref()
            .and_then(|m| m.get("dan_dao"))
            .map_or(0, |s| s.level);
        let hoa = p
            .linh_can
            .as_ref()
            .and_then(|lc| lc.get("elements")?.get("hoa")?.as_f64())
            .unwrap_or(0.0);
        let ngo = p.thien_phu.as_ref().map_or(50.0, |tp| tp.ngo_tinh);
        (sk, hoa, ngo)
    });
    if skill_lv + 1 < recipe.min_level {
        return err(
            "skill_too_low",
            format!(
                "{} needs Đan Đạo level {} (you have {skill_lv}).",
                recipe.name, recipe.min_level
            ),
        );
    }
    let p_str = pid.to_string();
    let mut pool: Vec<(sim_core::ItemId, String, f64, f64, f64)> = ctx
        .db
        .items_by_owner(&p_str)
        .iter()
        .copied()
        .filter_map(|iid| {
            let it = ctx.db.items.get(iid)?;
            if it.owner_id.as_deref() != Some(p_str.as_str())
                || it.bound == Some(true)
                || it.reserved == Some(true)
                || it.consigned == Some(true)
            {
                return None;
            }
            let tpl = it.template_id.clone()?;
            let stack = it.qty.unwrap_or(1.0).max(0.0);
            let age = it.extras.get("age").and_then(Value::as_f64).unwrap_or(1.0);
            Some((iid, tpl, stack, age, it.value.unwrap_or(10.0).max(1.0)))
        })
        .collect();
    let mut plan_take: Vec<(sim_core::ItemId, f64)> = Vec::new();
    for ing in &recipe.ingredients {
        match ing {
            sim_rules::crafting::alchemy::RecipeIngredient::MainHerb {
                herb_id,
                min_age,
                qty: need_each,
            } => {
                let mut need = f64::from((*need_each).saturating_mul(qty));
                for row in &mut pool {
                    if need <= 1e-6 {
                        break;
                    }
                    if row.1 == *herb_id && row.3 + 1e-6 >= *min_age && row.2 > 1e-6 {
                        let take = row.2.min(need);
                        row.2 -= take;
                        need -= take;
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
            sim_rules::crafting::alchemy::RecipeIngredient::ElementValue { element, value } => {
                let mut need_val = (*value) * f64::from(qty);
                for row in &mut pool {
                    if need_val <= 1e-6 {
                        break;
                    }
                    let matches_el = gd.items_herbs.herbs.get_by_key(&row.1).is_some_and(|h| {
                        h.element == *element || h.elements.iter().any(|e| e == element)
                    });
                    if matches_el && row.2 > 1e-6 {
                        let unit_v = row.4.max(1.0);
                        let take = row.2.min((need_val / unit_v).ceil().max(1.0));
                        row.2 -= take;
                        need_val -= take * unit_v;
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
    let cost = (sim_rules::crafting::alchemy::fuel_cost(&cfg, &recipe, 1.0).max(0) as f64)
        * f64::from(qty);
    let holder: Holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < cost {
        return err("insufficient_stones", "insufficient stones for fuel");
    }
    for (iid, take_qty) in plan_take {
        let left = ctx.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0) - take_qty;
        if left <= 1e-6 {
            let _ = ctx.db.remove_item(iid);
        } else if let Some(it) = ctx.db.items.get_mut(iid) {
            it.qty = Some(left);
        }
    }
    if cost > 0.0 {
        let _ = ctx
            .db
            .ledger
            .burn(&holder, cost, &MoneyCause::Custom("burn_craft".to_owned()));
    }
    let odds = sim_rules::crafting::alchemy::success_chance(
        &cfg,
        gd,
        sim_rules::crafting::alchemy::AlchemyOddsInput {
            difficulty: recipe.difficulty,
            skill_level: skill_lv,
            hoa_purity,
            ngo_tinh,
            alchemy_success_stat: 0.0,
            seat_craft_divider_pts: 0.0,
        },
    )
    .total;
    let mut succeeded = 0u32;
    for _ in 0..qty {
        if f64::from(ctx.rng.randf()) * 100.0 <= odds {
            succeeded += 1;
        }
    }
    let yield_each = r_def.yield_count.max(1);
    let unit_val = r_def.price.max(20.0);
    if succeeded > 0
        && let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items"))
    {
        ctx.db.upsert_item(
            iid,
            sim_data::ItemRecord {
                id: iid.to_string(),
                template_id: Some(recipe_id.to_owned()),
                name: Some(r_def.name.clone()),
                kind: Some("pill".to_owned()),
                owner_id: Some(p_str),
                qty: Some(f64::from(succeeded * yield_each)),
                value: Some(unit_val),
                tier: Some(i64::from(recipe.tier.max(1))),
                ..sim_data::ItemRecord::default()
            },
        );
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.season_time_used =
            Some((p.season_time_used.unwrap_or(0.0) + 0.25 * f64::from(qty)).min(1.0));
    }
    ack(
        "craft",
        format!(
            "crafted {succeeded}/{qty}x {} (odds {odds:.1}%, paid {cost:.0} LT)",
            r_def.name
        ),
    )
}

pub(super) fn handle_slot_talisman(
    pid: sim_core::PersonId,
    template_id: &str,
    target_item_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let valid_tpl = !template_id.is_empty()
        && ctx.game_data.is_some_and(|gd| {
            gd.crafting_talismans
                .talismans
                .get_by_key(template_id)
                .is_some()
        });
    if !valid_tpl {
        return err(
            "unknown_talisman",
            format!("unknown talisman template '{template_id}'"),
        );
    }
    let p_str = pid.to_string();
    let owned_ok = if let Some(iid_s) = target_item_id {
        parse_item_id(iid_s).is_some_and(|iid| {
            ctx.db.items.get(iid).is_some_and(|it| {
                it.owner_id.as_deref() == Some(p_str.as_str())
                    && it.template_id.as_deref() == Some(template_id)
            })
        })
    } else {
        ctx.db.items_by_owner(&p_str).iter().copied().any(|iid| {
            ctx.db.items.get(iid).is_some_and(|it| {
                it.template_id.as_deref() == Some(template_id)
                    && it.kind.as_deref().is_some_and(|k| k.contains("talisman"))
            })
        })
    };
    if !owned_ok {
        return err(
            "not_owned",
            format!("You do not own a '{template_id}' talisman."),
        );
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut list = p
            .slotted_talismans
            .as_ref()
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        let entry = Value::String(template_id.to_owned());
        if !list.contains(&entry) {
            list.push(entry);
        }
        p.slotted_talismans = Some(Value::Array(list));
    }
    ack("slot_talisman", format!("slotted {template_id}"))
}

pub(super) fn handle_tier_raise(
    pid: sim_core::PersonId,
    item_id: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(iid) = parse_item_id(item_id) else {
        return err(
            "not_owned",
            format!("item '{item_id}' is not an owned artifact"),
        );
    };
    let p_str = pid.to_string();
    let Some(cur_tier) = ctx
        .db
        .items
        .get(iid)
        .filter(|it| {
            it.owner_id.as_deref() == Some(p_str.as_str())
                && it.kind.as_deref() == Some("artifact")
                && it.consigned != Some(true)
                && it.reserved != Some(true)
        })
        .map(|it| it.tier.unwrap_or(1))
    else {
        return err(
            "not_owned",
            format!("item '{item_id}' is not an owned artifact"),
        );
    };
    if cur_tier >= 5 {
        return err("max_tier", "Artifact is already at maximum tier 5.");
    }
    let realm_idx = ctx.db.people.get(pid).map_or(0, |p| p.realm_index);
    if cur_tier > realm_idx {
        return err(
            "realm_too_low",
            format!("Raising past tier {cur_tier} requires realm {cur_tier}."),
        );
    }
    let Some(mid) = ctx.db.items_by_owner(&p_str).iter().copied().find(|&mid| {
        mid != iid
            && ctx.db.items.get(mid).is_some_and(|it| {
                it.bound != Some(true)
                    && it.reserved != Some(true)
                    && it.consigned != Some(true)
                    && matches!(
                        it.kind.as_deref(),
                        Some("material" | "ore" | "beast_material" | "special")
                    )
            })
    }) else {
        return err("missing_materials", "Requires at least 1 forging material.");
    };
    let cost = 100.0 * (cur_tier.max(1) as f64);
    let holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < cost {
        return err("insufficient_stones", "insufficient stones");
    }
    let _ = ctx
        .db
        .ledger
        .burn(&holder, cost, &MoneyCause::Custom("tier_raise".to_owned()));
    let left = ctx.db.items.get(mid).and_then(|it| it.qty).unwrap_or(1.0) - 1.0;
    if left <= 1e-6 {
        let _ = ctx.db.remove_item(mid);
    } else if let Some(it) = ctx.db.items.get_mut(mid) {
        it.qty = Some(left);
    }
    let odds = ctx.game_data.map_or(65.0, |gd| {
        let req = sim_rules::crafting::refinery::RefineRequest {
            op: sim_rules::crafting::refinery::OP_TIER_RAISE.to_owned(),
            tier: cur_tier.clamp(0, 4) as usize,
            from_tier: cur_tier.saturating_sub(1).clamp(0, 3) as usize,
            ..sim_rules::crafting::refinery::RefineRequest::default()
        };
        sim_rules::crafting::refinery::success_chance(gd, &req)
            .total
            .clamp(10.0, 95.0)
    });
    if f64::from(ctx.rng.randf()) * 100.0 > odds {
        return ack(
            "tier_raise",
            format!("tier raise of {item_id} failed (odds {odds:.1}%)"),
        );
    }
    if let Some(it) = ctx.db.items.get_mut(iid) {
        it.tier = Some((cur_tier + 1).min(5));
        it.value = Some((it.value.unwrap_or(100.0) * 1.4).round());
    }
    ack("tier_raise", format!("raised tier of {item_id}"))
}

pub(super) fn handle_plant_herb(
    pid: sim_core::PersonId,
    herb_id: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let Some(hdef) = (!herb_id.is_empty() && !herb_id.starts_with("__"))
        .then(|| gd.items_herbs.herbs.get_by_key(herb_id))
        .flatten()
    else {
        return err("unknown_herb", format!("Unknown herb '{herb_id}'."));
    };
    let (has_abode, grade, realm_idx, cur_plots) = match ctx.db.people.get(pid) {
        Some(p) => (
            p.home_id.as_deref().is_some_and(|s| !s.is_empty()) && p.abode_grade.unwrap_or(0) >= 1,
            p.abode_grade.unwrap_or(0).max(1),
            p.realm_index,
            p.extras
                .get("herb_plots")
                .and_then(Value::as_array)
                .map_or(0, Vec::len),
        ),
        None => return err("no_player", "character missing"),
    };
    if !has_abode {
        return err(
            "no_abode",
            "You need an abode or residence with plots to plant herbs.",
        );
    }
    let plot_cap = (grade as usize * 2).max(2);
    if cur_plots >= plot_cap {
        return err(
            "plots_full",
            format!("All {plot_cap} herb plot(s) are occupied."),
        );
    }
    if let Some(herb_rule) = sim_rules::crafting::herbs::herb_def_from_gd(gd, herb_id)
        && !sim_rules::crafting::herbs::is_seed_allowed_at_realm(
            &herb_rule,
            realm_idx,
            &[1, 2, 3, 4, 5],
        )
    {
        return err(
            "realm_too_low",
            format!("'{herb_id}' rarity exceeds your realm."),
        );
    }
    let p_str = pid.to_string();
    let Some(seed_iid) = ctx.db.items_by_owner(&p_str).iter().copied().find(|&iid| {
        ctx.db.items.get(iid).is_some_and(|it| {
            it.template_id.as_deref() == Some(herb_id)
                && matches!(it.kind.as_deref(), Some("herb" | "seed" | "herb_seed"))
                && it.bound != Some(true)
        })
    }) else {
        return err(
            "missing_seed",
            format!("You carry no '{herb_id}' herb/seed to plant."),
        );
    };
    let rem = ctx
        .db
        .items
        .get(seed_iid)
        .and_then(|it| it.qty)
        .unwrap_or(1.0)
        - 1.0;
    if rem <= 1e-6 {
        let _ = ctx.db.remove_item(seed_iid);
    } else if let Some(it) = ctx.db.items.get_mut(seed_iid) {
        it.qty = Some(rem);
    }
    let mature_age = (hdef.mature_years * 4.0).max(1.0);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut plots = p
            .extras
            .get("herb_plots")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        plots
            .push(json!({"herb_id": herb_id, "age": 0.0, "mature_age": mature_age, "ripe": false}));
        p.extras
            .insert("herb_plots".to_owned(), Value::Array(plots));
    }
    ack("plant", format!("planted {herb_id}"))
}

pub(super) fn handle_harvest_herb(
    pid: sim_core::PersonId,
    plot_idx_str: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Ok(idx) = plot_idx_str.parse::<usize>() else {
        return err("invalid_plot", format!("Invalid plot '{plot_idx_str}'."));
    };
    let (herb, age, mature) = {
        let Some(p) = ctx.db.people.get(pid) else {
            return err("no_player", "character missing");
        };
        let Some(plots) = p.extras.get("herb_plots").and_then(Value::as_array) else {
            return err("invalid_plot", format!("Plot {idx} is empty."));
        };
        let Some(plot) = plots.get(idx) else {
            return err("invalid_plot", format!("Plot {idx} is empty."));
        };
        (
            plot.get("herb_id")
                .and_then(Value::as_str)
                .unwrap_or("ngung_khi_thao")
                .to_owned(),
            plot.get("age").and_then(Value::as_f64).unwrap_or(0.0),
            plot.get("mature_age")
                .and_then(Value::as_f64)
                .unwrap_or(4.0),
        )
    };
    if age < mature {
        return err(
            "not_mature",
            format!("Plot {idx}: {herb} is not mature yet."),
        );
    }
    if let Some(p) = ctx.db.people.get_mut(pid)
        && let Some(Value::Array(plots)) = p.extras.get_mut("herb_plots")
        && idx < plots.len()
    {
        plots.remove(idx);
    }
    // Grant real herb ItemRecord from `gd.items_herbs`.
    let (hname, hval, hrarity) = ctx
        .game_data
        .and_then(|gd| gd.items_herbs.herbs.get_by_key(&herb))
        .map_or_else(
            || (herb.clone(), 12.0, 1_i64),
            |h| {
                (
                    h.name.clone(),
                    h.base_value.max(1.0),
                    i64::from(h.rarity.max(1)),
                )
            },
        );
    if let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items")) {
        ctx.db.upsert_item(
            iid,
            sim_data::ItemRecord {
                id: iid.to_string(),
                template_id: Some(herb.clone()),
                name: Some(hname.clone()),
                kind: Some("herb".to_owned()),
                owner_id: Some(pid.to_string()),
                qty: Some(1.0),
                value: Some(hval),
                rarity: Some(hrarity),
                ..sim_data::ItemRecord::default()
            },
        );
    }
    ack("harvest", format!("harvested {hname} from plot {idx}"))
}

pub(super) fn handle_set_beast_active(
    pid: sim_core::PersonId,
    beast_id: &str,
    active: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(bid) = parse_person_id(beast_id) else {
        return err("not_owned", "not_owned");
    };
    let p_str = pid.to_string();
    let owned = ctx
        .db
        .people
        .get(bid)
        .is_some_and(|b| b.is_beast && b.owner_id.as_deref() == Some(p_str.as_str()));
    if !owned {
        return err("not_owned", "not_owned");
    }
    if let Some(b) = ctx.db.people.get_mut(bid) {
        b.active_in_combat = Some(active);
    }
    ack("set_beast_active", format!("{beast_id}: active={active}"))
}

pub(super) fn is_player_at(ctx: &ActionCtx<'_>, pid: sim_core::PersonId, place_id: &str) -> bool {
    ctx.db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        == Some(place_id)
}
