//! Chain/story reward budget ledgers (`linh_thach`, `tu_vi`, item counts) and structured `clue`
//! persistence extracted from `events::effects_world` and `events::effects_apply` (`<= 780` LOC).

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId};
use sim_data::{EventFlagRecord, EventMetaRecord, GameData};
use sim_state::WorldDb;

use crate::events::effects_apply::CustomEffectCtx;
use crate::events::resolver::ResolveOutcome;
use crate::events::stories::LiveEvent;
use crate::story_facts::json_i64;

fn meta_budget_key(chain_id: &str) -> String {
    format!("budget:{chain_id}")
}

/// Ensures a non-story follow-up chain budget exists in `db.event_store.meta["budget:{chain_id}"]`
/// matching v1 `EventBudget.create_chain` (`RC4A-P2-08`).
pub(super) fn ensure_followup_chain_budget(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    root_pid: PersonId,
    existing_chain_id: &str,
) -> String {
    if !existing_chain_id.is_empty() {
        let mkey = meta_budget_key(existing_chain_id);
        if db.event_store.meta.contains_key(&mkey) {
            return existing_chain_id.to_owned();
        }
    }
    let cid = if !existing_chain_id.is_empty() {
        existing_chain_id.to_owned()
    } else {
        let seq = db.alloc_id("event_followups");
        format!("ch_{root_pid}_{seq}")
    };
    let realm = db.people.get(root_pid).map_or(0, |p| p.realm_index);
    let cached = crate::data_cache::story_data();
    let mult = cached
        .facts
        .budget_number("chain_budgets", "m_chain", 1.5)
        .max(0.0);
    let items_max = cached
        .facts
        .budget_number("chain_budgets", "chain_items_max", 2.0)
        .max(0.0) as i64;
    let c_kv = crate::story_facts::fortune_ceiling_mult(&cached.facts, db.people.get(root_pid));
    let lt_ev = crate::events::effects_items::lookup_budget(gd, realm, "linh_thach_max") * c_kv;
    let tv_ev = crate::events::effects_items::tu_vi_budget_amount(db, gd, root_pid, realm, 1.0);
    let lt_total = (lt_ev * mult).max(0.0);
    let tv_total = (tv_ev * mult).max(0.0);

    let mut fields = OrdMap::new();
    fields.insert("chain_id".to_owned(), json!(cid));
    fields.insert("root_id".to_owned(), json!(root_pid.to_string()));
    fields.insert("realm_index".to_owned(), json!(realm));
    fields.insert("mult".to_owned(), json!(mult));
    fields.insert(
        "total".to_owned(),
        json!({ "linh_thach": lt_total, "tu_vi": tv_total }),
    );
    fields.insert(
        "left".to_owned(),
        json!({ "linh_thach": lt_total, "tu_vi": tv_total }),
    );
    fields.insert("items_max".to_owned(), json!(items_max));
    fields.insert("items_used".to_owned(), json!(0));
    let mkey = meta_budget_key(&cid);
    db.event_store
        .meta
        .insert(mkey.clone(), EventMetaRecord { id: mkey, fields });
    cid
}

/// Checks whether the owning story instance or non-story follow-up chain still has item budget.
pub(super) fn story_can_grant_item(db: &WorldDb, event: &LiveEvent) -> bool {
    if !event.story_instance_id.is_empty()
        && let Some(srec) = db.event_store.stories.get(&event.story_instance_id)
    {
        let max_items = srec.extras.get("items_max").and_then(json_i64).unwrap_or(0);
        if max_items > 0 {
            let granted = srec
                .extras
                .get("items_granted")
                .and_then(json_i64)
                .unwrap_or(0);
            if granted >= max_items {
                return false;
            }
        }
    }
    if !event.chain_id.is_empty()
        && let Some(meta) = db.event_store.meta.get(&meta_budget_key(&event.chain_id))
    {
        let max_items = meta.fields.get("items_max").and_then(json_i64).unwrap_or(0);
        if max_items > 0 {
            let used = meta
                .fields
                .get("items_used")
                .and_then(json_i64)
                .unwrap_or(0);
            if used >= max_items {
                return false;
            }
        }
    }
    true
}

/// Increments item grant count on the owning story instance and/or non-story follow-up chain.
pub(super) fn record_story_item_granted(db: &mut WorldDb, event: &LiveEvent) {
    if !event.story_instance_id.is_empty()
        && let Some(srec) = db.event_store.stories.get_mut(&event.story_instance_id)
    {
        let cur = srec
            .extras
            .get("items_granted")
            .and_then(json_i64)
            .unwrap_or(0);
        srec.extras
            .insert("items_granted".to_owned(), Value::Number((cur + 1).into()));
    }
    if !event.chain_id.is_empty()
        && let Some(meta) = db
            .event_store
            .meta
            .get_mut(&meta_budget_key(&event.chain_id))
    {
        let cur = meta
            .fields
            .get("items_used")
            .and_then(json_i64)
            .unwrap_or(0);
        meta.fields
            .insert("items_used".to_owned(), Value::Number((cur + 1).into()));
    }
}

/// Clamps positive spirit stone grants against BOTH single-event `event_cap` (`linh_thach_max * c_kv`)
/// AND the owning story or follow-up chain remaining budget (`event_resolver.gd:2051`).
pub(super) fn clamp_event_stones_budget(
    db: &WorldDb,
    gd: Option<&GameData>,
    root_pid: PersonId,
    event: &LiveEvent,
    want: f64,
) -> f64 {
    if want <= 0.0 || !want.is_finite() {
        return 0.0;
    }
    let realm = db.people.get(root_pid).map_or(0, |p| p.realm_index);
    let base_lt = crate::events::effects_items::lookup_budget(gd, realm, "linh_thach_max");
    let c_kv = crate::story_facts::fortune_ceiling_mult(
        &crate::data_cache::story_data().facts,
        db.people.get(root_pid),
    );
    let event_cap = (base_lt * c_kv).max(0.0);

    if !event.story_instance_id.is_empty()
        && let Some(srec) = db.event_store.stories.get(&event.story_instance_id)
    {
        let mult = srec
            .extras
            .get("budget_mult")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        if mult > 0.0 {
            let cap = (event_cap * mult).max(0.0);
            let granted = srec
                .extras
                .get("stones_granted")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let left = (cap - granted).max(0.0);
            return want.min(event_cap).min(left);
        }
    }
    if !event.chain_id.is_empty()
        && let Some(meta) = db.event_store.meta.get(&meta_budget_key(&event.chain_id))
    {
        let left = meta
            .fields
            .get("left")
            .and_then(|l| l.get("linh_thach"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        return want.min(event_cap).min(left);
    }
    if event_cap > 0.0 {
        want.min(event_cap)
    } else {
        want
    }
}

/// Records spirit stones spent from the owning story or follow-up chain budget.
pub(super) fn record_event_stones_granted(db: &mut WorldDb, event: &LiveEvent, granted: f64) {
    if granted <= 0.0 {
        return;
    }
    if !event.story_instance_id.is_empty()
        && let Some(srec) = db.event_store.stories.get_mut(&event.story_instance_id)
    {
        let cur = srec
            .extras
            .get("stones_granted")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        srec.extras
            .insert("stones_granted".to_owned(), json!(cur + granted));
    }
    if !event.chain_id.is_empty()
        && let Some(meta) = db
            .event_store
            .meta
            .get_mut(&meta_budget_key(&event.chain_id))
        && let Some(left_obj) = meta.fields.get_mut("left").and_then(Value::as_object_mut)
    {
        let cur = left_obj
            .get("linh_thach")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        left_obj.insert("linh_thach".to_owned(), json!((cur - granted).max(0.0)));
    }
}

/// Clamps positive `tu_vi` grants inside stories or follow-up chains against single-event
/// `tu_vi_pct_max * c_kv * stage_cost` AND remaining chain `tu_vi` budget (`event_resolver.gd:2070`).
pub(super) fn clamp_event_tu_vi_budget(
    db: &WorldDb,
    gd: Option<&GameData>,
    root_pid: PersonId,
    event: &LiveEvent,
    want: f64,
) -> f64 {
    if want <= 0.0 || !want.is_finite() {
        return want;
    }
    let has_story = !event.story_instance_id.is_empty()
        && db
            .event_store
            .stories
            .contains_key(&event.story_instance_id);
    let has_chain = !event.chain_id.is_empty()
        && db
            .event_store
            .meta
            .contains_key(&meta_budget_key(&event.chain_id));
    if !has_story && !has_chain {
        return want;
    }
    let realm = db.people.get(root_pid).map_or(0, |p| p.realm_index);
    let event_cap =
        crate::events::effects_items::tu_vi_budget_amount(db, gd, root_pid, realm, 1.0).max(0.0);

    if has_story && let Some(srec) = db.event_store.stories.get(&event.story_instance_id) {
        let mult = srec
            .extras
            .get("budget_mult")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        if mult > 0.0 {
            let cap = (event_cap * mult).max(0.0);
            let granted = srec
                .extras
                .get("tu_vi_granted")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let left = (cap - granted).max(0.0);
            return want.min(event_cap).min(left);
        }
    }
    if has_chain && let Some(meta) = db.event_store.meta.get(&meta_budget_key(&event.chain_id)) {
        let left = meta
            .fields
            .get("left")
            .and_then(|l| l.get("tu_vi"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        return want.min(event_cap).min(left);
    }
    want
}

/// Records `tu_vi` spent from the owning story or follow-up chain budget.
pub(super) fn record_event_tu_vi_granted(db: &mut WorldDb, event: &LiveEvent, granted: f64) {
    if granted <= 0.0 {
        return;
    }
    if !event.story_instance_id.is_empty()
        && let Some(srec) = db.event_store.stories.get_mut(&event.story_instance_id)
    {
        let cur = srec
            .extras
            .get("tu_vi_granted")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        srec.extras
            .insert("tu_vi_granted".to_owned(), json!(cur + granted));
    }
    if !event.chain_id.is_empty()
        && let Some(meta) = db
            .event_store
            .meta
            .get_mut(&meta_budget_key(&event.chain_id))
        && let Some(left_obj) = meta.fields.get_mut("left").and_then(Value::as_object_mut)
    {
        let cur = left_obj.get("tu_vi").and_then(Value::as_f64).unwrap_or(0.0);
        left_obj.insert("tu_vi".to_owned(), json!((cur - granted).max(0.0)));
    }
}

/// Persists structured `clue` metadata (`region_id`, `place_id`, `slot`, `season`) on the flag,
/// world `pending_event_clues`, and root `event_clues` (`RC4A-P2-17` / `event_resolver.gd:2583`).
pub(super) fn apply_clue_effect(
    db: &mut WorldDb,
    ctx: &CustomEffectCtx<'_>,
    payload: &Value,
    out: &mut ResolveOutcome,
) {
    let kind = payload
        .get("kind")
        .and_then(Value::as_str)
        .unwrap_or("rumor");
    let slot = payload.get("slot").and_then(Value::as_str).unwrap_or("");
    let place_id = if !ctx.event.place_id.is_empty() {
        ctx.event.place_id.clone()
    } else {
        db.people
            .get(ctx.root_pid)
            .and_then(|p| p.location_id.clone())
            .unwrap_or_default()
    };
    let region_id = payload
        .get("region_id")
        .and_then(|v| {
            v.as_str()
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| v.as_i64().map(|n| format!("r{n}")))
        })
        .or_else(|| {
            crate::data_cache::parse_place_id_any(&place_id)
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.region_id.clone())
        })
        .unwrap_or_default();
    let clue_val = json!({
        "kind": kind,
        "template_id": ctx.event.template_id,
        "region_id": region_id,
        "place_id": place_id,
        "slot": slot,
        "season": ctx.abs_season,
    });
    let flag_name = format!("clue_{kind}_{}", ctx.event.template_id);
    db.event_store.set_flag(EventFlagRecord {
        id: format!("flag:{}|{flag_name}", ctx.event.root_id),
        kind: "flag".to_owned(),
        scope_id: ctx.event.root_id.clone(),
        name: flag_name,
        value: clue_val.clone(),
        expires_season: Some(-1),
        ..EventFlagRecord::default()
    });
    if !region_id.is_empty() {
        let wkey = "pending_event_clues".to_owned();
        let mut entry = db.world.extras.get(&wkey).cloned().unwrap_or_default();
        let mut items = entry
            .get("items")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        items.push(clue_val.clone());
        entry.insert("items".to_owned(), Value::Array(items));
        db.world.extras.insert(wkey, entry);
        if let Some(p) = db.people.get_mut(ctx.root_pid) {
            let mut list = p
                .extras
                .get("event_clues")
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            list.push(clue_val);
            p.extras
                .insert("event_clues".to_owned(), Value::Array(list));
        }
    }
    sim_world::memories::record_memory(
        db,
        ctx.root_pid,
        json!({
            "yr": ctx.year,
            "kind": "clue",
            "detail": kind,
            "region_id": region_id,
            "other_id": ctx.event.npc_id,
        }),
    );
    out.lines.push(format!("clue:{kind}"));
}

/// Reveals a hidden place by explicit ID, slot, or first hidden place in `db.places`.
pub(super) fn apply_reveal_place_effect(
    db: &mut WorldDb,
    ctx: &CustomEffectCtx<'_>,
    payload: &Value,
    out: &mut ResolveOutcome,
) {
    let explicit = payload
        .get("place")
        .or_else(|| payload.get("place_id"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let want_slot = payload
        .get("slot")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty());
    let target_pl = explicit.or_else(|| {
        db.places
            .iter()
            .find(|(_, pl)| {
                pl.hidden == Some(true)
                    && want_slot.is_none_or(|sl| {
                        pl.slot.as_ref().and_then(Value::as_str) == Some(sl)
                            || pl.extras.get("slot").and_then(Value::as_str) == Some(sl)
                            || pl
                                .site
                                .as_ref()
                                .and_then(|s| s.get("slot"))
                                .and_then(Value::as_str)
                                == Some(sl)
                    })
            })
            .or_else(|| db.places.iter().find(|(_, pl)| pl.hidden == Some(true)))
            .map(|(_, pl)| pl.id.clone())
    });
    if let Some(pl_key) = target_pl
        && let Some(pl_id) = crate::data_cache::parse_place_id_any(&pl_key)
        && let Some(pl) = db.places.get_mut(pl_id)
    {
        pl.hidden = Some(false);
        if let Some(p) = db.people.get_mut(ctx.root_pid) {
            let mut rev = p
                .extras
                .get("revealed_places")
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            let pv = Value::String(pl_key.clone());
            if !rev.contains(&pv) {
                rev.push(pv);
            }
            p.extras
                .insert("revealed_places".to_owned(), Value::Array(rev));
        }
        out.lines.push(format!("reveal_place:{pl_key}"));
    } else {
        out.lines.push("reveal_place:empty".to_owned());
    }
}

/// Applies an event-authored terrain/qi scar to the target place.
pub(super) fn apply_scar_effect(
    db: &mut WorldDb,
    ctx: &CustomEffectCtx<'_>,
    payload: &Value,
    out: &mut ResolveOutcome,
) {
    let d_density = payload
        .get("d_density")
        .and_then(Value::as_f64)
        .unwrap_or(-0.04);
    let cause = payload
        .get("cause")
        .and_then(Value::as_str)
        .unwrap_or(&ctx.event.template_id);
    let mut push = OrdMap::new();
    if let Some(pobj) = payload.get("push").and_then(Value::as_object) {
        for (k, v) in pobj {
            if let Some(f) = v.as_f64() {
                push.insert(k.clone(), f);
            }
        }
    }
    let target_pl = payload
        .get("place")
        .or_else(|| payload.get("place_id"))
        .and_then(Value::as_str)
        .unwrap_or(&ctx.event.place_id);
    if !target_pl.is_empty() {
        let _ = sim_world::provinces::map_change::scar(
            db, target_pl, d_density, &push, ctx.year, ctx.season, cause,
        );
    }
    out.lines.push(format!("scar:{target_pl}:{d_density:+.2}"));
}

/// Applies `tie_weaken`, `tie_end`, and `trait_trigger` custom effects (`RC16-4A-P3-08`).
pub(super) fn apply_tie_or_trait_trigger(
    db: &mut WorldDb,
    ctx: &CustomEffectCtx<'_>,
    effect_type: &str,
    payload: &Value,
    out: &mut ResolveOutcome,
) {
    let root_pid = ctx.root_pid;
    let event = ctx.event;
    let abs_season = ctx.abs_season;
    match effect_type {
        "tie_weaken" => {
            let kind = payload
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or("friend");
            let op = if kind == "debt" {
                "debt".to_owned()
            } else {
                format!("soft_{kind}")
            };
            let scope = payload
                .get("npc_id")
                .or_else(|| payload.get("npc"))
                .or_else(|| payload.get("other"))
                .and_then(Value::as_str)
                .unwrap_or("npc");
            let oid = crate::events::resolver::resolve_event_scope(scope, event);
            let mag = payload
                .get("delta")
                .or_else(|| payload.get("amount"))
                .and_then(Value::as_i64)
                .unwrap_or(20)
                .abs();
            let holder = payload
                .get("holder")
                .and_then(Value::as_str)
                .unwrap_or("npc");
            if let Ok(other_pid) = oid.parse::<PersonId>()
                && other_pid != root_pid
            {
                let (h_pid, t_pid) = if holder == "player" {
                    (root_pid, other_pid)
                } else {
                    (other_pid, root_pid)
                };
                crate::data_cache::enqueue_story_tie_op(
                    db, &op, h_pid, t_pid, -mag, abs_season, "event",
                );
                out.lines.push(format!("tie_weaken:{op}:{oid}"));
            }
        }
        "tie_end" => {
            let scope = payload
                .get("npc_id")
                .or_else(|| payload.get("npc"))
                .or_else(|| payload.get("other"))
                .and_then(Value::as_str)
                .unwrap_or("npc");
            let oid = crate::events::resolver::resolve_event_scope(scope, event);
            let holder = payload
                .get("holder")
                .and_then(Value::as_str)
                .unwrap_or("npc");
            let reason = payload
                .get("reason")
                .and_then(Value::as_str)
                .unwrap_or("parted");
            if let Ok(other_pid) = oid.parse::<PersonId>()
                && other_pid != root_pid
            {
                let (a_pid, b_pid) = if holder == "player" {
                    (root_pid, other_pid)
                } else {
                    (other_pid, root_pid)
                };
                sim_world::ties::enqueue_tie_op(
                    db,
                    "end",
                    a_pid,
                    b_pid,
                    json!({
                        "a": a_pid.to_string(),
                        "b": b_pid.to_string(),
                        "reason": reason,
                        "season": abs_season,
                    }),
                );
                out.lines.push(format!("tie_end:{oid}:{reason}"));
            }
        }
        "trait_trigger" => {
            let sc = crate::events::resolver::resolve_event_scope(
                payload
                    .get("scope")
                    .and_then(Value::as_str)
                    .unwrap_or("root"),
                event,
            );
            let tpid = sc.parse::<PersonId>().ok().unwrap_or(root_pid);
            let trig = payload
                .get("trigger")
                .or_else(|| payload.get("id"))
                .and_then(Value::as_str)
                .unwrap_or("");
            if !trig.is_empty() {
                let cached = crate::data_cache::story_data();
                let rules = ctx.gd.unwrap_or(&cached.facts.rules);
                let found = rules.traits.iter().find_map(|(_, _, td)| {
                    if !matches!(td.category.as_str(), "gained" | "coping") {
                        return None;
                    }
                    let raw = td
                        .fields
                        .get("trigger")
                        .or_else(|| td.fields.get("triggers"))?;
                    let hit = match raw {
                        sim_data::DataVal::Str(s) => s == trig,
                        sim_data::DataVal::List(l) => l.iter().any(|x| x.as_str() == Some(trig)),
                        _ => false,
                    };
                    hit.then(|| (td.id.clone(), td.category.clone()))
                });
                if let Some((tid, cat)) = found
                    && let Some(p) = db.people.get_mut(tpid)
                {
                    if cat == "coping" {
                        let nt = p.npc_traits.get_or_insert_with(Default::default);
                        nt.coping = Some(sim_data::records_entities::CopingTraitRecord {
                            id: tid.clone(),
                            expires: abs_season + 40,
                            ..Default::default()
                        });
                    } else {
                        crate::data_cache::grant_person_trait(p, &tid, false, None, abs_season);
                    }
                    out.lines.push(format!("trait_trigger:{trig}->{tid}"));
                }
            }
        }
        _ => {}
    }
}
