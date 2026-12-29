//! Mercy choice resolution (`spare`, `rob`, `execute`) and destiny perk commitment.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::PersonId;
use sim_data::EventFlagRecord;
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::demographics::{DeathRequest, npc_death};
use sim_world::memories::record_memory;

use crate::data_cache::enqueue_story_tie_op;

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
    /// Stones spent (on `"spare"`) or seized (on `"rob"`) via `MoneyLedger`.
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
        // Conserve stones by routing mercy payments to a LIVING counterparty NPC or local market
        // pool (`RC4A-P0-01`), burning only when neither a live counterparty nor any market exists.
        let payee = offer
            .npc_id
            .parse::<PersonId>()
            .ok()
            .filter(|&np| np != root_pid)
            .and_then(|np| crate::events::effects_world::resolve_live_person_holder(db, np))
            .or_else(|| {
                let place_id = db
                    .people
                    .get(root_pid)
                    .and_then(|p| p.location_id.as_deref())
                    .unwrap_or("");
                crate::events::effects_world::resolve_default_market_pool(db, place_id)
                    .map(Holder::Pool)
            });
        if let Some(to) = payee
            && to != holder
            && let Ok(spent) = db.ledger.transfer(
                &holder,
                &to,
                offer.cost_stones,
                &MoneyCause::Moved("mercy_cost".to_owned()),
            )
        {
            paid = spent;
        } else {
            let cause = MoneyCause::Custom("mercy_cost".to_owned());
            if let Ok(spent) = db.ledger.burn(&holder, offer.cost_stones, &cause) {
                paid = spent;
            }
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

/// Applies one of the three distinct mercy outcomes (`"spare"`, `"rob"`, `"execute"`),
/// rejecting unknown actions cleanly without modifying world state.
pub fn apply_mercy_action(
    db: &mut WorldDb,
    offer: &MercyChoice,
    action: &str,
    year: i32,
    season: u32,
    abs_season: i64,
) -> (MercyOutcome, String) {
    if !matches!(action, "spare" | "rob" | "execute") {
        return (
            MercyOutcome {
                ok: false,
                granted: false,
                paid: 0.0,
                reason: "unknown_mercy_action".to_owned(),
            },
            format!("unknown mercy action '{action}'"),
        );
    }
    let target_alive = offer
        .npc_id
        .parse::<PersonId>()
        .ok()
        .and_then(|np| db.people.get(np))
        .is_some_and(|p| p.alive);
    if !target_alive {
        return (
            MercyOutcome {
                ok: false,
                granted: false,
                paid: 0.0,
                reason: "target_dead".to_owned(),
            },
            "target_dead".to_owned(),
        );
    }
    let mut out = choose_mercy(db, offer, action == "spare", abs_season);
    if !out.ok {
        return (out.clone(), out.reason);
    }
    let root_pid = offer.root_id.parse::<PersonId>().ok();
    let npc_pid = offer.npc_id.parse::<PersonId>().ok();
    let npc_name = npc_pid
        .and_then(|np| db.people.get(np))
        .map(|p| p.name.trim())
        .filter(|s| !s.is_empty())
        .unwrap_or("the defeated cultivator")
        .to_owned();
    let msg = match action {
        "spare" => {
            if let Some(np) = npc_pid {
                db.event_store.set_flag(EventFlagRecord {
                    id: format!("flag:{np}|spared_by"),
                    kind: "flag".to_owned(),
                    scope_id: np.to_string(),
                    name: "spared_by".to_owned(),
                    value: Value::String(offer.root_id.clone()),
                    expires_season: Some(-1),
                    ..EventFlagRecord::default()
                });
                if let Some(p) = db.people.get_mut(np) {
                    let cur = crate::events::conditions_custom::attitude_of(p);
                    p.attitude = Some(Value::Number((cur + 15).clamp(-100, 100).into()));
                    let mut flags = p
                        .interaction_flags
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    flags.insert("spared_by".to_owned(), Value::String(offer.root_id.clone()));
                    p.interaction_flags = Some(Value::Object(flags));
                }
            }
            if let Some(rp) = root_pid
                && let Some(p) = db.people.get_mut(rp)
            {
                let cur = p
                    .extras
                    .get("merit")
                    .and_then(Value::as_f64)
                    .filter(|v| v.is_finite() && *v >= 0.0)
                    .unwrap_or(0.0);
                p.extras.insert("merit".to_owned(), json!(cur + 15.0));
                let life = p
                    .extras
                    .get("merit_lifetime")
                    .and_then(Value::as_f64)
                    .filter(|v| v.is_finite() && *v >= 0.0)
                    .unwrap_or(0.0)
                    .max(cur);
                p.extras
                    .insert("merit_lifetime".to_owned(), json!(life + 15.0));
            }
            if out.paid > 0.0 {
                format!("Spared {npc_name} (+{:.0} Spirit Stones).", out.paid)
            } else {
                format!("Spared {npc_name}.")
            }
        }
        "rob" => {
            let mut seized = 0.0;
            if let (Some(rp), Some(np)) = (root_pid, npc_pid) {
                if let (Some(from), Some(to)) = (
                    crate::events::effects_world::resolve_live_person_holder(db, np),
                    crate::events::effects_world::resolve_live_person_holder(db, rp),
                ) {
                    let take = (db.ledger.balance(&from) * 0.4).floor().max(0.0);
                    if take > 0.0
                        && from != to
                        && let Ok(p) = db.ledger.transfer(
                            &from,
                            &to,
                            take,
                            &MoneyCause::Moved("mercy_rob".to_owned()),
                        )
                    {
                        seized = p;
                    }
                }
                if let Some(p) = db.people.get_mut(np) {
                    let cur = crate::events::conditions_custom::attitude_of(p);
                    p.attitude = Some(Value::Number((cur - 25).clamp(-100, 100).into()));
                }
                enqueue_story_tie_op(db, "soft_enmity", np, rp, 40, abs_season, "mercy_rob");
                record_memory(
                    db,
                    rp,
                    json!({ "yr": year, "kind": "mercy_rob", "other_id": offer.npc_id, "stones": seized }),
                );
            }
            out.paid = seized;
            if seized > 0.0 {
                format!("Robbed {npc_name} (+{seized:.0} Spirit Stones).")
            } else {
                format!("Searched {npc_name}, but found no Spirit Stones.")
            }
        }
        _ => {
            if let (Some(rp), Some(np)) = (root_pid, npc_pid) {
                let victim_unjust = db.people.get(np).is_some_and(|p| {
                    let has_demon = |s: &str| s.to_ascii_lowercase().contains("demon");
                    let is_demonic = p.npc_traits.as_ref().is_some_and(|nt| {
                        nt.personality
                            .iter()
                            .chain(nt.fate.iter())
                            .chain(nt.path.iter())
                            .chain(nt.health.iter())
                            .any(|s| has_demon(s))
                            || [
                                nt.calling.as_deref(),
                                nt.upbringing.as_deref(),
                                nt.lifestyle.as_deref(),
                            ]
                            .into_iter()
                            .flatten()
                            .any(has_demon)
                            || nt.gained.iter().any(|g| has_demon(&g.id))
                            || nt.talent.iter().any(|t| has_demon(&t.id))
                    });
                    let mem_kills = p
                        .memories
                        .iter()
                        .filter(|m| {
                            let kind = m.get("kind").and_then(Value::as_str);
                            kind == Some("mercy_execute")
                                || (kind == Some("duel_win")
                                    && m.get("lethal").and_then(Value::as_bool) == Some(true))
                        })
                        .count() as f64;
                    let kills = p
                        .extras
                        .get("kill_count")
                        .and_then(Value::as_f64)
                        .filter(|v| v.is_finite() && *v >= 0.0)
                        .unwrap_or(0.0)
                        .max(mem_kills);
                    !is_demonic && kills < 1.0
                });
                if db.people.get(np).is_some_and(|p| p.alive && !p.is_player) {
                    let _ = npc_death(
                        db,
                        &DeathRequest {
                            person_id: np,
                            year,
                            season,
                            cause: "mercy_execute",
                            cause_key: "mercy_execute",
                            killer: Some(rp),
                            heir: None,
                            next_player_id: None,
                        },
                    );
                }
                if victim_unjust && let Some(p) = db.people.get_mut(rp) {
                    let cur = p
                        .extras
                        .get("merit")
                        .and_then(Value::as_f64)
                        .filter(|v| v.is_finite() && *v >= 0.0)
                        .unwrap_or(0.0);
                    p.extras
                        .insert("merit".to_owned(), json!((cur - 20.0).max(0.0)));
                }
                let _ =
                    crate::events::resolver_checks::apply_event_tam_ma(db, None, rp, 8.0, false);
                record_memory(
                    db,
                    rp,
                    json!({ "yr": year, "kind": "mercy_execute", "other_id": offer.npc_id }),
                );
            }
            format!("Executed {npc_name}.")
        }
    };
    (out, msg)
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

fn holder_for_person(db: &WorldDb, pid: PersonId) -> Holder {
    if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    }
}
