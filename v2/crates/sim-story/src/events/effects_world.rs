//! World-facing event effects (`ascend_upper_realm`, `unseal_*`, `quest_boon`, `dao_glimpse`,
//! `npc_dao_awaken`, `kill_npc`, routed stone charges, `co_duyen` spend, and trait bucket removal)
//! extracted from `events::effects_apply` to keep every file `<= 780` LOC.

use serde_json::{Value, json};
use sim_core::{PersonId, SectId};
use sim_data::{EventFlagRecord, PersonRecord};
use sim_state::{Holder, MoneyCause, WorldDb};

use crate::events::effects_apply::CustomEffectCtx;
use crate::events::resolver::ResolveOutcome;
use crate::events::stories::LiveEvent;

pub(super) fn actor_combat_power(p: &PersonRecord) -> f64 {
    let base = p.power.filter(|w| *w > 0.0).unwrap_or_else(|| {
        80.0 * sim_core::gmath::pow(2.4, p.realm_index.clamp(0, 4) as f64)
            * (1.0 + (p.stage.clamp(0, 3) as f64) * 0.14)
    });
    let vit = p.vitality.clamp(0.25, 1.0);
    base * (0.6 + 0.4 * vit)
}

pub(super) fn holder_for_person(db: &WorldDb, pid: PersonId) -> Holder {
    if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    }
}

/// Returns a person's ledger [`Holder`] ONLY when the person is living (`RC15-4A-P1-07`).
/// Dead people (player or NPC) return `None` so stones can never be trapped on dead purses.
pub(crate) fn resolve_live_person_holder(db: &WorldDb, pid: PersonId) -> Option<Holder> {
    if !db.people.get(pid).is_some_and(|p| p.alive) {
        return None;
    }
    if db.ledger.player_id() == Some(pid) {
        return Some(Holder::Player);
    }
    Some(Holder::Npc(pid))
}

/// Resolves an authored scope slug identically to `conditions::scope_id`, returning `""`
/// when a dynamic scope (`"story"`, `"other"`, `"npc"`, `"place"`, `"sect"`) is unbound.
pub(super) fn resolve_event_scope(scope: &str, event: &LiveEvent) -> String {
    match scope {
        "story" => event.story_instance_id.clone(),
        "world" => "world".to_owned(),
        "other" => {
            if !event.story_anchor_id.is_empty() {
                event.story_anchor_id.clone()
            } else {
                event.npc_id.clone()
            }
        }
        "npc" | "event_npc" => event.npc_id.clone(),
        "place" => event.place_id.clone(),
        "sect" => event.sect_id.clone(),
        "" | "root" | "player" => event.root_id.clone(),
        other => other.to_owned(),
    }
}

/// Applies a `tu_vi` delta via `sim_rules::cultivation::rules::tu_vi_step_plan` for positive
/// gains (advancing `level`, `stage`, `level_peak`, `tree_points`, `at_bottleneck`, and marking
/// hook dirty), and clamps negative deltas to `>= 0.0` (`RC6-04-P1-07`).
pub(super) fn apply_tu_vi_delta(
    db: &mut WorldDb,
    gd: Option<&sim_data::GameData>,
    pid: PersonId,
    amount: f64,
) -> bool {
    if !amount.is_finite() {
        return false;
    }
    if amount > 0.0 {
        let cached = crate::data_cache::story_data();
        let rules = gd.unwrap_or(&cached.facts.rules);
        let plan = {
            let Some(p) = db.people.get(pid) else {
                return false;
            };
            sim_rules::cultivation::rules::tu_vi_step_plan(p, rules, amount)
        };
        if let Some(p) = db.people.get_mut(pid) {
            p.level = plan.level;
            p.stage = plan.stage;
            p.tu_vi = plan.tu_vi;
            p.level_peak = p.level_peak.max(plan.level);
            if plan.tree_points_gained > 0 {
                p.tree_points = Some(p.tree_points.unwrap_or(0) + plan.tree_points_gained);
            }
            if plan.at_bottleneck {
                p.extras
                    .insert("at_bottleneck".to_owned(), Value::Bool(true));
            } else {
                p.extras.shift_remove("at_bottleneck");
            }
        }
        db.mark_hook_dirty(pid);
        return true;
    }
    if let Some(p) = db.people.get_mut(pid) {
        p.tu_vi = (p.tu_vi + amount).max(0.0);
        if amount < 0.0 {
            p.extras.shift_remove("at_bottleneck");
        }
        return true;
    }
    false
}

/// Strictly resolves `place_id -> region_id -> market_of_region` without arbitrary remote
/// fallback (used by event `market_shock` locality; `RC15-4A-P1-02`).
pub(super) fn resolve_strict_local_market(
    db: &WorldDb,
    place_id: &str,
) -> Option<sim_state::MarketKey> {
    if db.markets.is_empty() || place_id.is_empty() {
        return None;
    }
    let reg_id = crate::data_cache::parse_place_id_any(place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|pl| pl.region_id.as_deref())?;
    let mk_s = sim_world::economy::world_economy::market_of_region(db, reg_id);
    let sid = mk_s.strip_prefix("mk:").unwrap_or(&mk_s);
    if sid.is_empty() {
        return None;
    }
    let full_key = format!("mk:{sid}");
    let active = db
        .markets
        .get(&full_key)
        .is_some_and(|m| m.fields.get("detached").and_then(Value::as_bool) != Some(true));
    active.then(|| sim_state::MarketKey(sid.to_owned()))
}

/// Returns the active local market pool key strictly for `place_id`'s own region (`RC16-4A-P1-06`).
/// Never falls back to an unrelated market in another region when a place's region is unmarketed.
pub(super) fn resolve_default_market_pool(
    db: &WorldDb,
    place_id: &str,
) -> Option<sim_state::MarketKey> {
    resolve_strict_local_market(db, place_id)
}

/// Computes flag expiry preserving `-1` as the permanent sentinel (`RC04-P1-10`).
#[must_use]
pub(super) fn resolve_expiry(abs_season: i64, ttl: Option<i64>) -> i64 {
    ttl.map_or(-1, |t| if t >= 0 { abs_season + t } else { -1 })
}

/// Spends one `co_duyen` slot when `key` (or composite `effect_type:sub`) is in `co_duyen_effects`.
pub(super) fn maybe_spend_co_duyen(db: &mut WorldDb, root_id: &str, key: &str, composite: &str) {
    let is_cd = {
        let facts = &crate::data_cache::story_data().facts;
        facts.budget_list_contains("co_duyen_effects", key)
            || (!composite.is_empty() && facts.budget_list_contains("co_duyen_effects", composite))
    };
    if is_cd {
        crate::events::gates::spend_co_duyen(db, root_id);
    }
}

/// Deducts spirit stones via `MoneyLedger::transfer` to payee (`other_purse`, `sect`, `commons`)
/// when routed, falling back to `burn` only when no live payee or market pool exists.
pub(super) fn charge_event_stones(
    db: &mut WorldDb,
    from: &Holder,
    want: f64,
    event: &LiveEvent,
    source: &str,
    sect_spec: &str,
) -> f64 {
    if event.source == "npc" && db.markets.is_empty() {
        return 0.0;
    }
    if let Holder::Npc(np) = *from
        && !db.people.get(np).is_some_and(|p| p.alive)
    {
        return 0.0;
    }
    let avail = db.ledger.balance(from).max(0.0);
    let take = want.min(avail);
    if take <= 0.0 {
        return 0.0;
    }
    let cause_s = if source.is_empty() {
        "event_cost"
    } else {
        source
    };
    let place_ref = if !event.place_id.is_empty() {
        event.place_id.as_str()
    } else {
        event
            .root_id
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| db.people.get(pid))
            .and_then(|p| p.location_id.as_deref())
            .unwrap_or("")
    };
    let explicit_named_payee =
        !sect_spec.is_empty() || matches!(cause_s, "other_purse" | "victim" | "sect");
    let payee = resolve_payee_holder(db, event, cause_s, sect_spec, true)
        .filter(|to| {
            *to != *from
                && !matches!(to, Holder::Npc(np) if !db.people.get(*np).is_some_and(|p| p.alive))
        })
        .or_else(|| {
            (!explicit_named_payee)
                .then(|| {
                    resolve_default_market_pool(db, place_ref)
                        .map(Holder::Pool)
                        .filter(|to| *to != *from)
                })
                .flatten()
        });
    if let Some(to) = payee
        && let Ok(paid) =
            db.ledger
                .transfer(from, &to, take, &MoneyCause::Moved(cause_s.to_owned()))
    {
        return paid;
    }
    db.ledger
        .burn(from, take, &MoneyCause::Custom(cause_s.to_owned()))
        .unwrap_or(0.0)
}

/// Parameters for [`grant_event_stones`].
pub(super) struct StoneGrantSpec<'a> {
    pub(super) to: &'a Holder,
    pub(super) want: f64,
    pub(super) event: &'a LiveEvent,
    pub(super) source: &'a str,
    pub(super) sect_spec: &'a str,
    pub(super) gd: Option<&'a sim_data::GameData>,
    pub(super) root_pid: PersonId,
}

/// Grants positive spirit stones by transferring from the authored counterparty or default
/// local market `Holder::Pool` (above reserve floor + `Holder::Stash` overflow) without net
/// minting, falling back to `mint` ONLY when `db.markets.is_empty()` and no explicit
/// counterparty was specified (`RC6-04-P0-02` / `RC4A-P0-01`).
pub(super) fn grant_event_stones(db: &mut WorldDb, spec: &StoneGrantSpec<'_>) -> f64 {
    let StoneGrantSpec {
        to,
        want,
        event,
        source,
        sect_spec,
        gd,
        root_pid,
    } = *spec;
    if want <= 0.0 || !want.is_finite() {
        return 0.0;
    }
    if event.source == "npc" && db.markets.is_empty() {
        return 0.0;
    }
    if let Holder::Npc(np) = *to
        && !db.people.get(np).is_some_and(|p| p.alive)
    {
        return 0.0;
    }
    let want =
        crate::events::effects_budget::clamp_event_stones_budget(db, gd, root_pid, event, want);
    if want <= 0.0 {
        return 0.0;
    }
    let cause_s = if source.is_empty() {
        "event_reward"
    } else {
        source
    };
    let explicit_counterparty = !sect_spec.is_empty()
        || matches!(
            cause_s,
            "commons" | "sect" | "other_purse" | "victim" | "stash"
        );
    let from_opt = resolve_payee_holder(db, event, cause_s, sect_spec, false);
    let Some(from) = from_opt else {
        if explicit_counterparty || !db.markets.is_empty() {
            return 0.0;
        }
        let mc = MoneyCause::Custom(cause_s.to_owned());
        let minted = db.ledger.mint(to, want, &mc).unwrap_or(0.0);
        crate::events::effects_budget::record_event_stones_granted(db, event, minted);
        return minted;
    };
    if from == *to {
        return 0.0;
    }
    let mc = MoneyCause::Moved(cause_s.to_owned());
    let moved = if let Holder::Pool(ref mk) = from {
        let floor = db.ledger.pool_reserve_floor(mk).max(0.0);
        let paid_pool = db
            .ledger
            .transfer_above_floor(&from, to, want, floor, &mc)
            .unwrap_or(0.0);
        let rem = (want - paid_pool).max(0.0);
        let paid_stash = if rem > 0.0 {
            let stash = Holder::Stash(mk.clone());
            let take = rem.min(db.ledger.balance(&stash).max(0.0));
            if take > 0.0 {
                db.ledger.transfer(&stash, to, take, &mc).unwrap_or(0.0)
            } else {
                0.0
            }
        } else {
            0.0
        };
        paid_pool + paid_stash
    } else {
        let take = want.min(db.ledger.balance(&from).max(0.0));
        if take <= 0.0 {
            0.0
        } else {
            db.ledger.transfer(&from, to, take, &mc).unwrap_or(0.0)
        }
    };
    crate::events::effects_budget::record_event_stones_granted(db, event, moved);
    moved
}

fn active_sect_id(db: &WorldDb, raw: &str) -> Option<SectId> {
    if raw.is_empty() {
        return None;
    }
    let sid = raw.parse::<SectId>().ok().or_else(|| {
        db.sects
            .iter()
            .find(|(_, s)| s.key == raw || s.id == raw)
            .map(|(id, _)| id)
    })?;
    db.sects
        .get(sid)
        .filter(|s| s.status.as_deref().unwrap_or("active") == "active")
        .map(|_| sid)
}

pub(super) fn resolve_payee_holder(
    db: &WorldDb,
    event: &LiveEvent,
    source: &str,
    sect_spec: &str,
    is_charge: bool,
) -> Option<Holder> {
    let place_ref = if !event.place_id.is_empty() {
        event.place_id.as_str()
    } else {
        event
            .root_id
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| db.people.get(pid))
            .and_then(|p| p.location_id.as_deref())
            .unwrap_or("")
    };
    if !sect_spec.is_empty() {
        return active_sect_id(db, sect_spec).map(Holder::Sect);
    }
    match source {
        "other_purse" | "victim" => event
            .npc_id
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| resolve_live_person_holder(db, pid)),
        "sect" => {
            let sid = active_sect_id(db, &event.sect_id)
                .or_else(|| {
                    event
                        .root_id
                        .parse::<PersonId>()
                        .ok()
                        .and_then(|pid| db.people.get(pid))
                        .and_then(|p| p.sect_id.as_deref())
                        .and_then(|s| active_sect_id(db, s))
                })
                .or_else(|| {
                    crate::data_cache::parse_place_id_any(place_ref)
                        .and_then(|pl| db.places.get(pl))
                        .and_then(|pl| {
                            pl.sect_id
                                .as_deref()
                                .and_then(|s| active_sect_id(db, s))
                                .or_else(|| {
                                    pl.holder
                                        .as_ref()
                                        .and_then(Value::as_str)
                                        .and_then(|s| active_sect_id(db, s))
                                })
                        })
                });
            sid.map(Holder::Sect).or_else(|| {
                (!is_charge && event.source == "npc")
                    .then(|| resolve_default_market_pool(db, place_ref).map(Holder::Pool))
                    .flatten()
            })
        }
        "stash" => resolve_default_market_pool(db, place_ref).map(Holder::Stash),
        // Default/omitted/"event_reward"/"event_cost"/"commons"/unknown route to local market pool.
        _ => resolve_default_market_pool(db, place_ref).map(Holder::Pool),
    }
}

/// Removes `tr` from both flat `p.traits` (string and `{ "id": tr }` forms) and all typed
/// `p.npc_traits` buckets (`RC6-04-P2-13`).
pub(super) fn remove_trait_everywhere(p: &mut PersonRecord, tr: &str) {
    p.traits
        .retain(|v| v.as_str().or_else(|| v.get("id").and_then(Value::as_str)) != Some(tr));
    if let Some(nt) = p.npc_traits.as_mut() {
        nt.personality.retain(|x| x != tr);
        nt.fate.retain(|x| x != tr);
        nt.path.retain(|x| x != tr);
        nt.health.retain(|x| x != tr);
        nt.calling = nt.calling.take().filter(|x| x != tr);
        nt.upbringing = nt.upbringing.take().filter(|x| x != tr);
        nt.lifestyle = nt.lifestyle.take().filter(|x| x != tr);
        nt.gained.retain(|g| g.id != tr);
        nt.talent.retain(|t| t.id != tr);
        if nt.coping.as_ref().is_some_and(|c| c.id == tr) {
            nt.coping = None;
        }
    }
}

pub(super) fn apply_dao_glimpse(
    db: &mut WorldDb,
    ctx: &CustomEffectCtx<'_>,
    payload: &Value,
    out: &mut ResolveOutcome,
) {
    let bonus = payload
        .get("offer_bonus")
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0);
    let cat = payload
        .get("preferred_category")
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim();
    let pref_ways: Vec<String> = payload
        .get("preferred_ways")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let way = payload
        .get("way_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim();
    let facts = &crate::data_cache::story_data().facts;
    // `preferred_ways` is a soft ranking preference, never a hard gate (RC04-P1-08).
    let slot_and_ok = db.people.get(ctx.root_pid).and_then(|p| {
        let slot = facts.glimpse_slot(p)?;
        let ok = facts.can_glimpse_way(p, way, cat)
            || (!cat.is_empty() && facts.can_glimpse_way(p, way, ""));
        ok.then_some(slot)
    });
    if let Some(slot_key) = slot_and_ok
        && let Some(p) = db.people.get_mut(ctx.root_pid)
    {
        let mut g_obj = serde_json::Map::new();
        g_obj.insert("slot_key".to_owned(), Value::String(slot_key));
        g_obj.insert(
            "category".to_owned(),
            Value::String(if cat.is_empty() { "any" } else { cat }.to_owned()),
        );
        g_obj.insert("focus_category".to_owned(), Value::String(cat.to_owned()));
        if !way.is_empty() {
            g_obj.insert("way_id".to_owned(), Value::String(way.to_owned()));
        }
        g_obj.insert("preferred_ways".to_owned(), json!(pref_ways));
        g_obj.insert("bonus".to_owned(), json!(bonus));
        g_obj.insert(
            "source_event".to_owned(),
            Value::String(ctx.event.template_id.clone()),
        );
        p.extras
            .insert("pending_dao_glimpse".to_owned(), Value::Object(g_obj));
        out.lines.push(format!(
            "dao_glimpse:{}:+{bonus}",
            if cat.is_empty() { "any" } else { cat }
        ));
    } else {
        out.lines.push("dao_glimpse:empty".to_owned());
    }
}

pub(super) fn apply_quest_boon(
    db: &mut WorldDb,
    ctx: &CustomEffectCtx<'_>,
    payload: &Value,
    out: &mut ResolveOutcome,
) {
    let qid = payload
        .get("quest_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .or_else(|| (!ctx.event.story_id.is_empty()).then_some(ctx.event.story_id.as_str()))
        .unwrap_or(&ctx.event.template_id);
    let tpts = payload
        .get("tree_points")
        .and_then(Value::as_i64)
        .unwrap_or(0);
    if let Some(p) = db.people.get_mut(ctx.root_pid) {
        let mut boons = p
            .quest_boons
            .as_ref()
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        if !qid.is_empty()
            && boons
                .iter()
                .any(|b| b.get("quest_id").and_then(Value::as_str) == Some(qid))
        {
            out.lines.push(format!("quest_boon:dup:{qid}"));
            return;
        }
        if tpts > 0 {
            p.tree_points = Some(p.tree_points.unwrap_or(0) + tpts);
        }
        let mut entry = payload.clone();
        if !qid.is_empty()
            && let Some(obj) = entry.as_object_mut()
        {
            obj.entry("quest_id".to_owned())
                .or_insert_with(|| Value::String(qid.to_owned()));
        }
        boons.push(entry);
        p.quest_boons = Some(Value::Array(boons));
    }
    out.lines.push(format!("quest_boon:ok:+{tpts}"));
}

pub(super) fn apply_ascend_or_unseal(
    db: &mut WorldDb,
    ctx: &CustomEffectCtx<'_>,
    effect_type: &str,
    payload: &Value,
    out: &mut ResolveOutcome,
) {
    if effect_type == "ascend_upper_realm" {
        let cached = crate::data_cache::story_data();
        let trib_on = ctx
            .gd
            .and_then(|d| d.tribulation_rules.config.get("tribulation_enabled"))
            .or_else(|| {
                cached
                    .facts
                    .rules
                    .tribulation_rules
                    .config
                    .get("tribulation_enabled")
            })
            .and_then(sim_data::DataVal::as_bool)
            .unwrap_or(true);
        let already_cleared = db.people.get(ctx.root_pid).is_some_and(|p| {
            p.extras.get("ascended").and_then(Value::as_bool) == Some(true)
                || p.player_milestones
                    .as_ref()
                    .and_then(|ms| ms.get("ascension_tribulation_cleared"))
                    .and_then(Value::as_bool)
                    == Some(true)
        });
        if trib_on && !already_cleared {
            out.pending_ascension_tribulation = true;
            out.pending_ascension = false;
            out.lines
                .push("ascend_upper_realm:requires_tribulation".to_owned());
            return;
        }
        if let Some(p) = db.people.get_mut(ctx.root_pid) {
            let mut ms = p
                .player_milestones
                .as_ref()
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            ms.insert("ascended_upper_realm".to_owned(), Value::Bool(true));
            p.player_milestones = Some(Value::Object(ms));
        }
        out.pending_ascension = true;
        out.lines.push("ascend_upper_realm:pending".to_owned());
        return;
    }
    let opened = effect_type == "unseal_open";
    let cluster_id = payload
        .get("cluster")
        .or_else(|| payload.get("seal_id"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(&ctx.event.template_id);
    db.event_store.set_flag(EventFlagRecord {
        id: format!("flag:world|seal_{cluster_id}"),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: format!("seal_{cluster_id}"),
        value: Value::Bool(opened),
        expires_season: Some(-1),
        ..EventFlagRecord::default()
    });
    if opened {
        out.pending_unseal = Some(cluster_id.to_owned());
    }
    out.lines.push(format!("{effect_type}:{cluster_id}"));
}

pub(super) fn apply_npc_dao_awaken(
    db: &mut WorldDb,
    ctx: &CustomEffectCtx<'_>,
    payload: &Value,
    out: &mut ResolveOutcome,
) {
    let scope = payload
        .get("scope")
        .or_else(|| payload.get("npc"))
        .and_then(Value::as_str)
        .unwrap_or("other");
    let explicit_way = payload
        .get("way_id")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let target_pid = if let Some(ck) = payload
        .get("cast_key")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        crate::events::conditions_custom::person_by_cast_key(db, ck)
            .and_then(|p| p.id.parse::<PersonId>().ok())
    } else {
        let resolved = resolve_event_scope(scope, ctx.event);
        resolved.parse::<PersonId>().ok()
    };
    if let Some(tpid) = target_pid {
        let awakened = if let Some(p) = db.people.get_mut(tpid)
            && p.alive
        {
            if let Some(way) = explicit_way {
                crate::story_facts::unlock_way(p, way).then(|| way.to_owned())
            } else {
                let facts = &crate::data_cache::story_data().facts;
                crate::story_facts::awaken_scripted_way(facts, p)
            }
        } else {
            None
        };
        if let Some(way) = awakened {
            db.mark_hook_dirty(tpid);
            out.lines.push(format!("npc_dao_awaken:{tpid}:{way}"));
        }
    }
}

pub(super) fn apply_kill_npc(
    db: &mut WorldDb,
    ctx: &CustomEffectCtx<'_>,
    payload: &Value,
    out: &mut ResolveOutcome,
) {
    let cause = payload
        .get("cause")
        .and_then(Value::as_str)
        .unwrap_or("Tử chiến");
    let scope = payload
        .get("scope")
        .or_else(|| payload.get("npc"))
        .and_then(Value::as_str)
        .unwrap_or("other");
    let resolved = resolve_event_scope(scope, ctx.event);
    if let Ok(tpid) = resolved.parse::<PersonId>()
        && db.people.get(tpid).is_some_and(|p| p.alive && !p.is_player)
    {
        let _ = sim_world::demographics::npc_death(
            db,
            &sim_world::demographics::DeathRequest {
                person_id: tpid,
                year: ctx.year,
                season: ctx.season,
                cause,
                cause_key: "event_kill",
                killer: Some(ctx.root_pid),
                heir: None,
                next_player_id: None,
            },
        );
        out.lines.push(format!("kill_npc:{tpid}"));
    }
}
