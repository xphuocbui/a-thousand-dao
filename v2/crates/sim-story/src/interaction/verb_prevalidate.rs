//! Transactional pre-validation for interaction verb effects extracted from
//! `interaction::verb_effects` (`RC504-P2-28`, `RC6-04-P1-37`, `RC6-04-P1-42`, `RC6-04-P2-24`).

use serde_json::Value;
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, GameData, NpcInteractionsDef, PersonRecord};
use sim_state::WorldDb;
use sim_world::ties::families::children_of;

use crate::interaction::reqs::effective_item_rarity;
use crate::interaction::verb_manuals::{
    collect_pair_ties, curio_excluded, holder_for, teachable_manuals,
};
pub use crate::interaction::verb_preview::{
    InteractFlagPreview, InteractLoanPreview, InteractPreviewReq, InteractVerbPreview,
    NpcInteractPreview, preview_npc_interaction,
};
pub use crate::interaction::verb_scoring::sworn_help_realm_stipend;
use crate::interaction::verbs::VerbExecReq;
use crate::quests::stage_items::is_item_natal;

/// Immutable read-only context shared by execution and UI preview prevalidation (`RC-W5AR2-04`).
pub(super) struct PrevalidateCtx<'a> {
    pub(super) db: &'a WorldDb,
    pub(super) gd: Option<&'a GameData>,
    pub(super) interactions: &'a NpcInteractionsDef,
    pub(super) actor_id: PersonId,
    pub(super) npc_id: PersonId,
    pub(super) param: Option<&'a str>,
    pub(super) year: i32,
    pub(super) abs_season: i64,
}

impl<'a> PrevalidateCtx<'a> {
    pub(super) fn from_exec(req: &'a VerbExecReq<'_>, gd: Option<&'a GameData>) -> Self {
        Self {
            db: req.db,
            gd,
            interactions: req.interactions,
            actor_id: req.actor_id,
            npc_id: req.npc_id,
            param: req.param,
            year: req.year,
            abs_season: req.abs_season,
        }
    }
}

/// Input bundle for [`prevalidate_effects`].
pub(super) struct PrevalidateInput<'a> {
    pub(super) cid: &'a str,
    pub(super) sub_kind: &'a str,
    pub(super) accepted: bool,
    pub(super) band: &'a str,
    pub(super) effects: &'a [DataVal],
    pub(super) actor: &'a PersonRecord,
    pub(super) npc: &'a PersonRecord,
}

/// Strips an optional case-insensitive `"loan:"` prefix and surrounding whitespace so both
/// bare `"10"` and legacy UI-formatted `"loan:10"` resolve identically (`IC-W17-M2-04`).
pub(super) fn strip_loan_prefix(raw: &str) -> &str {
    let trimmed = raw.trim();
    if trimmed.len() >= 5
        && trimmed.is_char_boundary(5)
        && trimmed[..5].eq_ignore_ascii_case("loan:")
    {
        trimmed[5..].trim()
    } else {
        trimmed
    }
}

/// Validates an optional numeric `param` string (`RC6-04-P2-24`, `IC-W17-M2-04`), returning
/// `Ok(None)` when empty (or matching `allowed_sentinel` / empty `"loan:"`), `Ok(Some(v))` for
/// finite `v > 0.0`, and `Err("invalid_amount")` for non-numeric / non-finite / `<= 0.0` input.
pub(super) fn parse_positive_amount_param(
    param: Option<&str>,
    allowed_sentinel: Option<&str>,
) -> Result<Option<f64>, &'static str> {
    let Some(raw_trimmed) = param.map(str::trim).filter(|s| !s.is_empty()) else {
        return Ok(None);
    };
    if allowed_sentinel.is_some_and(|s| raw_trimmed.eq_ignore_ascii_case(s)) {
        return Ok(None);
    }
    let raw = if allowed_sentinel.is_some_and(|s| s.eq_ignore_ascii_case("loan")) {
        strip_loan_prefix(raw_trimmed)
    } else {
        raw_trimmed
    };
    if raw.is_empty() {
        return Ok(None);
    }
    let Ok(val) = raw.parse::<f64>() else {
        return Err("invalid_amount");
    };
    if !val.is_finite() || val <= 0.0 {
        return Err("invalid_amount");
    }
    Ok(Some(val))
}

/// Pre-validates `"trade_curio_debt"` so missing/unconfirmed natal items abort with zero partial
/// mutations (`RC6-04-P1-42`).
pub(super) fn check_trade_curio_precond(
    ctx: &PrevalidateCtx<'_>,
    actor: &PersonRecord,
) -> Option<&'static str> {
    let actor_str = ctx.actor_id.to_string();
    let raw_p = ctx.param.map(str::trim).unwrap_or("");
    let (confirm_natal, want) = match raw_p.strip_prefix("confirm:") {
        Some(rest) => (true, (!rest.is_empty()).then_some(rest)),
        None => (false, (!raw_p.is_empty()).then_some(raw_p)),
    };
    let has_valid = ctx.db.items_by_owner(&actor_str).iter().any(|&iid| {
        ctx.db.items.get(iid).is_some_and(|it| {
            want.is_none_or(|w| it.id == w)
                && !curio_excluded(actor, it)
                && (confirm_natal || !is_item_natal(actor, &it.id))
                && effective_item_rarity(it) >= 2
        })
    });
    if has_valid {
        return None;
    }
    let natal_hit = !confirm_natal
        && ctx.db.items_by_owner(&actor_str).iter().any(|&iid| {
            ctx.db.items.get(iid).is_some_and(|it| {
                want.is_none_or(|w| it.id == w)
                    && !curio_excluded(actor, it)
                    && is_item_natal(actor, &it.id)
                    && effective_item_rarity(it) >= 2
            })
        });
    Some(if natal_hit {
        "natal_confirm_required"
    } else {
        "no_curio"
    })
}

/// Returns `true` when `npc` belongs to an active sect different from `actor`'s sect (`RC-W5AR2-04`).
pub(super) fn has_valid_sect_intro(db: &WorldDb, actor: &PersonRecord, npc: &PersonRecord) -> bool {
    npc.parsed_sect_id().is_some_and(|sid| {
        actor.sect_id != npc.sect_id
            && db
                .sects
                .get(sid)
                .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
    })
}

/// Pre-validates transactional preconditions across `effects` so failed verbs commit zero
/// partial mutations (`RC504-P2-28`, `RC6-04-P1-42`, `RC6-04-P2-24`, `RC-W5AR2-04`).
pub(super) fn prevalidate_effects(
    ctx: &PrevalidateCtx<'_>,
    inp: &PrevalidateInput<'_>,
) -> Option<&'static str> {
    let cid = inp.cid;
    let sub_kind = inp.sub_kind;
    let accepted = inp.accepted;
    let band = inp.band;
    let effects = inp.effects;
    let actor = inp.actor;
    let npc = inp.npc;
    let teach_active = || {
        let cd_id = format!("flag:{}|teach_yr_{}_{}", ctx.actor_id, ctx.npc_id, ctx.year);
        ctx.db.event_store.get_flag(&cd_id).is_some_and(|r| {
            r.expires_season
                .is_none_or(|exp| exp < 0 || exp > ctx.abs_season)
        })
    };
    for eff in effects {
        let Some(etype) = eff.get("type").and_then(DataVal::as_str) else {
            continue;
        };
        if accepted && cid == "help" {
            let allow = match sub_kind {
                "guide" => etype == "guide_place",
                "introduction" => etype == "sect_intro",
                _ => etype == "loan_issue",
            };
            if matches!(etype, "loan_issue" | "guide_place" | "sect_intro") && !allow {
                continue;
            }
        }
        if !accepted
            && eff
                .get("when_hostile_only")
                .and_then(DataVal::as_bool)
                .unwrap_or(false)
            && band != "hostile"
        {
            continue;
        }
        match etype {
            "give_gift" => {
                let raw_p = ctx.param.map(str::trim).unwrap_or("");
                if let Ok(iid) = raw_p.parse::<ItemId>()
                    && let Some(it) = ctx.db.items.get(iid)
                    && it.owner_id.as_deref() == Some(actor.id.as_str())
                {
                    if curio_excluded(actor, it) || is_item_natal(actor, &it.id) {
                        return Some("item_protected");
                    }
                    continue;
                }
                let amt = if raw_p.is_empty() {
                    10.0
                } else {
                    raw_p.parse::<f64>().unwrap_or(-1.0)
                };
                if !amt.is_finite() || amt <= 0.0 {
                    return Some("invalid_amount");
                }
                let from = holder_for(ctx.db, ctx.actor_id);
                if ctx.db.ledger.balance(&from) + 1e-9 < amt {
                    return Some("insufficient_stones");
                }
            }
            "form_bond" => {
                let bond = eff
                    .get("bond")
                    .and_then(DataVal::as_str)
                    .unwrap_or("companion");
                let ties = collect_pair_ties(ctx.db, ctx.actor_id, ctx.npc_id);
                let a_kids: Vec<String> =
                    sim_world::ties::families::children_of(ctx.db, ctx.actor_id)
                        .into_iter()
                        .map(|k| k.to_string())
                        .collect();
                let b_kids: Vec<String> =
                    sim_world::ties::families::children_of(ctx.db, ctx.npc_id)
                        .into_iter()
                        .map(|k| k.to_string())
                        .collect();
                let is_kin = sim_rules::interaction_rules::shares_kin_relation(
                    &actor.id,
                    actor,
                    &npc.id,
                    npc,
                    ties.iter().any(|t| t == "kin"),
                    &a_kids,
                    &b_kids,
                );
                let am = crate::cast_life::marriages::master_id_of(ctx.db, ctx.actor_id);
                let bm = crate::cast_life::marriages::master_id_of(ctx.db, ctx.npc_id);
                let is_sd = sim_rules::interaction_rules::shares_su_do_relation(
                    &actor.id,
                    actor,
                    &npc.id,
                    npc,
                    ties.iter().any(|t| t == "su_do"),
                    am.as_deref(),
                    bm.as_deref(),
                );
                let is_kn = ties.iter().any(|t| t == "ket_nghia");
                let is_dl = ties.iter().any(|t| t == "dao_lu")
                    || actor.spouse_id.as_deref() == Some(npc.id.as_str())
                    || npc.spouse_id.as_deref() == Some(actor.id.as_str());
                match bond {
                    "dao_lu" => {
                        if !crate::events::materialize::can_pair_dao_lu_db(ctx.db, actor, npc)
                            || is_kn
                            || is_kin
                            || is_sd
                        {
                            return Some("dao_lu_ineligible");
                        }
                    }
                    "brotherhood" | "ket_nghia" => {
                        if is_dl || is_kin || is_sd {
                            return Some("bond_exclusion");
                        }
                    }
                    "disciple" | "su_do" if is_dl || is_kin || is_kn => {
                        return Some("bond_exclusion");
                    }
                    _ => {}
                }
            }
            "grant_insight" => {
                let lesson = ctx.param.unwrap_or("insight").trim();
                if !lesson.starts_with("manual:") && teach_active() {
                    return Some("teach_yearly_limit");
                }
            }
            "copy_manual" => {
                if let Some(tid) = ctx.param.and_then(|p| p.trim().strip_prefix("manual:")) {
                    if teach_active() {
                        return Some("teach_yearly_limit");
                    }
                    if !teachable_manuals(actor, npc).iter().any(|t| t == tid) {
                        return Some("manual_not_offered");
                    }
                }
            }
            "sect_intro" => {
                if !has_valid_sect_intro(ctx.db, actor, npc) {
                    return Some("invalid_introduction");
                }
            }
            "loan_issue" => {
                if let Some(err) =
                    crate::interaction::verb_loans::check_loan_issue_precond(ctx, eff)
                {
                    return Some(err);
                }
            }
            "loan_repay" => {
                if let Some(err) = crate::interaction::verb_loans::check_loan_repay_precond(ctx) {
                    return Some(err);
                }
            }
            "trade_curio_debt" => {
                if let Some(err) = check_trade_curio_precond(ctx, actor) {
                    return Some(err);
                }
            }
            "ask_work" => {
                let active_cap = ctx
                    .gd
                    .and_then(|g| {
                        g.quest_rules
                            .config
                            .get("active_cap")
                            .and_then(DataVal::as_i64)
                    })
                    .or_else(|| {
                        crate::data_cache::get_cached_story_data().and_then(|c| {
                            c.quest_rules
                                .config
                                .get("active_cap")
                                .and_then(DataVal::as_i64)
                        })
                    })
                    .unwrap_or(3)
                    .max(1) as usize;
                let actor_str = ctx.actor_id.to_string();
                let active_cnt = ctx
                    .db
                    .quests
                    .values()
                    .filter(|q| {
                        q.fields
                            .get("player_id")
                            .and_then(serde_json::Value::as_str)
                            == Some(actor_str.as_str())
                            && matches!(
                                q.fields.get("status").and_then(serde_json::Value::as_str),
                                Some("active" | "accepted" | "open" | "orphaned")
                            )
                    })
                    .count();
                if active_cnt >= active_cap {
                    return Some("quest_cap_full");
                }
            }
            "wager_stones" => {
                let parsed = match parse_positive_amount_param(ctx.param, None) {
                    Ok(v) => v,
                    Err(e) => return Some(e),
                };
                let w_r = crate::events::effects_items::lookup_budget(
                    ctx.gd,
                    npc.realm_index,
                    "linh_thach_max",
                )
                .max(80.0);
                let share = ctx
                    .interactions
                    .knobs
                    .get("wager_max_share")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.25);
                let a_bal = ctx
                    .db
                    .ledger
                    .balance(&holder_for(ctx.db, ctx.actor_id))
                    .max(0.0);
                let n_bal = ctx
                    .db
                    .ledger
                    .balance(&holder_for(ctx.db, ctx.npc_id))
                    .max(0.0);
                let cap = a_bal.min(n_bal).min((w_r * share).floor()).max(0.0);
                let stake = parsed
                    .or_else(|| eff.get("amount").and_then(DataVal::as_f64))
                    .unwrap_or(cap)
                    .min(cap);
                if stake <= 0.0 {
                    return Some("nothing_to_wager");
                }
            }
            _ => {}
        }
    }
    None
}

/// Propagates spouse, kin, and same-clan attitude ripple (`RC15-4B-P2-06`, `interaction_service.gd:3028-3190`).
pub(super) fn apply_clan_ripple(
    db: &mut WorldDb,
    interactions: &NpcInteractionsDef,
    actor_id: PersonId,
    npc_id: PersonId,
    base_delta: i64,
    abs_season: i64,
) {
    let min_abs = interactions
        .clan_ripple
        .get("min_abs_delta")
        .copied()
        .unwrap_or(6.0);
    if (base_delta.abs() as f64) < min_abs {
        return;
    }
    let share = interactions
        .clan_ripple
        .get("share")
        .copied()
        .unwrap_or(0.25);
    let max_recips = interactions
        .clan_ripple
        .get("max_recipients")
        .copied()
        .unwrap_or(6.0)
        .round()
        .max(1.0) as usize;
    let spouse_r = ((base_delta as f64 * 0.5).round() as i64).clamp(-12, 12);
    let kin_r = ((base_delta as f64 * 0.35).round() as i64).clamp(-10, 10);
    let mut clan_r = ((base_delta as f64 * share).round() as i64).clamp(-8, 8);
    if clan_r == 0 && kin_r != 0 {
        clan_r = base_delta.signum();
    }
    let Some(npc) = db.people.get(npc_id).cloned() else {
        return;
    };
    let mut seen: Vec<PersonId> = vec![npc_id, actor_id];
    let mut spouse_opt = npc
        .spouse_id
        .as_deref()
        .and_then(|s| s.parse::<PersonId>().ok())
        .filter(|id| {
            if seen.contains(id) {
                false
            } else {
                seen.push(*id);
                true
            }
        });
    let mut kin_ids = Vec::new();
    for &tid in db.ties_by_person(npc_id) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let Some(oid) = sim_world::ties::ties_ops::other_endpoint(tie, npc_id) else {
            continue;
        };
        if seen.contains(&oid) {
            continue;
        }
        if spouse_opt.is_none() && sim_world::ties::ties_ops::has_pin(db, npc_id, oid, "dao_lu") {
            seen.push(oid);
            spouse_opt = Some(oid);
        } else if sim_world::ties::ties_ops::has_pin(db, npc_id, oid, "kin") {
            seen.push(oid);
            kin_ids.push(oid);
        }
    }
    for par in [npc.parent_id.as_deref(), npc.co_parent_id.as_deref()]
        .into_iter()
        .flatten()
    {
        if let Ok(pid) = par.parse::<PersonId>()
            && !seen.contains(&pid)
        {
            seen.push(pid);
            kin_ids.push(pid);
        }
    }
    for cid in children_of(db, npc_id) {
        if !seen.contains(&cid) {
            seen.push(cid);
            kin_ids.push(cid);
        }
    }
    let npc_clan = npc
        .clan_id
        .as_deref()
        .map(str::trim)
        .unwrap_or("")
        .to_ascii_lowercase();
    let mut clan_ids: Vec<(PersonId, f64)> = Vec::new();
    if !npc_clan.is_empty() {
        let tcfg = sim_world::ties::TiesConfig::default();
        for &pid in db.living() {
            if seen.contains(&pid) {
                continue;
            }
            if let Some(p) = db.people.get(pid)
                && p.alive
                && !p.is_player
                && !p.is_beast
                && p.clan_id
                    .as_deref()
                    .is_some_and(|c| c.trim().eq_ignore_ascii_case(&npc_clan))
            {
                seen.push(pid);
                let tv = sim_world::ties::tie_value(&tcfg, db, npc_id, pid, abs_season).abs();
                clan_ids.push((pid, tv));
            }
        }
    }
    let shift = |db: &mut WorldDb, pid: PersonId, delta: i64| -> bool {
        if delta == 0 {
            return false;
        }
        if let Some(p) = db.people.get_mut(pid)
            && p.alive
            && !p.is_player
            && !p.is_beast
        {
            let cur = crate::events::conditions_custom::attitude_of(p);
            let next = (cur + delta).clamp(-100, 100);
            if next != cur {
                p.attitude = Some(Value::Number(next.into()));
                return true;
            }
        }
        false
    };
    if let Some(sp) = spouse_opt {
        let _ = shift(db, sp, spouse_r);
    }
    kin_ids.sort_by(|a, b| a.cmp_numeric(*b));
    let mut k_done = 0_usize;
    for kid in kin_ids {
        if k_done >= max_recips {
            break;
        }
        if shift(db, kid, kin_r) {
            k_done += 1;
        }
    }
    clan_ids.sort_by(|a, b| b.1.total_cmp(&a.1).then_with(|| a.0.cmp_numeric(b.0)));
    let mut c_done = 0_usize;
    for (clid, _) in clan_ids {
        if c_done >= max_recips {
            break;
        }
        if shift(db, clid, clan_r) {
            c_done += 1;
        }
    }
}

pub(super) fn favour_call_cooldown_seasons(gd: Option<&GameData>) -> i64 {
    gd.and_then(|d| {
        d.npc_relationships
            .config
            .get("favour_call_seasons")?
            .as_i64()
    })
    .or_else(|| {
        crate::data_cache::get_cached_story_data().and_then(|c| {
            c.facts
                .rules
                .npc_relationships
                .config
                .get("favour_call_seasons")?
                .as_i64()
        })
    })
    .unwrap_or(4)
    .max(1)
}

pub(super) fn callable_favour_kinds(
    db: &WorldDb,
    actor_id: PersonId,
    npc_id: PersonId,
    abs_season: i64,
) -> Vec<&'static str> {
    let mut out = Vec::new();
    let npc_str = npc_id.to_string();
    if let Some(tid) = db.tie_by_pair(actor_id, npc_id)
        && let Some(tie) = db.ties.get(tid)
    {
        let fav_owed = tie.favour.as_ref().and_then(Value::as_str) == Some(npc_str.as_str())
            || tie
                .pin
                .as_ref()
                .and_then(Value::as_object)
                .and_then(|p| p.get("favour"))
                .and_then(Value::as_str)
                == Some(npc_str.as_str())
            || tie.extras.get("favour").and_then(Value::as_str) == Some(npc_str.as_str());
        if fav_owed {
            out.push("favour");
        }
        let cfg = sim_world::ties::TiesConfig::default();
        if tie.debt.as_ref().is_some_and(|d| {
            d.get("debtor").and_then(Value::as_str) == Some(npc_str.as_str())
                && sim_world::ties::debt_s(&cfg, tie, abs_season) > 0
        }) {
            out.push("debt");
        }
    }
    let has_spared = db.people.get(npc_id).is_some_and(|n| {
        n.interaction_flags
            .as_ref()
            .and_then(|m| m.get("spared_by"))
            .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
    }) || crate::events::conditions::has_flag_active(
        db,
        &actor_id.to_string(),
        &format!("spared_by_{npc_id}"),
        abs_season,
    );
    if has_spared {
        out.push("spared");
    }
    out
}

pub(super) fn settle_called_favour(
    db: &mut WorldDb,
    actor_id: PersonId,
    npc_id: PersonId,
    kind: &str,
    abs_season: i64,
) {
    match kind {
        "favour" => {
            if let Some(tid) = db.tie_by_pair(actor_id, npc_id)
                && let Some(tie) = db.ties.get_mut(tid)
            {
                tie.favour = None;
                if let Some(pin) = tie.pin.as_mut().and_then(Value::as_object_mut) {
                    pin.remove("favour");
                }
                tie.extras.shift_remove("favour");
            }
        }
        "debt" => {
            sim_world::ties::ties_pin::end_part(
                db,
                actor_id,
                npc_id,
                "debt",
                "called_in",
                abs_season,
            );
            if let Some(tid) = db.tie_by_pair(actor_id, npc_id)
                && let Some(tie) = db.ties.get_mut(tid)
            {
                tie.debt = None;
            }
        }
        "spared" => {
            if let Some(nmut) = db.people.get_mut(npc_id)
                && let Some(flags) = nmut
                    .interaction_flags
                    .as_mut()
                    .and_then(Value::as_object_mut)
            {
                flags.remove("spared_by");
                if flags.is_empty() {
                    nmut.interaction_flags = None;
                }
            }
            db.event_store
                .flags
                .shift_remove(&format!("flag:{actor_id}|spared_by_{npc_id}"));
        }
        _ => {}
    }
}

/// Applies the selected boon for synthetic `"call_favour"` (`RC15-4B-P1-03`).
pub(super) fn apply_favour_boon(
    req: &mut VerbExecReq<'_>,
    gd: Option<&GameData>,
    actor: &PersonRecord,
    npc: &PersonRecord,
    boon: &str,
    call_cd: i64,
) -> Result<f64, &'static str> {
    match boon {
        "sect_intro" => {
            if !has_valid_sect_intro(req.db, actor, npc) {
                return Err("invalid_introduction");
            }
            let Some(sid) = npc.parsed_sect_id() else {
                return Err("invalid_introduction");
            };
            let _ =
                sim_world::sects::members::change_standing(req.db, sid, req.actor_id, 15.0, 0.0);
            Ok(0.0)
        }
        "trade_boon" => {
            if let Some(nmut) = req.db.people.get_mut(req.npc_id) {
                let mut f = nmut
                    .interaction_flags
                    .as_ref()
                    .and_then(Value::as_object)
                    .cloned()
                    .unwrap_or_default();
                f.insert(
                    "haggled_season".to_owned(),
                    serde_json::json!(req.abs_season),
                );
                f.insert(
                    "clan_invoked".to_owned(),
                    serde_json::json!(req.abs_season + call_cd),
                );
                nmut.interaction_flags = Some(Value::Object(f));
            }
            Ok(0.0)
        }
        "guide" => {
            let revealed = crate::interaction::verb_effects_ext::reveal_unknown_place_for_actor(
                req.db,
                req.actor_id,
                actor,
                npc,
            );
            if revealed.is_none() {
                crate::interaction::verb_manuals::record_active_buff(
                    req.db,
                    req.actor_id,
                    "call_favour",
                    "cultivation_speed_pct",
                    10.0,
                    req.abs_season + 2,
                );
            }
            Ok(0.0)
        }
        "stones" | "aid" | "lt" => {
            let (from, to) = (
                holder_for(req.db, req.npc_id),
                holder_for(req.db, req.actor_id),
            );
            let cap =
                crate::interaction::verb_loans::favour_repay_cost_with_gd(gd, npc.realm_index)
                    .min((req.db.ledger.balance(&from).max(0.0) * 0.25).floor());
            if cap >= 1.0
                && let Ok(paid) = req.db.ledger.transfer(
                    &from,
                    &to,
                    cap,
                    &sim_state::MoneyCause::Moved("call_favour".to_owned()),
                )
                && paid > 0.0
            {
                return Ok(paid);
            }
            Err("npc_cannot_pay")
        }
        "insight" | "guidance" | "cultivation" => {
            crate::interaction::verb_manuals::record_active_buff(
                req.db,
                req.actor_id,
                "call_favour",
                "cultivation_speed_pct",
                15.0,
                req.abs_season + 2,
            );
            if let Some(amut) = req.db.people.get_mut(req.actor_id) {
                amut.tam_ma = (amut.tam_ma - 3.0).max(0.0);
            }
            Ok(0.0)
        }
        _ => Err("invalid_boon"),
    }
}
