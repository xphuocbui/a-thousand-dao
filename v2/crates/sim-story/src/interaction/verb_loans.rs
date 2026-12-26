//! Loan issue/repayment, favour repayment, `loan_collection` followup cancellation, and
//! player-scoped lender flag helpers (`RC6-04-P0-06`, `RC6-04-P1-25`, `RC6-04-P2-24`, `RC6-04-P2-25`).

use serde_json::{Value, json};
use sim_core::PersonId;
use sim_data::DataVal;
use sim_state::{MoneyCause, WorldDb};

use crate::data_cache::enqueue_story_tie_op;
use crate::interaction::verb_manuals::holder_for;
use crate::interaction::verb_prevalidate::parse_positive_amount_param;
use crate::interaction::verbs::VerbExecReq;

/// Recomputes `lender.interaction_flags["owes_loan"|"owes_loan_overdue"]` strictly over loans
/// where `debtor_id == active_player_id` so NPC-to-NPC loans or multi-borrower repayments never
/// clobber player-facing lender state (`RC6-04-P0-06`).
pub(super) fn refresh_lender_loan_flags(db: &mut WorldDb, lender_id: PersonId) {
    let player_id = db.ledger.player_id().or_else(|| {
        db.people
            .iter()
            .find(|(_, p)| p.is_player)
            .map(|(id, _)| id)
    });
    let Some(pid) = player_id else {
        return;
    };
    let p_str = pid.to_string();
    let l_str = lender_id.to_string();
    let mut any_open = false;
    let mut any_overdue = false;
    if let Some(items) = db
        .world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
    {
        for l in items {
            let st = l.get("status").and_then(Value::as_str).unwrap_or("");
            let deb = l
                .get("debtor_id")
                .or_else(|| l.get("borrower_id"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let len = l.get("lender_id").and_then(Value::as_str).unwrap_or("");
            if deb == p_str && len == l_str {
                if st == "open" || st == "overdue" {
                    any_open = true;
                }
                if st == "overdue" {
                    any_overdue = true;
                }
            }
        }
    }
    set_lender_flag(db, lender_id, "owes_loan", any_open.then_some(true));
    set_lender_flag(
        db,
        lender_id,
        "owes_loan_overdue",
        any_overdue.then_some(true),
    );
}

/// Cancels pending `loan_collection` follow-ups in `db.event_store.followups` matching `loan_id`
/// or `(debtor, lender)` on repayment or deceased write-off (`RC6-04-P1-25`).
pub(super) fn cancel_loan_followups(db: &mut WorldDb, loan_id: &str, debtor: &str, lender: &str) {
    let to_remove: Vec<String> = db
        .event_store
        .followups
        .iter()
        .filter_map(|(k, fu)| {
            if fu.event_id != "loan_collection" && !k.starts_with("loan_collection") {
                return None;
            }
            let fu_lid = fu
                .extras
                .get("loan_id")
                .or_else(|| fu.scopes.get("loan_id"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let fu_other = fu
                .extras
                .get("other_id")
                .or_else(|| fu.scopes.get("other"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let id_match = !loan_id.is_empty() && fu_lid == loan_id;
            let pair_match = fu.root_id == debtor && fu_other == lender;
            (id_match || pair_match).then(|| k.clone())
        })
        .collect();
    for k in to_remove {
        let _ = db.event_store.remove_followup(&k);
    }
}

pub(super) fn has_open_loan_between(
    db: &WorldDb,
    debtor_id: PersonId,
    lender_id: PersonId,
) -> bool {
    let d_str = debtor_id.to_string();
    let l_str = lender_id.to_string();
    db.world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
        .is_some_and(|items| {
            items.iter().any(|l| {
                matches!(
                    l.get("status").and_then(Value::as_str),
                    Some("open" | "overdue")
                ) && l
                    .get("debtor_id")
                    .or_else(|| l.get("borrower_id"))
                    .and_then(Value::as_str)
                    == Some(d_str.as_str())
                    && l.get("lender_id").and_then(Value::as_str) == Some(l_str.as_str())
            })
        })
}

pub(super) fn has_overdue_loan_between(
    db: &WorldDb,
    debtor_id: PersonId,
    lender_id: PersonId,
) -> bool {
    let d_str = debtor_id.to_string();
    let l_str = lender_id.to_string();
    db.world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
        .is_some_and(|items| {
            items.iter().any(|l| {
                l.get("status").and_then(Value::as_str) == Some("overdue")
                    && l.get("debtor_id")
                        .or_else(|| l.get("borrower_id"))
                        .and_then(Value::as_str)
                        == Some(d_str.as_str())
                    && l.get("lender_id").and_then(Value::as_str) == Some(l_str.as_str())
            })
        })
}

pub(super) fn actor_has_any_overdue_loan(db: &WorldDb, debtor_id: PersonId) -> bool {
    let d_str = debtor_id.to_string();
    db.world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
        .is_some_and(|items| {
            items.iter().any(|l| {
                l.get("status").and_then(Value::as_str) == Some("overdue")
                    && l.get("debtor_id")
                        .or_else(|| l.get("borrower_id"))
                        .and_then(Value::as_str)
                        == Some(d_str.as_str())
            })
        })
}

fn set_lender_flag(db: &mut WorldDb, lender_id: PersonId, key: &str, val: Option<bool>) {
    if let Some(p) = db.people.get_mut(lender_id) {
        let mut flags = p
            .interaction_flags
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        if let Some(b) = val {
            flags.insert(key.to_owned(), Value::Bool(b));
        } else {
            flags.remove(key);
        }
        p.interaction_flags = (!flags.is_empty()).then_some(Value::Object(flags));
    }
}

pub(super) fn check_loan_issue_precond(
    req: &VerbExecReq<'_>,
    eff: &DataVal,
) -> Option<&'static str> {
    let parsed_amt = match parse_positive_amount_param(req.param, Some("loan")) {
        Ok(v) => v,
        Err(e) => return Some(e),
    };
    let a_str = req.actor_id.to_string();
    let n_str = req.npc_id.to_string();
    let max_active = req
        .interactions
        .knobs
        .get("max_active_loans")
        .and_then(DataVal::as_i64)
        .map(|v| v.max(1) as usize)
        .unwrap_or(2);
    let mut active_count = 0_usize;
    let mut owes_lender = false;
    if let Some(items) = req
        .db
        .world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
    {
        for l in items {
            let st = l.get("status").and_then(Value::as_str).unwrap_or("");
            let deb = l
                .get("debtor_id")
                .or_else(|| l.get("borrower_id"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let len = l.get("lender_id").and_then(Value::as_str).unwrap_or("");
            if matches!(st, "open" | "overdue") && deb == a_str {
                active_count += 1;
                if len == n_str {
                    owes_lender = true;
                }
            }
        }
    }
    if owes_lender {
        return Some("already_owes_lender");
    }
    if active_count >= max_active {
        return Some("max_loans_reached");
    }
    let loan_share = req
        .interactions
        .knobs
        .get("loan_share")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.50);
    let npc_realm = req.db.people.get(req.npc_id).map_or(0, |p| p.realm_index);
    let w_r =
        crate::events::effects_items::lookup_budget(None, npc_realm, "linh_thach_max").max(80.0);
    let from = holder_for(req.db, req.npc_id);
    let avail = req.db.ledger.balance(&from).max(0.0);
    let cap = (w_r * loan_share).floor().min(avail).max(0.0);
    let requested = parsed_amt
        .or_else(|| eff.get("amount").and_then(DataVal::as_f64))
        .unwrap_or(cap);
    if requested.min(cap).max(0.0) <= 0.0 {
        return Some("no_loan_capacity");
    }
    None
}

fn has_active_tie_debt(
    db: &WorldDb,
    actor_id: PersonId,
    npc_id: PersonId,
    abs_season: i64,
) -> bool {
    let a_str = actor_id.to_string();
    let cfg = sim_world::ties::TiesConfig::default();
    db.tie_by_pair(actor_id, npc_id)
        .and_then(|tid| db.ties.get(tid))
        .is_some_and(|t| {
            t.debt.as_ref().is_some_and(|d| {
                d.get("debtor").and_then(Value::as_str) == Some(a_str.as_str())
                    && sim_world::ties::debt_s(&cfg, t, abs_season) > 0
            })
        })
}

/// Default realm-scaled stipend table from `assets/data/economy.json["money"]["stipend"]`.
const DEFAULT_STIPEND_BY_REALM: [f64; 5] = [3.0, 20.0, 50.0, 325.0, 2500.0];

/// Computes sworn-sibling favour repayment cost `ceil(stipend[sibling_realm] * favour_cost_mult)`
/// matching oracle `ties.gd:1276-1279` & `interaction_service.gd:1906-1928` (`RC4B-P1-12`).
pub(super) fn favour_repay_cost(npc_realm: i64) -> f64 {
    let idx = npc_realm.max(0) as usize;
    let cached = crate::data_cache::get_cached_story_data();
    let stipend = cached
        .as_deref()
        .and_then(|c| c.facts.rules.economy.sections.get("money"))
        .and_then(|m| m.get("stipend"))
        .and_then(DataVal::as_list)
        .and_then(|list| {
            (!list.is_empty())
                .then(|| list[idx.min(list.len().saturating_sub(1))].as_f64())
                .flatten()
        })
        .unwrap_or(DEFAULT_STIPEND_BY_REALM[idx.min(DEFAULT_STIPEND_BY_REALM.len() - 1)]);
    let mult = cached
        .as_deref()
        .and_then(|c| {
            c.facts
                .rules
                .npc_relationships
                .config
                .get("favour_cost_mult")
        })
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    (stipend * mult).ceil().max(1.0)
}

fn has_owed_favour_pin(db: &WorldDb, actor_id: PersonId, npc_id: PersonId) -> bool {
    let a_str = actor_id.to_string();
    db.tie_by_pair(actor_id, npc_id)
        .and_then(|tid| db.ties.get(tid))
        .is_some_and(|t| {
            t.pin
                .as_ref()
                .and_then(Value::as_object)
                .and_then(|pin| pin.get("favour"))
                .and_then(Value::as_str)
                .is_some_and(|f| f == a_str)
                || t.favour
                    .as_ref()
                    .and_then(Value::as_str)
                    .is_some_and(|f| f == a_str)
        })
}

pub(super) fn check_loan_repay_precond(req: &VerbExecReq<'_>) -> Option<&'static str> {
    let a_str = req.actor_id.to_string();
    let n_str = req.npc_id.to_string();
    let mut owed = None;
    if let Some(items) = req
        .db
        .world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
    {
        for l in items {
            let st = l.get("status").and_then(Value::as_str).unwrap_or("");
            let deb = l
                .get("debtor_id")
                .or_else(|| l.get("borrower_id"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let len = l.get("lender_id").and_then(Value::as_str).unwrap_or("");
            if matches!(st, "open" | "overdue") && deb == a_str && len == n_str {
                owed = Some(l.get("amount").and_then(Value::as_f64).unwrap_or(0.0));
                break;
            }
        }
    }
    let Some(amt) = owed else {
        // Check non-decayed tie debt (`RC6-04-P2-25`) OR sworn-sibling `pin["favour"]` (`RC4B-P1-12`).
        let tie_debt_owed = has_active_tie_debt(req.db, req.actor_id, req.npc_id, req.abs_season);
        if tie_debt_owed {
            return None;
        }
        let favour_owed = has_owed_favour_pin(req.db, req.actor_id, req.npc_id);
        if !favour_owed {
            return Some("no_open_obligation");
        }
        let npc_realm = req.db.people.get(req.npc_id).map_or(0, |p| p.realm_index);
        let fcost = favour_repay_cost(npc_realm);
        let from = holder_for(req.db, req.actor_id);
        if req.db.ledger.balance(&from) + 1e-9 < fcost {
            return Some("insufficient_stones");
        }
        return None;
    };
    let from = holder_for(req.db, req.actor_id);
    if amt <= 0.0 || req.db.ledger.balance(&from) + 1e-9 < amt {
        return Some("insufficient_stones");
    }
    None
}

pub(super) fn apply_loan_issue(
    req: &mut VerbExecReq<'_>,
    eff: &DataVal,
    etype: &str,
    moved: &mut f64,
) -> Option<&'static str> {
    let a_str = req.actor_id.to_string();
    let n_str = req.npc_id.to_string();
    if let Some(err) = check_loan_issue_precond(req, eff) {
        return Some(err);
    }
    let parsed_amt = match parse_positive_amount_param(req.param, Some("loan")) {
        Ok(v) => v,
        Err(e) => return Some(e),
    };
    let loan_share = req
        .interactions
        .knobs
        .get("loan_share")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.50);
    let npc_realm = req.db.people.get(req.npc_id).map_or(0, |p| p.realm_index);
    let w_r =
        crate::events::effects_items::lookup_budget(None, npc_realm, "linh_thach_max").max(80.0);
    let from = holder_for(req.db, req.npc_id);
    let to = holder_for(req.db, req.actor_id);
    let avail = req.db.ledger.balance(&from).max(0.0);
    let cap = (w_r * loan_share).floor().min(avail).max(0.0);
    let requested = parsed_amt
        .or_else(|| eff.get("amount").and_then(DataVal::as_f64))
        .unwrap_or(cap);
    let amt = requested.min(cap).max(0.0);
    let term = req
        .interactions
        .knobs
        .get("loan_term")
        .and_then(DataVal::as_i64)
        .unwrap_or(8)
        .max(1);
    let Ok(paid) =
        req.db
            .ledger
            .transfer(&from, &to, amt, &MoneyCause::Moved("npc_loan".to_owned()))
    else {
        return Some("transfer_failed");
    };
    if paid > 0.0 {
        *moved += paid;
        enqueue_story_tie_op(
            req.db,
            "debt",
            req.actor_id,
            req.npc_id,
            (paid / 10.0).round().max(1.0) as i64,
            req.abs_season,
            etype,
        );
        let mut loans = req
            .db
            .world
            .extras
            .get("w_loans")
            .cloned()
            .unwrap_or_default();
        let next_lid = loans
            .get("next_id")
            .and_then(Value::as_u64)
            .unwrap_or_else(|| {
                loans
                    .get("items")
                    .and_then(Value::as_array)
                    .map_or(1, |a| a.len() as u64 + 1)
            });
        let mut items = loans
            .get("items")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        items.push(json!({
            "id": format!("loan_{next_lid}"),
            "debtor_id": a_str,
            "borrower_id": a_str,
            "lender_id": n_str,
            "amount": paid,
            "taken_season": req.abs_season,
            "due_season": req.abs_season + term,
            "status": "open",
            "follow_up_scheduled": false,
        }));
        loans.insert("next_id".to_owned(), json!(next_lid + 1));
        loans.insert("items".to_owned(), Value::Array(items));
        req.db.world.extras.insert("w_loans".to_owned(), loans);
        refresh_lender_loan_flags(req.db, req.npc_id);
    }
    None
}

pub(super) fn apply_loan_repay(
    req: &mut VerbExecReq<'_>,
    delta_att: &mut i64,
    moved: &mut f64,
) -> Option<&'static str> {
    let a_str = req.actor_id.to_string();
    let n_str = req.npc_id.to_string();
    let mut loan_idx = None;
    let mut loan_id = String::new();
    let mut owed = 0.0;
    let mut taken_s = req.abs_season;
    let mut due_s = req.abs_season;
    if let Some(items) = req
        .db
        .world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
    {
        for (i, l) in items.iter().enumerate() {
            let st = l.get("status").and_then(Value::as_str).unwrap_or("");
            let deb = l
                .get("debtor_id")
                .or_else(|| l.get("borrower_id"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let len = l.get("lender_id").and_then(Value::as_str).unwrap_or("");
            if matches!(st, "open" | "overdue") && deb == a_str && len == n_str {
                loan_idx = Some(i);
                loan_id = l.get("id").and_then(Value::as_str).unwrap_or("").to_owned();
                owed = l.get("amount").and_then(Value::as_f64).unwrap_or(0.0);
                taken_s = l
                    .get("taken_season")
                    .and_then(Value::as_i64)
                    .unwrap_or(req.abs_season);
                due_s = l
                    .get("due_season")
                    .and_then(Value::as_i64)
                    .unwrap_or(req.abs_season);
                break;
            }
        }
    }
    let Some(idx) = loan_idx else {
        // Synchronously clear active tie gratitude debt to prevent same-season `repay` spam (`RC15-4B-P2-05`).
        if has_active_tie_debt(req.db, req.actor_id, req.npc_id, req.abs_season) {
            sim_world::ties::ties_pin::end_part(
                req.db,
                req.actor_id,
                req.npc_id,
                "debt",
                "repaid",
                req.abs_season,
            );
            if let Some(tid) = req.db.tie_by_pair(req.actor_id, req.npc_id)
                && let Some(tie) = req.db.ties.get_mut(tid)
            {
                tie.debt = None;
            }
            return None;
        }
        // Sworn-sibling `favour` repayment: charge realm-scaled `fcost` via MoneyLedger (`"favour_repay"`),
        // clear `favour` synchronously, and grant ZERO unauthored attitude / `soft_friend` bonuses (`RC4B-P1-12`).
        if has_owed_favour_pin(req.db, req.actor_id, req.npc_id) {
            let npc_realm = req.db.people.get(req.npc_id).map_or(0, |p| p.realm_index);
            let fcost = favour_repay_cost(npc_realm);
            let from = holder_for(req.db, req.actor_id);
            if req.db.ledger.balance(&from) + 1e-9 < fcost {
                return Some("insufficient_stones");
            }
            let Ok(paid) =
                req.db
                    .ledger
                    .burn(&from, fcost, &MoneyCause::Custom("favour_repay".to_owned()))
            else {
                return Some("transfer_failed");
            };
            if paid + 1e-9 < fcost {
                return Some("insufficient_stones");
            }
            *moved += paid;
            if let Some(tid) = req.db.tie_by_pair(req.actor_id, req.npc_id)
                && let Some(tie) = req.db.ties.get_mut(tid)
            {
                if let Some(pin) = tie.pin.as_mut().and_then(Value::as_object_mut) {
                    pin.remove("favour");
                }
                if tie.favour.as_ref().and_then(Value::as_str) == Some(a_str.as_str()) {
                    tie.favour = None;
                }
                if tie.extras.get("favour").and_then(Value::as_str) == Some(a_str.as_str()) {
                    tie.extras.shift_remove("favour");
                }
            }
            return None;
        }
        return Some("no_open_obligation");
    };
    let from = holder_for(req.db, req.actor_id);
    let to = holder_for(req.db, req.npc_id);
    if owed <= 0.0 || req.db.ledger.balance(&from) + 1e-9 < owed {
        return Some("insufficient_stones");
    }
    let Ok(paid) = req.db.ledger.transfer(
        &from,
        &to,
        owed,
        &MoneyCause::Moved("loan_repay".to_owned()),
    ) else {
        return Some("transfer_failed");
    };
    if paid + 1e-9 < owed {
        return Some("insufficient_stones");
    }
    *moved += paid;
    if let Some(items) = req
        .db
        .world
        .extras
        .get_mut("w_loans")
        .and_then(|m| m.get_mut("items"))
        .and_then(Value::as_array_mut)
        && let Some(obj) = items.get_mut(idx).and_then(Value::as_object_mut)
    {
        obj.insert("status".to_owned(), Value::String("repaid".to_owned()));
    }
    cancel_loan_followups(req.db, &loan_id, &a_str, &n_str);
    refresh_lender_loan_flags(req.db, req.npc_id);
    sim_world::ties::enqueue_tie_op(
        req.db,
        "repay",
        req.actor_id,
        req.npc_id,
        json!({ "debtor": a_str, "creditor": n_str }),
    );
    let cd_until = req
        .db
        .people
        .get(req.npc_id)
        .and_then(|p| p.extras.get("loan_repay_att_cd"))
        .and_then(Value::as_i64)
        .unwrap_or(-999_999);
    if req.abs_season < due_s && req.abs_season - taken_s >= 1 && req.abs_season >= cd_until {
        let bonus = req
            .interactions
            .knobs
            .get("loan_early_repay_att")
            .and_then(DataVal::as_i64)
            .unwrap_or(5);
        *delta_att += bonus;
        if let Some(p) = req.db.people.get_mut(req.npc_id) {
            p.extras
                .insert("loan_repay_att_cd".to_owned(), json!(req.abs_season + 4));
        }
    }
    None
}

pub(super) struct OverdueLoanEvent {
    pub debtor: String,
    pub lender: String,
    pub loan_id: String,
    pub amt: f64,
    pub fu_done: bool,
}

pub(super) fn emit_overdue_loan_followup_and_event(
    db: &mut WorldDb,
    ev: OverdueLoanEvent,
    ctx: &mut sim_world::tick_ctx::TickCtx,
    event_ids: &mut Vec<sim_core::EventId>,
) {
    let OverdueLoanEvent {
        debtor,
        lender,
        loan_id,
        amt,
        fu_done,
    } = ev;
    if !fu_done {
        let fu_id = if loan_id.is_empty() {
            format!("loan_collection_{lender}_{}", ctx.abs_season)
        } else {
            format!("loan_collection_{loan_id}")
        };
        let mut extras = sim_core::OrdMap::new();
        extras.insert("loan_id".to_owned(), Value::String(loan_id.clone()));
        extras.insert("other_id".to_owned(), Value::String(lender.clone()));
        db.event_store.set_followup(sim_data::EventFollowupRecord {
            id: fu_id,
            event_id: "loan_collection".to_owned(),
            root_id: debtor.clone(),
            scheduled_at: ctx.abs_season,
            due_season: ctx.abs_season,
            scopes: json!({ "root": debtor, "other": lender, "loan_id": loan_id, "amount": amt }),
            extras,
            ..sim_data::EventFollowupRecord::default()
        });
    }
    let d_name = debtor
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id))
        .map_or_else(|| debtor.clone(), |p| p.name.clone());
    let l_name = lender
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id))
        .map_or_else(|| lender.clone(), |p| p.name.clone());
    if let Some(eid) = sim_core::EventId::from_u32(db.alloc_id("events")) {
        let text_en = format!(
            "{d_name}'s loan of {:.0} spirit stones from {l_name} is overdue.",
            amt
        );
        let text_vi = format!(
            "Khoản nợ {:.0} linh thạch của {d_name} với {l_name} đã quá hạn.",
            amt
        );
        let mut tp = sim_core::OrdMap::new();
        tp.insert("vi".to_owned(), Value::String(text_vi));
        tp.insert("en".to_owned(), Value::String(text_en.clone()));
        db.upsert_event(
            eid,
            sim_data::EventRecord {
                id: eid.to_string(),
                year: i64::from(ctx.year),
                season: i64::from(ctx.season),
                event_type: Some("loan_overdue".to_owned()),
                text: text_en.clone(),
                text_params: Some(tp),
                people: vec![Value::String(debtor.clone()), Value::String(lender.clone())],
                data: Some(json!({ "loan_id": loan_id, "amount": amt })),
                ..sim_data::EventRecord::default()
            },
        );
        event_ids.push(eid);
        ctx.news.push(sim_world::tick_ctx::NewsEntry {
            category: "interaction".to_owned(),
            text_markup: text_en,
            entity_ids: vec![debtor, lender],
        });
    }
}
