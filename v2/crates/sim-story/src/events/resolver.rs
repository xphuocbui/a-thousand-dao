//! Event choice resolution, ledger-safe rewards/costs, mercy & perk hooks.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{GodotPcg32, PersonId, SectId};
use sim_data::{EventFlagRecord, EventFollowupRecord, GameData};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::{memories::record_memory, sects::apply_sect_event_effect};

use crate::data_cache::{StoryTieOpts, enqueue_story_tie_op, enqueue_story_tie_op_opts};
use crate::events::conditions::{Condition, evaluate_condition, render_text};

pub(super) use crate::events::effects_world::resolve_event_scope;
use crate::events::effects_world::{actor_combat_power, apply_tu_vi_delta, holder_for_person};
pub use crate::events::mercy_perk::{
    MercyChoice, MercyOutcome, PerkOffer, PerkOutcome, apply_mercy_action, choose_mercy,
    commit_perk,
};
use crate::events::resolver_checks::{CheckInputs, evaluate_check};
use crate::events::stories::{EventCheck, EventEffect, LiveEvent, choice_offers_dao_lu};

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
    /// True when `khi_huyet_loss_pct` drove vitality to `<= 0.0` (player death signal).
    #[serde(default)]
    pub root_lethal: bool,
    /// True when `ascend_upper_realm` requests session-layer ascension/tribulation handling.
    #[serde(default)]
    pub pending_ascension: bool,
    /// Cluster/event identifier when `unseal_open` / `unseal_sealed` requests cluster unsealing.
    #[serde(default)]
    pub pending_unseal: Option<String>,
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
        let other_for_env = if !event.story_anchor_id.is_empty() {
            event.story_anchor_id.as_str()
        } else {
            event.npc_id.as_str()
        };
        let mut env = crate::events::stories::build_env(
            db,
            &event.root_id,
            other_for_env,
            (!event.story_instance_id.is_empty()).then_some(event.story_instance_id.as_str()),
            year,
            season,
            abs_season,
        );
        env.npc = crate::events::materialize::person_by_str(db, &event.npc_id);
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
        let is_story = event.source == "story";
        let dl_other_id = if !event.npc_id.is_empty() {
            event.npc_id.as_str()
        } else {
            event.story_anchor_id.as_str()
        };
        let eligible = match (
            db.people.get(root_pid),
            dl_other_id
                .parse::<PersonId>()
                .ok()
                .and_then(|id| db.people.get(id)),
        ) {
            (Some(r), Some(o)) => {
                crate::events::materialize::can_pair_dao_lu_ex(db, r, o, is_story)
                    && (is_story || crate::events::materialize::dao_lu_attainable_ok(db, r, o))
            }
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

    // Charge upfront spirit stone cost strictly via MoneyLedger (routing payee when specified).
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
        let paid = crate::events::effects_world::charge_event_stones(
            db,
            &root_holder,
            choice.stone_cost,
            event,
            &choice.stone_cost_source,
            &choice.stone_cost_sect,
        );
        if paid > 0.0 {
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
        &CheckInputs {
            db,
            gd,
            root_pid,
            root_realm,
            root_power,
            enemy_power,
            thien_phu: &stat_score_fn_val,
        },
        rng,
    );
    out.success = success;
    let outcome = if success {
        &choice.on_success
    } else {
        &choice.on_failure
    };
    ctx.abs_season = abs_season;
    let lines_before = out.lines.len();
    for eff in &outcome.effects {
        apply_effect(db, rng, &ctx, eff, &mut out);
    }
    let outcome_lines = &out.lines[lines_before..];
    let promised_grants = outcome
        .effects
        .iter()
        .filter(|e| match e {
            EventEffect::StonesDelta { amount, .. } => *amount > 0.0,
            EventEffect::Custom {
                effect_type,
                payload,
            } => match effect_type.as_str() {
                "insight" | "reveal_place" | "dao_glimpse" | "build_piece" | "plan_herb"
                | "breakthrough_pill" | "artifact" | "pill" | "herb" | "material" | "talisman"
                | "treasure" | "cong_phap" | "beast_egg" | "insect_brood" | "diagram"
                | "diagram_manual" => true,
                "linh_thach_routed" => {
                    payload.get("amount").and_then(Value::as_f64).unwrap_or(0.0) > 0.0
                }
                "linh_thach_budget" => {
                    let lo = payload.get("lo").and_then(Value::as_f64).unwrap_or(0.0);
                    let hi = payload.get("hi").and_then(Value::as_f64).unwrap_or(lo);
                    hi > 0.0
                }
                _ => false,
            },
            _ => false,
        })
        .count();
    let empty_grants = outcome_lines
        .iter()
        .filter(|l| l.ends_with(":empty"))
        .count();
    let zero_grant = promised_grants > 0 && empty_grants >= promised_grants;
    let empty_fallback = if success {
        &choice.success_empty_text
    } else {
        &choice.failure_empty_text
    };
    let raw_text = if zero_grant && !empty_fallback.trim().is_empty() {
        empty_fallback.as_str()
    } else {
        outcome.text.as_str()
    };
    let mut subs = event.subs.clone();
    subs.insert("paid".to_owned(), format!("{:.0}", out.paid));
    out.text = render_text(raw_text, &subs);
    let combat_mercy = matches!(
        &choice.check,
        EventCheck::Combat {
            mercy_allowed: true,
            ..
        }
    );
    if success
        && (combat_mercy || event.mercy_choice)
        && out.mercy_offer.is_none()
        && !event.npc_id.is_empty()
        && event
            .npc_id
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id))
            .is_some_and(|p| p.alive && !p.is_player && !p.is_beast)
    {
        let situation = match &choice.check {
            EventCheck::Combat { situation, .. } if !situation.is_empty() => situation.clone(),
            _ => event.template_id.clone(),
        };
        out.mercy_offer = Some(MercyChoice {
            reason: situation,
            cost_stones: 0.0,
            root_id: event.root_id.clone(),
            npc_id: event.npc_id.clone(),
        });
    }
    out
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
            if *amount > 0.0 {
                let m = crate::events::effects_world::grant_event_stones(
                    db,
                    &crate::events::effects_world::StoneGrantSpec {
                        to: root_holder,
                        want: *amount,
                        event,
                        source: cause,
                        sect_spec: "",
                        gd: ctx.gd,
                        root_pid,
                    },
                );
                if m > 0.0 {
                    out.lines.push(format!("stones:+{m:.0}"));
                } else {
                    out.lines.push("stones:empty".to_owned());
                }
            } else if *amount < 0.0 {
                let b = crate::events::effects_world::charge_event_stones(
                    db,
                    root_holder,
                    -*amount,
                    event,
                    cause,
                    "",
                );
                if b > 0.0 {
                    out.paid += b;
                    out.lines.push(format!("stones:-{b:.0}"));
                }
            }
        }
        EventEffect::TuViDelta { amount } => {
            let eff_amt = crate::events::effects_budget::clamp_event_tu_vi_budget(
                db, ctx.gd, root_pid, event, *amount,
            );
            if eff_amt.abs() > 1e-9 && apply_tu_vi_delta(db, ctx.gd, root_pid, eff_amt) {
                crate::events::effects_budget::record_event_tu_vi_granted(db, event, eff_amt);
                out.lines.push(format!("tu_vi:{eff_amt:+.1}"));
            } else if *amount > 0.0 {
                out.lines.push("tu_vi:empty".to_owned());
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
            let resolved_scope = resolve_event_scope(scope, event);
            if !resolved_scope.is_empty() {
                let expires_season = Some(crate::events::effects_world::resolve_expiry(
                    abs_season,
                    *ttl_seasons,
                ));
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
        }
        EventEffect::ClearFlag { scope, name } => {
            let resolved_scope = resolve_event_scope(scope, event);
            if !resolved_scope.is_empty() {
                db.event_store
                    .remove_flag(&format!("flag:{resolved_scope}|{name}"));
                out.lines.push(format!("clear_flag:{name}"));
            }
        }
        EventEffect::AddVar {
            scope,
            name,
            delta,
            min,
            max,
        } => {
            let resolved_scope = resolve_event_scope(scope, event);
            if !resolved_scope.is_empty() {
                let key = format!("var:{resolved_scope}|{name}");
                let (spec_init, spec_min, spec_max) = crate::events::story_helpers::read_var_bounds(
                    db,
                    &resolved_scope,
                    name,
                    *min,
                    *max,
                );
                let cur = db
                    .event_store
                    .get_flag(&key)
                    .and_then(|r| r.value.as_i64())
                    .unwrap_or(spec_init);
                let next = (cur + *delta).clamp(spec_min, spec_max);
                db.event_store.set_flag(EventFlagRecord {
                    id: key,
                    kind: "var".to_owned(),
                    scope_id: resolved_scope,
                    name: name.clone(),
                    value: Value::Number(next.into()),
                    expires_season: Some(-1),
                    lo: Some(spec_min),
                    hi: Some(spec_max),
                    ..EventFlagRecord::default()
                });
                // Preserve `{init, min, max}` spec object in `srec.variables` (RC04-P1-04).
                out.lines.push(format!("var:{name}={next}"));
            }
        }
        EventEffect::TieOp {
            op,
            other_id,
            strength,
            holder,
            authored,
            allow_vow_break,
        } => {
            let oid = match other_id.as_deref() {
                Some("other") => {
                    if !event.story_anchor_id.is_empty() {
                        event.story_anchor_id.as_str()
                    } else {
                        event.npc_id.as_str()
                    }
                }
                Some(s) if !s.is_empty() => s,
                _ => event.npc_id.as_str(),
            };
            if let Ok(other_pid) = oid.parse::<PersonId>()
                && other_pid != root_pid
            {
                // Match v1 `event_resolver.gd:2152-2162`: holder is root iff `holder == "player"`, else counterpart.
                let (holder_pid, to_pid) = if holder == "player" {
                    (root_pid, other_pid)
                } else {
                    (other_pid, root_pid)
                };
                if matches!(op.as_str(), "pin_dao_lu" | "dao_lu") {
                    let ok = match (db.people.get(root_pid), db.people.get(other_pid)) {
                        (Some(r), Some(o)) => crate::events::materialize::can_pair_dao_lu_ex(
                            db,
                            r,
                            o,
                            event.source == "story",
                        ),
                        _ => false,
                    };
                    if !ok {
                        return;
                    }
                    crate::story_facts::set_synchronous_dao_lu(db, root_pid, other_pid);
                }
                let is_authored = *authored
                    || matches!(
                        op.as_str(),
                        "pinned" | "pin_dao_lu" | "dao_lu" | "pin_kin" | "kin"
                    );
                enqueue_story_tie_op_opts(
                    db,
                    op,
                    holder_pid,
                    to_pid,
                    StoryTieOpts {
                        strength: *strength,
                        abs_season,
                        cause_kind: "event",
                        allow_taboo: false,
                        authored: is_authored,
                        allow_vow_break: *allow_vow_break,
                    },
                );
                out.lines.push(format!("tie_op:{op}:{oid}:{holder}"));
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
            let swap_root =
                matches!(spec.target_root.as_str(), "other" | "npc") && !event.npc_id.is_empty();
            let fu_root = if swap_root {
                event.npc_id.clone()
            } else {
                event.root_id.clone()
            };
            let fu_other = if swap_root {
                event.root_id.clone()
            } else {
                event.npc_id.clone()
            };
            let mut scopes = serde_json::Map::new();
            if let Some(st_scopes) = (!event.story_instance_id.is_empty())
                .then(|| db.event_store.stories.get(&event.story_instance_id))
                .flatten()
                .and_then(|s| s.scopes.as_object())
            {
                for k in ["sect", "place", "other2"] {
                    if let Some(v) = st_scopes.get(k) {
                        scopes.insert(k.to_owned(), v.clone());
                    }
                }
            }
            if !event.sect_id.is_empty() && !scopes.contains_key("sect") {
                scopes.insert("sect".to_owned(), Value::String(event.sect_id.clone()));
            }
            if !event.place_id.is_empty() && !scopes.contains_key("place") {
                scopes.insert("place".to_owned(), Value::String(event.place_id.clone()));
            }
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
            let active_chain_id = if !event.story_instance_id.is_empty() {
                db.event_store
                    .stories
                    .get(&event.story_instance_id)
                    .map(|s| s.chain_id.clone())
                    .unwrap_or_default()
            } else {
                crate::events::effects_budget::ensure_followup_chain_budget(
                    db,
                    ctx.gd,
                    root_pid,
                    &event.chain_id,
                )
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
                chain_id: active_chain_id,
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
            let dl_target = if !event.npc_id.is_empty() {
                event.npc_id.as_str()
            } else {
                event.story_anchor_id.as_str()
            };
            if let Ok(other_pid) = dl_target.parse::<PersonId>()
                && other_pid != root_pid
            {
                // Synchronously mark spouse fields to block same-season bigamy before S8b tie flush.
                crate::story_facts::set_synchronous_dao_lu(db, root_pid, other_pid);
                enqueue_story_tie_op(
                    db,
                    "pinned",
                    root_pid,
                    other_pid,
                    0,
                    abs_season,
                    "event_dao_lu",
                );
                out.lines.push(format!("dao_lu:{dl_target}"));
            }
        }
        EventEffect::Custom {
            effect_type,
            payload,
        } => {
            let cctx = crate::events::effects_apply::CustomEffectCtx {
                gd: ctx.gd,
                root_pid,
                root_holder,
                event,
                year: ctx.year,
                season: ctx.season,
                abs_season,
            };
            crate::events::effects_apply::apply_custom_effect(
                db,
                rng,
                &cctx,
                effect_type,
                payload,
                out,
            );
        }
    }
}
