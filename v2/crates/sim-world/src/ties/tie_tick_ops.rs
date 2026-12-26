//! Betrayal, debt repayment, and Pass 4/5 soft/debt handlers extracted from `ties/tie_tick.rs`.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId};
use sim_state::WorldDb;

use super::TieOp;
use crate::ties::ties_ops::{self, SoftWrite, TiesConfig};
use crate::ties::ties_pin;

pub(super) struct BetrayalReq<'a> {
    pub(super) betrayed: PersonId,
    pub(super) betrayer: PersonId,
    pub(super) delta_enmity: Option<i64>,
    pub(super) cause: &'a Value,
    pub(super) season: i64,
}

pub(super) fn apply_betrayal(
    db: &mut WorldDb,
    cfg: &TiesConfig,
    req: BetrayalReq<'_>,
    touched: &mut OrdMap<PersonId, ()>,
) {
    let (betrayed, betrayer, season) = (req.betrayed, req.betrayer, req.season);
    touched.insert(betrayed, ());
    touched.insert(betrayer, ());
    // CRITICAL (Mutation Bug #9, commit 5e225e476):
    // Betrayal MUST sever active `ket_nghia`, `dao_lu`, and `su_do` bonds on BOTH endpoints,
    // recording victim betrayal memory/ledger strictly on `betrayed` (`RC6-03-P2-29`).
    if let Some(tid) = db.tie_by_pair(betrayed, betrayer)
        && let Some(mut rec) = db.ties.get(tid).cloned()
    {
        if let Some(Value::Object(mut pin)) = rec.pin.take() {
            for k in ["ket_nghia", "dao_lu", "su_do"] {
                if pin.remove(k).is_some() {
                    ties_pin::end_part_with_betrayer(db, betrayed, betrayer, k, season);
                }
            }
            if !pin.is_empty() {
                rec.pin = Some(Value::Object(pin));
            }
        }
        rec.favour = None;
        db.upsert_tie(tid, rec);
    }
    let betrayed_s = betrayed.to_string();
    let betrayer_s = betrayer.to_string();
    if let Some(p) = db.people.get_mut(betrayed)
        && p.spouse_id.as_deref() == Some(betrayer_s.as_str())
    {
        p.spouse_id = None;
        p.marital_status = Some("single".to_owned());
        p.extras.shift_remove("co_residing_with");
        p.extras.shift_remove("co_residing");
    }
    if let Some(p) = db.people.get_mut(betrayer)
        && p.spouse_id.as_deref() == Some(betrayed_s.as_str())
    {
        p.spouse_id = None;
        p.marital_status = Some("single".to_owned());
        p.extras.shift_remove("co_residing_with");
        p.extras.shift_remove("co_residing");
    }
    let delta = req.delta_enmity.unwrap_or(cfg.delta_betrayal_enmity);
    ties_ops::write_soft(
        cfg,
        db,
        &SoftWrite {
            holder: betrayed,
            other: betrayer,
            kind: "enmity".to_owned(),
            delta_units: delta,
            season,
            outside_cap: false,
            deed: true,
            floor: false,
            cause: req.cause.clone(),
        },
    );
}

pub(super) fn apply_repay(
    db: &mut WorldDb,
    cfg: &TiesConfig,
    debtor: PersonId,
    creditor: PersonId,
    season: i64,
    touched: &mut OrdMap<PersonId, ()>,
) {
    let Some(tid) = db.tie_by_pair(debtor, creditor) else {
        return;
    };
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return;
    };
    if ties_ops::debt_s(cfg, &rec, season) <= 0 {
        return;
    }
    let debtor_s = debtor.to_string();
    if let Some(stored_debtor) = rec
        .debt
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|d| d.get("debtor"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        && stored_debtor != debtor_s
    {
        return;
    }
    rec.debt = None;
    rec.outside_cap = None;
    ties_pin::end_part(db, debtor, creditor, "debt", "repaid", season);
    let _ = crate::bilingual::log_bilingual(
        db,
        crate::bilingual::BilingualEvent {
            year: season / 4,
            season: season.rem_euclid(4),
            event_type: "tie_end".to_owned(),
            en: format!("{debtor} repaid a debt of gratitude to {creditor}."),
            vi: format!("{debtor} đã trả xong ân tình cho {creditor}."),
            people: vec![debtor.to_string(), creditor.to_string()],
            data: serde_json::json!({
                "part": "debt",
                "reason": "repaid",
                "news": "debt_repaid",
            })
            .as_object()
            .cloned()
            .unwrap_or_default(),
            news: false,
            ..crate::bilingual::BilingualEvent::default()
        },
    );
    // Match `tie_tick.gd:263`: treat `None` AND empty JSON object `Some({})` as empty soft (`RC6-03-P2-29`).
    let is_friend_or_empty = rec
        .soft
        .as_ref()
        .and_then(Value::as_object)
        .is_none_or(|s| s.is_empty() || s.get("kind").and_then(Value::as_str) == Some("friend"));
    if is_friend_or_empty {
        let cur = ties_ops::soft_s(cfg, &rec, debtor, season);
        let next_s = cur.max(100 * cfg.delta_repay_friend);
        rec.soft = Some(json!({
            "kind": "friend", "s": next_s, "set": season, "cause": {"kind": "repaid"},
        }));
    }
    db.upsert_tie(tid, rec);
    touched.insert(debtor, ());
    touched.insert(creditor, ());
}

pub(super) fn op_names_dead(op: &TieOp, dead: &OrdMap<PersonId, TieOp>) -> bool {
    match op {
        TieOp::Death { dead: d, .. } => dead.contains_key(d),
        TieOp::Betrayal {
            betrayed, betrayer, ..
        } => dead.contains_key(betrayed) || dead.contains_key(betrayer),
        TieOp::End { a, b, .. } | TieOp::Pinned { a, b, .. } => {
            dead.contains_key(a) || dead.contains_key(b)
        }
        TieOp::Repay { debtor, creditor }
        | TieOp::Debt {
            debtor, creditor, ..
        } => dead.contains_key(debtor) || dead.contains_key(creditor),
        TieOp::Notability { pid } => dead.contains_key(pid),
        TieOp::Soft { holder, other, .. } => dead.contains_key(holder) || dead.contains_key(other),
    }
}

pub(super) fn part_exists(cfg: &TiesConfig, db: &WorldDb, op: &TieOp, season: i64) -> bool {
    match op {
        TieOp::Debt {
            debtor, creditor, ..
        } => db
            .tie_by_pair(*debtor, *creditor)
            .and_then(|tid| db.ties.get(tid))
            .is_some_and(|r| ties_ops::debt_s(cfg, r, season) > 0),
        TieOp::Soft {
            holder, other, sk, ..
        } => db
            .tie_by_pair(*holder, *other)
            .and_then(|tid| db.ties.get(tid))
            .is_some_and(|r| {
                r.soft
                    .as_ref()
                    .and_then(Value::as_object)
                    .and_then(|s| s.get("kind"))
                    .and_then(Value::as_str)
                    == Some(sk.as_str())
                    && ties_ops::soft_s(cfg, r, *holder, season) > 0
            }),
        _ => false,
    }
}

pub(super) fn apply_soft_or_debt(
    cfg: &TiesConfig,
    db: &mut WorldDb,
    op: &TieOp,
    season: i64,
    touched: &mut OrdMap<PersonId, ()>,
) {
    match op {
        TieOp::Soft {
            holder,
            other,
            sk,
            delta,
            deed,
            floor,
            outside_cap,
            cause,
        } => {
            ties_ops::write_soft(
                cfg,
                db,
                &SoftWrite {
                    holder: *holder,
                    other: *other,
                    kind: sk.clone(),
                    delta_units: *delta,
                    season,
                    outside_cap: *outside_cap,
                    deed: *deed,
                    floor: *floor,
                    cause: cause.clone(),
                },
            );
            touched.insert(*holder, ());
            touched.insert(*other, ());
        }
        TieOp::Debt {
            debtor,
            creditor,
            delta,
            cause,
        } => {
            ties_ops::write_debt(cfg, db, *debtor, *creditor, *delta, season, cause.clone());
            touched.insert(*debtor, ());
            touched.insert(*creditor, ());
        }
        _ => {}
    }
}
