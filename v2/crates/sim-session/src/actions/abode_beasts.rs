//! Abode, formation, herb garden, spirit beast, and insect colony operations (Wave 4 Lane 4B).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{IdKey, PersonId};
use sim_state::MoneyCause;
use sim_world::provinces::cave_abode::raise_abode;

use crate::actions::{ActionCtx, ack, err};
use crate::views::resolve_person_id;

#[path = "beasts_colonies.rs"]
mod beasts_colonies;
use beasts_colonies::{
    op_advance_beast, op_beast_mut, op_colony_mut, op_disband_colony, op_evolve_swarm,
    op_feed_beast_core, op_hatch_egg, op_release_beast, op_reorder_colony, set_beast_flag,
};

const VALID_ABODE_WORKS: &[&str] = &[
    "spirit_grove",
    "qi_channel",
    "vein_dressing",
    "sect_array",
    "worked_mine",
    "tended_abode",
    "private_spring",
    "focus_array",
    "earth_fire_furnace",
    "talisman_altar",
    "beast_pen",
    "herb_garden",
];
const VALID_FORMATIONS: &[&str] = &[
    "tu_linh",
    "thanh_moc",
    "ho_son",
    "dia_hoa_dan",
    "linh_cham_bao",
    "thanh_mac_phu",
    "tinh_tam_tran",
    "thanh_tuyen_tran",
    "an_vu_tran",
    "ngu_thu_vien",
    "dan_coc",
];
const VALID_COLONY_MODES: &[&str] = &["breed", "dormant", "harvest", "guard", "combat"];

/// Dispatches all 9 `Command::AbodeOp` verbs (`claim_abode`, `plant`, `harvest` live in `economy.rs`).
pub fn handle_abode_op(
    op: &str,
    place_id: Option<&str>,
    work_id: Option<&str>,
    herb_id: Option<&str>,
    plot_index: Option<u32>,
    seasons: Option<u32>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    match op.trim() {
        "open_abode" => op_open_abode(pid, place_id, seasons.unwrap_or(0), ctx),
        "raise_abode" => op_raise_abode(pid, ctx),
        "take_residence" => op_take_residence(pid, seasons.unwrap_or(0), ctx),
        "abode_sleep" => op_abode_sleep(pid, work_id, ctx),
        "build_work" => op_build_work(pid, work_id, ctx),
        "fund_building" => op_fund_building(pid, place_id, work_id, ctx),
        "formation_build" => op_formation_build(pid, work_id, ctx),
        "apply_plant_plan" => op_apply_plant_plan(pid, herb_id.or(work_id), ctx),
        "harvest_and_replant" => op_harvest_and_replant(pid, plot_index.unwrap_or(0), herb_id, ctx),
        other => err("unknown_abode_op", format!("Unknown abode op '{other}'.")),
    }
}

/// Dispatches all 18 `Command::BeastColonyOp` verbs (`set_beast_active` lives in `economy.rs`).
pub fn handle_beast_colony_op(
    op: &str,
    entity_id: &str,
    target_id: Option<&str>,
    value_i32: Option<i32>,
    value_bool: Option<bool>,
    _material_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    match op.trim() {
        "hatch_beast" => op_hatch_egg(pid, entity_id, false, ctx),
        "hatch_insect" => op_hatch_egg(pid, entity_id, true, ctx),
        "bind_natal_beast" => set_beast_flag(pid, entity_id, "bind_natal_beast", true, true, ctx),
        "unbind_natal_beast" => {
            set_beast_flag(pid, entity_id, "unbind_natal_beast", true, false, ctx)
        }
        "tend_beast" => op_beast_mut(
            pid,
            entity_id,
            "tend_beast",
            |b| {
                b.loyalty = Some((b.loyalty.unwrap_or(50.0) + 5.0).clamp(0.0, 100.0));
                "tended beast".to_owned()
            },
            ctx,
        ),
        "rename_beast" => {
            let nm = target_id
                .map(str::trim)
                .unwrap_or("Spirit Beast")
                .to_owned();
            op_beast_mut(
                pid,
                entity_id,
                "rename_beast",
                move |b| {
                    b.name = nm.clone();
                    format!("renamed beast to {nm}")
                },
                ctx,
            )
        }
        "toggle_beast_active" => set_beast_flag(
            pid,
            entity_id,
            "toggle_beast_active",
            false,
            value_bool.unwrap_or(true),
            ctx,
        ),
        "advance_beast" => op_advance_beast(pid, entity_id, ctx),
        "feed_beast_core" => {
            op_feed_beast_core(pid, entity_id, target_id, value_i32.unwrap_or(1), ctx)
        }
        "release_beast" => op_release_beast(pid, entity_id, ctx),
        "reorder_colony" => {
            op_reorder_colony(pid, entity_id, value_i32.unwrap_or(0).max(0) as usize, ctx)
        }
        "set_colony_deploy" => {
            let d = value_i32.unwrap_or(0).max(0);
            op_colony_mut(
                pid,
                entity_id,
                "set_colony_deploy",
                move |c, _, _| {
                    c.insert("deployed".to_owned(), Value::Bool(d > 0));
                    c.insert("deploy_count".to_owned(), json!(d));
                    Ok(format!("set deploy={d}"))
                },
                ctx,
            )
        }
        "set_colony_breed_target" => {
            let t = value_i32.unwrap_or(10).max(0);
            op_colony_mut(
                pid,
                entity_id,
                "set_colony_breed_target",
                move |c, _, _| {
                    c.insert("breed_target".to_owned(), json!(t));
                    Ok(format!("set breed_target={t}"))
                },
                ctx,
            )
        }
        "set_colony_mode" => {
            let mode = target_id.map(str::trim).unwrap_or("");
            if !VALID_COLONY_MODES.contains(&mode) {
                return err("invalid_mode", format!("invalid colony mode '{mode}'"));
            }
            let ms = mode.to_owned();
            op_colony_mut(
                pid,
                entity_id,
                "set_colony_mode",
                move |c, _, _| {
                    c.insert("mode".to_owned(), Value::String(ms.clone()));
                    c.insert("dormant".to_owned(), Value::Bool(ms == "dormant"));
                    c.insert(
                        "active".to_owned(),
                        Value::Bool(matches!(ms.as_str(), "combat" | "guard")),
                    );
                    Ok(format!("set mode={ms}"))
                },
                ctx,
            )
        }
        "set_colony_stone_substitute" => {
            let sub = value_bool.unwrap_or(false);
            op_colony_mut(
                pid,
                entity_id,
                "set_colony_stone_substitute",
                move |c, _, _| {
                    c.insert("stone_substitute".to_owned(), Value::Bool(sub));
                    Ok(format!("set stone_substitute={sub}"))
                },
                ctx,
            )
        }
        "evolve_swarm" => op_evolve_swarm(pid, entity_id, ctx),
        "cull_colony" => {
            let qty = value_i32.unwrap_or(1).max(1) as u64;
            op_colony_mut(
                pid,
                entity_id,
                "cull_colony",
                move |c, _, _| {
                    let next = c
                        .get("population")
                        .or_else(|| c.get("count"))
                        .and_then(Value::as_u64)
                        .unwrap_or(0)
                        .saturating_sub(qty);
                    c.insert("population".to_owned(), json!(next));
                    Ok(format!("culled {qty} insects ({next} left)"))
                },
                ctx,
            )
        }
        "disband_colony" => op_disband_colony(pid, entity_id, ctx),
        other => err(
            "unknown_beast_colony_op",
            format!("Unknown beast/colony op '{other}'."),
        ),
    }
}

pub(super) fn try_burn_lt(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    cost: f64,
    cause: MoneyCause,
) -> Option<Reply> {
    let holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < cost {
        return Some(err(
            "insufficient_stones",
            format!("insufficient stones (need {cost:.0} LT)"),
        ));
    }
    let _ = ctx.db.ledger.burn(&holder, cost, &cause);
    None
}

fn op_open_abode(
    pid: PersonId,
    tile_str: Option<&str>,
    _grade: u32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = tile_str.map(str::trim).unwrap_or("");
    let Some((tx_s, ty_s)) = raw.split_once(',') else {
        return err(
            "not_open_wilderness",
            "Expected wilderness coordinates 'x,y'.",
        );
    };
    let (Ok(tx), Ok(ty)) = (tx_s.trim().parse::<i32>(), ty_s.trim().parse::<i32>()) else {
        return err(
            "not_open_wilderness",
            format!("Invalid tile coordinates '{raw}'."),
        );
    };
    if tx <= 0 || ty <= 0 || (tx == 0 && ty == 0) {
        return err(
            "not_open_wilderness",
            format!("Tile {raw} is not open wilderness."),
        );
    }
    let (gw, gh) = ctx.game_data.map_or((540, 360), |gd| {
        (
            gd.world_map_meta.grid[0].max(1) as i32,
            gd.world_map_meta.grid[1].max(1) as i32,
        )
    });
    if tx >= gw || ty >= gh {
        return err(
            "not_open_wilderness",
            format!("Tile {raw} lies outside the continent."),
        );
    }
    let occupied = ctx.db.places.iter().any(|(_, pl)| {
        pl.tile.as_ref().and_then(Value::as_array).is_some_and(|a| {
            a.first().and_then(Value::as_i64) == Some(i64::from(tx))
                && a.get(1).and_then(Value::as_i64) == Some(i64::from(ty))
        })
    });
    if occupied {
        return err(
            "not_open_wilderness",
            format!("A place already stands at tile {raw}."),
        );
    }
    let realm_idx = ctx.db.people.get(pid).map_or(0, |p| p.realm_index);
    let cost = sim_world::provinces::cave_abode::grade_cost(1, realm_idx).max(100) as f64;
    if let Some(r) = try_burn_lt(ctx, pid, cost, MoneyCause::Abode) {
        return r;
    }
    let Some(new_lid) = sim_core::PlaceId::from_raw(ctx.db.alloc_id("places")) else {
        return err("alloc_failed", "abode place ID allocation failed");
    };
    let pid_s = format!("l{}", new_lid.get());
    ctx.db.places.insert_with_id(
        new_lid,
        sim_data::PlaceRecord {
            id: pid_s.clone(),
            name: format!("Cave Abode ({tx},{ty})"),
            kind: Some("cave_abode".to_owned()),
            tile: Some(json!([tx, ty])),
            density: Some(1.15),
            ..sim_data::PlaceRecord::default()
        },
    );
    let _ = ctx.db.set_person_location(pid, Some(new_lid));
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.home_id = Some(pid_s.clone());
        p.abode_grade = Some(1);
    }
    ack(
        "open_abode",
        format!("opened cave abode {pid_s} at tile {raw} (paid {cost:.0} LT)"),
    )
}

fn op_take_residence_inner(pid: PersonId, grade: u32, ctx: &mut ActionCtx<'_>) -> Reply {
    if grade == 0 || grade > 4 {
        return err(
            "invalid_residence_grade",
            "Residences at this settlement are grade 1 to 4.",
        );
    }
    let Some(loc) = ctx.db.people.get(pid).and_then(|p| p.location_id.clone()) else {
        return err("no_location", "You must be at a settlement.");
    };
    let cost = 50.0 * f64::from(grade);
    if let Some(r) = try_burn_lt(ctx, pid, cost, MoneyCause::Abode) {
        return r;
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.home_id = Some(loc.clone());
        p.abode_grade = Some(i64::from(grade));
    }
    ack(
        "take_residence",
        format!("took grade-{grade} residence at {loc}"),
    )
}

fn op_raise_abode(pid: sim_core::PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(home) = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone())
        .filter(|s| !s.is_empty())
    else {
        return err(
            "residence_fixed_grade",
            "The residence's grade is fixed: rent or buy a better one, or open a cave abode.",
        );
    };
    let is_fixed = ctx.db.people.get(pid).and_then(|p| p.abode_grade).is_none();
    if is_fixed {
        return err(
            "residence_fixed_grade",
            "The residence's grade is fixed: rent or buy a better one, or open a cave abode.",
        );
    }
    match raise_abode(ctx.db, pid, &home) {
        Ok(g) => ack("raise_abode", format!("raised abode to grade {g}")),
        Err(e) => err("abode_refused", e.to_string()),
    }
}

fn op_take_residence(pid: sim_core::PersonId, grade: u32, ctx: &mut ActionCtx<'_>) -> Reply {
    op_take_residence_inner(pid, grade, ctx)
}

fn op_abode_sleep(
    pid: sim_core::PersonId,
    work_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let target = work_opt.map(str::trim).unwrap_or("");
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let has_dormant = p
        .extras
        .get("dormant_works")
        .and_then(Value::as_array)
        .is_some_and(|a| !a.is_empty());
    if !has_dormant {
        return err(
            "no_dormant_work",
            "No work is dormant: a work sleeps only when a lost slot forces it (rule 9).",
        );
    }
    p.extras.insert(
        "abode_sleep_target".to_owned(),
        Value::String(target.to_owned()),
    );
    ack("abode_sleep", format!("updated sleeping work '{target}'"))
}

fn op_build_work(
    pid: sim_core::PersonId,
    work_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let work_id = work_opt.map(str::trim).unwrap_or("");
    if !VALID_ABODE_WORKS.contains(&work_id) {
        return err("unknown_work", format!("No work '{work_id}'."));
    }
    let Some((home_ok, grade, spent, cur_lv)) = ctx.db.people.get(pid).map(|p| {
        let lv = p
            .extras
            .get("abode_work_levels")
            .and_then(|m| m.get(work_id))
            .and_then(Value::as_i64)
            .unwrap_or(0);
        (
            p.home_id.as_deref().is_some_and(|s| !s.is_empty()),
            p.abode_grade.unwrap_or(0),
            p.season_time_used.unwrap_or(0.0),
            lv,
        )
    }) else {
        return err("no_player", "character missing");
    };
    if !home_ok {
        return err("no_abode", "Open or claim an abode first.");
    }
    if spent + 1e-9 >= 1.0 {
        return err("season_spent", "Building abode work takes a season.");
    }
    let max_lv = grade.clamp(1, 5);
    if cur_lv >= max_lv {
        return err(
            "max_level",
            format!("Work '{work_id}' is already at max level {max_lv} for this abode grade."),
        );
    }
    let next_lv = cur_lv + 1;
    let cost = ctx
        .game_data
        .and_then(|gd| sim_world::provinces::cave_abode::work_cost_lt(gd, work_id, next_lv))
        .unwrap_or(100.0 * next_lv as f64);
    if let Some(r) = try_burn_lt(ctx, pid, cost, MoneyCause::Works) {
        return r;
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut levels = p
            .extras
            .get("abode_work_levels")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        levels.insert(work_id.to_owned(), json!(next_lv));
        p.extras
            .insert("abode_work_levels".to_owned(), Value::Object(levels));
        let mut works = p
            .extras
            .get("abode_works")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        let entry = Value::String(work_id.to_owned());
        if !works.contains(&entry) {
            works.push(entry);
        }
        p.extras
            .insert("abode_works".to_owned(), Value::Array(works));
        p.season_time_used = Some((spent + 1.0).min(1.0));
    }
    ack(
        "build_work",
        format!("built abode work '{work_id}' Lv.{next_lv} (paid {cost:.0} LT)"),
    )
}

fn op_fund_building(
    pid: sim_core::PersonId,
    place_opt: Option<&str>,
    building_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
        return err(
            "no_sect",
            "Province buildings are funded through a sect, and you belong to none.",
        );
    };
    let bid = building_opt.map(str::trim).unwrap_or("");
    let cfg = sim_world::provinces::buildings::building_config();
    if bid.is_empty() || !cfg.kinds.contains_key(&bid.to_owned()) {
        return err("unknown_building", format!("Unknown building '{bid}'."));
    }
    let prov_id_opt = place_opt
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(|s| {
            if s.starts_with('v') {
                Some(s.to_owned())
            } else {
                sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", s)
                    .and_then(|lid| ctx.db.places.get(lid))
                    .and_then(|pl| pl.province_id.clone())
            }
        })
        .or_else(|| {
            ctx.db
                .people
                .get(pid)
                .and_then(|p| p.location_id.as_deref())
                .and_then(|s| sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", s))
                .and_then(|lid| ctx.db.places.get(lid))
                .and_then(|pl| pl.province_id.clone())
        });
    let Some(prov_id_s) = prov_id_opt else {
        return err("no_province", "No province found to fund this building.");
    };
    let Some(prid) = sim_state::parse_prefixed_id::<sim_core::ProvinceId>("v", &prov_id_s) else {
        return err("no_province", format!("Invalid province '{prov_id_s}'."));
    };
    let Some(next_lv) = ctx.db.provinces.get(prid).map(|prov| {
        prov.buildings
            .as_ref()
            .and_then(|b| b.get(bid)?.get("level")?.as_i64())
            .unwrap_or(0)
            + 1
    }) else {
        return err(
            "no_province",
            format!("Province '{prov_id_s}' does not exist."),
        );
    };
    let cost = sim_world::provinces::buildings::building_cost(bid, next_lv).max(50.0);
    if let Some(r) = try_burn_lt(ctx, pid, cost, MoneyCause::Works) {
        return r;
    }
    if let Some(prov) = ctx.db.provinces.get_mut(prid) {
        let mut map = prov
            .buildings
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let def_opt = cfg.kinds.get(&bid.to_owned());
        map.insert(bid.to_owned(), json!({
            "kind": bid, "level": next_lv, "ruined": false, "unpaid": 0,
            "infra": def_opt.map_or(0.0, |d| d.infra), "cap_b": def_opt.map_or(0.0, |d| d.cap_b),
            "funded_by_sect": sid.to_string(),
        }));
        prov.buildings = Some(Value::Object(map));
    }
    ack(
        "fund_building",
        format!("funded building '{bid}' Lv.{next_lv} in {prov_id_s} (paid {cost:.0} LT)"),
    )
}

fn op_formation_build(
    pid: sim_core::PersonId,
    form_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let fid = form_opt.map(str::trim).unwrap_or("");
    let known = VALID_FORMATIONS.contains(&fid)
        || ctx
            .game_data
            .is_some_and(|gd| gd.crafting_formations.formations.get_by_key(fid).is_some());
    if !known {
        return err(
            "unknown_formation",
            format!("Cannot build: unknown formation '{fid}'"),
        );
    }
    let cost = ctx
        .game_data
        .and_then(|gd| {
            gd.crafting_formations
                .formations
                .get_by_key(fid)?
                .fields
                .get("cost_lt")?
                .as_f64()
        })
        .unwrap_or(80.0);
    if let Some(r) = try_burn_lt(ctx, pid, cost, MoneyCause::Abode) {
        return r;
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut forms = p
            .extras
            .get("abode_formations")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        forms.push(Value::String(fid.to_owned()));
        p.extras
            .insert("abode_formations".to_owned(), Value::Array(forms));
    }
    ack("formation_build", format!("built formation '{fid}'"))
}

fn op_apply_plant_plan(
    pid: sim_core::PersonId,
    plan_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let plan = plan_opt.map(str::trim).unwrap_or("");
    let valid = !plan.is_empty()
        && !plan.starts_with("__")
        && ctx
            .game_data
            .is_some_and(|gd| gd.combat_items.get_by_key(plan).is_some());
    if !valid {
        return err("no_recipe", "no_recipe");
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras
            .insert("plant_plan".to_owned(), Value::String(plan.to_owned()));
    }
    ack("apply_plant_plan", format!("applied plant plan '{plan}'"))
}

fn op_harvest_and_replant(
    pid: sim_core::PersonId,
    plot_index: u32,
    herb_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let requested_herb = herb_opt
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let idx = plot_index as usize;
    let p_str = pid.to_string();

    // Primary v1 path: planted herbs stored in `db.items` with `kind == "herb"` and `plot == plot_index`.
    let item_plot_match = ctx
        .db
        .items_by_owner(&p_str)
        .iter()
        .copied()
        .find_map(|iid| {
            let it = ctx.db.items.get(iid)?;
            if it.kind.as_deref() != Some("herb") {
                return None;
            }
            let matches_plot = it.plot.as_ref().and_then(|v| {
                v.as_u64()
                    .or_else(|| v.as_i64().and_then(|n| u64::try_from(n).ok()))
            }) == Some(u64::from(plot_index));
            if !matches_plot {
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
    if let Some((planted_iid, old_herb, age_years)) = item_plot_match {
        let old_hdef = gd.items_herbs.herbs.get_by_key(&old_herb);
        let mature_years = old_hdef.map_or(1.0, |h| h.mature_years.max(0.25));
        if age_years + 1e-9 < mature_years {
            return err(
                "not_mature",
                format!("Plot {idx} ({old_herb}) is not mature yet."),
            );
        }
        let replant_herb = requested_herb.unwrap_or_else(|| old_herb.clone());
        let Some(hdef) = gd.items_herbs.herbs.get_by_key(&replant_herb) else {
            return err("unknown_herb", format!("Unknown herb '{replant_herb}'."));
        };
        let owned_seed_iid = ctx.db.items_by_owner(&p_str).iter().copied().find(|&iid| {
            ctx.db.items.get(iid).is_some_and(|it| {
                it.kind.as_deref() == Some("seed")
                    && (it.template_id.as_deref() == Some(replant_herb.as_str())
                        || it.template.as_ref().and_then(Value::as_str)
                            == Some(replant_herb.as_str()))
            })
        });
        if owned_seed_iid.is_none() {
            let seed_cost = hdef.seed_price.max(0.0);
            if seed_cost > 0.0
                && let Some(r) = try_burn_lt(
                    ctx,
                    pid,
                    seed_cost,
                    MoneyCause::Custom("herb_seed".to_owned()),
                )
            {
                return r;
            }
        }
        if let Some(seed_iid) = owned_seed_iid {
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
        if let Some(it) = ctx.db.items.get_mut(planted_iid) {
            it.plot = None;
        }
        if let Some(new_iid) = sim_core::ItemId::from_raw(ctx.db.alloc_id("items")) {
            ctx.db.upsert_item(
                new_iid,
                sim_data::ItemRecord {
                    id: new_iid.to_string(),
                    template_id: Some(replant_herb.clone()),
                    template: Some(Value::String(replant_herb.clone())),
                    name: Some(hdef.name.clone()),
                    kind: Some("herb".to_owned()),
                    owner_id: Some(p_str),
                    plot: Some(json!(plot_index)),
                    age: Some(0.0),
                    qty: Some(1.0),
                    value: Some(hdef.base_value.max(1.0)),
                    ..sim_data::ItemRecord::default()
                },
            );
        }
        return ack(
            "harvest_and_replant",
            format!("harvested & replanted plot {plot_index} with {replant_herb}"),
        );
    }

    let replant_herb = requested_herb.unwrap_or_else(|| "ngung_khi_thao".to_owned());
    let Some(hdef) = gd.items_herbs.herbs.get_by_key(&replant_herb) else {
        return err("unknown_herb", format!("Unknown herb '{replant_herb}'."));
    };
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
        (
            slot.get("herb_id")
                .and_then(Value::as_str)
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
    let mature_age = (hdef.mature_years * 4.0).max(1.0);
    if let Some(p) = ctx.db.people.get_mut(pid)
        && let Some(Value::Array(plots)) = p.extras.get_mut("herb_plots")
        && idx < plots.len()
    {
        plots[idx] =
            json!({"herb_id": replant_herb, "age": 0.0, "mature_age": mature_age, "ripe": false});
    }
    if let Some(iid) = sim_core::ItemId::from_raw(ctx.db.alloc_id("items")) {
        let (hname, hval) = gd.items_herbs.herbs.get_by_key(&old_herb).map_or_else(
            || (old_herb.clone(), 12.0),
            |h| (h.name.clone(), h.base_value.max(1.0)),
        );
        ctx.db.upsert_item(
            iid,
            sim_data::ItemRecord {
                id: iid.to_string(),
                template_id: Some(old_herb),
                name: Some(hname),
                kind: Some("herb".to_owned()),
                owner_id: Some(pid.to_string()),
                qty: Some(1.0),
                value: Some(hval),
                ..sim_data::ItemRecord::default()
            },
        );
    }
    ack(
        "harvest_and_replant",
        format!("harvested & replanted plot {plot_index} with {replant_herb}"),
    )
}
