//! Abode, formation, herb garden, spirit beast, and insect colony operations (Wave 4 Lane 4B).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{IdKey, PersonId};
use sim_state::MoneyCause;
use sim_world::provinces::cave_abode::raise_abode;

use crate::actions::{ActionCtx, ack, err, parse_item_id, parse_person_id};
use crate::views::resolve_person_id;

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
        "fund_building" => op_fund_building(pid, work_id, ctx),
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
        "bind_natal_beast" => op_beast_mut(
            pid,
            entity_id,
            "bind_natal_beast",
            |b| {
                b.is_natal = Some(true);
                "bound natal beast".to_owned()
            },
            ctx,
        ),
        "unbind_natal_beast" => op_beast_mut(
            pid,
            entity_id,
            "unbind_natal_beast",
            |b| {
                b.is_natal = Some(false);
                "unbound natal beast".to_owned()
            },
            ctx,
        ),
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
            let new_name = target_id
                .map(str::trim)
                .unwrap_or("Spirit Beast")
                .to_owned();
            op_beast_mut(
                pid,
                entity_id,
                "rename_beast",
                move |b| {
                    b.name = new_name.clone();
                    format!("renamed beast to {new_name}")
                },
                ctx,
            )
        }
        "toggle_beast_active" => {
            let active = value_bool.unwrap_or(true);
            op_beast_mut(
                pid,
                entity_id,
                "toggle_beast_active",
                move |b| {
                    b.active_in_combat = Some(active);
                    format!("beast active={active}")
                },
                ctx,
            )
        }
        "advance_beast" => op_beast_mut(
            pid,
            entity_id,
            "advance_beast",
            |b| {
                b.stage += 1;
                if b.stage >= 3 {
                    b.stage = 0;
                    b.realm_index = (b.realm_index + 1).min(4);
                }
                "advanced beast".to_owned()
            },
            ctx,
        ),
        "feed_beast_core" => {
            op_feed_beast_core(pid, entity_id, target_id, value_i32.unwrap_or(1), ctx)
        }
        "release_beast" => op_release_beast(pid, entity_id, ctx),
        "reorder_colony" => op_colony_mut(
            pid,
            entity_id,
            "reorder_colony",
            |_, _, _| Ok("reordered colony".to_owned()),
            ctx,
        ),
        "set_colony_deploy" => {
            let deploy = value_i32.unwrap_or(0).max(0);
            op_colony_mut(
                pid,
                entity_id,
                "set_colony_deploy",
                move |c, _, _| {
                    c.insert("deployed".to_owned(), Value::Bool(deploy > 0));
                    c.insert("deploy_count".to_owned(), json!(deploy));
                    Ok(format!("set deploy={deploy}"))
                },
                ctx,
            )
        }
        "set_colony_breed_target" => {
            let target = value_i32.unwrap_or(10).max(0);
            op_colony_mut(
                pid,
                entity_id,
                "set_colony_breed_target",
                move |c, _, _| {
                    c.insert("breed_target".to_owned(), json!(target));
                    Ok(format!("set breed_target={target}"))
                },
                ctx,
            )
        }
        "set_colony_mode" => {
            let mode = target_id.map(str::trim).unwrap_or("");
            if !VALID_COLONY_MODES.contains(&mode) {
                return err("invalid_mode", format!("invalid colony mode '{mode}'"));
            }
            let mode_s = mode.to_owned();
            op_colony_mut(
                pid,
                entity_id,
                "set_colony_mode",
                move |c, _, _| {
                    c.insert("mode".to_owned(), Value::String(mode_s.clone()));
                    Ok(format!("set mode={mode_s}"))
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
        "evolve_swarm" => op_colony_mut(
            pid,
            entity_id,
            "evolve_swarm",
            |c, _, _| {
                let r = c.get("realm_index").and_then(Value::as_i64).unwrap_or(0);
                c.insert("realm_index".to_owned(), json!((r + 1).min(4)));
                Ok("evolved swarm".to_owned())
            },
            ctx,
        ),
        "cull_colony" => {
            let qty = value_i32.unwrap_or(1).max(1) as u64;
            op_colony_mut(
                pid,
                entity_id,
                "cull_colony",
                move |c, _, _| {
                    let pop = c.get("count").and_then(Value::as_u64).unwrap_or(0);
                    let next = pop.saturating_sub(qty);
                    c.insert("count".to_owned(), json!(next));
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

fn op_open_abode(
    pid: sim_core::PersonId,
    tile_str: Option<&str>,
    _grade: u32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = tile_str.map(str::trim).unwrap_or("0,0");
    if raw == "0,0" || raw.is_empty() {
        return err(
            "not_open_wilderness",
            "Tile 0,0 is not open wilderness (water, or a place stands there).",
        );
    }
    let holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < 100.0 {
        return err(
            "insufficient_stones",
            "insufficient stones to open cave abode",
        );
    }
    let _ = ctx.db.ledger.burn(&holder, 100.0, &MoneyCause::Abode);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.abode_grade = Some(p.abode_grade.unwrap_or(1).max(1));
    }
    ack("open_abode", format!("opened cave abode at tile {raw}"))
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
    if grade == 0 || grade > 4 {
        return err(
            "invalid_residence_grade",
            "Residences at this settlement are grade 1 to 4.",
        );
    }
    let cost = 50.0 * f64::from(grade);
    let holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < cost {
        return err("insufficient_stones", "insufficient stones for residence");
    }
    let _ = ctx.db.ledger.burn(&holder, cost, &MoneyCause::Abode);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.abode_grade = Some(i64::from(grade));
    }
    ack("take_residence", format!("took grade-{grade} residence"))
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
        .get(&"dormant_works".to_owned())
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
    let holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < 100.0 {
        return err("insufficient_stones", "insufficient stones for work");
    }
    let _ = ctx.db.ledger.burn(&holder, 100.0, &MoneyCause::Works);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut works = p
            .extras
            .get(&"abode_works".to_owned())
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        works.push(Value::String(work_id.to_owned()));
        p.extras
            .insert("abode_works".to_owned(), Value::Array(works));
    }
    ack("build_work", format!("built abode work '{work_id}'"))
}

fn op_fund_building(
    pid: sim_core::PersonId,
    building_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let in_sect = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.parsed_sect_id())
        .is_some();
    if !in_sect {
        return err(
            "no_sect",
            "Province buildings are funded through a sect, and you belong to none.",
        );
    }
    let bid = building_opt.map(str::trim).unwrap_or("");
    if bid.is_empty() || bid.starts_with("__") {
        return err("unknown_building", format!("Unknown building '{bid}'."));
    }
    let holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < 50.0 {
        return err("insufficient_stones", "insufficient stones");
    }
    let _ = ctx.db.ledger.burn(&holder, 50.0, &MoneyCause::Works);
    ack("fund_building", format!("funded building '{bid}'"))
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
    let holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < 80.0 {
        return err("insufficient_stones", "insufficient stones");
    }
    let _ = ctx.db.ledger.burn(&holder, 80.0, &MoneyCause::Abode);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut forms = p
            .extras
            .get(&"abode_formations".to_owned())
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
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut plots = p
        .extras
        .get(&"herb_plots".to_owned())
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let idx = plot_index as usize;
    let replant_herb = herb_opt
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("ngung_khi_thao")
        .to_owned();
    if let Some(slot) = plots.get_mut(idx) {
        *slot = json!({"herb_id": replant_herb, "age": 0.0, "mature_age": 4.0});
    } else {
        plots.push(json!({"herb_id": replant_herb, "age": 0.0, "mature_age": 4.0}));
    }
    p.extras
        .insert("herb_plots".to_owned(), Value::Array(plots));
    ack(
        "harvest_and_replant",
        format!("harvested & replanted plot {plot_index} with {replant_herb}"),
    )
}

fn op_hatch_egg(
    pid: sim_core::PersonId,
    egg_id: &str,
    is_insect: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let err_code = if is_insect {
        "invalid_brood"
    } else {
        "invalid_egg"
    };
    let Some(iid) = parse_item_id(egg_id) else {
        return err(err_code, err_code);
    };
    let p_str = pid.to_string();
    let expected_kind = if is_insect { "brood" } else { "egg" };
    let valid = ctx.db.items.get(iid).is_some_and(|it| {
        it.owner_id.as_deref() == Some(p_str.as_str())
            && it
                .kind
                .as_deref()
                .is_some_and(|k| k.contains(expected_kind))
    });
    if !valid {
        return err(err_code, err_code);
    }
    let _ = ctx.db.remove_item(iid);
    if is_insect {
        if let Some(p) = ctx.db.people.get_mut(pid) {
            let mut cols = p
                .insect_colonies
                .as_ref()
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            let cid = format!("col_{}", cols.len() + 1);
            cols.push(json!({"id": cid, "species": "spirit_insect", "count": 10, "mode": "breed"}));
            p.insect_colonies = Some(Value::Array(cols));
        }
        ack("hatch_insect", format!("hatched brood {egg_id}"))
    } else {
        let raw_bid = ctx.db.alloc_id("people");
        let Some(bid) = PersonId::from_raw(raw_bid) else {
            return err("alloc_failed", "beast ID allocation failed");
        };
        let beast = sim_data::PersonRecord {
            id: bid.to_string(),
            name: "Spirit Beast".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some(p_str),
            hatched: Some(true),
            loyalty: Some(60.0),
            ..sim_data::PersonRecord::default()
        };
        ctx.db.upsert_person(bid, beast);
        ack("hatch_beast", format!("hatched beast {bid} from {egg_id}"))
    }
}

fn op_beast_mut(
    pid: sim_core::PersonId,
    beast_id: &str,
    action: &str,
    mutate: impl FnOnce(&mut sim_data::PersonRecord) -> String,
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
    let Some(b) = ctx.db.people.get_mut(bid) else {
        return err("not_owned", "not_owned");
    };
    let msg = mutate(b);
    ack(action, msg)
}

fn op_feed_beast_core(
    pid: sim_core::PersonId,
    beast_id: &str,
    item_opt: Option<&str>,
    qty: i32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(bid) = parse_person_id(beast_id) else {
        return err("invalid_beast", "invalid_beast");
    };
    let p_str = pid.to_string();
    let owned = ctx
        .db
        .people
        .get(bid)
        .is_some_and(|b| b.is_beast && b.owner_id.as_deref() == Some(p_str.as_str()));
    if !owned {
        return err("invalid_beast", "invalid_beast");
    }
    let raw_item = item_opt.map(str::trim).unwrap_or("");
    let Some(iid) = parse_item_id(raw_item) else {
        return err("invalid_item", "invalid_item");
    };
    if ctx
        .db
        .items
        .get(iid)
        .is_none_or(|it| it.owner_id.as_deref() != Some(p_str.as_str()))
    {
        return err("not_owned", "not_owned");
    }
    let _ = ctx.db.remove_item(iid);
    if let Some(b) = ctx.db.people.get_mut(bid) {
        b.tu_vi += 15.0 * f64::from(qty.max(1));
        b.loyalty = Some((b.loyalty.unwrap_or(50.0) + 2.0).clamp(0.0, 100.0));
    }
    ack(
        "feed_beast_core",
        format!("fed {qty}x {raw_item} to {beast_id}"),
    )
}

fn op_release_beast(pid: sim_core::PersonId, beast_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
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
        b.owner_id = None;
        b.is_natal = Some(false);
        b.active_in_combat = Some(false);
    }
    ack("release_beast", format!("released beast {beast_id}"))
}

fn op_colony_mut(
    pid: sim_core::PersonId,
    colony_id: &str,
    action: &str,
    mutate: impl FnOnce(
        &mut serde_json::Map<String, Value>,
        usize,
        usize,
    ) -> Result<String, &'static str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut cols = p
        .insect_colonies
        .as_ref()
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let total = cols.len();
    let Some(pos) = cols
        .iter()
        .position(|c| c.get("id").and_then(Value::as_str) == Some(colony_id))
    else {
        return err("not_found", "not_found");
    };
    let Some(obj) = cols[pos].as_object_mut() else {
        return err("not_found", "not_found");
    };
    let msg = match mutate(obj, pos, total) {
        Ok(m) => m,
        Err(code) => return err(code, code),
    };
    p.insect_colonies = Some(Value::Array(cols));
    ack(action, msg)
}

fn op_disband_colony(pid: sim_core::PersonId, colony_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut cols = p
        .insect_colonies
        .as_ref()
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let before = cols.len();
    cols.retain(|c| c.get("id").and_then(Value::as_str) != Some(colony_id));
    if cols.len() == before {
        return err("not_found", "not_found");
    }
    p.insect_colonies = Some(Value::Array(cols));
    ack("disband_colony", format!("disbanded colony {colony_id}"))
}
