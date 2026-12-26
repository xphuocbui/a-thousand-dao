//! Spirit beast & insect colony core lifecycle handlers split from `abode_beasts.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::PersonId;
use sim_data::DataVal;
use sim_state::MoneyCause;

use crate::actions::{
    ActionCtx, ack, check_season_budget, commit_season_budget, err, parse_item_id, parse_person_id,
};

use super::{apply_natal_severance, try_burn_lt};

#[path = "beasts_colonies_ops.rs"]
mod ops;
pub(super) use ops::{op_advance_beast, op_evolve_swarm, op_feed_beast_core};

const BASE_ELEMENTS: &[&str] = &["kim", "moc", "thuy", "hoa", "tho"];

pub(super) fn beast_slots_cap(ctx: &ActionCtx<'_>, pid: PersonId) -> usize {
    let Some(p) = ctx.db.people.get(pid) else {
        return 1;
    };
    let (base_slots, step) = ctx.game_data.map_or((1_usize, 40.0), |gd| {
        let cfg = &gd.creatures_linh_thu.config;
        (
            cfg.get("max_beasts_base")
                .and_then(DataVal::as_i64)
                .unwrap_or(1)
                .max(1) as usize,
            cfg.get("than_hon_per_extra_beast")
                .and_then(DataVal::as_f64)
                .unwrap_or(40.0)
                .max(1.0),
        )
    });
    let than_hon = p.thien_phu.as_ref().map_or(50.0, |tp| tp.than_hon).max(0.0);
    let th_bonus = (than_hon / step).floor().max(0.0) as usize;
    let cap16 = if sim_rules::dao::person_capabilities(p).contains(&16) {
        ctx.game_data.map_or(1_usize, |gd| {
            sim_rules::dao::capability_param_f64(gd, 16, "extra_beasts", 1.0)
                .round()
                .max(0.0) as usize
        })
    } else {
        0
    };
    (base_slots + th_bonus + cap16).max(1)
}

pub(super) fn colony_slots_cap(ctx: &ActionCtx<'_>, pid: PersonId) -> usize {
    let Some(p) = ctx.db.people.get(pid) else {
        return 1;
    };
    let (base_slots, per_lv, skill_key) = ctx.game_data.map_or_else(
        || (1_usize, 3_i64, "ngu_thu".to_owned()),
        |gd| {
            let cfg = &gd.creatures_linh_trung.config;
            (
                cfg.get("colony_slots_base")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(1)
                    .max(1) as usize,
                cfg.get("colony_slots_per_skill_levels")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(3)
                    .max(1),
                cfg.get("skill")
                    .and_then(DataVal::as_str)
                    .unwrap_or("ngu_thu")
                    .to_owned(),
            )
        },
    );
    let skill_lv = p
        .skills
        .as_ref()
        .and_then(|m| m.get(&skill_key))
        .map_or(0, |s| s.level)
        .max(0);
    let skill_bonus = (skill_lv / per_lv) as usize;
    let pen_bonus = usize::from(
        p.extras
            .get("abode_work_levels")
            .and_then(|m| m.get("beast_pen"))
            .and_then(Value::as_i64)
            .unwrap_or(0)
            > 0,
    );
    let cap16 = if sim_rules::dao::person_capabilities(p).contains(&16) {
        ctx.game_data.map_or(1_usize, |gd| {
            sim_rules::dao::capability_param_f64(gd, 16, "extra_colony_slots", 1.0)
                .round()
                .max(0.0) as usize
        })
    } else {
        0
    };
    (base_slots + skill_bonus + pen_bonus + cap16).max(1)
}

pub(super) fn op_tend_beast(pid: PersonId, beast_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let bid = match require_owned_beast(ctx, pid, beast_id, "not_owned") {
        Ok(b) => b,
        Err(r) => return *r,
    };
    let abs_s = ctx.abs_season();
    let (realm, last_s) = ctx.db.people.get(bid).map_or((0, -999), |b| {
        (
            b.realm_index.clamp(0, 4) as usize,
            b.extras
                .get("last_tended_season")
                .and_then(Value::as_i64)
                .unwrap_or(-999),
        )
    });
    if last_s == abs_s {
        return err(
            "already_tended",
            "This spirit beast has already been tended this season.",
        );
    }
    let next_season = match check_season_budget(ctx, pid, 1.0) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let (feed_lt, tend_frac, tend_gain, max_loy) = ctx.game_data.map_or_else(
        || ([2.0, 10.0, 75.0, 500.0, 3750.0][realm], 0.5, 15.0, 100.0),
        |gd| {
            let cfg = &gd.creatures_linh_thu.config;
            let fl = cfg
                .get("feed_lt_by_season")
                .and_then(DataVal::as_list)
                .and_then(|l| l.get(realm.min(l.len().saturating_sub(1))))
                .and_then(DataVal::as_f64)
                .unwrap_or([2.0, 10.0, 75.0, 500.0, 3750.0][realm]);
            let tf = cfg
                .get("tend_cost_frac")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.5);
            let loy = cfg.get("loyalty");
            let tg = loy
                .and_then(|l| l.get("tend_gain"))
                .and_then(DataVal::as_f64)
                .unwrap_or(15.0);
            let ml = loy
                .and_then(|l| l.get("max"))
                .and_then(DataVal::as_f64)
                .unwrap_or(100.0);
            (fl, tf, tg, ml)
        },
    );
    let cost = (feed_lt * tend_frac).round().max(1.0);
    if let Some(r) = try_burn_lt(ctx, pid, cost, MoneyCause::Custom("tend_beast".to_owned())) {
        return r;
    }
    if let Some(b) = ctx.db.people.get_mut(bid) {
        b.loyalty = Some((b.loyalty.unwrap_or(50.0) + tend_gain).clamp(0.0, max_loy));
        b.extras
            .insert("last_tended_season".to_owned(), json!(abs_s));
    }
    commit_season_budget(ctx, pid, next_season);
    ack(
        "tend_beast",
        format!("tended beast {beast_id} (paid {cost:.0} LT)"),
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
    pid: PersonId,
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
    let (item_species_hint, item_elem_hint, egg_realm, qty) = match ctx.db.items.get(iid) {
        Some(it)
            if it.owner_id.as_deref() == Some(p_str.as_str())
                && it.qty.unwrap_or(1.0) > 0.0
                && !it.bound.unwrap_or(false)
                && !it.reserved.unwrap_or(false)
                && !it.consigned.unwrap_or(false)
                && !it.lost.unwrap_or(false)
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && it
                    .kind
                    .as_deref()
                    .is_some_and(|k| k.contains(expected_kind)) =>
        {
            let hint = if is_insect {
                it.species_id
                    .clone()
                    .or_else(|| it.species.clone())
                    .or_else(|| it.template_id.clone())
            } else {
                it.family_id
                    .clone()
                    .or_else(|| it.species_id.clone())
                    .or_else(|| it.species.clone())
                    .or_else(|| it.template_id.clone())
            }
            .unwrap_or_default();
            let r = it.realm_index.or(it.tier).unwrap_or(0).clamp(0, 4);
            (hint, it.element.clone(), r, it.qty.unwrap_or(1.0))
        }
        _ => return err(err_code, err_code),
    };
    let owner_realm = ctx.db.people.get(pid).map_or(0, |p| p.realm_index);
    if egg_realm > owner_realm {
        return err(
            "realm_too_high",
            "Cannot hatch a companion above your current realm.",
        );
    }

    if is_insect {
        let (species_id, elem, hatch_cnt) = if let Some(gd) = ctx.game_data {
            let sp_map = gd
                .creatures_linh_trung
                .config
                .get("species")
                .and_then(DataVal::as_map);
            let Some(v) = sp_map.and_then(|m| m.get(&item_species_hint)) else {
                return err(
                    "unknown_species",
                    format!("Unknown spirit insect species '{item_species_hint}'."),
                );
            };
            let cnt = gd
                .creatures_linh_trung
                .config
                .get("hatch_start_count")
                .and_then(DataVal::as_i64)
                .and_then(|v| u64::try_from(v).ok())
                .unwrap_or(20);
            (
                item_species_hint.clone(),
                v.get("element")
                    .and_then(DataVal::as_str)
                    .unwrap_or("kim")
                    .to_owned(),
                cnt,
            )
        } else {
            if item_species_hint.is_empty() {
                return err("unknown_species", "Unknown spirit insect species.");
            }
            (item_species_hint.clone(), "kim".to_owned(), 20_u64)
        };
        // Enforce colony slot cap, 1-per-species invariant, & 1.0 season budget BEFORE consuming brood.
        let col_cap = colony_slots_cap(ctx, pid);
        let (cur_cols, has_dup) = ctx.db.people.get(pid).map_or((0_usize, false), |p| {
            let arr = p
                .insect_colonies
                .as_ref()
                .and_then(Value::as_array)
                .map(Vec::as_slice)
                .unwrap_or(&[]);
            let dup = arr
                .iter()
                .any(|c| c.get("species_id").and_then(Value::as_str) == Some(species_id.as_str()));
            (arr.len(), dup)
        });
        if has_dup {
            return err(
                "duplicate_species",
                format!("You already tend a colony of '{species_id}'."),
            );
        }
        if cur_cols >= col_cap {
            return err(
                "slots_full",
                format!("No free Spirit Insect colony slots (limit {col_cap})."),
            );
        }
        let next_season = match check_season_budget(ctx, pid, 1.0) {
            Ok(s) => s,
            Err(r) => return *r,
        };
        consume_one_item(ctx, iid, qty);
        if let Some(p) = ctx.db.people.get_mut(pid) {
            let mut cols = p
                .insect_colonies
                .as_ref()
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            let seq = p
                .extras
                .get("next_colony_seq")
                .and_then(Value::as_u64)
                .unwrap_or_else(|| cols.len() as u64 + 1);
            let cid = format!("col_{seq}");
            p.extras
                .insert("next_colony_seq".to_owned(), json!(seq + 1));
            cols.push(json!({
                "id": cid,
                "species_id": species_id,
                "element": elem,
                "tier": egg_realm,
                "realm_index": egg_realm,
                "population": hatch_cnt,
                "count": hatch_cnt,
                "deploy_count": 0,
                "mode": "breed",
                "active": false,
                "deployed": false,
                "dormant": false,
                "dormant_seasons": 0,
                "evolve_insight_pp": 0.0,
            }));
            p.insect_colonies = Some(Value::Array(cols));
        }
        commit_season_budget(ctx, pid, next_season);
        return ack("hatch_insect", format!("hatched brood {egg_id}"));
    }

    // Enforce beast slot cap BEFORE consuming the egg!
    let cap = beast_slots_cap(ctx, pid);
    let owned_living_beasts = ctx.db.people.get(pid).map_or(0_usize, |p| {
        p.beasts
            .iter()
            .filter_map(|v| v.as_str().and_then(|s| s.parse::<PersonId>().ok()))
            .filter(|&bid| {
                ctx.db.people.get(bid).is_some_and(|b| {
                    b.is_beast && b.alive && b.owner_id.as_deref() == Some(p_str.as_str())
                })
            })
            .count()
    });
    if owned_living_beasts >= cap {
        return err(
            "slots_full",
            format!("No free Spirit Beast slots (limit {cap})."),
        );
    }
    let loc_id = ctx.db.people.get(pid).and_then(|p| p.location_id.clone());
    let (family_id, beast_name, def_elem, hatch_loy, base_share) = if let Some(gd) = ctx.game_data {
        let fam_map = gd
            .creatures_linh_thu
            .config
            .get("beast_families")
            .and_then(DataVal::as_map);
        let Some(v) = fam_map.and_then(|m| m.get(&item_species_hint)) else {
            return err(
                "unknown_species",
                format!("Unknown spirit beast family '{item_species_hint}'."),
            );
        };
        let loy = gd
            .creatures_linh_thu
            .config
            .get("loyalty")
            .and_then(|l| l.get("hatch_start"))
            .and_then(DataVal::as_f64)
            .unwrap_or(85.0);
        let share = gd
            .creatures_linh_thu
            .config
            .get("beast_base_share")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.35);
        (
            item_species_hint.clone(),
            v.get("name")
                .and_then(DataVal::as_str)
                .unwrap_or("Spirit Beast")
                .to_owned(),
            v.get("default_element")
                .and_then(DataVal::as_str)
                .unwrap_or("phong")
                .to_owned(),
            loy,
            share,
        )
    } else {
        if item_species_hint.is_empty() {
            return err("unknown_species", "Unknown spirit beast family.");
        }
        (
            item_species_hint.clone(),
            "Spirit Beast".to_owned(),
            "phong".to_owned(),
            85.0,
            0.35,
        )
    };
    let next_season = match check_season_budget(ctx, pid, 1.0) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let elem = item_elem_hint.filter(|s| !s.is_empty()).unwrap_or(def_elem);
    let raw_bid = ctx.db.alloc_id("people");
    let Some(bid) = PersonId::from_u32(raw_bid) else {
        return err("alloc_failed", "beast ID allocation failed");
    };
    consume_one_item(ctx, iid, qty);
    // RC5A-P1-06: Populate `linh_can` and `root` on hatched beasts (matching v1 `beast_keeper.gd`).
    let mut lc_elems = serde_json::Map::new();
    let mut lc_vars = serde_json::Map::new();
    if BASE_ELEMENTS.contains(&elem.as_str()) {
        lc_elems.insert(elem.clone(), json!(60.0));
    } else if !elem.is_empty() {
        lc_vars.insert(elem.clone(), json!(60.0));
    }
    let linh_can_val = json!({
        "elements": Value::Object(lc_elems),
        "variants": Value::Object(lc_vars),
    });
    let mut extras = sim_core::OrdMap::new();
    extras.insert("element".to_owned(), Value::String(elem.clone()));
    let beast = sim_data::PersonRecord {
        id: bid.to_string(),
        name: beast_name,
        alive: true,
        is_beast: true,
        owner_id: Some(p_str),
        location_id: loc_id,
        realm_index: egg_realm,
        stage: 0,
        hatched: Some(true),
        loyalty: Some(hatch_loy),
        bond_years: Some(0.0),
        active_in_combat: Some(true),
        family_id: Some(family_id),
        linh_can: Some(linh_can_val.clone()),
        root: Some(linh_can_val),
        combat: Some(json!({ "strikes": elem, "power_share": base_share })),
        extras,
        ..sim_data::PersonRecord::default()
    };
    ctx.db.upsert_person(bid, beast);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.beasts.push(Value::String(bid.to_string()));
    }
    commit_season_budget(ctx, pid, next_season);
    ack("hatch_beast", format!("hatched beast {bid} from {egg_id}"))
}

fn consume_one_item(ctx: &mut ActionCtx<'_>, iid: sim_core::ItemId, qty: f64) {
    if qty <= 1.0 + 1e-6 {
        let _ = ctx.db.remove_item(iid);
    } else if let Some(it) = ctx.db.items.get_mut(iid) {
        it.qty = Some(qty - 1.0);
    }
}

pub(super) fn require_owned_beast(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    beast_id: &str,
    err_code: &'static str,
) -> Result<PersonId, Box<Reply>> {
    let Some(bid) = parse_person_id(beast_id) else {
        return Err(Box::new(err(err_code, err_code)));
    };
    let p_str = pid.to_string();
    match ctx.db.people.get(bid) {
        Some(b) if b.is_beast && b.owner_id.as_deref() == Some(p_str.as_str()) => {
            if !b.alive {
                return Err(Box::new(err(
                    "beast_dead",
                    "Cannot command a dead spirit beast.",
                )));
            }
            Ok(bid)
        }
        _ => Err(Box::new(err(err_code, err_code))),
    }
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

pub(super) fn op_release_beast(pid: PersonId, beast_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let bid = match require_owned_beast(ctx, pid, beast_id, "not_owned") {
        Ok(b) => b,
        Err(r) => return *r,
    };
    if ctx
        .db
        .people
        .get(bid)
        .is_some_and(|b| b.is_natal == Some(true))
        && let Some(owner) = ctx.db.people.get_mut(pid)
    {
        apply_natal_severance(owner, ctx.game_data, true);
    }
    if let Some(b) = ctx.db.people.get_mut(bid) {
        b.owner_id = None;
        b.is_natal = Some(false);
        b.active_in_combat = Some(false);
        b.bond_years = Some(0.0);
        b.extras.shift_remove("natal_bond_years");
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.beasts.retain(|v| v.as_str() != Some(beast_id));
    }
    ack("release_beast", format!("released beast {beast_id}"))
}

pub(super) fn op_colony_mut(
    pid: PersonId,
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

pub(super) fn op_disband_colony(pid: PersonId, colony_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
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
