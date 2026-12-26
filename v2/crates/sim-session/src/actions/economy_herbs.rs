//! Herb garden plant/harvest, beast active toggle, and placement helpers split from `economy_craft.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_data::{DataVal, GameData};
use sim_rules::character::{linh_can::LinhCan, rules::field_plots};
use sim_rules::crafting::herbs::{
    herb_def_from_gd, herb_equiv_params_from_gd, is_seed_allowed_at_realm, value_at,
};

use crate::actions::{ActionCtx, ack, can_alloc_table_ids, err};

fn parse_plot_index(val: Option<&Value>) -> Option<usize> {
    let v = val?;
    let raw = v
        .as_u64()
        .or_else(|| v.as_i64().and_then(|n| u64::try_from(n).ok()))
        .or_else(|| {
            v.as_f64()
                .filter(|f| f.is_finite() && *f >= 0.0)
                .map(|f| f.floor() as u64)
        })?;
    usize::try_from(raw).ok()
}

fn field_base_plots(gd: &GameData) -> i64 {
    gd.session_actions
        .sections
        .get("field")
        .and_then(|f| f.get("base_plots"))
        .and_then(DataVal::as_i64)
        .unwrap_or(3)
        .max(1)
}

fn field_must_be_home(gd: &GameData) -> bool {
    gd.session_actions
        .sections
        .get("field")
        .and_then(|f| f.get("must_be_home"))
        .and_then(DataVal::as_bool)
        .unwrap_or(true)
}

fn field_seed_rarities(gd: &GameData) -> Vec<i64> {
    gd.session_actions
        .sections
        .get("field")
        .and_then(|f| f.get("seed_rarity_by_realm"))
        .and_then(DataVal::as_list)
        .map(|l| l.iter().filter_map(DataVal::as_i64).collect())
        .filter(|v: &Vec<i64>| !v.is_empty())
        .unwrap_or_else(|| vec![3, 4, 5, 6, 6])
}

fn active_plot_cap(ctx: &ActionCtx<'_>, gd: &GameData, pid: sim_core::PersonId) -> usize {
    let Some(p) = ctx.db.people.get(pid) else {
        return 1;
    };
    let lc = LinhCan::from_person(p);
    let sheet = crate::views::fight::fight_compile::build_full_sheet(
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
    field_plots(&lc, gd, &sheet, field_base_plots(gd))
        .total
        .floor()
        .max(1.0) as usize
}

pub(super) fn handle_plant_herb(
    pid: sim_core::PersonId,
    herb_id: &str,
    plot_index: Option<usize>,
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
    let p_str = pid.to_string();
    let mut used_plot_indices = std::collections::BTreeSet::new();
    for &iid in ctx.db.items_by_owner(&p_str) {
        if let Some(it) = ctx.db.items.get(iid)
            && it.kind.as_deref() == Some("herb")
            && it.lost != Some(true)
            && it.qty.unwrap_or(1.0) > 0.0
            && it.extras.get("destroyed_year").is_none_or(Value::is_null)
            && let Some(pl) = parse_plot_index(it.plot.as_ref())
        {
            used_plot_indices.insert(pl);
        }
    }
    let (has_abode, at_home, has_cap14, realm_idx, legacy_occ) = match ctx.db.people.get(pid) {
        Some(p) => {
            let h = p.home_id.as_deref().unwrap_or("");
            let res_g = p
                .extras
                .get("residence_grade")
                .and_then(Value::as_i64)
                .unwrap_or(0);
            let eff_grade = p.abode_grade.unwrap_or(0).max(res_g);
            let cap14 = sim_rules::dao::person_capabilities(p).contains(&14);
            let mut occ = used_plot_indices.clone();
            if let Some(arr) = p.extras.get("herb_plots").and_then(Value::as_array) {
                for (i, v) in arr.iter().enumerate() {
                    if !v.is_null() {
                        occ.insert(i);
                    }
                }
            }
            (
                !h.is_empty() && eff_grade >= 1,
                !h.is_empty() && p.location_id.as_deref() == Some(h),
                cap14,
                p.realm_index,
                occ,
            )
        }
        None => return err("no_player", "character missing"),
    };
    if !has_abode {
        return err(
            "no_abode",
            "You need an abode or residence with plots to plant herbs.",
        );
    }
    if field_must_be_home(gd) && !at_home && !has_cap14 {
        return err("not_at_abode", "Return to your abode to plant herbs.");
    }
    let plot_cap = active_plot_cap(ctx, gd, pid);
    let target_slot = if let Some(req_idx) = plot_index {
        if req_idx >= plot_cap {
            return err(
                "invalid_plot",
                format!("Plot index {req_idx} exceeds plot capacity {plot_cap}."),
            );
        }
        // Check occupancy across BOTH item-backed plots and legacy `herb_plots` BEFORE consuming seed!
        if legacy_occ.contains(&req_idx) {
            return err(
                "plot_occupied",
                format!("Plot {req_idx} is already occupied."),
            );
        }
        req_idx
    } else {
        let Some(free_idx) = (0..plot_cap).find(|i| !legacy_occ.contains(i)) else {
            return err(
                "plots_full",
                format!("All {plot_cap} herb plot(s) are occupied."),
            );
        };
        free_idx
    };
    let seed_rarities = field_seed_rarities(gd);
    if let Some(herb_rule) = herb_def_from_gd(gd, herb_id)
        && !is_seed_allowed_at_realm(&herb_rule, realm_idx, &seed_rarities)
    {
        return err(
            "realm_too_low",
            format!("'{herb_id}' rarity exceeds your realm."),
        );
    }
    let Some(seed_iid) = ctx.db.items_by_owner(&p_str).iter().copied().find(|&iid| {
        ctx.db.items.get(iid).is_some_and(|it| {
            it.template_id.as_deref() == Some(herb_id)
                && matches!(it.kind.as_deref(), Some("seed" | "herb_seed"))
                && it.qty.unwrap_or(0.0) > 0.0
                && it.lost != Some(true)
                && it.bound != Some(true)
                && it.reserved != Some(true)
                && it.consigned != Some(true)
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && parse_plot_index(it.plot.as_ref()).is_none()
        })
    }) else {
        return err(
            "missing_seed",
            format!("You carry no '{herb_id}' seed to plant."),
        );
    };
    if !can_alloc_table_ids(ctx.db, "items", 1) {
        return err("alloc_failed", "item ID allocation failed");
    }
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
    // Canonical item-backed planted herb storage (`kind: "herb", plot: Some(target_slot)`).
    if let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items")) {
        ctx.db.upsert_item(
            iid,
            sim_data::ItemRecord {
                id: iid.to_string(),
                template_id: Some(herb_id.to_owned()),
                name: Some(hdef.name.clone()),
                kind: Some("herb".to_owned()),
                owner_id: Some(p_str),
                qty: Some(1.0),
                age: Some(0.0),
                plot: Some(json!(target_slot)),
                value: Some(hdef.base_value.max(1.0)),
                rarity: Some(i64::from(hdef.rarity.max(1))),
                element: (!hdef.element.is_empty()).then(|| hdef.element.clone()),
                ..sim_data::ItemRecord::default()
            },
        );
    }
    ack("plant", format!("planted {herb_id} in plot {target_slot}"))
}

pub(super) fn handle_harvest_herb(
    pid: sim_core::PersonId,
    plot_idx_str: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Ok(idx) = plot_idx_str.trim().parse::<usize>() else {
        return err("invalid_plot", format!("Invalid plot '{plot_idx_str}'."));
    };
    let must_be_home = ctx.game_data.is_none_or(field_must_be_home);
    let can_tend = ctx.db.people.get(pid).is_some_and(|p| {
        let at_home = p
            .home_id
            .as_deref()
            .is_some_and(|h| !h.is_empty() && p.location_id.as_deref() == Some(h));
        let has_cap14 = sim_rules::dao::person_capabilities(p).contains(&14);
        !must_be_home || at_home || has_cap14
    });
    if !can_tend {
        return err("not_at_abode", "Return to your abode to harvest herbs.");
    }
    // Primary canonical path: resolve item-backed planted herb (`kind: "herb", plot: Some(idx)`).
    let p_str = pid.to_string();
    let item_match = ctx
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
            let pl = parse_plot_index(it.plot.as_ref())?;
            if pl != idx {
                return None;
            }
            let tpl = it
                .template_id
                .as_deref()
                .or_else(|| it.template.as_ref().and_then(Value::as_str))
                .unwrap_or("ngung_khi_thao")
                .to_owned();
            Some((iid, tpl, it.age.unwrap_or(0.0)))
        });
    if let Some((planted_iid, herb, age_years)) = item_match {
        let mature_years = ctx
            .game_data
            .and_then(|gd| gd.items_herbs.herbs.get_by_key(&herb))
            .map_or(1.0, |h| h.mature_years.max(0.25));
        if age_years + 1e-9 < mature_years {
            return err(
                "not_mature",
                format!("Plot {idx}: {herb} is not mature yet."),
            );
        }
        let hname = ctx
            .game_data
            .and_then(|gd| gd.items_herbs.herbs.get_by_key(&herb))
            .map_or_else(|| herb.clone(), |h| h.name.clone());
        let harvested_val = ctx.game_data.and_then(|gd| {
            let hd = herb_def_from_gd(gd, &herb)?;
            let eq = herb_equiv_params_from_gd(gd);
            Some(value_at(&hd, age_years, eq).round().max(1.0))
        });
        if let Some(it) = ctx.db.items.get_mut(planted_iid) {
            it.plot = None;
            it.qty = Some(1.0);
            if let Some(v) = harvested_val {
                it.value = Some(v);
            }
        }
        return ack("harvest", format!("harvested {hname} from plot {idx}"));
    }
    // Fallback legacy path: `p.extras["herb_plots"]`.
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
        if plot.is_null() {
            return err("invalid_plot", format!("Plot {idx} is empty."));
        }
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
    if !can_alloc_table_ids(ctx.db, "items", 1) {
        return err("alloc_failed", "item ID allocation failed");
    }
    if let Some(p) = ctx.db.people.get_mut(pid)
        && let Some(Value::Array(plots)) = p.extras.get_mut("herb_plots")
        && idx < plots.len()
    {
        plots[idx] = Value::Null;
    }
    let age_years = (age / 4.0).max(0.25);
    let (hname, hval, hrarity, helement) = ctx
        .game_data
        .and_then(|gd| gd.items_herbs.herbs.get_by_key(&herb))
        .map_or_else(
            || (herb.clone(), 12.0, 1_i64, None),
            |h| {
                let v = ctx
                    .game_data
                    .and_then(|gd| {
                        let hd = herb_def_from_gd(gd, &herb)?;
                        let eq = herb_equiv_params_from_gd(gd);
                        Some(value_at(&hd, age_years, eq).round().max(1.0))
                    })
                    .unwrap_or_else(|| h.base_value.max(1.0));
                (
                    h.name.clone(),
                    v,
                    i64::from(h.rarity.max(1)),
                    (!h.element.is_empty()).then(|| h.element.clone()),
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
                age: Some(age_years),
                element: helement,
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
    crate::actions::abode_beasts::set_beast_active_checked(
        pid,
        beast_id,
        "set_beast_active",
        active,
        ctx,
    )
}

pub(super) fn is_player_at(ctx: &ActionCtx<'_>, pid: sim_core::PersonId, place_id: &str) -> bool {
    ctx.db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        == Some(place_id)
}
