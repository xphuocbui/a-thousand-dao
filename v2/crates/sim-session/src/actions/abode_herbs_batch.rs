//! Opt-in retreat auto-harvest & replant batching (`T-047`, `RC-W5AR5-02`) split from `abode_herbs.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::PersonId;
use sim_data::{GameData, PersonRecord};
use sim_rules::crafting::alchemy::{RecipeIngredient, recipe_from_gd};
use sim_rules::crafting::herbs::{
    herb_def_from_gd, herb_equiv_params_from_gd, is_basic_herb, value_at,
};
use sim_state::{SessionState, WorldDb};

use crate::actions::{ActionCtx, ack, err};
use crate::host::SimHost;

use super::abode_herbs::{harvest_and_replant, parse_plot_index};

/// Result of running one seasonal opt-in auto-harvest & replant pass during retreat (`T-047`).
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub(crate) struct RetreatHerbBatchOutcome {
    pub(crate) harvested: u32,
    pub(crate) replanted: u32,
    pub(crate) batch_ready: bool,
}

/// Returns `true` when opt-in Herb Auto-Harvest & Replant Batching is enabled (`T-047`).
/// Defaults strictly to `false` so standard retreat stop-on-ripe behavior is preserved.
#[must_use]
pub(crate) fn auto_harvest_replant_enabled(
    session: &SessionState,
    person: Option<&PersonRecord>,
) -> bool {
    if let Some(&b) = session.retreat_wake_prefs.get("auto_harvest_replant") {
        return b;
    }
    person
        .and_then(|p| p.extras.get("auto_harvest_replant"))
        .and_then(Value::as_bool)
        .unwrap_or(false)
}

/// Resolves the active batch/plan target: explicit `target_id` first, falling back to `plant_plan`.
#[must_use]
pub(super) fn resolve_batch_target<'a>(
    person: Option<&'a PersonRecord>,
    target_id: Option<&'a str>,
) -> Option<&'a str> {
    target_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            person
                .and_then(|p| p.extras.get("plant_plan"))
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
        })
}

/// Computes the minimum harvest age (in years) for `herb_tpl` given an optional active recipe
/// target (`RC-W5AR5-02`): honors `MainHerb.min_age` so breakthrough herbs (e.g. `hoang_tinh_sam`
/// needing `40y` for `truc_co_dan` while `mature_years == 10y`) are never harvested early.
#[must_use]
pub(super) fn effective_harvest_min_years(
    gd: &GameData,
    target_opt: Option<&str>,
    herb_tpl: &str,
) -> f64 {
    let mut min_y = herb_def_from_gd(gd, herb_tpl).map_or(1.0, |h| h.mature_years.max(0.25));
    if let Some(target) = target_opt.map(str::trim).filter(|s| !s.is_empty())
        && let Some(recipe) = recipe_from_gd(gd, target)
    {
        for ing in &recipe.ingredients {
            if let RecipeIngredient::MainHerb {
                herb_id, min_age, ..
            } = ing
                && herb_id == herb_tpl
            {
                min_y = min_y.max(*min_age);
            }
        }
    }
    min_y
}

/// Toggles opt-in Herb Auto-Harvest & Replant Batching via `Command::AbodeOp`.
pub(super) fn op_set_auto_harvest_replant(
    pid: PersonId,
    work_id: Option<&str>,
    herb_id: Option<&str>,
    seasons: Option<u32>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let parsed_arg =
        work_id
            .or(herb_id)
            .and_then(|raw| match raw.trim().to_ascii_lowercase().as_str() {
                "true" | "1" | "on" | "yes" | "enable" | "enabled" => Some(true),
                "false" | "0" | "off" | "no" | "disable" | "disabled" => Some(false),
                _ => None,
            });
    let enabled = parsed_arg
        .or_else(|| seasons.map(|s| s > 0))
        .unwrap_or_else(|| !auto_harvest_replant_enabled(ctx.session, ctx.db.people.get(pid)));
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    ctx.session
        .retreat_wake_prefs
        .insert("auto_harvest_replant".to_owned(), enabled);
    p.extras
        .insert("auto_harvest_replant".to_owned(), Value::Bool(enabled));
    if !enabled {
        p.extras.shift_remove("last_retreat_herb_batch");
    }
    ack(
        "set_auto_harvest_replant",
        format!("auto_harvest_replant={enabled}"),
    )
}

/// Returns `true` when `pid`'s harvested (non-planted) inventory herbs satisfy every herb
/// ingredient of `target_id` (a recipe ID or direct herb ID), or saved `plant_plan`, using
/// the exact sequential disjoint whole-unit consumption model of `economy_craft.rs` (`RC-W5AR5-02`).
#[must_use]
pub(crate) fn player_has_recipe_herb_batch(
    db: &WorldDb,
    gd: Option<&GameData>,
    pid: PersonId,
    target_id: Option<&str>,
) -> bool {
    let Some(gd) = gd else {
        return false;
    };
    let Some(person) = db.people.get(pid) else {
        return false;
    };
    let Some(target) = resolve_batch_target(Some(person), target_id) else {
        return false;
    };
    let eq_params = herb_equiv_params_from_gd(gd);
    let p_str = pid.to_string();
    let mut pool: Vec<(sim_core::ItemId, String, f64, f64, f64, bool)> = db
        .items_by_owner(&p_str)
        .iter()
        .filter_map(|&iid| {
            let it = db.items.get(iid)?;
            if it.kind.as_deref() != Some("herb")
                || it.lost == Some(true)
                || it.bound == Some(true)
                || it.reserved == Some(true)
                || it.consigned == Some(true)
                || it
                    .extras
                    .get("destroyed_year")
                    .is_some_and(|v| !v.is_null())
                || it.plot.as_ref().and_then(parse_plot_index).is_some()
            {
                return None;
            }
            let stack = it.qty.unwrap_or(1.0).max(0.0);
            if stack <= 1e-6 {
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
                })?
                .to_owned();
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

    if let Some(recipe) = recipe_from_gd(gd, target) {
        if recipe.ingredients.is_empty() {
            return false;
        }
        // Pass 1: consume strict `MainHerb` requirements (honoring `min_age`) before `ElementValue`.
        for ing in &recipe.ingredients {
            if let RecipeIngredient::MainHerb {
                herb_id,
                min_age,
                qty: need_each,
            } = ing
            {
                let mut need = f64::from((*need_each).max(1));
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
        }
        // Pass 2: consume disjoint `ElementValue` requirements using whole ceiled units
        // (`economy_craft.rs:208`), prioritizing basic herbs first.
        for ing in &recipe.ingredients {
            if let RecipeIngredient::ElementValue { element, value } = ing {
                let mut need_val = (*value).max(1.0);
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
                        }
                    }
                }
                if need_val > 1e-6 {
                    return false;
                }
            }
        }
        return true;
    }

    if gd.items_herbs.herbs.get_by_key(target).is_some() {
        let total: f64 = pool
            .iter()
            .filter(|row| row.1 == target)
            .map(|row| row.2)
            .sum();
        return total + 1e-6 >= 1.0;
    }
    false
}

/// Runs one deterministic auto-harvest & replant pass after a retreat season step (`T-047`).
/// Harvests every eligible ripe planted plot (honoring `MainHerb.min_age` when active target
/// or saved `plant_plan` requires a longer age) and immediately re-sows each with its own `herb_id`.
pub(crate) fn step_retreat_auto_herb_batch(
    host: &mut SimHost,
    pid: PersonId,
    target_id: Option<&str>,
    acc_harvested: &mut u32,
    acc_replanted: &mut u32,
) -> RetreatHerbBatchOutcome {
    if !auto_harvest_replant_enabled(&host.session, host.db.people.get(pid)) {
        return RetreatHerbBatchOutcome::default();
    }
    let Some(gd_arc) = host.game_data.clone() else {
        return RetreatHerbBatchOutcome::default();
    };
    let gd = gd_arc.as_ref();
    let eff_target = resolve_batch_target(host.db.people.get(pid), target_id).map(str::to_owned);
    let p_str = pid.to_string();
    let mut ripe_plots: Vec<u32> = host
        .db
        .items_by_owner(&p_str)
        .iter()
        .filter_map(|&iid| {
            let it = host.db.items.get(iid)?;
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
            let eff_min_y = effective_harvest_min_years(gd, eff_target.as_deref(), tpl);
            let age_y = it
                .age
                .or_else(|| it.extras.get("age").and_then(Value::as_f64))
                .unwrap_or(0.0);
            (age_y + 1e-9 >= eff_min_y).then_some(p_idx)
        })
        .collect();
    if let Some(arr) = host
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
            let eff_min_y = effective_harvest_min_years(gd, eff_target.as_deref(), tpl);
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
    ripe_plots.dedup();

    let mut step_harvested = 0_u32;
    let mut step_replanted = 0_u32;
    if !ripe_plots.is_empty() {
        let cache_arc = std::sync::Arc::clone(&host.graph_cache);
        let template_lib = host.ticker_rt.event_engine.as_ref().map(|e| &e.templates);
        let mut ctx = ActionCtx {
            year: host.year,
            season: host.season,
            seed: host.seed,
            locale: &host.settings.locale,
            rng: &mut host.rng,
            session: &mut host.session,
            db: &mut host.db,
            game_data: Some(gd),
            template_lib,
            dao_graph: cache_arc.dao_graph(),
            mastery_idx: cache_arc.mastery_index(),
            way_catalog: cache_arc.way_catalog_if_loaded(),
            observer_mode: &mut host.observer_mode,
            storyteller_preset: &mut host.storyteller_preset,
            storyteller_overrides: &mut host.storyteller_overrides,
            watched_targets: &mut host.watched_targets,
            pinned_replays: &mut host.pinned_replays,
            active_diagram_preset: &mut host.active_diagram_preset,
            known_replay_ids: Vec::new(),
            claims: Some(&mut host.ticker_rt.claims),
        };
        for p_idx in ripe_plots {
            let mut replanted = false;
            let rep = harvest_and_replant(pid, p_idx, None, &mut replanted, &mut ctx);
            if matches!(rep, Reply::ActionAck { .. }) {
                step_harvested += 1;
                step_replanted += u32::from(replanted);
            }
        }
    }
    *acc_harvested += step_harvested;
    *acc_replanted += step_replanted;
    if let Some(p) = host.db.people.get_mut(pid) {
        p.extras.insert(
            "last_retreat_herb_batch".to_owned(),
            json!({
                "harvested": *acc_harvested,
                "replanted": *acc_replanted,
            }),
        );
    }
    let batch_ready = step_harvested > 0
        && player_has_recipe_herb_batch(&host.db, Some(gd), pid, eff_target.as_deref());
    if step_harvested > 0 || step_replanted > 0 {
        host.recompute_sim_hash();
    }
    RetreatHerbBatchOutcome {
        harvested: step_harvested,
        replanted: step_replanted,
        batch_ready,
    }
}
