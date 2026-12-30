//! Abode herb plant-plan & harvest-and-replant helpers split from `abode_beasts.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_data::{DataVal, GameData, HerbDef};
use sim_rules::crafting::herbs::{herb_def_from_gd, herb_value_gd, is_seed_allowed_at_realm};
use sim_state::{Holder, MarketKey, MoneyCause};

use crate::actions::land_density::herb_fit_at_place_for;
use crate::actions::{ActionCtx, ack, err, parse_place_id};

/// Parses a non-negative integer plot index from either integer or whole-float JSON (`plot: 0.0`).
pub(super) fn parse_plot_index(val: &Value) -> Option<u32> {
    if let Some(u) = val.as_u64() {
        return u32::try_from(u).ok();
    }
    if let Some(i) = val.as_i64() {
        return u32::try_from(i).ok();
    }
    if let Some(f) = val.as_f64()
        && f.is_finite()
        && f >= 0.0
        && f.fract().abs() < 1e-6
    {
        return u32::try_from(f.round() as i64).ok();
    }
    None
}

fn can_tend_home_field(ctx: &ActionCtx<'_>, pid: sim_core::PersonId) -> bool {
    ctx.db.people.get(pid).is_some_and(|p| {
        let h = p.home_id.as_deref().unwrap_or("");
        if h.is_empty() {
            return false;
        }
        p.location_id.as_deref() == Some(h) || sim_rules::dao::person_capabilities(p).contains(&14)
    })
}

fn seed_rarity_caps_from_gd(gd: &GameData) -> Vec<i64> {
    gd.session_actions
        .sections
        .get("field")
        .and_then(|field| field.get("seed_rarity_by_realm"))
        .and_then(DataVal::as_list)
        .map(|l| l.iter().filter_map(DataVal::as_i64).collect())
        .filter(|v: &Vec<i64>| !v.is_empty())
        .unwrap_or_else(|| vec![3, 4, 5, 6, 6])
}

/// Resolves the canonical market pool key (WITHOUT `"mk:"` prefix) serving `pid`'s home place.
pub(super) fn resolve_home_market_key(
    ctx: &ActionCtx<'_>,
    pid: sim_core::PersonId,
) -> Option<MarketKey> {
    let place_s = ctx.db.people.get(pid).and_then(|p| {
        p.home_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or(p.location_id.as_deref())
    });
    let reg_id = place_s
        .and_then(parse_place_id)
        .and_then(|lid| ctx.db.places.get(lid))
        .and_then(|pl| pl.region_id.clone());
    if let Some(rid) = reg_id.as_deref() {
        let mk_id = sim_world::economy::market_of_region(ctx.db, rid);
        if let Some(stripped) = mk_id.strip_prefix("mk:")
            && ctx.db.markets.contains_key(&mk_id)
        {
            return Some(MarketKey(stripped.to_owned()));
        }
        if let Some((k, _)) = ctx
            .db
            .markets
            .iter()
            .find(|(_, m)| match m.fields.get("regions") {
                Some(Value::Array(arr)) => arr.iter().any(|v| v.as_str() == Some(rid)),
                Some(Value::Object(map)) => map.contains_key(rid),
                _ => false,
            })
        {
            let stripped = k.strip_prefix("mk:").unwrap_or(k.as_str());
            return Some(MarketKey(stripped.to_owned()));
        }
    }
    ctx.db
        .people
        .get(pid)
        .and_then(|p| p.sect_id.as_deref())
        .filter(|sid| !sid.is_empty() && ctx.db.markets.contains_key(&format!("mk:{sid}")))
        .map(|sid| MarketKey(sid.to_owned()))
}

pub(super) fn op_apply_plant_plan(
    pid: sim_core::PersonId,
    plan_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let saved_plan = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.extras.get("plant_plan"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let plan = plan_opt
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or(saved_plan)
        .unwrap_or_default();
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let recipe_opt = (!plan.is_empty() && !plan.starts_with("__"))
        .then(|| sim_rules::crafting::alchemy::recipe_from_gd(gd, &plan))
        .flatten();
    let direct_herb_opt = if recipe_opt.is_none() && !plan.is_empty() && !plan.starts_with("__") {
        gd.items_herbs.herbs.get_by_key(&plan).map(|h| h.id.clone())
    } else {
        None
    };
    if recipe_opt.is_none() && direct_herb_opt.is_none() {
        return err("no_recipe", "no_recipe");
    }
    if !can_tend_home_field(ctx, pid) {
        return err(
            "not_at_abode",
            "Return to your abode (or hold Portable Cave Abode) to apply a plant plan.",
        );
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras
            .insert("plant_plan".to_owned(), Value::String(plan.clone()));
    }
    // Execute immediate harvest-and-plant for the plan's herbs at abode or with Cap #14.
    let mut planted = 0_usize;
    let mut harvested = 0_usize;
    {
        let seed_rarities = seed_rarity_caps_from_gd(gd);
        let realm_idx = ctx.db.people.get(pid).map_or(0, |p| p.realm_index);
        let home_pl = ctx
            .db
            .people
            .get(pid)
            .and_then(|p| p.home_id.as_deref())
            .and_then(parse_place_id)
            .and_then(|lid| ctx.db.places.get(lid));
        let is_plantable_herb = |hid: &str| -> bool {
            let Some(hd) = gd.items_herbs.herbs.get_by_key(hid) else {
                return false;
            };
            herb_def_from_gd(gd, hid)
                .is_some_and(|hr| is_seed_allowed_at_realm(&hr, realm_idx, &seed_rarities))
                && home_pl.is_none_or(|pl| {
                    herb_fit_at_place_for(gd, hd, pl, ctx.db, ctx.db.people.get(pid)).plantable
                })
        };
        let mut main_herbs: Vec<String> = Vec::new();
        if let Some(ref hid) = direct_herb_opt {
            main_herbs.push(hid.clone());
        } else if let Some(ref recipe) = recipe_opt {
            for ing in &recipe.ingredients {
                if let sim_rules::crafting::alchemy::RecipeIngredient::MainHerb { herb_id, .. } =
                    ing
                    && !main_herbs.contains(herb_id)
                {
                    main_herbs.push(herb_id.clone());
                }
            }
            // RC16-5A-03 / T-047: include matching plantable realm-allowed herbs for ElementValue
            // ingredients so Plant Plan covers full recipe ingredients (both pure ElementValue
            // recipes and hybrid MainHerb + ElementValue recipes).
            for ing in &recipe.ingredients {
                if let sim_rules::crafting::alchemy::RecipeIngredient::ElementValue {
                    element, ..
                } = ing
                    && !main_herbs.iter().any(|hid| {
                        gd.items_herbs.herbs.get_by_key(hid).is_some_and(|hd| {
                            (hd.element == *element || hd.elements.iter().any(|e| e == element))
                                && is_plantable_herb(&hd.id)
                        })
                    })
                    && let Some(best_id) = gd
                        .items_herbs
                        .herbs
                        .iter()
                        .filter(|(_, _, hd)| {
                            (hd.element == *element || hd.elements.iter().any(|e| e == element))
                                && is_plantable_herb(&hd.id)
                        })
                        .min_by(|(_, _, a), (_, _, b)| {
                            a.seed_price
                                .total_cmp(&b.seed_price)
                                .then_with(|| a.id.cmp(&b.id))
                        })
                        .map(|(_, _, hd)| hd.id.clone())
                    && !main_herbs.contains(&best_id)
                {
                    main_herbs.push(best_id);
                }
            }
        }
        let p_str = pid.to_string();
        let mut ripe_plots: Vec<u32> = ctx
            .db
            .items_by_owner(&p_str)
            .iter()
            .filter_map(|&iid| {
                let it = ctx.db.items.get(iid)?;
                if it.kind.as_deref() != Some("herb")
                    || it.lost == Some(true)
                    || it.qty.unwrap_or(1.0) <= 0.0
                    || it
                        .extras
                        .get("destroyed_year")
                        .is_some_and(|v| !v.is_null())
                {
                    return None;
                }
                let p_idx = parse_plot_index(it.plot.as_ref()?)?;
                let tpl = it
                    .template_id
                    .as_deref()
                    .filter(|s| !s.is_empty())
                    .or_else(|| {
                        it.template
                            .as_ref()
                            .and_then(Value::as_str)
                            .filter(|s| !s.is_empty())
                    })?;
                let eff_min_y =
                    super::abode_herbs_batch::effective_harvest_min_years(gd, Some(&plan), tpl);
                let age_y = it
                    .age
                    .or_else(|| it.extras.get("age").and_then(Value::as_f64))
                    .unwrap_or(0.0);
                (age_y + 1e-9 >= eff_min_y).then_some(p_idx)
            })
            .collect();
        if let Some(arr) = ctx
            .db
            .people
            .get(pid)
            .and_then(|p| p.extras.get("herb_plots"))
            .and_then(Value::as_array)
        {
            for (idx, slot) in arr.iter().enumerate() {
                if slot.is_null() {
                    continue;
                }
                let tpl = slot
                    .get("herb_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or("ngung_khi_thao");
                let eff_min_y =
                    super::abode_herbs_batch::effective_harvest_min_years(gd, Some(&plan), tpl);
                let age = slot.get("age").and_then(Value::as_f64).unwrap_or(0.0);
                let mat = slot
                    .get("mature_age")
                    .and_then(Value::as_f64)
                    .unwrap_or(4.0)
                    .max(eff_min_y * 4.0);
                if age + 1e-9 >= mat && !ripe_plots.contains(&(idx as u32)) {
                    ripe_plots.push(idx as u32);
                }
            }
        }
        ripe_plots.sort();
        for (i, p_idx) in ripe_plots.into_iter().enumerate() {
            let want = main_herbs
                .get(i % main_herbs.len().max(1))
                .map(String::as_str);
            // RC15-5A-61: a harvest whose replant failed is not a planted plot.
            let mut replanted = false;
            let rep = harvest_and_replant(pid, p_idx, want, &mut replanted, ctx);
            if matches!(rep, Reply::ActionAck { .. }) {
                harvested += 1;
                planted += usize::from(replanted);
            }
        }
        // Fill every fallow plot cycling through plan herbs until plots or seeds run out (`T-047`).
        if !main_herbs.is_empty() {
            let max_attempts = 64_usize;
            let mut consecutive_fails = 0_usize;
            for h_idx in 0..max_attempts {
                let herb = &main_herbs[h_idx % main_herbs.len()];
                let rep = crate::actions::economy::plant_herb_from_plan(pid, herb, ctx);
                if matches!(rep, Reply::ActionAck { .. }) {
                    planted += 1;
                    consecutive_fails = 0;
                } else {
                    if matches!(
                        &rep,
                        Reply::Error { error }
                            if matches!(
                                error.code.as_str(),
                                "plots_full" | "no_free_plot" | "no_abode" | "not_at_abode"
                            )
                    ) {
                        break;
                    }
                    consecutive_fails += 1;
                    if consecutive_fails >= main_herbs.len() {
                        break;
                    }
                }
            }
        }
    }
    ack(
        "apply_plant_plan",
        format!("applied plant plan '{plan}' (harvested={harvested}, planted={planted})"),
    )
}

pub(super) fn pay_seed_cost_local(
    ctx: &mut ActionCtx<'_>,
    pid: sim_core::PersonId,
    seed_cost: f64,
) -> Option<Reply> {
    if seed_cost <= 0.0 {
        return None;
    }
    let holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) < seed_cost {
        return Some(err(
            "insufficient_stones",
            format!("insufficient stones (need {seed_cost:.0} LT)"),
        ));
    }
    // RC5A-P1-20: MarketKey MUST NOT carry a second `"mk:"` prefix (credits `Holder::Pool(MarketKey("s<id>"))`).
    let res = if let Some(mk_key) = resolve_home_market_key(ctx, pid) {
        ctx.db.ledger.transfer(
            &holder,
            &Holder::Pool(mk_key),
            seed_cost,
            &MoneyCause::Moved("herb_seed".to_owned()),
        )
    } else {
        ctx.db.ledger.burn(
            &holder,
            seed_cost,
            &MoneyCause::Custom("herb_seed".to_owned()),
        )
    };
    if let Err(e) = res {
        return Some(err("insufficient_stones", e.to_string()));
    }
    None
}

fn has_home_market_access(ctx: &ActionCtx<'_>, pid: sim_core::PersonId) -> bool {
    let place_s = ctx.db.people.get(pid).and_then(|p| {
        p.home_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or(p.location_id.as_deref())
    });
    let Some(pl) = place_s
        .and_then(parse_place_id)
        .and_then(|lid| ctx.db.places.get(lid))
    else {
        return false;
    };
    if pl.extras.get("destroyed").and_then(Value::as_bool) == Some(true)
        || pl
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
        || pl.extras.get("closed").and_then(Value::as_bool) == Some(true)
    {
        return false;
    }
    if pl.market.unwrap_or(false) {
        return true;
    }
    let Some(mk_key) = resolve_home_market_key(ctx, pid) else {
        return false;
    };
    let p_sect = ctx.db.people.get(pid).and_then(|p| p.sect_id.as_deref());
    if let Ok(sid) = mk_key.0.parse::<sim_core::SectId>()
        && let Some(sect) = ctx.db.sects.get(sid)
    {
        if sect.status.as_deref().unwrap_or("active") != "active" {
            return false;
        }
        let open_dial = sect
            .dials
            .as_ref()
            .and_then(|d| d.get("openness"))
            .and_then(Value::as_i64)
            .unwrap_or(2);
        if open_dial <= 0 && p_sect != Some(mk_key.0.as_str()) {
            return false;
        }
    }
    true
}

/// Direct `Replant` command (`T-047`): always re-sows the harvested plot's own `herb_id`,
/// ignoring any stale caller/dropdown default so plot species never silently drift.
pub(super) fn op_harvest_and_replant(
    pid: sim_core::PersonId,
    plot_index: u32,
    _herb_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    harvest_and_replant(pid, plot_index, None, &mut false, ctx)
}

/// Harvests a ripe plot, then replants it; `replanted` turns `true` only when a new herb is set.
pub(super) fn harvest_and_replant(
    pid: sim_core::PersonId,
    plot_index: u32,
    herb_opt: Option<&str>,
    replanted: &mut bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    if !can_tend_home_field(ctx, pid) {
        return err("not_at_abode", "Return to your abode to harvest plots.");
    }
    let requested_herb = herb_opt
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let idx = plot_index as usize;
    let p_str = pid.to_string();
    let seed_rarities = seed_rarity_caps_from_gd(gd);
    // RC15-5A-63: the harvest and the replant may each add an item, so check room up front.
    if !crate::actions::can_alloc_table_ids(ctx.db, "items", 2) {
        return err("alloc_failed", "No room is left for new items.");
    }

    // Primary canonical path: item-backed planted herbs in `db.items` with `plot == plot_index`.
    let item_plot_match = ctx
        .db
        .items_by_owner(&p_str)
        .iter()
        .copied()
        .find_map(|iid| {
            let it = ctx.db.items.get(iid)?;
            if it.kind.as_deref() != Some("herb")
                || it.lost == Some(true)
                || it.qty.unwrap_or(1.0) <= 0.0
                || it
                    .extras
                    .get("destroyed_year")
                    .is_some_and(|v| !v.is_null())
            {
                return None;
            }
            if parse_plot_index(it.plot.as_ref()?) != Some(plot_index) {
                return None;
            }
            let tpl = it
                .template_id
                .as_deref()
                .filter(|s| !s.is_empty())
                .or_else(|| {
                    it.template
                        .as_ref()
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                })
                .unwrap_or("ngung_khi_thao")
                .to_owned();
            Some((iid, tpl, it.age.unwrap_or(0.0)))
        });
    if let Some((planted_iid, old_herb, age_years)) = item_plot_match {
        let old_hdef = gd.items_herbs.herbs.get_by_key(&old_herb);
        let mature_years =
            herb_def_from_gd(gd, &old_herb).map_or(1.0, |h| h.mature_years.max(0.25));
        if age_years + 1e-9 < mature_years {
            return err(
                "not_mature",
                format!("Plot {idx} ({old_herb}) is not mature yet."),
            );
        }
        let harvested_val = herb_value_gd(gd, &old_herb, age_years)
            .unwrap_or_else(|| old_hdef.map_or(12.0, |oh| oh.base_value.max(1.0)));
        let origin_market = resolve_home_market_key(ctx, pid).map(|mk| format!("mk:{}", mk.0));
        // Complete harvest unconditionally BEFORE attempting replant, stamping `origin_market`.
        if let Some(it) = ctx.db.items.get_mut(planted_iid) {
            it.plot = None;
            it.qty = Some(it.qty.unwrap_or(1.0).max(1.0));
            if let Some(oh) = old_hdef {
                it.name = Some(oh.name.clone());
            }
            it.value = Some(harvested_val.max(1.0));
            if let Some(ref om) = origin_market {
                it.origin_market = Some(om.clone());
            }
        }
        crate::codex_discovery::note_herb(ctx.session, ctx.db, &old_herb, "known");
        let replant_herb = requested_herb.unwrap_or_else(|| old_herb.clone());
        let Some(replant_hdef) = gd.items_herbs.herbs.get_by_key(&replant_herb) else {
            return ack(
                "harvest_and_replant",
                format!(
                    "harvested plot {plot_index} ({old_herb}); unknown replant '{replant_herb}'"
                ),
            );
        };
        return finish_replant(
            ctx,
            ReplantReq {
                pid,
                p_str: &p_str,
                plot_index,
                old_herb: &old_herb,
                replant_herb: &replant_herb,
                replant_hdef,
                seed_rarities: &seed_rarities,
            },
            replanted,
        );
    }

    // Legacy `extras["herb_plots"]` read-through path (harvests using `old_hdef`, never `replant_hdef`!).
    let (old_herb, age, mature) = {
        let Some(p) = ctx.db.people.get(pid) else {
            return err("no_player", "character missing");
        };
        let Some(plots) = p.extras.get("herb_plots").and_then(Value::as_array) else {
            return err("invalid_plot", format!("Plot {idx} does not exist."));
        };
        let Some(slot) = plots.get(idx) else {
            return err("invalid_plot", format!("Plot {idx} does not exist."));
        };
        if slot.is_null() {
            return err("empty_plot", format!("Plot {idx} is empty."));
        }
        (
            slot.get("herb_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or("ngung_khi_thao")
                .to_owned(),
            slot.get("age").and_then(Value::as_f64).unwrap_or(0.0),
            slot.get("mature_age")
                .and_then(Value::as_f64)
                .unwrap_or(4.0),
        )
    };
    if age < mature {
        return err(
            "not_mature",
            format!("Plot {idx} ({old_herb}) is not mature yet."),
        );
    }
    let age_years = (age / 4.0).max(0.25);
    let old_hdef = gd.items_herbs.herbs.get_by_key(&old_herb);
    let harvested_val = herb_value_gd(gd, &old_herb, age_years)
        .unwrap_or_else(|| old_hdef.map_or(12.0, |oh| oh.base_value.max(1.0)));
    let (old_name, old_rar, old_el) = old_hdef.map_or_else(
        || (old_herb.clone(), 1_i64, None),
        |oh| {
            (
                oh.name.clone(),
                i64::from(oh.rarity.max(1)),
                (!oh.element.is_empty()).then(|| oh.element.clone()),
            )
        },
    );
    if let Some(p) = ctx.db.people.get_mut(pid)
        && let Some(Value::Array(plots)) = p.extras.get_mut("herb_plots")
        && idx < plots.len()
    {
        plots[idx] = Value::Null;
    }
    let origin_market = resolve_home_market_key(ctx, pid).map(|mk| format!("mk:{}", mk.0));
    if let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items")) {
        ctx.db.upsert_item(
            iid,
            sim_data::ItemRecord {
                id: iid.to_string(),
                template_id: Some(old_herb.clone()),
                name: Some(old_name),
                kind: Some("herb".to_owned()),
                owner_id: Some(pid.to_string()),
                qty: Some(1.0),
                age: Some(age_years),
                value: Some(harvested_val.max(1.0)),
                rarity: Some(old_rar),
                element: old_el,
                origin_market,
                ..sim_data::ItemRecord::default()
            },
        );
        let _ = crate::codex_discovery::record_codex_discovery(
            ctx.session,
            ctx.db,
            "herbs",
            &old_herb,
            "known",
        );
    }
    let replant_herb = requested_herb.unwrap_or_else(|| old_herb.clone());
    let Some(replant_hdef) = gd.items_herbs.herbs.get_by_key(&replant_herb) else {
        return ack(
            "harvest_and_replant",
            format!("harvested plot {plot_index} ({old_herb}); unknown replant '{replant_herb}'"),
        );
    };
    finish_replant(
        ctx,
        ReplantReq {
            pid,
            p_str: &p_str,
            plot_index,
            old_herb: &old_herb,
            replant_herb: &replant_herb,
            replant_hdef,
            seed_rarities: &seed_rarities,
        },
        replanted,
    )
}

struct ReplantReq<'a> {
    pid: sim_core::PersonId,
    p_str: &'a str,
    plot_index: u32,
    old_herb: &'a str,
    replant_herb: &'a str,
    replant_hdef: &'a HerbDef,
    seed_rarities: &'a [i64],
}

fn finish_replant(ctx: &mut ActionCtx<'_>, req: ReplantReq<'_>, replanted: &mut bool) -> Reply {
    let ReplantReq {
        pid,
        p_str,
        plot_index,
        old_herb,
        replant_herb,
        replant_hdef,
        seed_rarities,
    } = req;
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    if let Some(home_pl) = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.home_id.as_deref())
        .and_then(parse_place_id)
        .and_then(|lid| ctx.db.places.get(lid))
        && !herb_fit_at_place_for(gd, replant_hdef, home_pl, ctx.db, ctx.db.people.get(pid))
            .plantable
    {
        return ack(
            "harvest_and_replant",
            format!(
                "harvested plot {plot_index} ({old_herb}); '{replant_herb}' cannot grow in this climate"
            ),
        );
    }
    let realm_idx = ctx.db.people.get(pid).map_or(0, |p| p.realm_index);
    if let Some(seed_iid) = find_usable_seed(ctx, p_str, replant_herb) {
        consume_one_seed(ctx, seed_iid);
    } else {
        if let Some(herb_rule) = herb_def_from_gd(gd, replant_herb)
            && !is_seed_allowed_at_realm(&herb_rule, realm_idx, seed_rarities)
        {
            return ack(
                "harvest_and_replant",
                format!(
                    "harvested plot {plot_index} ({old_herb}); realm too low to buy '{replant_herb}' seed"
                ),
            );
        }
        let seed_cost = replant_hdef.seed_price.max(0.0).round();
        if seed_cost <= 0.0 || !has_home_market_access(ctx, pid) {
            return ack(
                "harvest_and_replant",
                format!("harvested plot {plot_index} ({old_herb}); missing '{replant_herb}' seed"),
            );
        }
        if pay_seed_cost_local(ctx, pid, seed_cost).is_some() {
            return ack(
                "harvest_and_replant",
                format!(
                    "harvested plot {plot_index} ({old_herb}); insufficient LT to buy '{replant_herb}' seed"
                ),
            );
        }
    }
    insert_item_herb_plot(ctx, pid, plot_index, replant_herb, replant_hdef);
    *replanted = true;
    ack(
        "harvest_and_replant",
        format!("harvested {old_herb} & replanted plot {plot_index} with {replant_herb}"),
    )
}

fn insert_item_herb_plot(
    ctx: &mut ActionCtx<'_>,
    pid: sim_core::PersonId,
    plot_index: u32,
    herb_id: &str,
    hdef: &HerbDef,
) {
    if let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items")) {
        ctx.db.upsert_item(
            iid,
            sim_data::ItemRecord {
                id: iid.to_string(),
                template_id: Some(herb_id.to_owned()),
                name: Some(hdef.name.clone()),
                kind: Some("herb".to_owned()),
                owner_id: Some(pid.to_string()),
                qty: Some(1.0),
                age: Some(0.0),
                plot: Some(json!(plot_index)),
                value: Some(hdef.base_value.max(1.0)),
                rarity: Some(i64::from(hdef.rarity.max(1))),
                element: (!hdef.element.is_empty()).then(|| hdef.element.clone()),
                ..sim_data::ItemRecord::default()
            },
        );
    }
}

fn find_usable_seed(ctx: &ActionCtx<'_>, p_str: &str, herb: &str) -> Option<sim_core::ItemId> {
    ctx.db.items_by_owner(p_str).iter().copied().find(|&iid| {
        ctx.db.items.get(iid).is_some_and(|it| {
            // Only true seed items with qty > 0 & !lost may replant; exclude harvested `"herb"` items.
            matches!(it.kind.as_deref(), Some("seed" | "herb_seed"))
                && it.qty.unwrap_or(1.0) > 0.0
                && !it.bound.unwrap_or(false)
                && !it.reserved.unwrap_or(false)
                && !it.consigned.unwrap_or(false)
                && !it.lost.unwrap_or(false)
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && it
                    .plot
                    .as_ref()
                    .and_then(Value::as_f64)
                    .is_none_or(|p| p < 0.0)
                && (it.template_id.as_deref() == Some(herb)
                    || it.template.as_ref().and_then(Value::as_str) == Some(herb))
        })
    })
}

fn consume_one_seed(ctx: &mut ActionCtx<'_>, seed_iid: sim_core::ItemId) {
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
}
