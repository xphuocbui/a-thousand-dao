//! Herb garden plant/harvest, beast active toggle, and placement helpers split from `economy_craft.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_data::{DataVal, GameData};
use sim_rules::character::{linh_can::LinhCan, rules::field_plots};
use sim_rules::crafting::herbs::{
    herb_def_from_gd, herb_equiv_params_from_gd, is_seed_allowed_at_realm, value_at,
};
use sim_state::{Holder, MarketKey, MoneyCause};

use crate::actions::land_density::herb_fit_at_place_for;
use crate::actions::{
    ActionCtx, ack, can_alloc_table_ids, err, item_template_id, parse_item_id, parse_place_id,
};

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

/// Resolves the canonical regional market ID (`"mk:s..."`) & pool key for `pid`'s home place.
fn resolve_home_market_info(
    ctx: &ActionCtx<'_>,
    pid: sim_core::PersonId,
) -> (Option<String>, Option<MarketKey>) {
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
            return (Some(mk_id.clone()), Some(MarketKey(stripped.to_owned())));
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
            return (Some(k.clone()), Some(MarketKey(stripped.to_owned())));
        }
    }
    if let Some(sid) = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.sect_id.as_deref())
        .filter(|s| !s.is_empty())
    {
        let mk_id = format!("mk:{sid}");
        if ctx.db.markets.contains_key(&mk_id) {
            return (Some(mk_id), Some(MarketKey(sid.to_owned())));
        }
    }
    (None, None)
}

pub(super) fn handle_plant_herb(
    pid: sim_core::PersonId,
    herb_id: &str,
    plot_index: Option<usize>,
    transplant_item: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let p_str = pid.to_string();
    // RC16-5A-03 (`herb_field.gd:121-196`): support transplanting an owned unplanted `"herb"`
    // item (preserving `it.age`) OR buying a seed via `seed_price` LT (consuming an existing
    // `"seed"|"herb_seed"` inventory stack first when held for backwards compatibility).
    let transplant_raw = transplant_item
        .map(str::trim)
        .filter(|s| s.starts_with('i'))
        .or_else(|| {
            let trimmed = herb_id.trim();
            trimmed.starts_with('i').then_some(trimmed)
        });
    let transplant_iid = if let Some(raw) = transplant_raw {
        let Some(iid) = parse_item_id(raw) else {
            return err("not_owned", format!("You do not own herb '{raw}'."));
        };
        let Some(it) = ctx.db.items.get(iid).filter(|it| {
            it.owner_id.as_deref() == Some(p_str.as_str())
                && it.kind.as_deref() == Some("herb")
                && it.qty.unwrap_or(0.0) > 0.0
                && it.lost != Some(true)
                && it.bound != Some(true)
                && it.reserved != Some(true)
                && it.consigned != Some(true)
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
        }) else {
            return err("not_owned", format!("You do not own herb '{raw}'."));
        };
        if parse_plot_index(it.plot.as_ref()).is_some() {
            return err("already_planted", "That herb is already planted.");
        }
        Some(iid)
    } else {
        None
    };
    let resolved_herb_id: String = if let Some(tiid) = transplant_iid {
        ctx.db
            .items
            .get(tiid)
            .map(|it| item_template_id(it).to_owned())
            .unwrap_or_default()
    } else {
        herb_id.trim().to_owned()
    };
    let Some(hdef) = (!resolved_herb_id.is_empty() && !resolved_herb_id.starts_with("__"))
        .then(|| gd.items_herbs.herbs.get_by_key(&resolved_herb_id))
        .flatten()
    else {
        return err(
            "unknown_herb",
            format!("Unknown herb '{resolved_herb_id}'."),
        );
    };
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
    let (home_id, has_abode, at_home, has_cap14, realm_idx, legacy_occ) =
        match ctx.db.people.get(pid) {
            Some(p) => {
                let h = p.home_id.clone().unwrap_or_default();
                let res_g = p
                    .extras
                    .get("residence_grade")
                    .and_then(Value::as_i64)
                    .unwrap_or(0);
                let place_qi_grade = parse_place_id(&h)
                    .and_then(|lid| ctx.db.places.get(lid))
                    .and_then(|pl| pl.qi.as_ref())
                    .and_then(|q| {
                        q.get("abode")
                            .and_then(|a| a.get("grade"))
                            .and_then(Value::as_i64)
                            .or_else(|| q.get("residences")?.get(&p_str)?.get("grade")?.as_i64())
                    })
                    .unwrap_or(0);
                let slot_grade = i64::from(p.abode_slot.is_some());
                let eff_grade = p
                    .abode_grade
                    .unwrap_or(0)
                    .max(res_g)
                    .max(place_qi_grade)
                    .max(slot_grade);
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
                    h.clone(),
                    !h.is_empty() && eff_grade >= 1,
                    !h.is_empty() && p.location_id.as_deref() == Some(h.as_str()),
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
    // RC16-5A-03: enforce Formula G climate/element/density fit (`HerbFit.plantable`).
    if let Some(home_pl) = parse_place_id(&home_id).and_then(|lid| ctx.db.places.get(lid)) {
        let fit = herb_fit_at_place_for(gd, hdef, home_pl, ctx.db, ctx.db.people.get(pid));
        if !fit.plantable {
            return err(
                "unplantable_climate",
                format!(
                    "{} cannot grow at this abode (fit {:.2}).",
                    hdef.name, fit.fit
                ),
            );
        }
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
    if let Some(tiid) = transplant_iid {
        let cur_qty = ctx.db.items.get(tiid).and_then(|it| it.qty).unwrap_or(1.0);
        if cur_qty <= 1.0 + 1e-6 {
            if let Some(it) = ctx.db.items.get_mut(tiid) {
                it.plot = Some(json!(target_slot));
                it.qty = Some(1.0);
            }
        } else {
            if !can_alloc_table_ids(ctx.db, "items", 1) {
                return err("alloc_failed", "item ID allocation failed");
            }
            if let Some(mut cloned) = ctx.db.items.get(tiid).cloned()
                && let Some(new_id) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items"))
            {
                if let Some(orig) = ctx.db.items.get_mut(tiid) {
                    orig.qty = Some(cur_qty - 1.0);
                }
                cloned.id = new_id.to_string();
                cloned.qty = Some(1.0);
                cloned.plot = Some(json!(target_slot));
                ctx.db.upsert_item(new_id, cloned);
            }
        }
        return ack(
            "plant",
            format!("transplanted {resolved_herb_id} into plot {target_slot}"),
        );
    }

    let seed_rarities = field_seed_rarities(gd);
    if let Some(herb_rule) = herb_def_from_gd(gd, &resolved_herb_id)
        && !is_seed_allowed_at_realm(&herb_rule, realm_idx, &seed_rarities)
    {
        return err(
            "realm_too_low",
            format!("'{resolved_herb_id}' rarity exceeds your realm."),
        );
    }
    if !can_alloc_table_ids(ctx.db, "items", 1) {
        return err("alloc_failed", "item ID allocation failed");
    }
    // Consume an existing explicit seed item if present; otherwise buy seed via `seed_price` LT
    // into regional market pool (oracle `herb_field.gd:136-143`, `RC16-5A-03`).
    let existing_seed = ctx.db.items_by_owner(&p_str).iter().copied().find(|&iid| {
        ctx.db.items.get(iid).is_some_and(|it| {
            it.template_id.as_deref() == Some(resolved_herb_id.as_str())
                && matches!(it.kind.as_deref(), Some("seed" | "herb_seed"))
                && it.qty.unwrap_or(0.0) > 0.0
                && it.lost != Some(true)
                && it.bound != Some(true)
                && it.reserved != Some(true)
                && it.consigned != Some(true)
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && parse_plot_index(it.plot.as_ref()).is_none()
        })
    });
    if let Some(seed_iid) = existing_seed {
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
    } else {
        // Oracle `herb_field.gd:82-110` (`home_market_access`): LT seed purchase requires an
        // open, non-destroyed home/regional market serving the player's abode.
        let home_pl = parse_place_id(&home_id).and_then(|lid| ctx.db.places.get(lid));
        let place_blocked = home_pl.is_none_or(|pl| {
            pl.extras.get("destroyed").and_then(Value::as_bool) == Some(true)
                || pl
                    .extras
                    .get("destroyed_year")
                    .is_some_and(|v| !v.is_null())
                || pl.extras.get("closed").and_then(Value::as_bool) == Some(true)
        });
        let (_, mk_key) = resolve_home_market_info(ctx, pid);
        let market_open = !place_blocked
            && (home_pl.is_some_and(|pl| pl.market.unwrap_or(false))
                || mk_key.as_ref().is_some_and(|mk| {
                    let p_sect = ctx.db.people.get(pid).and_then(|p| p.sect_id.as_deref());
                    if let Ok(sid) = mk.0.parse::<sim_core::SectId>()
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
                        if open_dial <= 0 && p_sect != Some(mk.0.as_str()) {
                            return false;
                        }
                    }
                    true
                }));
        if !market_open {
            return err(
                "no_market",
                "No open regional market serves your abode for seed purchases.",
            );
        }
        let price = hdef.seed_price.max(0.0).round();
        if price > 0.0 {
            let holder = ctx.holder_of(pid);
            if ctx.db.ledger.balance(&holder) + 1e-9 < price {
                return err(
                    "insufficient_stones",
                    format!("A {} seed costs {price:.0} LT.", hdef.name),
                );
            }
            let pay_res = if let Some(mk) = mk_key {
                ctx.db
                    .ledger
                    .transfer(
                        &holder,
                        &Holder::Pool(mk),
                        price,
                        &MoneyCause::Moved("herb_seed".to_owned()),
                    )
                    .map(|_| ())
            } else {
                ctx.db
                    .ledger
                    .burn(&holder, price, &MoneyCause::Custom("herb_seed".to_owned()))
                    .map(|_| ())
            };
            if let Err(e) = pay_res {
                return err("insufficient_stones", e.to_string());
            }
        }
    }
    // Canonical item-backed planted herb storage (`kind: "herb", plot: Some(target_slot)`).
    if let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items")) {
        ctx.db.upsert_item(
            iid,
            sim_data::ItemRecord {
                id: iid.to_string(),
                template_id: Some(resolved_herb_id.clone()),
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
    ack(
        "plant",
        format!("planted {resolved_herb_id} in plot {target_slot}"),
    )
}

pub(super) fn handle_harvest_herb(
    pid: sim_core::PersonId,
    plot_idx_str: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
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
    let (origin_market, _) = resolve_home_market_info(ctx, pid);
    let trimmed = plot_idx_str.trim();
    // RC16-5A-33 (`game_session.gd:7015-7018`): batch `"harvest all"` (`"" | "all" | "-1"`)
    // skips immature plots, whereas an explicit single plot (`plot >= 0`) allows forced early harvest.
    if trimmed.is_empty() || trimmed.eq_ignore_ascii_case("all") || trimmed == "-1" {
        let p_str = pid.to_string();
        let planted: Vec<(sim_core::ItemId, String, f64)> = ctx
            .db
            .items_by_owner(&p_str)
            .iter()
            .copied()
            .filter_map(|iid| {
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
                let _ = parse_plot_index(it.plot.as_ref())?;
                let tpl = item_template_id(it);
                let tpl_s = if tpl.is_empty() {
                    "ngung_khi_thao"
                } else {
                    tpl
                };
                Some((iid, tpl_s.to_owned(), it.age.unwrap_or(0.0)))
            })
            .collect();
        let legacy_planted: Vec<(usize, String, f64, f64)> = ctx
            .db
            .people
            .get(pid)
            .and_then(|p| p.extras.get("herb_plots"))
            .and_then(Value::as_array)
            .map(|arr| {
                arr.iter()
                    .enumerate()
                    .filter_map(|(idx, slot)| {
                        if slot.is_null() {
                            return None;
                        }
                        let herb = slot
                            .get("herb_id")
                            .and_then(Value::as_str)
                            .filter(|s| !s.is_empty())
                            .unwrap_or("ngung_khi_thao")
                            .to_owned();
                        let age = slot.get("age").and_then(Value::as_f64).unwrap_or(0.0);
                        let mature = slot
                            .get("mature_age")
                            .and_then(Value::as_f64)
                            .unwrap_or(4.0);
                        Some((idx, herb, age, mature))
                    })
                    .collect()
            })
            .unwrap_or_default();
        if planted.is_empty() && legacy_planted.is_empty() {
            return err("empty_plot", "No herbs are currently planted.");
        }
        let mut harvested_n = 0_usize;
        for (iid, herb, age_years) in planted {
            let mature_years = ctx
                .game_data
                .and_then(|gd| gd.items_herbs.herbs.get_by_key(&herb))
                .map_or(1.0, |h| h.mature_years.max(0.25));
            if age_years + 1e-9 < mature_years {
                continue;
            }
            let harvested_val = ctx.game_data.and_then(|gd| {
                let hd = herb_def_from_gd(gd, &herb)?;
                let eq = herb_equiv_params_from_gd(gd);
                Some(value_at(&hd, age_years, eq).round().max(1.0))
            });
            if let Some(it) = ctx.db.items.get_mut(iid) {
                it.plot = None;
                it.qty = Some(1.0);
                if let Some(v) = harvested_val {
                    it.value = Some(v);
                }
                if let Some(ref om) = origin_market {
                    it.origin_market = Some(om.clone());
                }
            }
            crate::codex_discovery::note_herb(ctx.session, ctx.db, &herb, "known");
            harvested_n += 1;
        }
        for (idx, herb, age_s, mature_s) in legacy_planted {
            if age_s + 1e-9 < mature_s {
                continue;
            }
            if !can_alloc_table_ids(ctx.db, "items", 1) {
                break;
            }
            let _ = harvest_legacy_herb_slot(pid, idx, &herb, age_s, origin_market.clone(), ctx);
            harvested_n += 1;
        }
        if harvested_n == 0 {
            return err("not_mature", "No planted herbs are mature yet.");
        }
        return ack("harvest", format!("harvested {harvested_n} mature herb(s)"));
    }
    let Ok(idx) = trimmed.parse::<usize>() else {
        return err("invalid_plot", format!("Invalid plot '{plot_idx_str}'."));
    };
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
    if let Some((planted_iid, herb, age_years)) = item_match {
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
            if let Some(ref om) = origin_market {
                it.origin_market = Some(om.clone());
            }
        }
        crate::codex_discovery::note_herb(ctx.session, ctx.db, &herb, "known");
        return ack("harvest", format!("harvested {hname} from plot {idx}"));
    }
    // Fallback legacy path: `p.extras["herb_plots"]` (also permits explicit single-plot early harvest).
    let (herb, age) = {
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
                .filter(|s| !s.is_empty())
                .unwrap_or("ngung_khi_thao")
                .to_owned(),
            plot.get("age").and_then(Value::as_f64).unwrap_or(0.0),
        )
    };
    if !can_alloc_table_ids(ctx.db, "items", 1) {
        return err("alloc_failed", "item ID allocation failed");
    }
    let hname = harvest_legacy_herb_slot(pid, idx, &herb, age, origin_market, ctx);
    ack("harvest", format!("harvested {hname} from plot {idx}"))
}

fn harvest_legacy_herb_slot(
    pid: sim_core::PersonId,
    idx: usize,
    herb: &str,
    age_seasons: f64,
    origin_market: Option<String>,
    ctx: &mut ActionCtx<'_>,
) -> String {
    if let Some(p) = ctx.db.people.get_mut(pid)
        && let Some(Value::Array(plots)) = p.extras.get_mut("herb_plots")
        && idx < plots.len()
    {
        plots[idx] = Value::Null;
    }
    let age_years = (age_seasons / 4.0).max(0.25);
    let (hname, hval, hrarity, helement) = ctx
        .game_data
        .and_then(|gd| gd.items_herbs.herbs.get_by_key(herb))
        .map_or_else(
            || (herb.to_owned(), 12.0, 1_i64, None),
            |h| {
                let v = ctx
                    .game_data
                    .and_then(|gd| {
                        let hd = herb_def_from_gd(gd, herb)?;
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
                template_id: Some(herb.to_owned()),
                name: Some(hname.clone()),
                kind: Some("herb".to_owned()),
                owner_id: Some(pid.to_string()),
                qty: Some(1.0),
                value: Some(hval),
                rarity: Some(hrarity),
                age: Some(age_years),
                element: helement,
                origin_market,
                ..sim_data::ItemRecord::default()
            },
        );
    }
    crate::codex_discovery::note_herb(ctx.session, ctx.db, herb, "known");
    hname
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
