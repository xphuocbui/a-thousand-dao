//! Event choice resolution, ledger-safe rewards/costs, mercy & perk hooks.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{GodotPcg32, PersonId, SectId, gmath};
use sim_data::{EventFlagRecord, EventFollowupRecord, GameData};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::{memories::record_memory, sects::apply_sect_event_effect, ties::enqueue_tie_op};

use crate::events::effects_apply::{CustomEffectCtx, apply_custom_effect};
use crate::events::stories::{
    EventCheck, EventEffect, LiveEvent, choice_offers_dao_lu, is_dao_lu_eligible_for_template,
};

/// Pending mercy offer produced by an event outcome.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct MercyChoice {
    /// Reason slug describing the mercy situation.
    pub reason: String,
    /// Optional spirit stone cost required to grant mercy.
    pub cost_stones: f64,
    /// Person ID offered mercy.
    pub root_id: String,
    /// Bound counterpart NPC ID when applicable.
    pub npc_id: String,
}

/// Result of resolving a mercy choice.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct MercyOutcome {
    /// True when the resolution succeeded.
    pub ok: bool,
    /// True when mercy was accepted/granted.
    pub granted: bool,
    /// Stones spent via `MoneyLedger`.
    pub paid: f64,
    /// Refusal code when `ok == false`.
    pub reason: String,
}

/// Pending perk offer produced by an event outcome.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PerkOffer {
    /// Offer identifier.
    pub offer_id: String,
    /// Candidate perk IDs.
    pub options: Vec<String>,
    /// Person ID receiving the perk.
    pub root_id: String,
}

/// Result of committing a perk choice.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PerkOutcome {
    /// True when the perk was committed.
    pub ok: bool,
    /// Selected perk ID (empty on failure).
    pub perk_id: String,
    /// Refusal code when `ok == false`.
    pub reason: String,
}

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
pub fn resolve_choice(
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    event: &LiveEvent,
    choice_index: usize,
    year: i32,
    _season: u32,
    abs_season: i64,
) -> ResolveOutcome {
    resolve_choice_inner(db, None, rng, event, choice_index, year, abs_season)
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
    resolve_choice_inner(db, gd, rng, event, choice_index, year, abs_season)
}

fn resolve_choice_inner(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    rng: &mut GodotPcg32,
    event: &LiveEvent,
    choice_index: usize,
    year: i32,
    abs_season: i64,
) -> ResolveOutcome {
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

    let (root_realm, stat_score_fn_val) = match db.people.get(root_pid) {
        Some(p) => (p.realm_index, p.thien_phu.clone().unwrap_or_default()),
        None => (0, sim_data::records_entities::ThienPhuRecord::default()),
    };
    let mut ctx = EffectCtx {
        root_pid,
        root_holder: &root_holder,
        event,
        year,
        abs_season,
        gd,
    };
    // Execute unconditional `always` effects before check outcome (matches v1 event_resolver.gd).
    for eff in &choice.always {
        apply_effect(db, rng, &ctx, eff, &mut out);
    }
    let success = evaluate_check(&choice.check, root_realm, &stat_score_fn_val, rng);
    out.success = success;
    let outcome = if success {
        &choice.on_success
    } else {
        &choice.on_failure
    };
    out.text = outcome.text.clone();
    ctx.abs_season = abs_season;
    for eff in &outcome.effects {
        apply_effect(db, rng, &ctx, eff, &mut out);
    }
    out
}

/// Resolves a mercy offer, charging `cost_stones` strictly via `MoneyLedger` when accepted.
pub fn choose_mercy(
    db: &mut WorldDb,
    offer: &MercyChoice,
    grant: bool,
    abs_season: i64,
) -> MercyOutcome {
    let Ok(root_pid) = offer.root_id.parse::<PersonId>() else {
        return MercyOutcome {
            ok: false,
            granted: false,
            paid: 0.0,
            reason: "invalid_root".to_owned(),
        };
    };
    if !grant {
        db.event_store.set_flag(EventFlagRecord {
            id: format!("flag:{}|mercy_refused_{}", offer.root_id, offer.reason),
            kind: "flag".to_owned(),
            scope_id: offer.root_id.clone(),
            name: format!("mercy_refused_{}", offer.reason),
            value: Value::Bool(true),
            expires_season: Some(abs_season + 16),
            ..EventFlagRecord::default()
        });
        return MercyOutcome {
            ok: true,
            granted: false,
            paid: 0.0,
            reason: String::new(),
        };
    }
    let holder = holder_for_person(db, root_pid);
    let mut paid = 0.0;
    if offer.cost_stones > 0.0 {
        let avail = db.ledger.balance(&holder);
        if avail + 1e-9 < offer.cost_stones {
            return MercyOutcome {
                ok: false,
                granted: false,
                paid: 0.0,
                reason: "insufficient_stones".to_owned(),
            };
        }
        let cause = MoneyCause::Custom("mercy_cost".to_owned());
        if let Ok(spent) = db.ledger.burn(&holder, offer.cost_stones, &cause) {
            paid = spent;
        }
    }
    db.event_store.set_flag(EventFlagRecord {
        id: format!("flag:{}|mercy_granted_{}", offer.root_id, offer.reason),
        kind: "flag".to_owned(),
        scope_id: offer.root_id.clone(),
        name: format!("mercy_granted_{}", offer.reason),
        value: Value::Bool(true),
        expires_season: Some(abs_season + 24),
        ..EventFlagRecord::default()
    });
    record_memory(
        db,
        root_pid,
        json!({
            "kind": "mercy_granted",
            "reason": offer.reason,
            "other_id": offer.npc_id,
            "season": abs_season,
        }),
    );
    MercyOutcome {
        ok: true,
        granted: true,
        paid,
        reason: String::new(),
    }
}

/// Commits one perk from a pending [`PerkOffer`] onto the recipient person record.
pub fn commit_perk(db: &mut WorldDb, offer: &PerkOffer, perk_id: &str) -> PerkOutcome {
    if !offer.options.iter().any(|opt| opt == perk_id) {
        return PerkOutcome {
            ok: false,
            perk_id: String::new(),
            reason: "perk_not_offered".to_owned(),
        };
    }
    let Ok(root_pid) = offer.root_id.parse::<PersonId>() else {
        return PerkOutcome {
            ok: false,
            perk_id: String::new(),
            reason: "invalid_root".to_owned(),
        };
    };
    let Some(person) = db.people.get_mut(root_pid) else {
        return PerkOutcome {
            ok: false,
            perk_id: String::new(),
            reason: "person_not_found".to_owned(),
        };
    };
    let already_has = person
        .perks
        .iter()
        .any(|v| v.as_str().is_some_and(|s| s == perk_id));
    if !already_has {
        person.perks.push(Value::String(perk_id.to_owned()));
    }
    PerkOutcome {
        ok: true,
        perk_id: perk_id.to_owned(),
        reason: String::new(),
    }
}

fn evaluate_check(
    check: &EventCheck,
    root_realm: i64,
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
            f64::from(rng.randf()) < gmath::clamp_f64(*base_prob, 0.05, 0.95)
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
                enqueue_tie_op(
                    db,
                    op,
                    root_pid,
                    other_pid,
                    json!({ "s": strength, "season": abs_season }),
                );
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
            let mut scopes = serde_json::Map::new();
            scopes.insert("root".to_owned(), Value::String(event.root_id.clone()));
            if !event.npc_id.is_empty() {
                scopes.insert("other".to_owned(), Value::String(event.npc_id.clone()));
            }
            let mut extras = sim_core::OrdMap::new();
            if spec.allow_dead_other {
                extras.insert("allow_dead_other".to_owned(), Value::Bool(true));
            }
            db.event_store.set_followup(EventFollowupRecord {
                id: fid.clone(),
                event_id: spec.event_id.clone(),
                root_id: event.root_id.clone(),
                scheduled_at: abs_season,
                due_season: abs_season + spec.delay_seasons.max(0),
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
                enqueue_tie_op(
                    db,
                    "pin_dao_lu",
                    root_pid,
                    other_pid,
                    json!({ "pk": "dao_lu", "season": abs_season }),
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
