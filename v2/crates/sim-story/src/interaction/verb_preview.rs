//! Read-only 37-verb NPC interaction preview (`T-065`), wired through `verb_prevalidate.rs`.

use serde_json::Value;
use sim_core::PersonId;
use sim_data::{DataVal, GameData, InteractionVerbDef, PersonRecord};
use sim_state::WorldDb;

use crate::interaction::dialogue_voice::{is_npc_haggled_this_season, npc_attitude_band};
use crate::interaction::reqs::{check_requirements, check_trait_side};
use crate::interaction::verb_loans::{
    check_loan_issue_precond, favour_repay_cost_with_gd, has_open_loan_between,
    has_overdue_loan_between,
};
use crate::interaction::verb_manuals::{
    collect_pair_ties, curio_excluded, holder_for, teachable_manuals,
};
use crate::interaction::verb_prevalidate::{
    PrevalidateCtx, PrevalidateInput, callable_favour_kinds, has_valid_sect_intro,
    prevalidate_effects,
};
use crate::interaction::verb_scoring::{
    AcceptScoreInput, compute_accept_score, eval_f7_trait_alignment, is_zero_slot_burn_verb,
    max_interactions_per_season, preview_sworn_help,
};
use crate::quests::stage_items::is_item_natal;

/// Request parameters for pure read-only 37-verb interaction preview (`T-065`).
pub struct InteractPreviewReq<'a> {
    pub db: &'a WorldDb,
    pub gd: &'a GameData,
    pub actor_id: PersonId,
    pub npc_id: PersonId,
    pub year: i32,
    pub abs_season: i64,
    pub season_time_used: f64,
    pub locale: &'a str,
}

/// Read-only preview of one NPC interaction memory flag.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct InteractFlagPreview {
    pub key: String,
    pub label: String,
    pub expires_season: Option<i64>,
}

/// Read-only preview of one open or overdue loan between actor and NPC.
#[derive(Debug, Clone, PartialEq)]
pub struct InteractLoanPreview {
    pub loan_id: String,
    pub amount_lt: f64,
    pub status: String,
    pub due_season: i64,
    pub seasons_left: i64,
}

/// Read-only preview of one of the 37 social interaction verbs.
#[derive(Debug, Clone, PartialEq)]
pub struct InteractVerbPreview {
    pub id: String,
    pub name: String,
    pub group: String,
    pub visible: bool,
    pub enabled: bool,
    pub disabled_reason: Option<String>,
    pub cooldown_left: u32,
    pub time_cost: f64,
    pub bypass_season_limit: bool,
    pub always_accept: bool,
    pub confirm: bool,
    pub param_kind: Option<String>,
    pub trait_hook: Option<String>,
    pub accept_score: Option<f64>,
    pub likely_accept: bool,
    pub f7_tam_ma_warning: Option<f64>,
    pub loan_max_lt: Option<f64>,
    pub wager_max_lt: Option<f64>,
    pub options: Option<Vec<String>>,
}

/// Complete read-only interaction preview bundle mapped to `sim_api::CharacterInteractDto`.
#[derive(Debug, Clone, PartialEq)]
pub struct NpcInteractPreview {
    pub npc_id: String,
    pub met: bool,
    pub here: bool,
    pub attitude: i64,
    pub attitude_band: String,
    pub interactions_used: u32,
    pub interactions_max: u32,
    pub season_time_used: f64,
    pub season_time_left: f64,
    pub pending_event_blocks: bool,
    pub player_stones: f64,
    pub npc_stones: f64,
    pub haggled_this_season: bool,
    pub flags: Vec<InteractFlagPreview>,
    pub open_loans: Vec<InteractLoanPreview>,
    pub callable_favours: Vec<String>,
    pub can_call_sworn_help: bool,
    pub sworn_help_reason: Option<String>,
    pub sworn_help_expected_lt: Option<f64>,
    pub can_co_reside_dao_lu: bool,
    pub verbs: Vec<InteractVerbPreview>,
}

/// Evaluates read-only prevalidation across all 37 social verbs (36 authored + `call_favour`).
#[must_use]
pub fn preview_npc_interaction(req: &InteractPreviewReq<'_>) -> Option<NpcInteractPreview> {
    if req.actor_id == req.npc_id {
        return None;
    }
    let actor = req.db.people.get(req.actor_id)?;
    let npc = req.db.people.get(req.npc_id)?;
    if !actor.alive || !npc.alive || actor.is_beast || npc.is_beast {
        return None;
    }
    let is_vi = req.locale.trim().to_ascii_lowercase().starts_with("vi");
    let interactions = &req.gd.npc_interactions;
    let first_meeting = !npc.met_player.unwrap_or(false);
    let raw_att = crate::events::conditions_custom::attitude_of(npc);
    let is_player_actor = actor.is_player || req.db.ledger.player_id() == Some(req.actor_id);
    let cur_att = if first_meeting
        && is_player_actor
        && raw_att == 0
        && npc.last_talk_season.unwrap_or(-1) < 0
    {
        crate::interaction::season_tick::compute_first_meeting_att0(
            req.db,
            npc,
            actor,
            req.abs_season,
        )
    } else {
        raw_att
    };
    let band = npc_attitude_band(cur_att);
    let a_loc = actor.location_id.as_deref().unwrap_or("");
    let n_loc = npc.location_id.as_deref().unwrap_or("");
    let here = !a_loc.is_empty() && a_loc == n_loc;
    let max_int = max_interactions_per_season(interactions) as u32;
    let talk_cnt_key = format!(
        "flag:{}|talk_cnt_{}_{}",
        req.actor_id, req.npc_id, req.abs_season
    );
    let used_int = req
        .db
        .event_store
        .get_flag(&talk_cnt_key)
        .and_then(|r| r.value.as_u64())
        .unwrap_or(0) as u32;
    let time_used = actor
        .season_time_used
        .unwrap_or(req.season_time_used)
        .clamp(0.0, 1.0);
    let time_left = (1.0 - time_used).clamp(0.0, 1.0);
    let pending_blocks = crate::events::pulse::has_pending_event_in_world(req.db);
    let player_stones = req
        .db
        .ledger
        .balance(&holder_for(req.db, req.actor_id))
        .max(0.0);
    let npc_stones = req
        .db
        .ledger
        .balance(&holder_for(req.db, req.npc_id))
        .max(0.0);
    let haggled = is_npc_haggled_this_season(npc, req.abs_season);
    let bond_ties = collect_pair_ties(req.db, req.actor_id, req.npc_id);
    let favours = callable_favour_kinds(req.db, req.actor_id, req.npc_id, req.abs_season);
    let open_loans = collect_open_loans_between(req.db, req.actor_id, req.npc_id, req.abs_season);
    let flags = collect_npc_interact_flags(req.db, req.actor_id, req.npc_id, npc, req.abs_season);
    let (can_sworn, sworn_reason, sworn_lt) = preview_sworn_help(
        req.db,
        req.gd,
        req.actor_id,
        req.npc_id,
        npc,
        req.abs_season,
    );
    let can_co_reside = actor.spouse_id.as_deref() == Some(npc.id.as_str())
        || npc.spouse_id.as_deref() == Some(actor.id.as_str())
        || bond_ties.iter().any(|t| t == "dao_lu");

    let f7_used_before = actor
        .heart_demon_used
        .as_ref()
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
        .max(0.0);

    let mut verbs = Vec::with_capacity(interactions.verbs.len() + 1);
    let ctx = VerbPreviewCtx {
        req,
        actor,
        npc,
        cur_att,
        here,
        used_int,
        max_int,
        time_used,
        pending_blocks,
        npc_stones,
        player_stones,
        f7_used_before,
        bond_ties: &bond_ties,
        is_vi,
    };
    for (_, _, vdef) in interactions.verbs.iter() {
        verbs.push(preview_authored_verb(&ctx, vdef));
    }
    verbs.push(preview_call_favour_verb(&ctx, &favours));

    Some(NpcInteractPreview {
        npc_id: npc.id.clone(),
        met: !first_meeting,
        here,
        attitude: cur_att,
        attitude_band: band.to_owned(),
        interactions_used: used_int,
        interactions_max: max_int,
        season_time_used: time_used,
        season_time_left: time_left,
        pending_event_blocks: pending_blocks,
        player_stones,
        npc_stones,
        haggled_this_season: haggled,
        flags,
        open_loans,
        callable_favours: favours.into_iter().map(str::to_owned).collect(),
        can_call_sworn_help: can_sworn,
        sworn_help_reason: sworn_reason.map(str::to_owned),
        sworn_help_expected_lt: sworn_lt,
        can_co_reside_dao_lu: can_co_reside,
        verbs,
    })
}

struct VerbPreviewCtx<'a> {
    req: &'a InteractPreviewReq<'a>,
    actor: &'a PersonRecord,
    npc: &'a PersonRecord,
    cur_att: i64,
    here: bool,
    used_int: u32,
    max_int: u32,
    time_used: f64,
    pending_blocks: bool,
    npc_stones: f64,
    player_stones: f64,
    f7_used_before: f64,
    bond_ties: &'a [String],
    is_vi: bool,
}

fn preview_authored_verb(
    ctx: &VerbPreviewCtx<'_>,
    vdef: &InteractionVerbDef,
) -> InteractVerbPreview {
    let req = ctx.req;
    let cid = vdef.id.as_str();
    let bypass = is_zero_slot_burn_verb(cid, vdef);
    let is_browse_trade = matches!(cid, "trade" | "barter");
    let trait_ok = check_trait_side(ctx.actor, ctx.npc, vdef);
    let req_fail = check_requirements(
        req.db,
        ctx.actor,
        ctx.npc,
        ctx.cur_att,
        ctx.bond_ties,
        vdef,
        req.abs_season,
    );
    let remote_overdue_repay =
        cid == "repay" && has_overdue_loan_between(req.db, req.actor_id, req.npc_id);
    let cd_key = format!("flag:{}|verb_cd_{}_{cid}", req.actor_id, req.npc_id);
    let cd_left = if vdef.cooldown > 0 {
        req.db
            .event_store
            .get_flag(&cd_key)
            .and_then(|r| r.expires_season)
            .map_or(0, |exp| (exp - req.abs_season).max(0) as u32)
    } else {
        0
    };
    let f7 = eval_f7_trait_alignment(
        Some(req.gd),
        ctx.actor,
        &vdef.tags,
        ctx.f7_used_before,
        &req.gd.npc_interactions,
    );
    let eff_time = if vdef.time > 0.0 {
        (vdef.time * f7.cost_mult).clamp(0.0, vdef.time)
    } else {
        0.0
    };
    let band = npc_attitude_band(ctx.cur_att);
    let sub_kind = if cid == "help" { "loan" } else { "" };
    let (score, is_never) = compute_accept_score(&AcceptScoreInput {
        db: req.db,
        gd: Some(req.gd),
        interactions: &req.gd.npc_interactions,
        actor_id: req.actor_id,
        npc_id: req.npc_id,
        actor: ctx.actor,
        npc: ctx.npc,
        vdef,
        cid,
        sub_kind,
        cur_att: ctx.cur_att,
        bond_ties: ctx.bond_ties,
        abs_season: req.abs_season,
    });
    let trade_band_ok = !is_browse_trade
        || sim_rules::interaction_rules::try_band_rank(band).is_some_and(|r| r >= 2);
    let likely_accept =
        trade_band_ok && (vdef.always_accept || cid == "threaten" || (!is_never && score >= 0.0));

    let make_pctx = |param: Option<&'static str>| PrevalidateCtx {
        db: req.db,
        gd: Some(req.gd),
        interactions: &req.gd.npc_interactions,
        actor_id: req.actor_id,
        npc_id: req.npc_id,
        param,
        year: req.year,
        abs_season: req.abs_season,
    };
    let mut help_loan_ok = false;
    let options = match cid {
        "help" => {
            let mut opts = Vec::new();
            let loan_eff = vdef
                .accept_effects
                .iter()
                .find(|e| e.get("type").and_then(DataVal::as_str) == Some("loan_issue"));
            let loan_pctx = make_pctx(None);
            if loan_eff.is_some_and(|eff| check_loan_issue_precond(&loan_pctx, eff).is_none()) {
                help_loan_ok = true;
                opts.push("loan".to_owned());
            }
            opts.push("guide".to_owned());
            if has_valid_sect_intro(req.db, ctx.actor, ctx.npc) {
                opts.push("introduction".to_owned());
            }
            Some(opts)
        }
        "teach" => {
            let mut opts = vec!["insight".to_owned()];
            for m in teachable_manuals(ctx.actor, ctx.npc) {
                opts.push(format!("manual:{m}"));
            }
            Some(opts)
        }
        _ => None,
    };

    let effects = if likely_accept {
        &vdef.accept_effects
    } else {
        &vdef.refuse_effects
    };
    let mut extra_confirm = false;
    let preval_err = if cid == "help" {
        options
            .as_ref()
            .is_some_and(Vec::is_empty)
            .then_some("no_valid_option")
    } else if cid == "gift" {
        let gift_probe = find_gift_probe_param(req.db, ctx.actor, ctx.player_stones);
        let pctx = PrevalidateCtx {
            db: req.db,
            gd: Some(req.gd),
            interactions: &req.gd.npc_interactions,
            actor_id: req.actor_id,
            npc_id: req.npc_id,
            param: gift_probe.as_deref(),
            year: req.year,
            abs_season: req.abs_season,
        };
        prevalidate_effects(
            &pctx,
            &PrevalidateInput {
                cid,
                sub_kind,
                accepted: likely_accept,
                band,
                effects,
                actor: ctx.actor,
                npc: ctx.npc,
            },
        )
    } else {
        let pctx = make_pctx(None);
        let raw_err = prevalidate_effects(
            &pctx,
            &PrevalidateInput {
                cid,
                sub_kind,
                accepted: likely_accept,
                band,
                effects,
                actor: ctx.actor,
                npc: ctx.npc,
            },
        );
        if cid == "trade_curio" && raw_err == Some("natal_confirm_required") {
            extra_confirm = true;
            None
        } else {
            raw_err
        }
    };

    let disabled_reason = if !trait_ok {
        Some("missing_trait")
    } else if !ctx.here && !remote_overdue_repay {
        Some("not_same_place")
    } else if let Some(rf) = req_fail {
        Some(rf)
    } else if !bypass && ctx.used_int >= ctx.max_int {
        Some("season_interaction_limit")
    } else if cd_left > 0 {
        Some("verb_on_cooldown")
    } else if vdef.time > 0.0 && ctx.pending_blocks {
        Some("pending_event_blocks_timed_verb")
    } else if eff_time > 0.0 && ctx.time_used + eff_time > 1.0 + 1e-6 {
        Some("insufficient_focus_time")
    } else {
        preval_err
    };

    let visible = trait_ok && (req_fail.is_none() || vdef.show_greyed_on_req_fail);
    let loan_max_lt = (cid == "help").then(|| {
        if !help_loan_ok {
            return 0.0;
        }
        let share = req
            .gd
            .npc_interactions
            .knobs
            .get("loan_share")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.50);
        let w_r = crate::events::effects_items::lookup_budget(
            Some(req.gd),
            ctx.npc.realm_index,
            "linh_thach_max",
        )
        .max(80.0);
        (w_r * share).floor().min(ctx.npc_stones).max(0.0)
    });
    let wager_max_lt = (cid == "wager").then(|| {
        let share = req
            .gd
            .npc_interactions
            .knobs
            .get("wager_max_share")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.25);
        let w_r = crate::events::effects_items::lookup_budget(
            Some(req.gd),
            ctx.npc.realm_index,
            "linh_thach_max",
        )
        .max(80.0);
        ctx.player_stones
            .min(ctx.npc_stones)
            .min((w_r * share).floor())
            .max(0.0)
    });
    let name = if ctx.is_vi && !vdef.name_vi.trim().is_empty() {
        vdef.name_vi.clone()
    } else if !vdef.name.trim().is_empty() {
        vdef.name.clone()
    } else {
        vdef.id.clone()
    };

    InteractVerbPreview {
        id: vdef.id.clone(),
        name,
        group: if vdef.group.is_empty() {
            "social".to_owned()
        } else {
            vdef.group.clone()
        },
        visible,
        enabled: disabled_reason.is_none(),
        disabled_reason: disabled_reason.map(str::to_owned),
        cooldown_left: cd_left,
        time_cost: eff_time,
        bypass_season_limit: bypass,
        always_accept: vdef.always_accept,
        confirm: vdef.confirm || extra_confirm,
        param_kind: (!vdef.param_kind.is_empty()).then(|| vdef.param_kind.clone()),
        trait_hook: (!vdef.trait_hook.is_empty()).then(|| vdef.trait_hook.clone()),
        accept_score: (!vdef.always_accept && score.is_finite()).then_some(score),
        likely_accept,
        f7_tam_ma_warning: (!is_browse_trade && f7.tam_ma_raw > 0.0).then_some(f7.tam_ma_raw),
        loan_max_lt,
        wager_max_lt,
        options,
    }
}

fn preview_call_favour_verb(
    ctx: &VerbPreviewCtx<'_>,
    favours: &[&'static str],
) -> InteractVerbPreview {
    let req = ctx.req;
    let cd_key = format!("flag:{}|verb_cd_{}_call_favour", req.actor_id, req.npc_id);
    let cd_left = req
        .db
        .event_store
        .get_flag(&cd_key)
        .and_then(|r| r.expires_season)
        .map_or(0, |exp| (exp - req.abs_season).max(0) as u32);
    let met = ctx.npc.met_player == Some(true);
    let disabled_reason = if !ctx.here {
        Some("not_same_place")
    } else if !met {
        Some("not_met")
    } else if favours.is_empty() {
        Some("no_callable_favour")
    } else if ctx.used_int >= ctx.max_int {
        Some("season_interaction_limit")
    } else if cd_left > 0 {
        Some("verb_on_cooldown")
    } else {
        None
    };
    let mut boons = vec![
        "insight".to_owned(),
        "trade_boon".to_owned(),
        "guide".to_owned(),
    ];
    let stones_cap = favour_repay_cost_with_gd(Some(req.gd), ctx.npc.realm_index)
        .min((ctx.npc_stones * 0.25).floor());
    if stones_cap >= 1.0 {
        boons.push("stones".to_owned());
    }
    if has_valid_sect_intro(req.db, ctx.actor, ctx.npc) {
        boons.push("sect_intro".to_owned());
    }
    InteractVerbPreview {
        id: "call_favour".to_owned(),
        name: if ctx.is_vi {
            "Đòi ân tình".to_owned()
        } else {
            "Call in favour".to_owned()
        },
        group: "favour".to_owned(),
        visible: !favours.is_empty(),
        enabled: disabled_reason.is_none(),
        disabled_reason: disabled_reason.map(str::to_owned),
        cooldown_left: cd_left,
        time_cost: 0.0,
        bypass_season_limit: false,
        always_accept: true,
        confirm: true,
        param_kind: Some("call_favour".to_owned()),
        trait_hook: None,
        accept_score: None,
        likely_accept: true,
        f7_tam_ma_warning: None,
        loan_max_lt: None,
        wager_max_lt: None,
        options: Some(boons),
    }
}

fn find_gift_probe_param(db: &WorldDb, actor: &PersonRecord, player_stones: f64) -> Option<String> {
    if player_stones >= 1.0 {
        return Some("1".to_owned());
    }
    db.items_by_owner(&actor.id).iter().find_map(|&iid| {
        let it = db.items.get(iid)?;
        (!curio_excluded(actor, it) && !is_item_natal(actor, &it.id)).then(|| it.id.clone())
    })
}

fn collect_open_loans_between(
    db: &WorldDb,
    actor_id: PersonId,
    npc_id: PersonId,
    abs_season: i64,
) -> Vec<InteractLoanPreview> {
    let (a_str, n_str) = (actor_id.to_string(), npc_id.to_string());
    let mut out = Vec::new();
    let Some(items) = db
        .world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
    else {
        return out;
    };
    for l in items {
        let st = l.get("status").and_then(Value::as_str).unwrap_or("");
        let deb = l
            .get("debtor_id")
            .or_else(|| l.get("borrower_id"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let len = l.get("lender_id").and_then(Value::as_str).unwrap_or("");
        if matches!(st, "open" | "overdue") && deb == a_str && len == n_str {
            let due = l
                .get("due_season")
                .and_then(Value::as_i64)
                .unwrap_or(abs_season);
            out.push(InteractLoanPreview {
                loan_id: l.get("id").and_then(Value::as_str).unwrap_or("").to_owned(),
                amount_lt: l
                    .get("amount")
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0)
                    .max(0.0),
                status: st.to_owned(),
                due_season: due,
                seasons_left: due - abs_season,
            });
        }
    }
    out
}

fn collect_npc_interact_flags(
    db: &WorldDb,
    actor_id: PersonId,
    npc_id: PersonId,
    npc: &PersonRecord,
    abs_season: i64,
) -> Vec<InteractFlagPreview> {
    const KNOWN_FLAGS: [(&str, &str); 11] = [
        ("gifted_by", "Received notable gift"),
        ("taught", "Taught you"),
        ("owes_loan", "Open loan"),
        ("owes_loan_overdue", "Overdue loan"),
        ("spared_by", "Spared in combat"),
        ("clan_invoked", "Clan name invoked"),
        ("haggled_season", "Haggled this season"),
        ("sparred", "Sparred together"),
        ("threatened_by", "Threatened by you"),
        ("charmed", "Charmed"),
        ("grudge", "Holds a grudge"),
    ];
    let mut out = Vec::new();
    for (key, label) in KNOWN_FLAGS {
        if key == "owes_loan" {
            if has_open_loan_between(db, actor_id, npc_id) {
                out.push(InteractFlagPreview {
                    key: key.to_owned(),
                    label: label.to_owned(),
                    expires_season: None,
                });
            }
            continue;
        }
        if key == "owes_loan_overdue" {
            if has_overdue_loan_between(db, actor_id, npc_id) {
                out.push(InteractFlagPreview {
                    key: key.to_owned(),
                    label: label.to_owned(),
                    expires_season: None,
                });
            }
            continue;
        }
        let mut active = false;
        let mut exp_opt: Option<i64> = None;
        if let Some(val) = npc.interaction_flags.as_ref().and_then(|m| m.get(key)) {
            match val {
                Value::Bool(true) => active = true,
                Value::Number(n) if key == "clan_invoked" => {
                    if let Some(exp) = n.as_i64()
                        && exp > abs_season
                    {
                        active = true;
                        exp_opt = Some(exp);
                    }
                }
                Value::Number(n) if key == "haggled_season" => {
                    if n.as_i64() == Some(abs_season) {
                        active = true;
                        exp_opt = Some(abs_season + 1);
                    }
                }
                Value::Object(obj) => {
                    let ok_val = obj.get("value").and_then(Value::as_bool).unwrap_or(true);
                    let exp = obj.get("expires_season").and_then(Value::as_i64);
                    if ok_val && exp.is_none_or(|e| e < 0 || e > abs_season) {
                        active = true;
                        exp_opt = exp.filter(|&e| e >= 0);
                    }
                }
                _ => {}
            }
        }
        if !active
            && crate::events::conditions::has_flag_active(
                db,
                &actor_id.to_string(),
                &format!("{key}_{npc_id}"),
                abs_season,
            )
        {
            active = true;
            exp_opt = db
                .event_store
                .get_flag(&format!("flag:{actor_id}|{key}_{npc_id}"))
                .and_then(|r| r.expires_season)
                .filter(|&e| e >= 0);
        }
        if active {
            out.push(InteractFlagPreview {
                key: key.to_owned(),
                label: label.to_owned(),
                expires_season: exp_opt,
            });
        }
    }
    out
}
