//! Event choice resolution, ledger-safe rewards/costs, mercy & perk hooks.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{GodotPcg32, PersonId, SectId};
use sim_data::{EventFlagRecord, GameData};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::{memories::record_memory, sects::apply_sect_event_effect};

use crate::data_cache::{StoryTieOpts, enqueue_story_tie_op_opts};
use crate::events::conditions::{Condition, evaluate_condition, render_text};

pub(super) use crate::events::effects_world::resolve_event_scope;
use crate::events::effects_world::{actor_combat_power, apply_tu_vi_delta, holder_for_person};
pub use crate::events::mercy_perk::{
    MercyChoice, MercyOutcome, PerkOffer, PerkOutcome, apply_mercy_action, choose_mercy,
    commit_perk,
};
use crate::events::resolver_checks::{
    CheckInputs, DaoLuCommitCtx, apply_event_tam_ma, check_choice_dao_lu_eligible,
    count_promised_grants, evaluate_check, extract_place_ground_tags, resolve_combat_enemy_pid,
    schedule_event_followup, try_commit_event_dao_lu,
};
pub use crate::events::resolver_checks::{CombatCheckOutcome, CombatCheckRequest};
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
    /// True when `ascend_upper_realm` requests session-layer direct ascension handling.
    #[serde(default)]
    pub pending_ascension: bool,
    /// True when `ascend_upper_realm` must launch the 4-wave Ascension Tribulation
    /// (`tribulation_enabled == true` and not yet cleared) instead of instant ascension.
    #[serde(default)]
    pub pending_ascension_tribulation: bool,
    /// Cluster/event identifier when `unseal_open` / `unseal_sealed` requests cluster unsealing.
    #[serde(default)]
    pub pending_unseal: Option<String>,
    /// True when the player chose a synthesized broke/all-locked `free_exit` choice (`T-062`).
    #[serde(default)]
    pub free_exit: bool,
    /// Authored World History chronicle IDs uncovered by `uncover_chronicle` effects (`T-087`).
    #[serde(default)]
    pub uncovered_chronicles: Vec<String>,
}

/// Resolves `choice_index` on `event`, routing all currency deltas strictly through `MoneyLedger`.
struct ResolveCtx<'a> {
    gd: Option<&'a GameData>,
    year: i32,
    season: u32,
    abs_season: i64,
}

/// Type alias for optional event combat check callbacks (`IC-W16-M2-01`).
type CombatCb<'a> = &'a mut dyn FnMut(
    &mut WorldDb,
    &CombatCheckRequest<'_>,
    &mut GodotPcg32,
) -> Option<CombatCheckOutcome>;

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
        None,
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
    type NoCb =
        fn(&mut WorldDb, &CombatCheckRequest<'_>, &mut GodotPcg32) -> Option<CombatCheckOutcome>;
    resolve_choice_with_combat::<NoCb>(db, gd, rng, event, choice_index, (year, abs_season), None)
}

/// Resolves `choice_index` using [`GameData`] and an optional caller-supplied combat callback
/// (`IC-W16-M2-01` / `RC16-4A-P0-02`) for `EventCheck::Combat` choices.
/// `time` carries `(year, abs_season)`.
pub fn resolve_choice_with_combat<F>(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    rng: &mut GodotPcg32,
    event: &LiveEvent,
    choice_index: usize,
    time: (i32, i64),
    combat_cb: Option<&mut F>,
) -> ResolveOutcome
where
    F: FnMut(&mut WorldDb, &CombatCheckRequest<'_>, &mut GodotPcg32) -> Option<CombatCheckOutcome>,
{
    let (year, abs_season) = time;
    let season = abs_season.rem_euclid(4) as u32;
    let dyn_cb: Option<CombatCb<'_>> = combat_cb.map(|f| f as CombatCb<'_>);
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
        dyn_cb,
    )
}

fn resolve_choice_inner(
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    event: &LiveEvent,
    choice_index: usize,
    rc: &ResolveCtx<'_>,
    combat_cb: Option<CombatCb<'_>>,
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
    if choice_offers_dao_lu(choice) && !check_choice_dao_lu_eligible(db, event, choice, root_pid) {
        return ResolveOutcome {
            ok: false,
            blocked: true,
            reason: "dao_lu_ineligible".to_owned(),
            ..ResolveOutcome::default()
        };
    }

    let is_free_exit = choice
        .tags
        .iter()
        .any(|t| t == crate::events::l10n_overlay::FREE_EXIT_TAG)
        || choice.id == crate::events::l10n_overlay::FREE_EXIT_TAG;
    let mut out = ResolveOutcome {
        ok: true,
        free_exit: is_free_exit,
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
    let combat_enemy = match &choice.check {
        EventCheck::Combat { enemy_id, .. } => resolve_combat_enemy_pid(event, enemy_id),
        _ => event.npc_id.parse::<PersonId>().ok(),
    };
    let enemy_power = combat_enemy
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
        if root_is_dead(db, root_pid, &out) {
            break;
        }
    }
    if root_is_dead(db, root_pid, &out) {
        clear_post_mortem_state(db, root_pid, &mut out);
        out.success = false;
        let raw_text = if !choice.on_failure.text.trim().is_empty() {
            choice.on_failure.text.as_str()
        } else {
            choice.on_success.text.as_str()
        };
        let mut subs = event.subs.clone();
        subs.insert("paid".to_owned(), format!("{:.0}", out.paid));
        out.text = render_text(raw_text, &subs);
        return out;
    }
    let combat_override = if let (
        Some(cb),
        EventCheck::Combat {
            enemy_id,
            base_prob,
            situation,
            no_heal,
            ..
        },
    ) = (combat_cb, &choice.check)
    {
        let place_owned = if !event.place_id.is_empty() {
            event.place_id.clone()
        } else {
            db.people
                .get(root_pid)
                .and_then(|p| p.location_id.clone())
                .unwrap_or_default()
        };
        let req = CombatCheckRequest {
            root_pid,
            enemy_id: resolve_combat_enemy_pid(event, enemy_id),
            enemy_spec: enemy_id.as_str(),
            situation: situation.as_str(),
            no_heal: *no_heal,
            place_id: place_owned.as_str(),
            ground_tags: extract_place_ground_tags(db, &place_owned),
            base_prob: *base_prob,
            year,
            abs_season,
        };
        cb(db, &req, rng)
    } else {
        None
    };
    let success = if let Some(res) = combat_override {
        out.lines.extend(res.lines);
        res.won
    } else {
        evaluate_check(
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
        )
    };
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
        if root_is_dead(db, root_pid, &out) {
            clear_post_mortem_state(db, root_pid, &mut out);
            break;
        }
    }
    let outcome_lines = &out.lines[lines_before..];
    let promised_grants = count_promised_grants(&outcome.effects);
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
    let is_combat_check = matches!(&choice.check, EventCheck::Combat { .. });
    let combat_mercy = matches!(
        &choice.check,
        EventCheck::Combat {
            mercy_allowed: true,
            ..
        }
    );
    if success
        && !root_is_dead(db, root_pid, &out)
        && (combat_mercy || (event.mercy_choice && is_combat_check))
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

fn root_is_dead(db: &WorldDb, root_pid: PersonId, out: &ResolveOutcome) -> bool {
    out.root_lethal || db.people.get(root_pid).is_some_and(|p| !p.alive)
}

fn clear_post_mortem_state(db: &mut WorldDb, root_pid: PersonId, out: &mut ResolveOutcome) {
    out.mercy_offer = None;
    out.perk_offer = None;
    out.start_stories.clear();
    out.advance_stages.clear();
    out.pending_ascension = false;
    out.pending_ascension_tribulation = false;
    out.pending_unseal = None;
    if let Some(p) = db.people.get_mut(root_pid) {
        p.extras.shift_remove("pending_dao_glimpse");
    }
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
            if let Some(applied) = apply_event_tam_ma(db, ctx.gd, root_pid, *amount, true) {
                out.lines.push(format!("tam_ma:{applied:+.1}"));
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
                if let Ok(tpid) = resolved_scope.parse::<PersonId>()
                    && let Some(p) = db.people.get_mut(tpid)
                {
                    if let Some(map) = p.interaction_flags.as_mut().and_then(Value::as_object_mut) {
                        map.remove(name);
                        if map.is_empty() {
                            p.interaction_flags = None;
                        }
                    }
                    if let Some(map) = p.extras.get_mut("flags").and_then(Value::as_object_mut) {
                        map.remove(name);
                    }
                }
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
                    let dl_ctx = DaoLuCommitCtx {
                        is_story: event.source == "story",
                        authored: *authored || event.source == "story",
                        allow_vow_break: *allow_vow_break,
                        abs_season,
                        cause_kind: "event",
                    };
                    if try_commit_event_dao_lu(db, root_pid, other_pid, &dl_ctx) {
                        out.lines.push(format!("tie_op:{op}:{oid}:{holder}"));
                    } else {
                        out.lines.push("dao_lu:blocked".to_owned());
                    }
                    return;
                }
                let is_authored = *authored || matches!(op.as_str(), "pinned" | "pin_kin" | "kin");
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
                        deed: false,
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
            let line = schedule_event_followup(db, ctx.gd, rng, root_pid, event, spec, abs_season);
            out.lines.push(line);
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
            let dl_ctx = DaoLuCommitCtx {
                is_story: event.source == "story",
                authored: true,
                allow_vow_break: false,
                abs_season,
                cause_kind: "event_dao_lu",
            };
            if let Ok(other_pid) = dl_target.parse::<PersonId>()
                && try_commit_event_dao_lu(db, root_pid, other_pid, &dl_ctx)
            {
                out.lines.push(format!("dao_lu:{dl_target}"));
            } else {
                out.lines.push("dao_lu:blocked".to_owned());
            }
        }
        EventEffect::Custom {
            effect_type,
            payload,
        } => {
            use crate::events::effects_apply::{CustomEffectCtx, apply_custom_effect};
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
