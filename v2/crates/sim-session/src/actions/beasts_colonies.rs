//! Spirit beast & insect colony action handlers split from `abode_beasts.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{IdKey, PersonId};
use sim_state::MoneyCause;

use crate::actions::{ActionCtx, ack, err, parse_item_id, parse_person_id};

use super::try_burn_lt;

pub(super) fn set_beast_flag(
    pid: PersonId,
    id: &str,
    op: &str,
    natal: bool,
    val: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    op_beast_mut(
        pid,
        id,
        op,
        move |b| {
            if natal {
                b.is_natal = Some(val);
            } else {
                b.active_in_combat = Some(val);
            }
            format!("{op}={val}")
        },
        ctx,
    )
}

pub(super) fn op_reorder_colony(
    pid: PersonId,
    entity_id: &str,
    target_pos: usize,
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
    let Some(pos) = cols
        .iter()
        .position(|c| c.get("id").and_then(Value::as_str) == Some(entity_id))
    else {
        return err("not_found", "not_found");
    };
    let item = cols.remove(pos);
    let dst = target_pos.min(cols.len());
    cols.insert(dst, item);
    p.insect_colonies = Some(Value::Array(cols));
    ack(
        "reorder_colony",
        format!("reordered colony {entity_id} -> {dst}"),
    )
}

pub(super) fn op_hatch_egg(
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
        let species_id = ctx
            .game_data
            .and_then(|gd| gd.creatures_linh_trung.config.get("species"))
            .and_then(sim_data::DataVal::as_list)
            .and_then(|l| l.first())
            .and_then(|s| s.get("id"))
            .and_then(sim_data::DataVal::as_str)
            .unwrap_or("spirit_insect")
            .to_owned();
        if let Some(p) = ctx.db.people.get_mut(pid) {
            let mut cols = p
                .insect_colonies
                .as_ref()
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            let cid = format!("col_{}", cols.len() + 1);
            cols.push(json!({
                "id": cid,
                "species_id": species_id,
                "realm_index": 0,
                "population": 10,
                "mode": "breed",
                "active": false,
                "dormant": false,
                "dormant_seasons": 0,
            }));
            p.insect_colonies = Some(Value::Array(cols));
        }
        ack("hatch_insect", format!("hatched brood {egg_id}"))
    } else {
        let beast_name = ctx
            .game_data
            .and_then(|gd| gd.creatures_linh_thu.config.get("species"))
            .and_then(sim_data::DataVal::as_list)
            .and_then(|l| l.first())
            .and_then(|s| s.get("name"))
            .and_then(sim_data::DataVal::as_str)
            .unwrap_or("Spirit Beast")
            .to_owned();
        let raw_bid = ctx.db.alloc_id("people");
        let Some(bid) = PersonId::from_raw(raw_bid) else {
            return err("alloc_failed", "beast ID allocation failed");
        };
        let beast = sim_data::PersonRecord {
            id: bid.to_string(),
            name: beast_name,
            alive: true,
            is_beast: true,
            owner_id: Some(p_str.clone()),
            hatched: Some(true),
            loyalty: Some(60.0),
            ..sim_data::PersonRecord::default()
        };
        ctx.db.upsert_person(bid, beast);
        if let Some(p) = ctx.db.people.get_mut(pid) {
            p.beasts.push(Value::String(bid.to_string()));
        }
        ack("hatch_beast", format!("hatched beast {bid} from {egg_id}"))
    }
}

fn require_owned_beast(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    beast_id: &str,
    err_code: &'static str,
) -> Result<PersonId, Box<Reply>> {
    let Some(bid) = parse_person_id(beast_id) else {
        return Err(Box::new(err(err_code, err_code)));
    };
    let p_str = pid.to_string();
    let owned = ctx
        .db
        .people
        .get(bid)
        .is_some_and(|b| b.is_beast && b.owner_id.as_deref() == Some(p_str.as_str()));
    if owned {
        Ok(bid)
    } else {
        Err(Box::new(err(err_code, err_code)))
    }
}

pub(super) fn op_advance_beast(pid: PersonId, beast_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let bid = match require_owned_beast(ctx, pid, beast_id, "not_owned") {
        Ok(b) => b,
        Err(r) => return *r,
    };
    let (realm, stage, tu_vi) = ctx
        .db
        .people
        .get(bid)
        .map_or((0, 0, 0.0), |b| (b.realm_index, b.stage, b.tu_vi));
    if realm >= 4 && stage >= 3 {
        return err("max_realm", "beast is already at peak realm");
    }
    let need_tu_vi =
        30.0 * f64::from((realm.max(0) + 1) as u32) * f64::from((stage.max(0) + 1) as u32);
    let cost_lt = 40.0 * f64::from((realm.max(0) + 1) as u32);
    if tu_vi + 1e-9 < need_tu_vi {
        return err(
            "insufficient_tu_vi",
            format!("need {need_tu_vi:.0} beast tu_vi"),
        );
    }
    if let Some(r) = try_burn_lt(
        ctx,
        pid,
        cost_lt,
        MoneyCause::Custom("advance_beast".to_owned()),
    ) {
        return r;
    }
    if let Some(b) = ctx.db.people.get_mut(bid) {
        b.tu_vi = (b.tu_vi - need_tu_vi).max(0.0);
        b.stage += 1;
        if b.stage >= 3 {
            b.stage = 0;
            b.realm_index = (b.realm_index + 1).min(4);
        }
    }
    ack(
        "advance_beast",
        format!("advanced beast {beast_id} (paid {cost_lt:.0} LT)"),
    )
}

pub(super) fn op_evolve_swarm(pid: PersonId, colony_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let cur = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.insect_colonies.as_ref()?.as_array())
        .and_then(|cols| {
            cols.iter()
                .find(|c| c.get("id").and_then(Value::as_str) == Some(colony_id))
        })
        .map(|c| {
            (
                c.get("realm_index").and_then(Value::as_i64).unwrap_or(0),
                c.get("population")
                    .or_else(|| c.get("count"))
                    .and_then(Value::as_u64)
                    .unwrap_or(0),
            )
        });
    let Some((realm, pop)) = cur else {
        return err("not_found", "not_found");
    };
    if realm >= 4 {
        return err("max_realm", "swarm is already at peak realm");
    }
    let min_pop = 10_u64 * (realm.max(0) as u64 + 1);
    let cost_lt = 80.0 * f64::from((realm.max(0) + 1) as u32);
    if pop < min_pop {
        return err(
            "insufficient_population",
            format!("need {min_pop} insects to evolve"),
        );
    }
    if let Some(r) = try_burn_lt(
        ctx,
        pid,
        cost_lt,
        MoneyCause::Custom("evolve_swarm".to_owned()),
    ) {
        return r;
    }
    op_colony_mut(
        pid,
        colony_id,
        "evolve_swarm",
        move |c, _, _| {
            c.insert("realm_index".to_owned(), json!((realm + 1).min(4)));
            c.insert(
                "population".to_owned(),
                json!(pop.saturating_sub(min_pop / 2).max(1)),
            );
            Ok(format!(
                "evolved swarm to realm {} (paid {cost_lt:.0} LT)",
                (realm + 1).min(4)
            ))
        },
        ctx,
    )
}

pub(super) fn op_beast_mut(
    pid: PersonId,
    beast_id: &str,
    action: &str,
    mutate: impl FnOnce(&mut sim_data::PersonRecord) -> String,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let bid = match require_owned_beast(ctx, pid, beast_id, "not_owned") {
        Ok(b) => b,
        Err(r) => return *r,
    };
    let Some(b) = ctx.db.people.get_mut(bid) else {
        return err("not_owned", "not_owned");
    };
    let msg = mutate(b);
    ack(action, msg)
}

pub(super) fn op_feed_beast_core(
    pid: PersonId,
    beast_id: &str,
    item_opt: Option<&str>,
    qty: i32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let bid = match require_owned_beast(ctx, pid, beast_id, "invalid_beast") {
        Ok(b) => b,
        Err(r) => return *r,
    };
    let raw_item = item_opt.map(str::trim).unwrap_or("");
    let Some(iid) = parse_item_id(raw_item) else {
        return err("invalid_item", "invalid_item");
    };
    let p_str = pid.to_string();
    let Some((stack, kind_ok)) = ctx
        .db
        .items
        .get(iid)
        .filter(|it| it.owner_id.as_deref() == Some(p_str.as_str()))
        .map(|it| {
            let k = it.kind.as_deref().unwrap_or("");
            (
                it.qty.unwrap_or(1.0).max(1.0) as i32,
                matches!(
                    k,
                    "beast_core" | "core" | "material" | "beast_material" | "herb" | "pill"
                ),
            )
        })
    else {
        return err("not_owned", "not_owned");
    };
    if !kind_ok {
        return err(
            "invalid_item",
            "Only beast cores or consumable materials can be fed to a beast.",
        );
    }
    let use_qty = qty.clamp(1, stack);
    if use_qty >= stack {
        let _ = ctx.db.remove_item(iid);
    } else if let Some(it) = ctx.db.items.get_mut(iid) {
        it.qty = Some(f64::from(stack - use_qty));
    }
    if let Some(b) = ctx.db.people.get_mut(bid) {
        b.tu_vi += 15.0 * f64::from(use_qty);
        b.loyalty = Some((b.loyalty.unwrap_or(50.0) + 2.0).clamp(0.0, 100.0));
    }
    ack(
        "feed_beast_core",
        format!("fed {use_qty}x {raw_item} to {beast_id}"),
    )
}

pub(super) fn op_release_beast(pid: PersonId, beast_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let bid = match require_owned_beast(ctx, pid, beast_id, "not_owned") {
        Ok(b) => b,
        Err(r) => return *r,
    };
    if let Some(b) = ctx.db.people.get_mut(bid) {
        b.owner_id = None;
        b.is_natal = Some(false);
        b.active_in_combat = Some(false);
    }
    ack("release_beast", format!("released beast {beast_id}"))
}

pub(super) fn op_colony_mut(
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

pub(super) fn op_disband_colony(
    pid: sim_core::PersonId,
    colony_id: &str,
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
    let before = cols.len();
    cols.retain(|c| c.get("id").and_then(Value::as_str) != Some(colony_id));
    if cols.len() == before {
        return err("not_found", "not_found");
    }
    p.insect_colonies = Some(Value::Array(cols));
    ack("disband_colony", format!("disbanded colony {colony_id}"))
}
