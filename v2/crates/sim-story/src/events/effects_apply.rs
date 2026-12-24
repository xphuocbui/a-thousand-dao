//! Extended authored effect handlers (`events_stories`, `events_hooks`, `events_templates`).
//!
//! Keeps [`super::resolver`] concise and executes every effect type found in the JSON corpus
//! strictly through `MoneyLedger`, `WorldDb`, and `sim_world`.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, IdKey, ItemId, PersonId, SectId};
use sim_data::{EventFlagRecord, GameData, ItemRecord};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::sects::members::change_standing;

use crate::data_cache::{get_cached_story_data, realm_budget_value};
use crate::events::resolver::ResolveOutcome;
use crate::events::stories::LiveEvent;

/// Borrowed context for [`apply_custom_effect`].
pub(super) struct CustomEffectCtx<'a> {
    pub(super) gd: Option<&'a GameData>,
    pub(super) root_pid: PersonId,
    pub(super) root_holder: &'a Holder,
    pub(super) event: &'a LiveEvent,
    pub(super) abs_season: i64,
}

/// Applies one polymorphic `Custom` effect emitted from authored event JSON.
pub(super) fn apply_custom_effect(
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    ctx: &CustomEffectCtx<'_>,
    effect_type: &str,
    payload: &Value,
    out: &mut ResolveOutcome,
) {
    let gd = ctx.gd;
    let root_pid = ctx.root_pid;
    let root_holder = ctx.root_holder;
    let event = ctx.event;
    let abs_season = ctx.abs_season;
    let realm = db.people.get(root_pid).map_or(0, |p| p.realm_index);
    match effect_type {
        "linh_thach_budget" => {
            let lo = payload.get("lo").and_then(Value::as_f64).unwrap_or(0.15);
            let hi = payload.get("hi").and_then(Value::as_f64).unwrap_or(lo);
            let frac = lo + f64::from(rng.randf()) * (hi - lo).max(0.0);
            let budget = lookup_budget(gd, realm, "linh_thach_max");
            let amt = (budget * frac).round().max(1.0);
            let cause_s = payload
                .get("source")
                .and_then(Value::as_str)
                .unwrap_or("event_reward");
            let mc = MoneyCause::Custom(cause_s.to_owned());
            if let Ok(m) = db.ledger.mint(root_holder, amt, &mc) {
                out.lines.push(format!("stones:+{m:.0}"));
            }
        }
        "tu_vi_budget" => {
            let lo = payload.get("lo").and_then(Value::as_f64).unwrap_or(0.15);
            let hi = payload.get("hi").and_then(Value::as_f64).unwrap_or(lo);
            let frac = lo + f64::from(rng.randf()) * (hi - lo).max(0.0);
            let base = lookup_budget(gd, realm, "tu_vi");
            let gain = (base * frac).max(1.0);
            if let Some(p) = db.people.get_mut(root_pid) {
                p.tu_vi = (p.tu_vi + gain).max(0.0);
                out.lines.push(format!("tu_vi:+{gain:.1}"));
            }
        }
        "dan_doc" => {
            let delta = payload.get("amount").and_then(Value::as_f64).unwrap_or(0.0);
            if let Some(p) = db.people.get_mut(root_pid) {
                p.dan_doc = (p.dan_doc + delta).max(0.0);
                out.lines.push(format!("dan_doc:{delta:+.1}"));
            }
        }
        "khi_huyet_loss_pct" => {
            let pct = payload.get("amount").and_then(Value::as_f64).unwrap_or(0.0);
            if let Some(p) = db.people.get_mut(root_pid) {
                p.vitality = (p.vitality - pct / 100.0).clamp(0.05, 1.0);
                out.lines.push(format!("vitality:-{pct:.0}%"));
            }
        }
        "tree_point" => {
            let delta = payload.get("amount").and_then(Value::as_i64).unwrap_or(1);
            if let Some(p) = db.people.get_mut(root_pid) {
                p.tree_points = Some((p.tree_points.unwrap_or(0) + delta).max(0));
                out.lines.push(format!("tree_point:{delta:+}"));
            }
        }
        "grant_trait" => {
            if let Some(tr) = payload.get("trait").and_then(Value::as_str)
                && !tr.is_empty()
                && let Some(p) = db.people.get_mut(root_pid)
            {
                let v = Value::String(tr.to_owned());
                if !p.traits.contains(&v) {
                    p.traits.push(v);
                }
                out.lines.push(format!("trait:+{tr}"));
            }
        }
        "remove_trait" => {
            if let Some(tr) = payload.get("trait").and_then(Value::as_str)
                && let Some(p) = db.people.get_mut(root_pid)
            {
                p.traits.retain(|v| v.as_str() != Some(tr));
                out.lines.push(format!("trait:-{tr}"));
            }
        }
        "var_set" => {
            let name = payload.get("var").and_then(Value::as_str).unwrap_or("");
            let scope = resolve_scope(
                payload
                    .get("scope")
                    .and_then(Value::as_str)
                    .unwrap_or("story"),
                event,
            );
            let val = payload
                .get("value")
                .cloned()
                .unwrap_or(Value::Number(0.into()));
            if !name.is_empty() {
                db.event_store.set_flag(EventFlagRecord {
                    id: format!("var:{scope}|{name}"),
                    kind: "var".to_owned(),
                    scope_id: scope,
                    name: name.to_owned(),
                    value: val.clone(),
                    expires_season: Some(-1),
                    ..EventFlagRecord::default()
                });
                out.lines.push(format!("var:{name}={val}"));
            }
        }
        "relationship" => {
            let delta = payload.get("amount").and_then(Value::as_i64).unwrap_or(0);
            if let Ok(npc_pid) = event.npc_id.parse::<PersonId>()
                && let Some(npc) = db.people.get_mut(npc_pid)
            {
                let cur = npc.attitude.as_ref().and_then(Value::as_i64).unwrap_or(0);
                let next = (cur + delta).clamp(-100, 100);
                npc.attitude = Some(Value::Number(next.into()));
                out.lines.push(format!("relationship:{delta:+}"));
            }
        }
        "sect_standing" => {
            let delta = payload.get("amount").and_then(Value::as_f64).unwrap_or(0.0);
            let sid = event
                .sect_id
                .parse::<SectId>()
                .ok()
                .or_else(|| db.people.get(root_pid).and_then(|p| p.parsed_sect_id()));
            if let Some(s) = sid {
                let _ = change_standing(db, s, root_pid, delta, 0.0);
                out.lines.push(format!("sect_standing:{delta:+.0}"));
            }
        }
        "sect_attitude" | "sect_loyalty" => {
            let amt = payload.get("amount").and_then(Value::as_f64).unwrap_or(0.0);
            let key = payload.get("sect").and_then(Value::as_str).unwrap_or("");
            let matched = db
                .sects
                .iter()
                .find(|(_, s)| s.key == key || s.id == key)
                .map(|(id, _)| id);
            if let Some(sid) = matched
                && let Some(s) = db.sects.get_mut(sid)
            {
                let field = if effect_type == "sect_loyalty" {
                    "loyalty"
                } else {
                    "event_attitude"
                };
                let cur = s
                    .extras
                    .get(&field.to_owned())
                    .and_then(Value::as_f64)
                    .unwrap_or(50.0);
                s.extras
                    .insert(field.to_owned(), json!((cur + amt).clamp(0.0, 100.0)));
                out.lines.push(format!("{effect_type}:{key}:{amt:+.0}"));
            }
        }
        "market_shock" => {
            let good = payload
                .get("good_kind")
                .and_then(Value::as_str)
                .unwrap_or("pill");
            let delta = payload.get("delta").and_then(Value::as_f64).unwrap_or(0.10);
            let dur = payload
                .get("duration_seasons")
                .and_then(Value::as_i64)
                .unwrap_or(3);
            let key = "w_market_shocks".to_owned();
            let mut entry = db.world.extras.get(&key).cloned().unwrap_or_default();
            let mut list = entry
                .get(&"items".to_owned())
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            list.push(json!({
                "good_kind": good,
                "delta": delta,
                "expires_season": abs_season + dur,
            }));
            entry.insert("items".to_owned(), Value::Array(list));
            db.world.extras.insert(key, entry);
            out.lines.push(format!("market_shock:{good}:{delta:+.2}"));
        }
        "access" => {
            if let Some(key) = payload.get("key").and_then(Value::as_str) {
                let ttl = payload.get("expires_seasons").and_then(Value::as_i64);
                db.event_store.set_flag(EventFlagRecord {
                    id: format!("flag:{}|access_{key}", event.root_id),
                    kind: "flag".to_owned(),
                    scope_id: event.root_id.clone(),
                    name: format!("access_{key}"),
                    value: Value::Bool(true),
                    expires_season: Some(ttl.map_or(-1, |t| abs_season + t)),
                    ..EventFlagRecord::default()
                });
                out.lines.push(format!("access:{key}"));
            }
        }
        "uncover_chronicle" => {
            if let Some(cid) = payload.get("chronicle_id").and_then(Value::as_str) {
                db.event_store.set_flag(EventFlagRecord {
                    id: format!("flag:world|chronicle_uncovered_{cid}"),
                    kind: "flag".to_owned(),
                    scope_id: "world".to_owned(),
                    name: format!("chronicle_uncovered_{cid}"),
                    value: Value::Bool(true),
                    expires_season: Some(-1),
                    ..EventFlagRecord::default()
                });
                out.lines.push(format!("chronicle:{cid}"));
            }
        }
        "clue" | "reveal_place" | "insight" | "scar" | "dao_glimpse" | "npc_dao_awaken"
        | "quest_boon" | "ascend_upper_realm" => {
            if effect_type == "insight"
                && let Some(p) = db.people.get_mut(root_pid)
            {
                p.has_insight = Some(true);
            }
            let flag_name = format!("ev_{effect_type}_{}", event.template_id);
            db.event_store.set_flag(EventFlagRecord {
                id: format!("flag:{}|{flag_name}", event.root_id),
                kind: "flag".to_owned(),
                scope_id: event.root_id.clone(),
                name: flag_name,
                value: Value::Bool(true),
                expires_season: Some(-1),
                ..EventFlagRecord::default()
            });
            out.lines.push(format!("{effect_type}:ok"));
        }
        "artifact" | "pill" | "herb" | "material" | "talisman" | "treasure" | "cong_phap"
        | "beast_egg" | "insect_brood" => {
            if let Some(iid) = grant_event_item(db, gd, root_pid, effect_type, payload, realm) {
                out.lines.push(format!("item:{effect_type}:{iid}"));
            }
        }
        other => {
            out.lines.push(format!("{other}:applied"));
        }
    }
}

fn grant_event_item(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    owner: PersonId,
    kind: &str,
    payload: &Value,
    realm: i64,
) -> Option<ItemId> {
    let raw = db.alloc_id("items");
    let iid = ItemId::from_raw(raw)?;
    let template_id = payload
        .get("recipe")
        .or_else(|| payload.get("talisman"))
        .or_else(|| payload.get("treasure"))
        .or_else(|| payload.get("item"))
        .and_then(Value::as_str)
        .unwrap_or(kind);
    let (name, val) = resolve_item_meta(gd, kind, template_id, realm);
    let grade = payload
        .get("grade_offset")
        .and_then(Value::as_i64)
        .map_or(realm.clamp(0, 4), |off| (realm + off).clamp(0, 4));
    let rarity = payload
        .get("rarity")
        .or_else(|| payload.get("rarity_max"))
        .and_then(Value::as_i64)
        .unwrap_or((grade + 1).clamp(1, 5));
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(owner.to_string()),
            kind: Some(kind.to_owned()),
            template_id: Some(template_id.to_owned()),
            name: Some(name),
            grade: Some(grade),
            rarity: Some(rarity),
            tier: Some((grade + 1).clamp(1, 5)),
            qty: Some(1.0),
            value: Some(val),
            ..ItemRecord::default()
        },
    );
    Some(iid)
}

fn resolve_item_meta(
    gd: Option<&GameData>,
    kind: &str,
    template_id: &str,
    realm: i64,
) -> (String, f64) {
    if let Some(data) = gd {
        if let Some(it) = data.combat_items.get_by_key(template_id) {
            return (it.name.clone(), 120.0 * (1.0 + realm as f64));
        }
        if let Some(t) = data.items_treasures.get_by_key(template_id) {
            return (t.name.clone(), 400.0 * (1.0 + realm as f64));
        }
        if let Some(h) = data.items_herbs.herbs.get_by_key(template_id) {
            return (h.name.clone(), 60.0 * (1.0 + realm as f64));
        }
        if let Some(m) = data.items_materials.get_by_key(template_id) {
            return (m.name.clone(), 50.0 * (1.0 + realm as f64));
        }
        if let Some(r) = data.items_recipes.recipes.get_by_key(template_id) {
            return (r.name.clone(), 80.0 * (1.0 + realm as f64));
        }
    }
    let label = format!("{kind}:{template_id}");
    (label, 50.0 * (1.0 + realm.max(0) as f64))
}

fn lookup_budget(gd: Option<&GameData>, realm: i64, key: &str) -> f64 {
    if let Some(data) = gd {
        return realm_budget_value(&data.events_budgets, realm, key);
    }
    if let Some(cached) = get_cached_story_data() {
        return realm_budget_value(&cached.events_budgets, realm, key);
    }
    match key {
        "linh_thach_max" | "linh_thach" => {
            80.0 * sim_core::gmath::pow(10.0, realm.clamp(0, 3) as f64)
        }
        _ => 40.0 * (1.0 + realm.max(0) as f64 * 2.5),
    }
}

fn resolve_scope(scope: &str, event: &LiveEvent) -> String {
    match scope {
        "story" if !event.story_instance_id.is_empty() => event.story_instance_id.clone(),
        "world" => "world".to_owned(),
        "other" if !event.npc_id.is_empty() => event.npc_id.clone(),
        "" | "root" | "player" => event.root_id.clone(),
        other => other.to_owned(),
    }
}
