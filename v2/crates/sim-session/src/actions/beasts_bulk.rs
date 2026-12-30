//! Spirit beast nickname persistence, entity-ID-keyed reorder, and bulk Tend/Feed handlers (`T-052`).

use std::collections::{BTreeMap, BTreeSet};

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{IdKey, ItemId, PersonId};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_state::MoneyCause;

use crate::actions::{
    ActionCtx, ack, check_season_budget, commit_season_budget, err, parse_item_id, parse_person_id,
    strict_player_id,
};

use super::beasts_colonies::{
    allowed_beast_elements, beast_feed_season_lt, herb_elements_of, is_beast_catalyst,
    op_beast_mut, require_owned_beast,
};
use super::{is_planted_herb, item_is_available, item_tpl_key, try_burn_lt};

/// Shared beast-class feed/catalyst material predicate (`RC-W6AR5-03`).
#[must_use]
pub(crate) fn is_beast_feed_material(gd: Option<&GameData>, it: &ItemRecord, tpl: &str) -> bool {
    tpl != "linh_thach_khoang"
        && (is_beast_catalyst(gd, tpl)
            || it.extras.get("resource_kind").and_then(Value::as_str) == Some("beast"))
}

/// Shared beast herb diet predicate matching case-insensitively and requiring non-empty
/// herb elements when `allowed_els` is empty (`RC-W6AR5-03`).
#[must_use]
pub(crate) fn herb_matches_beast_diet(h_els: &[String], allowed_els: &BTreeSet<String>) -> bool {
    if allowed_els.is_empty() {
        !h_els.is_empty()
    } else {
        h_els
            .iter()
            .any(|he| allowed_els.iter().any(|ae| ae.eq_ignore_ascii_case(he)))
    }
}

/// Shared colony ID matcher supporting both explicit `"id"` and legacy synthesized `"col_{idx}"`
/// (`RC-W6AR5-06`).
#[must_use]
pub(crate) fn colony_matches_id(c: &Value, idx: usize, target: &str) -> bool {
    let explicit = c
        .get("id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty());
    explicit == Some(target) || (explicit.is_none() && format!("col_{idx}") == target)
}

/// Canonical authored-beast predicate shared between `rename_beast` and `BeastsDetailView` (`T-052`).
#[must_use]
pub(crate) fn is_authored_beast(b: &PersonRecord) -> bool {
    b.cast_key.as_deref().is_some_and(|s| !s.is_empty())
        || b.authored_rank.as_deref().is_some_and(|s| !s.is_empty())
        || b.extras.get("is_authored").and_then(Value::as_bool) == Some(true)
        || b.extras
            .get("key")
            .and_then(Value::as_str)
            .is_some_and(|s| !s.is_empty())
}

/// Persists or clears a non-authored spirit beast's nickname across save/load (`T-052`, `RC16-5A-23`).
pub(crate) fn op_rename_beast(
    pid: PersonId,
    beast_id: &str,
    raw_nickname: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let bid = match require_owned_beast(ctx, pid, beast_id, "not_owned") {
        Ok(b) => b,
        Err(r) => return *r,
    };
    if ctx.db.people.get(bid).is_some_and(is_authored_beast) {
        return err(
            "authored_beast",
            "Authored spirit beasts cannot be renamed.",
        );
    }
    let cleaned: String = raw_nickname
        .chars()
        .filter(|c| !c.is_control())
        .collect::<String>()
        .trim()
        .chars()
        .take(24)
        .collect::<String>()
        .trim()
        .to_owned();
    op_beast_mut(
        pid,
        beast_id,
        "rename_beast",
        move |b| {
            if cleaned.is_empty() {
                b.nickname = None;
                b.extras.shift_remove("nickname");
                "cleared beast nickname".to_owned()
            } else {
                b.nickname = Some(cleaned.clone());
                b.extras
                    .insert("nickname".to_owned(), Value::String(cleaned.clone()));
                format!("nicknamed beast '{cleaned}'")
            }
        },
        ctx,
    )
}

/// Top-level `Command::RenameBeast` entrypoint (`T-052`).
pub fn rename_beast_cmd(beast_id: &str, nickname: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = strict_player_id(ctx) else {
        return err("no_player", "no active character");
    };
    op_rename_beast(pid, beast_id, nickname, ctx)
}

fn person_colonies(p: &PersonRecord) -> Vec<Value> {
    p.insect_colonies
        .as_ref()
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default()
}

/// Entity-ID-keyed colony reorder (`target_id: Some(other_colony_id)`), with backwards-compatible
/// index fallback (`target_pos`) when `target_id` is omitted (`T-052`).
pub(super) fn op_reorder_colony(
    pid: PersonId,
    entity_id: &str,
    target_id: Option<&str>,
    target_pos: usize,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut cols = person_colonies(p);
    let src_id = entity_id.trim();
    let Some(pos) = cols
        .iter()
        .enumerate()
        .find_map(|(i, c)| colony_matches_id(c, i, src_id).then_some(i))
    else {
        return err("not_found", "not_found");
    };
    let dst = if let Some(tid) = target_id.map(str::trim).filter(|s| !s.is_empty()) {
        if tid == src_id {
            return ack(
                "reorder_colony",
                format!("colony {src_id} already at {pos}"),
            );
        }
        let Some(tpos) = cols
            .iter()
            .enumerate()
            .find_map(|(i, c)| colony_matches_id(c, i, tid).then_some(i))
        else {
            return err(
                "target_not_found",
                format!("Target colony '{tid}' not found."),
            );
        };
        tpos
    } else {
        target_pos.min(cols.len().saturating_sub(1))
    };
    let mut item = cols.remove(pos);
    let has_explicit_id = item
        .get("id")
        .and_then(Value::as_str)
        .is_some_and(|s| !s.is_empty());
    let id_taken = cols
        .iter()
        .any(|c| c.get("id").and_then(Value::as_str) == Some(src_id));
    if !has_explicit_id
        && !id_taken
        && let Some(obj) = item.as_object_mut()
    {
        obj.insert("id".to_owned(), Value::String(src_id.to_owned()));
    }
    let clamped_dst = dst.min(cols.len());
    cols.insert(clamped_dst, item);
    p.insect_colonies = Some(Value::Array(cols));
    ack(
        "reorder_colony",
        format!("reordered colony {src_id} -> {clamped_dst}"),
    )
}

/// Entity-ID-keyed spirit beast reorder on `person.beasts` (`T-052`).
pub(super) fn op_reorder_beast(
    pid: PersonId,
    entity_id: &str,
    target_id: Option<&str>,
    target_pos: usize,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let bid = match require_owned_beast(ctx, pid, entity_id, "not_owned") {
        Ok(b) => b,
        Err(r) => return *r,
    };
    let src_key = bid.to_string();
    let target_key = if let Some(raw_t) = target_id.map(str::trim).filter(|s| !s.is_empty()) {
        let Ok(tbid) = require_owned_beast(ctx, pid, raw_t, "target_not_found") else {
            return err(
                "target_not_found",
                format!("Target beast '{raw_t}' not found."),
            );
        };
        Some(tbid.to_string())
    } else {
        None
    };
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut ids: Vec<String> = p
        .beasts
        .iter()
        .filter_map(|v| v.as_str().map(str::trim).filter(|s| !s.is_empty()))
        .map(str::to_owned)
        .collect();
    if !ids.iter().any(|s| s == &src_key) {
        ids.push(src_key.clone());
    }
    if let Some(ref tk) = target_key
        && !ids.iter().any(|s| s == tk)
    {
        ids.push(tk.clone());
    }
    let Some(pos) = ids.iter().position(|s| s == &src_key) else {
        return err("not_owned", "not_owned");
    };
    let dst = if let Some(ref tk) = target_key {
        if tk == &src_key {
            return ack("reorder_beast", format!("beast {src_key} already at {pos}"));
        }
        ids.iter().position(|s| s == tk).unwrap_or(pos)
    } else {
        target_pos.min(ids.len().saturating_sub(1))
    };
    let moved = ids.remove(pos);
    let clamped_dst = dst.min(ids.len());
    ids.insert(clamped_dst, moved);
    p.beasts = ids.into_iter().map(Value::String).collect();
    ack(
        "reorder_beast",
        format!("reordered beast {src_key} -> {clamped_dst}"),
    )
}

fn collect_owned_living_beast_ids(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    filter_ids: &[String],
) -> Result<Vec<PersonId>, Box<Reply>> {
    let p_str = pid.to_string();
    let mut out = Vec::new();
    if !filter_ids.is_empty() {
        for raw in filter_ids {
            let bid = require_owned_beast(ctx, pid, raw, "not_owned")?;
            if !out.contains(&bid) {
                out.push(bid);
            }
        }
        return Ok(out);
    }
    if let Some(owner) = ctx.db.people.get(pid) {
        for v in &owner.beasts {
            if let Some(bid) = v.as_str().and_then(parse_person_id)
                && !out.contains(&bid)
                && ctx.db.people.get(bid).is_some_and(|b| {
                    b.is_beast && b.alive && b.owner_id.as_deref() == Some(p_str.as_str())
                })
            {
                out.push(bid);
            }
        }
    }
    for &bid in ctx.db.living() {
        if !out.contains(&bid)
            && ctx.db.people.get(bid).is_some_and(|b| {
                b.is_beast && b.alive && b.owner_id.as_deref() == Some(p_str.as_str())
            })
        {
            out.push(bid);
        }
    }
    Ok(out)
}

/// Bulk-tends all eligible owned living spirit beasts in a single 1-season session (`T-052`).
pub(super) fn op_bulk_tend_beasts(
    pid: PersonId,
    filter_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (tend_frac, tend_gain, max_loy, healthy_min) =
        ctx.game_data.map_or((0.5, 15.0, 100.0, 70.0), |gd| {
            let cfg = &gd.creatures_linh_thu.config;
            let tf = cfg
                .get("tend_cost_frac")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.5);
            let loy = cfg.get("loyalty");
            (
                tf,
                loy.and_then(|l| l.get("tend_gain"))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(15.0),
                loy.and_then(|l| l.get("max"))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(100.0),
                loy.and_then(|l| l.get("tend_healthy_min"))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(70.0),
            )
        });
    let abs_s = ctx.abs_season();
    let all_beasts = match collect_owned_living_beast_ids(ctx, pid, filter_ids) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let mut eligible: Vec<(PersonId, i64)> = Vec::new();
    for bid in all_beasts {
        let Some(b) = ctx.db.people.get(bid) else {
            continue;
        };
        let last_s = b
            .extras
            .get("last_tended_season")
            .and_then(Value::as_i64)
            .unwrap_or(-999);
        if last_s == abs_s {
            continue;
        }
        let injured_s = b.injured_seasons.unwrap_or(0);
        let cur_loy = b.loyalty.unwrap_or(0.0);
        if injured_s > 0 || cur_loy < healthy_min {
            eligible.push((bid, b.realm_index.clamp(0, 4)));
        }
    }
    if eligible.is_empty() {
        return err(
            "already_healthy",
            "All spirit beasts are already healthy and tended this season.",
        );
    }
    let next_season = match check_season_budget(ctx, pid, 1.0) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let Some(owner_snap) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let total_cost: f64 = eligible
        .iter()
        .map(|&(_, realm)| {
            let feed_lt = beast_feed_season_lt(ctx, pid, &owner_snap, realm);
            (feed_lt * tend_frac - 1e-9).ceil().max(1.0)
        })
        .sum();
    if let Some(r) = try_burn_lt(
        ctx,
        pid,
        total_cost,
        MoneyCause::Custom("tend_beast".to_owned()),
    ) {
        return r;
    }
    for &(bid, _) in &eligible {
        if let Some(b) = ctx.db.people.get_mut(bid) {
            b.loyalty = Some((b.loyalty.unwrap_or(50.0) + tend_gain).clamp(0.0, max_loy));
            b.injured_seasons = Some(0);
            b.injured_this_season = Some(false);
            b.extras
                .insert("last_tended_season".to_owned(), json!(abs_s));
        }
    }
    commit_season_budget(ctx, pid, next_season);
    ack(
        "bulk_tend_beasts",
        format!(
            "tended {} beast(s) (paid {total_cost:.0} LT)",
            eligible.len()
        ),
    )
}

/// Evaluates whether `it` is an eligible diet feed for `beast`, returning its unit value if valid.
fn diet_feed_unit_value(ctx: &ActionCtx<'_>, beast: &PersonRecord, it: &ItemRecord) -> Option<f64> {
    let tpl = item_tpl_key(it);
    let allowed_els = allowed_beast_elements(ctx.game_data, beast);
    match it.kind.as_deref().unwrap_or("") {
        "material" | "beast_material" => {
            if !is_beast_feed_material(ctx.game_data, it, tpl) {
                return None;
            }
            Some(
                ctx.game_data
                    .and_then(|gd| gd.items_materials.get_by_key(tpl))
                    .map(|m| m.base_value)
                    .or(it.value)
                    .unwrap_or(10.0)
                    .max(1.0),
            )
        }
        "herb" => {
            if is_planted_herb(it) {
                return None;
            }
            let h_els = herb_elements_of(ctx.game_data, tpl, it.element.as_deref());
            if !herb_matches_beast_diet(&h_els, &allowed_els) {
                return None;
            }
            Some(
                ctx.game_data
                    .and_then(|gd| {
                        sim_rules::crafting::herbs::herb_value_gd(gd, tpl, it.age.unwrap_or(0.0))
                    })
                    .or(it.value)
                    .unwrap_or(10.0)
                    .max(1.0),
            )
        }
        _ => None,
    }
}

/// Bulk-feeds owned living spirit beasts atomically using diet-filtered beast cores or matching
/// herbs (`T-052`, `RC-W6AR5-03`).
pub(super) fn op_bulk_feed_beasts(
    pid: PersonId,
    explicit_item: Option<&str>,
    qty_per_beast: i32,
    filter_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if qty_per_beast <= 0 {
        return err("invalid_qty", "Feed quantity must be positive.");
    }
    let beasts = match collect_owned_living_beast_ids(ctx, pid, filter_ids) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    if beasts.is_empty() {
        return err("no_beasts", "You own no living spirit beasts to feed.");
    }
    let Some(owner_snap) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let max_loy = ctx
        .game_data
        .and_then(|gd| {
            gd.creatures_linh_thu
                .config
                .get("loyalty")?
                .get("max")?
                .as_f64()
        })
        .unwrap_or(100.0);
    let p_str = pid.to_string();
    let explicit_raw = explicit_item.map(str::trim).filter(|s| !s.is_empty());
    let explicit_iid = if let Some(raw) = explicit_raw {
        let Some(iid) = parse_item_id(raw) else {
            return err("invalid_item", format!("Invalid feed item '{raw}'."));
        };
        let Some(it) = ctx
            .db
            .items
            .get(iid)
            .filter(|it| item_is_available(it, &p_str))
        else {
            return err("not_owned", format!("Item '{raw}' is not available."));
        };
        let tpl = item_tpl_key(it);
        match it.kind.as_deref().unwrap_or("") {
            "material" | "beast_material" => {
                if tpl == "linh_thach_khoang" {
                    return err("forbidden_material", "Raw spirit stone ore cannot be fed.");
                }
                if !is_beast_feed_material(ctx.game_data, it, tpl) {
                    return err("invalid_feed", "Requires a beast-class material or herb.");
                }
            }
            "herb" => {
                if is_planted_herb(it) {
                    return err("planted_herb", "Harvest a herb before feeding it.");
                }
            }
            _ => return err("invalid_feed", "Requires a beast-class material or herb."),
        }
        Some(iid)
    } else {
        None
    };

    // Pre-plan every deduction against scratch stack counts before mutating WorldDb.
    let mut owned_ids: Vec<ItemId> = ctx.db.items_by_owner(&p_str).to_vec();
    owned_ids.sort_by_key(|id| id.as_u32());
    let mut remaining: BTreeMap<u32, i32> = BTreeMap::new();
    for &iid in &owned_ids {
        if let Some(it) = ctx
            .db
            .items
            .get(iid)
            .filter(|it| item_is_available(it, &p_str))
        {
            let stack = it.qty.unwrap_or(1.0).floor().max(0.0) as i32;
            if stack > 0 {
                remaining.insert(iid.get(), stack);
            }
        }
    }

    let mut plan: Vec<(PersonId, i64, ItemId, i32, f64)> = Vec::new();
    if let Some(iid) = explicit_iid {
        let Some(it) = ctx.db.items.get(iid) else {
            return err("not_owned", "not_owned");
        };
        let is_herb = it.kind.as_deref() == Some("herb");
        for bid in beasts {
            let Some(beast_snap) = ctx.db.people.get(bid) else {
                continue;
            };
            let Some(uv) = diet_feed_unit_value(ctx, beast_snap, it) else {
                if !filter_ids.is_empty() {
                    let code = if is_herb {
                        "element_mismatch"
                    } else {
                        "invalid_feed"
                    };
                    return err(code, "Selected feed item does not match beast diet.");
                }
                continue;
            };
            plan.push((bid, beast_snap.realm_index, iid, qty_per_beast, uv));
        }
        if plan.is_empty() {
            let code = if is_herb {
                "element_mismatch"
            } else {
                "invalid_feed"
            };
            return err(code, "Feed item does not match any target beast diet.");
        }
        let need_total = qty_per_beast.saturating_mul(plan.len() as i32);
        let avail = remaining.get(&iid.get()).copied().unwrap_or(0);
        if avail < need_total {
            return err(
                "insufficient_feed",
                format!("Need {need_total} feed units, only {avail} available."),
            );
        }
    } else {
        for bid in beasts {
            let Some(beast_snap) = ctx.db.people.get(bid) else {
                continue;
            };
            let picked = owned_ids.iter().copied().find_map(|iid| {
                let rem = remaining.get(&iid.get()).copied().unwrap_or(0);
                if rem <= 0 {
                    return None;
                }
                let it = ctx.db.items.get(iid)?;
                let uv = diet_feed_unit_value(ctx, beast_snap, it)?;
                Some((iid, qty_per_beast.min(rem), uv))
            });
            if let Some((iid, use_qty, uv)) = picked {
                if let Some(slot) = remaining.get_mut(&iid.get()) {
                    *slot = (*slot - use_qty).max(0);
                }
                plan.push((bid, beast_snap.realm_index, iid, use_qty, uv));
            }
        }
        if plan.is_empty() {
            return err(
                "no_feed_available",
                "No eligible diet-matching feed items available for your spirit beasts.",
            );
        }
    }

    // Commit phase (infallible once pre-planned).
    let mut item_use: BTreeMap<u32, (ItemId, i32)> = BTreeMap::new();
    let mut items_consumed = 0_i32;
    let mut total_credited = 0_i64;
    for &(bid, realm, iid, use_qty, unit_val) in &plan {
        item_use
            .entry(iid.get())
            .and_modify(|e| e.1 += use_qty)
            .or_insert((iid, use_qty));
        let feed_lt = beast_feed_season_lt(ctx, pid, &owner_snap, realm);
        let credited =
            (unit_val / feed_lt.max(1.0)).round().clamp(1.0, 4.0) as i64 * i64::from(use_qty);
        if let Some(b) = ctx.db.people.get_mut(bid) {
            let prev = b
                .extras
                .get("prepaid_feed_seasons")
                .and_then(Value::as_i64)
                .unwrap_or(0);
            b.extras
                .insert("prepaid_feed_seasons".into(), json!(prev + credited));
            b.loyalty = Some((b.loyalty.unwrap_or(50.0) + 5.0).clamp(0.0, max_loy));
        }
        items_consumed += use_qty;
        total_credited += credited;
    }
    for &(iid, use_qty) in item_use.values() {
        let stack = ctx
            .db
            .items
            .get(iid)
            .and_then(|it| it.qty)
            .unwrap_or(1.0)
            .floor()
            .max(1.0) as i32;
        if use_qty >= stack {
            let _ = ctx.db.remove_item(iid);
        } else if let Some(itm) = ctx.db.items.get_mut(iid) {
            itm.qty = Some(f64::from(stack - use_qty));
        }
    }
    ack(
        "bulk_feed_beasts",
        format!(
            "fed {} beast(s) ({items_consumed} item(s), +{total_credited} prepaid feed seasons)",
            plan.len()
        ),
    )
}
