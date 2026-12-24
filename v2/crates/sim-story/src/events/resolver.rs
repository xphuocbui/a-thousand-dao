//! Event choice resolution, ledger-safe rewards/costs, mercy & perk hooks.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{GodotPcg32, PersonId, SectId, gmath};
use sim_data::{EventFlagRecord, EventFollowupRecord, GameData};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::{memories::record_memory, sects::apply_sect_event_effect};

use crate::data_cache::enqueue_story_tie_op;
use crate::events::conditions::{Condition, evaluate_condition, render_text};

use crate::events::effects_apply::{CustomEffectCtx, apply_custom_effect};
pub use crate::events::mercy_perk::{
    MercyChoice, MercyOutcome, PerkOffer, PerkOutcome, apply_mercy_action, choose_mercy,
    commit_perk,
};
use crate::events::stories::{
    EventCheck, EventEffect, LiveEvent, choice_offers_dao_lu, is_dao_lu_eligible_for_template,
};

/// Result returned from [`resolve_choice`].
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct ResolveOutcome {
    /// True when the choice executed cleanly.
    pub ok: bool,
    /// True when the check passed.
    pub success: bool,
    /// True when blocked by validation/eligibility rules (e.g. `dao_lu_ineligible`).
    pub blocked: bool,
    /// Refusal code when `ok == false`.
    pub reason: String,
    /// Rendered outcome text.
    pub text: String,
    /// Effect summary lines.
    pub lines: Vec<String>,
    /// Stones charged via `MoneyLedger`.
    pub paid: f64,
    /// Pending mercy offer raised by this choice, if any.
    pub mercy_offer: Option<MercyChoice>,
    /// Pending perk offer raised by this choice, if any.
    pub perk_offer: Option<PerkOffer>,
    /// Requested story start IDs triggered by effects.
    pub start_stories: Vec<String>,
    /// Requested story stage transitions triggered by effects.
    pub advance_stages: Vec<String>,
    /// Requested story end status triggered by effects.
    pub end_story_status: Option<String>,
}

/// Resolves `choice_index` on `event`, routing all currency deltas strictly through `MoneyLedger`.
struct ResolveCtx<'a> {
    gd: Option<&'a GameData>,
    year: i32,
    season: u32,
    abs_season: i64,
}

/// Resolves `choice_index` on `event`, routing all currency deltas strictly through `MoneyLedger`.
pub fn resolve_choice(
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    event: &LiveEvent,
    choice_index: usize,
    year: i32,
    season: u32,
    abs_season: i64,
) -> ResolveOutcome {
    resolve_choice_inner(
        db,
        rng,
        event,
        choice_index,
        &ResolveCtx {
            gd: None,
            year,
            season,
            abs_season,
        },
    )
}

/// Resolves `choice_index` using [`GameData`] for per-realm budgets and item catalogues.
pub fn resolve_choice_with_gd(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    rng: &mut GodotPcg32,
    event: &LiveEvent,
    choice_index: usize,
    year: i32,
    abs_season: i64,
) -> ResolveOutcome {
    let season = abs_season.rem_euclid(4) as u32;
    resolve_choice_inner(
        db,
        rng,
        event,
        choice_index,
        &ResolveCtx {
            gd,
            year,
            season,
            abs_season,
        },
    )
}

fn resolve_choice_inner(
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    event: &LiveEvent,
    choice_index: usize,
    rc: &ResolveCtx<'_>,
) -> ResolveOutcome {
    let gd = rc.gd;
    let year = rc.year;
    let season = rc.season;
    let abs_season = rc.abs_season;
    let Some(choice) = event.choices.get(choice_index) else {
        return ResolveOutcome {
            ok: false,
            blocked: true,
            reason: "invalid_choice".to_owned(),
            ..ResolveOutcome::default()
        };
    };
    if choice.locked {
        return ResolveOutcome {
            ok: false,
            blocked: true,
            reason: "choice_locked".to_owned(),
            ..ResolveOutcome::default()
        };
    }
    if !matches!(choice.show_conditions, Condition::Always) {
        let env = crate::events::stories::build_env(
            db,
            &event.root_id,
            &event.npc_id,
            (!event.story_instance_id.is_empty()).then_some(event.story_instance_id.as_str()),
            year,
            season,
            abs_season,
        );
        if !evaluate_condition(&choice.show_conditions, &env, db) {
            return ResolveOutcome {
                ok: false,
                blocked: true,
                reason: "choice_locked".to_owned(),
                ..ResolveOutcome::default()
            };
        }
    }
    let Ok(root_pid) = event.root_id.parse::<PersonId>() else {
        return ResolveOutcome {
            ok: false,
            blocked: true,
            reason: "invalid_root".to_owned(),
            ..ResolveOutcome::default()
        };
    };

    // Revalidate Dao Companion oath eligibility before committing any reward/cost/flag.
    if choice_offers_dao_lu(choice) {
        let eligible = match (
            db.people.get(root_pid),
            event
                .npc_id
                .parse::<PersonId>()
                .ok()
                .and_then(|id| db.people.get(id)),
        ) {
            (Some(r), Some(o)) => is_dao_lu_eligible_for_template(r, o),
            _ => false,
        };
        if !eligible {
            return ResolveOutcome {
                ok: false,
                blocked: true,
                reason: "dao_lu_ineligible".to_owned(),
                ..ResolveOutcome::default()
            };
        }
    }

    let mut out = ResolveOutcome {
        ok: true,
        ..ResolveOutcome::default()
    };

    // Charge upfront spirit stone cost strictly via MoneyLedger.
    let root_holder = holder_for_person(db, root_pid);
    if choice.stone_cost > 0.0 {
        let avail = db.ledger.balance(&root_holder);
        if avail + 1e-9 < choice.stone_cost {
            return ResolveOutcome {
                ok: false,
                blocked: true,
                reason: "insufficient_stones".to_owned(),
                ..ResolveOutcome::default()
            };
        }
        let cause = MoneyCause::Custom("event_cost".to_owned());
        if let Ok(paid) = db.ledger.burn(&root_holder, choice.stone_cost, &cause) {
            out.paid = paid;
            out.lines.push(format!("paid:{paid:.0}"));
        }
    }

    let (root_realm, stat_score_fn_val, root_power) = match db.people.get(root_pid) {
        Some(p) => (
            p.realm_index,
            p.thien_phu.clone().unwrap_or_default(),
            actor_combat_power(p),
        ),
        None => (
            0,
            sim_data::records_entities::ThienPhuRecord::default(),
            100.0,
        ),
    };
    let enemy_power = event
        .npc_id
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id))
        .map(actor_combat_power);
    let mut ctx = EffectCtx {
        root_pid,
        root_holder: &root_holder,
        event,
        year,
        season,
        abs_season,
        gd,
    };
    // Execute unconditional `always` effects before check outcome (matches v1 event_resolver.gd).
    for eff in &choice.always {
        apply_effect(db, rng, &ctx, eff, &mut out);
    }
    let success = evaluate_check(
        &choice.check,
        root_realm,
        root_power,
        enemy_power,
        &stat_score_fn_val,
        rng,
    );
    out.success = success;
    let outcome = if success {
        &choice.on_success
    } else {
        &choice.on_failure
    };
    out.text = render_text(&outcome.text, &event.subs);
    ctx.abs_season = abs_season;
    for eff in &outcome.effects {
        apply_effect(db, rng, &ctx, eff, &mut out);
    }
    out
}

fn actor_combat_power(p: &sim_data::PersonRecord) -> f64 {
    let base = 80.0 * gmath::pow(2.4, p.realm_index.clamp(0, 4) as f64);
    let stage_mult = 1.0 + (p.stage.clamp(0, 3) as f64) * 0.14;
    let vit = p.vitality.clamp(0.25, 1.0);
    base * stage_mult * (0.6 + 0.4 * vit)
}

fn evaluate_check(
    check: &EventCheck,
    root_realm: i64,
    root_power: f64,
    enemy_power: Option<f64>,
    thien_phu: &sim_data::records_entities::ThienPhuRecord,
    rng: &mut GodotPcg32,
) -> bool {
    match check {
        EventCheck::None => true,
        EventCheck::Chance { base_prob } => {
            f64::from(rng.randf()) < gmath::clamp_f64(*base_prob, 0.0, 1.0)
        }
        EventCheck::RealmCheck {
            difficulty_realm,
            base_prob,
            per_realm_delta,
        } => {
            let prob = base_prob + per_realm_delta * ((root_realm - *difficulty_realm) as f64);
            f64::from(rng.randf()) < gmath::clamp_f64(prob, 0.05, 0.95)
        }
        EventCheck::Combat { base_prob, .. } => {
            let opp = enemy_power.unwrap_or_else(|| {
                let b = 80.0 * gmath::pow(2.4, root_realm.clamp(0, 4) as f64);
                let scale = (1.15 - *base_prob).clamp(0.65, 1.45);
                b * scale
            });
            let ratio = root_power / (root_power + opp).max(1.0);
            let prob = gmath::clamp_f64(0.15 + 0.70 * ratio, 0.08, 0.92);
            f64::from(rng.randf()) < prob
        }
        EventCheck::Stat { stat, difficulty } => {
            let val = thien_phu.get(stat).unwrap_or(50.0) + (root_realm.max(0) as f64) * 6.0;
            let prob = gmath::clamp_f64(0.5 + (val - *difficulty) * 0.015, 0.08, 0.95);
            f64::from(rng.randf()) < prob
        }
    }
}

struct EffectCtx<'a> {
    root_pid: PersonId,
    root_holder: &'a Holder,
    event: &'a LiveEvent,
    year: i32,
    season: u32,
    abs_season: i64,
    gd: Option<&'a GameData>,
}

fn apply_effect(
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    ctx: &EffectCtx<'_>,
    eff: &EventEffect,
    out: &mut ResolveOutcome,
) {
    let root_pid = ctx.root_pid;
    let root_holder = ctx.root_holder;
    let event = ctx.event;
    let year = ctx.year;
    let abs_season = ctx.abs_season;
    match eff {
        EventEffect::StonesDelta { amount, cause } => {
            let mc = MoneyCause::Custom(if cause.is_empty() {
                "event_reward".to_owned()
            } else {
                cause.clone()
            });
            if *amount > 0.0 {
                if let Ok(m) = db.ledger.mint(root_holder, *amount, &mc) {
                    out.lines.push(format!("stones:+{m:.0}"));
                }
            } else if *amount < 0.0 {
                let burn_amt = (-*amount).min(db.ledger.balance(root_holder));
                if burn_amt > 0.0
                    && let Ok(b) = db.ledger.burn(root_holder, burn_amt, &mc)
                {
                    out.paid += b;
                    out.lines.push(format!("stones:-{b:.0}"));
                }
            }
        }
        EventEffect::TuViDelta { amount } => {
            if let Some(p) = db.people.get_mut(root_pid) {
                p.tu_vi = (p.tu_vi + *amount).max(0.0);
                out.lines.push(format!("tu_vi:{amount:+.1}"));
            }
        }
        EventEffect::LifespanBonusDelta { amount } => {
            if let Some(p) = db.people.get_mut(root_pid) {
                p.lifespan_bonus = (p.lifespan_bonus + *amount).max(0.0);
                out.lines.push(format!("lifespan_bonus:{amount:+.1}"));
            }
        }
        EventEffect::TamMaDelta { amount } => {
            if let Some(p) = db.people.get_mut(root_pid) {
                p.tam_ma = (p.tam_ma + *amount).max(0.0);
                out.lines.push(format!("tam_ma:{amount:+.1}"));
            }
        }
        EventEffect::SetFlag {
            scope,
            name,
            value,
            ttl_seasons,
        } => {
            let resolved_scope = resolve_scope(scope, event);
            let expires_season = ttl_seasons.map(|ttl| abs_season + ttl).or(Some(-1));
            db.event_store.set_flag(EventFlagRecord {
                id: format!("flag:{resolved_scope}|{name}"),
                kind: "flag".to_owned(),
                scope_id: resolved_scope,
                name: name.clone(),
                value: Value::Bool(*value),
                expires_season,
                ..EventFlagRecord::default()
            });
            out.lines.push(format!("flag:{name}={value}"));
        }
        EventEffect::ClearFlag { scope, name } => {
            let resolved_scope = resolve_scope(scope, event);
            db.event_store
                .remove_flag(&format!("flag:{resolved_scope}|{name}"));
            out.lines.push(format!("clear_flag:{name}"));
        }
        EventEffect::AddVar {
            scope,
            name,
            delta,
            min,
            max,
        } => {
            let resolved_scope = resolve_scope(scope, event);
            let key = format!("var:{resolved_scope}|{name}");
            let cur = db
                .event_store
                .get_flag(&key)
                .and_then(|r| r.value.as_i64())
                .unwrap_or(0);
            let next = (cur + *delta).clamp(*min, *max);
            db.event_store.set_flag(EventFlagRecord {
                id: key,
                kind: "var".to_owned(),
                scope_id: resolved_scope,
                name: name.clone(),
                value: Value::Number(next.into()),
                expires_season: Some(-1),
                ..EventFlagRecord::default()
            });
            out.lines.push(format!("var:{name}={next}"));
        }
        EventEffect::TieOp {
            op,
            other_id,
            strength,
        } => {
            let oid = other_id.as_deref().unwrap_or(&event.npc_id);
            if let Ok(other_pid) = oid.parse::<PersonId>()
                && other_pid != root_pid
            {
                enqueue_story_tie_op(db, op, root_pid, other_pid, *strength, abs_season, "event");
                out.lines.push(format!("tie_op:{op}:{oid}"));
            }
        }
        EventEffect::RecordMemory { tag, detail } => {
            record_memory(
                db,
                root_pid,
                json!({
                    "yr": year,
                    "kind": tag,
                    "tag": tag,
                    "detail": detail,
                    "other_id": event.npc_id,
                }),
            );
            out.lines.push(format!("memory:{tag}"));
        }
        EventEffect::SectEffect {
            treasury_delta,
            loyalty_delta,
            cause,
        } => {
            if let Ok(sid) = event.sect_id.parse::<SectId>() {
                let mc = MoneyCause::Custom(if cause.is_empty() {
                    "event_sect".to_owned()
                } else {
                    cause.clone()
                });
                let _ = apply_sect_event_effect(db, sid, *treasury_delta, *loyalty_delta, &mc);
                out.lines.push(format!("sect:{sid}"));
            }
        }
        EventEffect::ScheduleFollowup { spec } => {
            let raw_id = db.alloc_id("event_followups");
            let fid = format!("u{raw_id}");
            let fu_root = if spec.target_root == "other" && !event.npc_id.is_empty() {
                event.npc_id.clone()
            } else {
                event.root_id.clone()
            };
            let fu_other = if spec.target_root == "other" && !event.npc_id.is_empty() {
                event.root_id.clone()
            } else {
                event.npc_id.clone()
            };
            let mut scopes = serde_json::Map::new();
            scopes.insert("root".to_owned(), Value::String(fu_root.clone()));
            if !fu_other.is_empty() {
                scopes.insert("other".to_owned(), Value::String(fu_other));
            }
            let mut extras = sim_core::OrdMap::new();
            if spec.allow_dead_other {
                extras.insert("allow_dead_other".to_owned(), Value::Bool(true));
            }
            let lo = spec.delay_seasons.max(0);
            let hi = spec.delay_max_seasons.max(lo);
            let delay = if hi > lo {
                lo + rng.rand_bounded((hi - lo + 1) as u32) as i64
            } else {
                lo
            };
            db.event_store.set_followup(EventFollowupRecord {
                id: fid.clone(),
                event_id: spec.event_id.clone(),
                root_id: fu_root,
                scheduled_at: abs_season,
                due_season: abs_season + delay,
                wait_seasons: spec.wait_seasons.max(1),
                hook: spec.hook.clone(),
                hook_place_id: spec.hook_place_id.clone(),
                chain_id: String::new(),
                followup_of: event.template_id.clone(),
                scopes: Value::Object(scopes),
                extras,
            });
            out.lines.push(format!("followup:{fid}:{}", spec.event_id));
        }
        EventEffect::StartStory { story_id } => out.start_stories.push(story_id.clone()),
        EventEffect::AdvanceStory { next_stage } => out.advance_stages.push(next_stage.clone()),
        EventEffect::EndStory { status } => out.end_story_status = Some(status.clone()),
        EventEffect::OfferMercy {
            reason,
            cost_stones,
        } => {
            out.mercy_offer = Some(MercyChoice {
                reason: reason.clone(),
                cost_stones: *cost_stones,
                root_id: event.root_id.clone(),
                npc_id: event.npc_id.clone(),
            });
        }
        EventEffect::OfferPerk { offer_id, options } => {
            out.perk_offer = Some(PerkOffer {
                offer_id: offer_id.clone(),
                options: options.clone(),
                root_id: event.root_id.clone(),
            });
        }
        EventEffect::OfferDaoLu => {
            if let Ok(other_pid) = event.npc_id.parse::<PersonId>()
                && other_pid != root_pid
            {
                enqueue_story_tie_op(
                    db,
                    "pinned",
                    root_pid,
                    other_pid,
                    0,
                    abs_season,
                    "event_dao_lu",
                );
                out.lines.push(format!("dao_lu:{}", event.npc_id));
            }
        }
        EventEffect::Custom {
            effect_type,
            payload,
        } => {
            let cctx = CustomEffectCtx {
                gd: ctx.gd,
                root_pid,
                root_holder,
                event,
                year: ctx.year,
                season: ctx.season,
                abs_season,
            };
            apply_custom_effect(db, rng, &cctx, effect_type, payload, out);
        }
    }
}

fn holder_for_person(db: &WorldDb, pid: PersonId) -> Holder {
    if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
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
