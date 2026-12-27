//! Extended authored effect handlers (`events_stories`, `events_hooks`, `events_templates`).
//!
//! Keeps [`super::resolver`] concise and executes every effect type found in the JSON corpus
//! strictly through `MoneyLedger`, `WorldDb`, and `sim_world`.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, PersonId, SectId};
use sim_data::{EventFlagRecord, GameData};
use sim_state::{Holder, WorldDb};
use sim_world::sects::members::change_standing;

use crate::events::effects_budget::{
    apply_clue_effect, apply_reveal_place_effect, apply_scar_effect, apply_tie_or_trait_trigger,
    clamp_event_tu_vi_budget, record_event_tu_vi_granted, record_story_item_granted,
    story_can_grant_item,
};
use crate::events::effects_items::{
    grant_build_piece, grant_event_item, lookup_budget, per_realm_i64,
    resolve_next_breakthrough_recipe, resolve_plan_herb, tu_vi_budget_amount,
};
use crate::events::effects_world::{
    StoneGrantSpec, apply_ascend_or_unseal, apply_dao_glimpse, apply_kill_npc,
    apply_npc_dao_awaken, apply_quest_boon, apply_tu_vi_delta, charge_event_stones,
    grant_event_stones, maybe_spend_co_duyen, remove_trait_everywhere, resolve_expiry,
    resolve_strict_local_market,
};
use crate::events::resolver::{ResolveOutcome, resolve_event_scope};
use crate::events::stories::LiveEvent;

/// Borrowed context for [`apply_custom_effect`].
pub(super) struct CustomEffectCtx<'a> {
    pub(super) gd: Option<&'a GameData>,
    pub(super) root_pid: PersonId,
    pub(super) root_holder: &'a Holder,
    pub(super) event: &'a LiveEvent,
    pub(super) year: i32,
    pub(super) season: u32,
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
    let sub_key = payload
        .get("talisman")
        .or_else(|| payload.get("kind"))
        .and_then(Value::as_str)
        .unwrap_or("");
    let composite_key = if sub_key.is_empty() {
        String::new()
    } else {
        format!("{effect_type}:{sub_key}")
    };
    if event.source == "npc" {
        if matches!(
            effect_type,
            "build_piece" | "dao_glimpse" | "ascend_upper_realm"
        ) {
            return;
        }
        let facts = &crate::data_cache::story_data().facts;
        if facts.budget_list_contains("player_only_effects", effect_type)
            || (!composite_key.is_empty()
                && facts.budget_list_contains("player_only_effects", &composite_key))
        {
            return;
        }
    }
    let realm = db.people.get(root_pid).map_or(0, |p| p.realm_index);
    match effect_type {
        "linh_thach_routed" => {
            let amt = payload.get("amount").and_then(Value::as_f64).unwrap_or(0.0);
            let source = payload
                .get("source")
                .and_then(Value::as_str)
                .unwrap_or("event_reward");
            let sect = payload.get("sect").and_then(Value::as_str).unwrap_or("");
            if amt < 0.0 {
                let b = charge_event_stones(db, root_holder, -amt, event, source, sect);
                if b > 0.0 {
                    out.paid += b;
                    out.lines.push(format!("stones:-{b:.0}"));
                }
            } else if amt > 0.0 {
                let m = grant_event_stones(
                    db,
                    &StoneGrantSpec {
                        to: root_holder,
                        want: amt,
                        event,
                        source,
                        sect_spec: sect,
                        gd,
                        root_pid,
                    },
                );
                if m > 0.0 {
                    out.lines.push(format!("stones:+{m:.0}"));
                } else {
                    out.lines.push("stones:empty".to_owned());
                }
            }
        }
        "linh_thach_budget" => {
            let lo = payload.get("lo").and_then(Value::as_f64).unwrap_or(0.15);
            let hi = payload.get("hi").and_then(Value::as_f64).unwrap_or(lo);
            let frac = lo + f64::from(rng.randf()) * (hi - lo).max(0.0);
            let cause_s = payload
                .get("source")
                .and_then(Value::as_str)
                .unwrap_or("event_reward");
            let sect_s = payload.get("sect").and_then(Value::as_str).unwrap_or("");
            let budget = lookup_budget(gd, realm, "linh_thach_max");
            let c_kv = crate::story_facts::fortune_ceiling_mult(
                &crate::data_cache::story_data().facts,
                db.people.get(root_pid),
            );
            let raw = (budget * c_kv * frac).round();
            if raw < 0.0 {
                // Match v1 `event_context.gd:110` + `event_validator.gd:443-446`: scale by
                // `linh_thach_max * c_kv` first, then clamp magnitude to `linh_thach_loss_max`.
                let loss_cap = lookup_budget(gd, realm, "linh_thach_loss_max");
                let want = (-raw).clamp(1.0, loss_cap.max(1.0));
                let b = charge_event_stones(db, root_holder, want, event, cause_s, sect_s);
                if b > 0.0 {
                    out.paid += b;
                    out.lines.push(format!("stones:-{b:.0}"));
                }
            } else if raw > 0.0 {
                let m = grant_event_stones(
                    db,
                    &StoneGrantSpec {
                        to: root_holder,
                        want: raw.max(1.0),
                        event,
                        source: cause_s,
                        sect_spec: sect_s,
                        gd,
                        root_pid,
                    },
                );
                if m > 0.0 {
                    out.lines.push(format!("stones:+{m:.0}"));
                } else {
                    out.lines.push("stones:empty".to_owned());
                }
            }
        }
        "tu_vi_budget" => {
            let lo = payload.get("lo").and_then(Value::as_f64).unwrap_or(0.15);
            let hi = payload.get("hi").and_then(Value::as_f64).unwrap_or(lo);
            let frac = lo + f64::from(rng.randf()) * (hi - lo).max(0.0);
            let raw_gain = tu_vi_budget_amount(db, gd, root_pid, realm, frac);
            let gain = clamp_event_tu_vi_budget(db, gd, root_pid, event, raw_gain);
            if gain.abs() > 1e-9 && apply_tu_vi_delta(db, gd, root_pid, gain) {
                record_event_tu_vi_granted(db, event, gain);
                out.lines.push(format!("tu_vi:{gain:+.1}"));
            } else if raw_gain > 0.0 {
                out.lines.push("tu_vi:empty".to_owned());
            }
        }
        "dan_doc" => {
            let delta = payload.get("amount").and_then(Value::as_f64).unwrap_or(0.0);
            if let Some(applied) =
                crate::events::resolver_checks::apply_event_dan_doc(db, gd, root_pid, delta, true)
            {
                out.lines.push(format!("dan_doc:{applied:+.1}"));
            }
        }
        "khi_huyet_loss_pct" => {
            let pct = payload
                .get("pct")
                .or_else(|| payload.get("amount"))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            // Off-screen NPC pulses clamp vitality to >= 0.1 and never kill (`RC4A-P1-06`).
            let is_npc_pulse = event.source == "npc";
            let (is_lethal, is_player) = if let Some(p) = db.people.get_mut(root_pid) {
                let floor = if is_npc_pulse { 0.1 } else { 0.0 };
                p.vitality = (p.vitality - pct / 100.0).clamp(floor, 1.0);
                out.lines.push(format!("vitality:-{pct:.0}%"));
                (!is_npc_pulse && p.vitality <= 0.0, p.is_player)
            } else {
                (false, false)
            };
            if is_lethal {
                if is_player {
                    out.root_lethal = true;
                } else {
                    let _ = sim_world::demographics::npc_death(
                        db,
                        &sim_world::demographics::DeathRequest {
                            person_id: root_pid,
                            year: ctx.year,
                            season: ctx.season,
                            cause: "Tử chiến",
                            cause_key: "event_lethal",
                            killer: None,
                            heir: None,
                            next_player_id: None,
                        },
                    );
                }
            }
        }
        "tree_point" => {
            let raw_delta = payload.get("amount").and_then(Value::as_i64).unwrap_or(1);
            let delta = if raw_delta > 0 {
                let cached = crate::data_cache::story_data();
                let budgets = gd
                    .map(|d| &d.events_budgets)
                    .unwrap_or(&cached.events_budgets);
                let cap = per_realm_i64(budgets, realm, "tree_point_max", [1, 1, 2, 2, 3]).max(1);
                raw_delta.min(cap)
            } else {
                raw_delta
            };
            if let Some(p) = db.people.get_mut(root_pid) {
                p.tree_points = Some((p.tree_points.unwrap_or(0) + delta).max(0));
                out.lines.push(format!("tree_point:{delta:+}"));
            }
        }
        "grant_trait" => {
            let sc = resolve_event_scope(
                payload
                    .get("scope")
                    .and_then(Value::as_str)
                    .unwrap_or("root"),
                event,
            );
            let tpid = sc.parse::<PersonId>().ok().unwrap_or(root_pid);
            let ttl = payload
                .get("expires_seasons")
                .or_else(|| payload.get("ttl_seasons"))
                .and_then(Value::as_i64);
            let permanent = payload.get("permanent").and_then(Value::as_bool);
            if let Some(tr) = payload.get("trait").and_then(Value::as_str)
                && !tr.is_empty()
                && let Some(p) = db.people.get_mut(tpid)
            {
                crate::data_cache::grant_person_trait_with_gd(
                    p, gd, tr, permanent, ttl, abs_season,
                );
                out.lines.push(format!("trait:+{tr}"));
            }
        }
        "remove_trait" => {
            let sc = resolve_event_scope(
                payload
                    .get("scope")
                    .and_then(Value::as_str)
                    .unwrap_or("root"),
                event,
            );
            let tpid = sc.parse::<PersonId>().ok().unwrap_or(root_pid);
            if let Some(tr) = payload.get("trait").and_then(Value::as_str)
                && let Some(p) = db.people.get_mut(tpid)
            {
                remove_trait_everywhere(p, tr);
                out.lines.push(format!("trait:-{tr}"));
            }
        }
        "var_set" => {
            let name = payload.get("var").and_then(Value::as_str).unwrap_or("");
            let scope = resolve_event_scope(
                payload
                    .get("scope")
                    .and_then(Value::as_str)
                    .unwrap_or("story"),
                event,
            );
            let raw_val = payload
                .get("value")
                .cloned()
                .unwrap_or(Value::Number(0.into()));
            if !name.is_empty() && !scope.is_empty() {
                let (_, mn, mx) = crate::events::story_helpers::read_var_bounds(
                    db,
                    &scope,
                    name,
                    i64::MIN / 4,
                    i64::MAX / 4,
                );
                let val = match crate::story_facts::json_i64(&raw_val) {
                    Some(n) => Value::Number(n.clamp(mn, mx).into()),
                    None => raw_val,
                };
                db.event_store.set_flag(EventFlagRecord {
                    id: format!("var:{scope}|{name}"),
                    kind: "var".to_owned(),
                    scope_id: scope,
                    name: name.to_owned(),
                    value: val.clone(),
                    expires_season: Some(-1),
                    lo: Some(mn),
                    hi: Some(mx),
                    ..EventFlagRecord::default()
                });
                // Preserve `{init, min, max}` spec object in `srec.variables` (RC04-P1-04).
                out.lines.push(format!("var:{name}={val}"));
            }
        }
        "relationship" => {
            let delta = payload
                .get("amount")
                .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f.round() as i64)))
                .unwrap_or(0);
            let scope = payload
                .get("npc")
                .or_else(|| payload.get("scope"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or("npc");
            let target_id = resolve_event_scope(scope, event);
            if let Ok(npc_pid) = target_id.parse::<PersonId>() {
                if event.source == "npc" {
                    // Off-screen NPC pulses enqueue an NPC-NPC soft tie instead of mutating
                    // player-facing `attitude` (`RC4A-P1-06` / `event_resolver.gd:3456`).
                    if npc_pid != root_pid && delta != 0 {
                        let op = if delta > 0 {
                            "soft_friend"
                        } else {
                            "soft_enmity"
                        };
                        crate::data_cache::enqueue_story_tie_op(
                            db,
                            op,
                            root_pid,
                            npc_pid,
                            delta.abs(),
                            abs_season,
                            "npc_event",
                        );
                        out.lines
                            .push(format!("relationship_tie:{op}:{}", delta.abs()));
                    }
                } else if let Some(npc) = db.people.get_mut(npc_pid) {
                    let cur = crate::events::conditions_custom::attitude_of(npc);
                    let next = (cur + delta).clamp(-100, 100);
                    npc.attitude = Some(Value::Number(next.into()));
                    out.lines.push(format!("relationship:{delta:+}"));
                }
            }
        }
        "sect_standing" => {
            let delta = payload.get("amount").and_then(Value::as_f64).unwrap_or(0.0);
            let sid = payload
                .get("sect")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .and_then(|sk| {
                    sk.parse::<SectId>().ok().or_else(|| {
                        db.sects
                            .iter()
                            .find(|(_, s)| s.key == sk || s.id == sk)
                            .map(|(id, _)| id)
                    })
                })
                .or_else(|| event.sect_id.parse::<SectId>().ok())
                .or_else(|| db.people.get(root_pid).and_then(|p| p.parsed_sect_id()));
            if let Some(s) = sid {
                let _ = change_standing(db, s, root_pid, delta, 0.0);
                out.lines.push(format!("sect_standing:{delta:+.0}"));
            }
        }
        "sect_attitude" => {
            let amt = payload.get("amount").and_then(Value::as_f64).unwrap_or(0.0);
            let key_a = payload.get("sect").and_then(Value::as_str).unwrap_or("");
            let key_b = payload
                .get("other_sect")
                .and_then(Value::as_str)
                .unwrap_or("");
            let find_sect = |k: &str| {
                if k.is_empty() {
                    return None;
                }
                k.parse::<SectId>().ok().or_else(|| {
                    db.sects
                        .iter()
                        .find(|(_, s)| s.key == k || s.id == k)
                        .map(|(id, _)| id)
                })
            };
            let sa = if !key_a.is_empty() {
                find_sect(key_a)
            } else {
                event
                    .sect_id
                    .parse::<SectId>()
                    .ok()
                    .or_else(|| db.people.get(root_pid).and_then(|p| p.parsed_sect_id()))
            };
            let sb = if !key_b.is_empty() {
                find_sect(key_b)
            } else {
                event
                    .npc_id
                    .parse::<PersonId>()
                    .ok()
                    .and_then(|np| db.people.get(np))
                    .and_then(|p| p.parsed_sect_id())
                    .or_else(|| {
                        event
                            .story_anchor_id
                            .parse::<PersonId>()
                            .ok()
                            .and_then(|np| db.people.get(np))
                            .and_then(|p| p.parsed_sect_id())
                    })
            };
            if let (Some(a), Some(b)) = (sa, sb)
                && a != b
                && let Some(s) = db.sects.get_mut(a)
            {
                // Match oracle `event_resolver.gd:2529-2547`: one-way `sa.attitude[sb]`.
                let dst = b.to_string();
                let mut att = s
                    .attitude
                    .as_ref()
                    .and_then(Value::as_object)
                    .cloned()
                    .unwrap_or_default();
                let cur = att.get(&dst).and_then(Value::as_f64).unwrap_or(0.0);
                att.insert(dst, json!((cur + amt).clamp(-100.0, 100.0)));
                s.attitude = Some(Value::Object(att));
                out.lines.push(format!("sect_attitude:{a}:{b}:{amt:+.0}"));
            }
        }
        "sect_loyalty" => {
            let amt = payload.get("amount").and_then(Value::as_f64).unwrap_or(0.0);
            let key = payload.get("sect").and_then(Value::as_str).unwrap_or("");
            let matched = if !key.is_empty() {
                key.parse::<SectId>().ok().or_else(|| {
                    db.sects
                        .iter()
                        .find(|(_, s)| s.key == key || s.id == key)
                        .map(|(id, _)| id)
                })
            } else {
                event
                    .sect_id
                    .parse::<SectId>()
                    .ok()
                    .or_else(|| db.people.get(root_pid).and_then(|p| p.parsed_sect_id()))
            };
            if let Some(sid) = matched
                && let Some(s) = db.sects.get_mut(sid)
            {
                let cur = s.loyalty.unwrap_or(60.0);
                let next = (cur + amt).clamp(0.0, 100.0);
                s.loyalty = Some(next);
                let has_lord = s.lord_id.as_deref().is_some_and(|l| !l.trim().is_empty());
                let lstate = sim_world::sects::loyalty_state(next, has_lord);
                s.loyalty_state = Some(Value::String(lstate.to_owned()));
                let tag = if key.is_empty() { &s.id } else { key };
                out.lines.push(format!("sect_loyalty:{tag}:{amt:+.0}"));
            }
        }
        "market_shock" => {
            let good = payload
                .get("good_kind")
                .or_else(|| payload.get("class_id"))
                .and_then(Value::as_str)
                .unwrap_or("pill");
            let delta = payload.get("delta").and_then(Value::as_f64).unwrap_or(0.10);
            let place_ref = if !event.place_id.is_empty() {
                event.place_id.as_str()
            } else {
                db.people
                    .get(root_pid)
                    .and_then(|p| p.location_id.as_deref())
                    .unwrap_or("")
            };
            let local_mk =
                resolve_strict_local_market(db, place_ref).map(|mk| format!("mk:{}", mk.0));
            crate::scripted::apply_market_shock_scoped(
                db,
                payload,
                abs_season,
                local_mk.as_deref(),
                2,
                true,
            );
            out.lines.push(format!("market_shock:{good}:{delta:+.2}"));
        }
        "access" => {
            if let Some(key) = payload.get("key").and_then(Value::as_str) {
                let ttl = payload.get("expires_seasons").and_then(Value::as_i64);
                let flag_name = format!("access:{key}");
                db.event_store.set_flag(EventFlagRecord {
                    id: format!("flag:{}|{flag_name}", event.root_id),
                    kind: "flag".to_owned(),
                    scope_id: event.root_id.clone(),
                    name: flag_name.clone(),
                    value: Value::Bool(true),
                    expires_season: Some(resolve_expiry(abs_season, ttl)),
                    ..EventFlagRecord::default()
                });
                out.lines.push(flag_name);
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
                // Mutate the matching hidden EventRecord in `db.events` per v1 `uncover_chronicle_in_db`.
                let tier = payload
                    .get("tier")
                    .and_then(Value::as_str)
                    .unwrap_or("major")
                    .to_owned();
                for (_, ev) in db.events.iter_mut() {
                    if let Some(data) = ev.data.as_mut()
                        && data.get("id").and_then(Value::as_str) == Some(cid)
                    {
                        ev.event_type = Some("story".to_owned());
                        ev.news = Some(true);
                        if let Some(obj) = data.as_object_mut() {
                            obj.insert("secret".to_owned(), Value::Bool(false));
                            obj.insert("uncovered".to_owned(), Value::Bool(true));
                            obj.insert("tier".to_owned(), Value::String(tier.clone()));
                        }
                    }
                }
                out.lines.push(format!("chronicle:{cid}"));
            }
        }
        "insight" => {
            let amt = payload.get("amount").and_then(Value::as_i64).unwrap_or(1);
            if realm == 3
                && let Some(p) = db.people.get_mut(root_pid)
                && !p.has_insight.unwrap_or(false)
            {
                p.has_insight = Some(true);
                let cur = p
                    .extras
                    .get("insight_points")
                    .and_then(Value::as_i64)
                    .unwrap_or(0);
                p.extras
                    .insert("insight_points".to_owned(), json!((cur + amt).max(0)));
                out.lines.push(format!("insight:+{amt}"));
            } else {
                out.lines.push("insight:empty".to_owned());
            }
        }
        "clue" => apply_clue_effect(db, ctx, payload, out),
        "reveal_place" => apply_reveal_place_effect(db, ctx, payload, out),
        "scar" => apply_scar_effect(db, ctx, payload, out),
        "dao_glimpse" => apply_dao_glimpse(db, ctx, payload, out),
        "npc_dao_awaken" => apply_npc_dao_awaken(db, ctx, payload, out),
        "quest_boon" => apply_quest_boon(db, ctx, payload, out),
        "build_piece" => {
            if !story_can_grant_item(db, event) {
                out.lines.push("build_piece:empty".to_owned());
            } else if let Some(iid) = grant_build_piece(db, gd, rng, root_pid, payload, realm) {
                record_story_item_granted(db, event);
                out.lines.push(format!("build_piece:{iid}"));
            } else {
                out.lines.push("build_piece:empty".to_owned());
            }
        }
        "set_npc_flag" => {
            let flag = payload.get("flag").and_then(Value::as_str).unwrap_or("");
            let val = payload.get("value").cloned().unwrap_or(Value::Bool(true));
            let ttl = resolve_expiry(
                abs_season,
                payload.get("expires_seasons").and_then(Value::as_i64),
            );
            let scope = payload
                .get("scope")
                .or_else(|| payload.get("npc"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or("other");
            let target_pid = resolve_event_scope(scope, event).parse::<PersonId>().ok();
            if !flag.is_empty()
                && let Some(tpid) = target_pid
            {
                db.event_store.set_flag(EventFlagRecord {
                    id: format!("flag:{tpid}|{flag}"),
                    kind: "flag".to_owned(),
                    scope_id: tpid.to_string(),
                    name: flag.to_owned(),
                    value: val.clone(),
                    expires_season: Some(ttl),
                    ..EventFlagRecord::default()
                });
                if let Some(p) = db.people.get_mut(tpid) {
                    let mut map = p
                        .interaction_flags
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    map.insert(flag.to_owned(), val);
                    p.interaction_flags = Some(Value::Object(map));
                }
                out.lines.push(format!("npc_flag:{flag}"));
            }
        }
        "kill_npc" => apply_kill_npc(db, ctx, payload, out),
        "offer_mercy" => {
            let reason = payload
                .get("reason")
                .and_then(Value::as_str)
                .unwrap_or(&event.template_id);
            let cost_stones = payload
                .get("cost_stones")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            out.mercy_offer = Some(crate::events::mercy_perk::MercyChoice {
                reason: reason.to_owned(),
                cost_stones,
                root_id: event.root_id.clone(),
                npc_id: event.npc_id.clone(),
            });
            out.lines.push(format!("offer_mercy:{reason}"));
        }
        "offer_perk" => {
            let offer_id = payload
                .get("offer_id")
                .and_then(Value::as_str)
                .unwrap_or(&event.template_id);
            let options: Vec<String> = payload
                .get("options")
                .and_then(Value::as_array)
                .map(|a| {
                    a.iter()
                        .filter_map(Value::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            if !options.is_empty() {
                out.perk_offer = Some(crate::events::mercy_perk::PerkOffer {
                    offer_id: offer_id.to_owned(),
                    options,
                    root_id: event.root_id.clone(),
                });
                out.lines.push(format!("offer_perk:{offer_id}"));
            }
        }
        "ascend_upper_realm" | "unseal_sealed" | "unseal_open" => {
            apply_ascend_or_unseal(db, ctx, effect_type, payload, out);
        }
        "plan_herb" => {
            if !story_can_grant_item(db, event) {
                out.lines.push("plan_herb:empty".to_owned());
            } else if let Some((herb_id, target_age)) = resolve_plan_herb(db, gd, root_pid, realm) {
                let hp = json!({
                    "herb": herb_id,
                    "age": target_age,
                    "bypass_age_cap": true,
                });
                if let Some(iid) = grant_event_item(db, gd, rng, root_pid, "herb", &hp, realm) {
                    record_story_item_granted(db, event);
                    maybe_spend_co_duyen(db, &event.root_id, "plan_herb", "");
                    out.lines.push(format!("plan_herb:{iid}"));
                } else {
                    out.lines.push("plan_herb:empty".to_owned());
                }
            } else {
                out.lines.push("plan_herb:empty".to_owned());
            }
        }
        "breakthrough_pill" => {
            if !story_can_grant_item(db, event) {
                out.lines.push("breakthrough_pill:empty".to_owned());
            } else if let Some((rec_id, _)) = resolve_next_breakthrough_recipe(gd, realm) {
                let bp = json!({ "recipe": rec_id, "bypass_price_cap": true });
                if let Some(iid) = grant_event_item(db, gd, rng, root_pid, "pill", &bp, realm) {
                    record_story_item_granted(db, event);
                    maybe_spend_co_duyen(db, &event.root_id, "breakthrough_pill", "");
                    out.lines.push(format!("breakthrough_pill:{iid}"));
                } else {
                    out.lines.push("breakthrough_pill:empty".to_owned());
                }
            } else {
                out.lines.push("breakthrough_pill:empty".to_owned());
            }
        }
        "tie_weaken" | "tie_end" | "trait_trigger" => {
            apply_tie_or_trait_trigger(db, ctx, effect_type, payload, out);
        }
        "artifact" | "pill" | "herb" | "material" | "talisman" | "treasure" | "cong_phap"
        | "beast_egg" | "insect_brood" | "diagram" | "diagram_manual" => {
            if !story_can_grant_item(db, event) {
                out.lines.push(format!("{effect_type}:empty"));
            } else if let Some(iid) =
                grant_event_item(db, gd, rng, root_pid, effect_type, payload, realm)
            {
                record_story_item_granted(db, event);
                maybe_spend_co_duyen(db, &event.root_id, effect_type, &composite_key);
                out.lines.push(format!("item:{effect_type}:{iid}"));
            } else {
                out.lines.push(format!("{effect_type}:empty"));
            }
        }
        other => {
            out.lines.push(format!("{other}:unsupported"));
        }
    }
}
