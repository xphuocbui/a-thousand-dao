//! Full 36-verb interaction engine driven by `npc_interactions.json` and `npc_dialogue_lines.json`.

use serde_json::{Value, json};
use sim_core::PersonId;
use sim_data::{
    DataVal, EventFlagRecord, GameData, InteractionVerbDef, NpcDialogueLinesDef,
    NpcInteractionsDef, PersonRecord,
};
use sim_rules::interaction_rules::{band_rank, shares_su_do_relation};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::{memories::record_memory, ties::enqueue_tie_op};

use crate::interaction::dialogue_voice::{
    BilingualLineInput, npc_attitude_band, select_dialogue_line_bilingual,
};
use crate::interaction::service::InteractionOutcome;

/// Normalizes external verb aliases onto canonical `npc_interactions.json` verb IDs (`36` verbs).
#[must_use]
pub fn canonical_verb_id(raw: &str) -> &str {
    match raw.trim().to_ascii_lowercase().as_str() {
        "talk" | "chat" => "greet",
        "ask_news" => "news",
        "inspect" | "inspect_relation" => "about",
        "sworn" | "propose_sworn_bond" => "brotherhood",
        "propose_dao_lu" => "dao_lu",
        "request_spar" => "spar",
        "ask_work" => "work",
        other => {
            // Return the original trimmed slice when it already matches a canonical verb ID.
            let _ = other;
            raw.trim()
        }
    }
}

/// Request context for executing any of the `36` authored verbs from `npc_interactions.json`.
pub struct VerbExecReq<'a> {
    pub db: &'a mut WorldDb,
    pub interactions: &'a NpcInteractionsDef,
    pub dialogue: &'a NpcDialogueLinesDef,
    pub actor_id: PersonId,
    pub npc_id: PersonId,
    pub verb_id: &'a str,
    pub param: Option<&'a str>,
    pub year: i32,
    pub season: u32,
    pub abs_season: i64,
    pub locale: &'a str,
}

/// Metadata parameters for [`interact_npc_with_gd`].
#[derive(Debug, Clone, Copy)]
pub struct InteractMeta<'a> {
    /// Optional verb parameter (e.g. gift stone amount or note).
    pub param: Option<&'a str>,
    /// Current calendar year.
    pub year: i32,
    /// Current season index (`0..=3`).
    pub season: u32,
    /// Current absolute season (`year * 4 + season`).
    pub abs_season: i64,
    /// Active locale code (`"vi"` or `"en"`).
    pub locale: &'a str,
}

/// Convenience entry point accepting `&GameData` directly.
pub fn interact_npc_with_gd(
    db: &mut WorldDb,
    gd: &GameData,
    actor_id: PersonId,
    npc_id: PersonId,
    verb_id: &str,
    meta: &InteractMeta<'_>,
) -> InteractionOutcome {
    exec_verb_from_data(&mut VerbExecReq {
        db,
        interactions: &gd.npc_interactions,
        dialogue: &gd.npc_dialogue_lines,
        actor_id,
        npc_id,
        verb_id,
        param: meta.param,
        year: meta.year,
        season: meta.season,
        abs_season: meta.abs_season,
        locale: meta.locale,
    })
}

/// Executes any of the `36` verbs defined in `npc_interactions.json` with requirement checks,
/// cooldowns, ledger-safe transfers, tie/flag mutations, and genuine bilingual dialogue prose.
pub fn exec_verb_from_data(req: &mut VerbExecReq<'_>) -> InteractionOutcome {
    if req.actor_id == req.npc_id {
        return refuse("self_interaction");
    }
    let cid = canonical_verb_id(req.verb_id).to_owned();
    let Some(vdef) = req.interactions.verbs.get_by_key(&cid).cloned() else {
        return refuse("unknown_verb");
    };

    let (actor_snap, npc_snap) = match (
        req.db.people.get(req.actor_id).cloned(),
        req.db.people.get(req.npc_id).cloned(),
    ) {
        (Some(a), Some(n)) => (a, n),
        _ => return refuse("person_not_found"),
    };
    if !actor_snap.alive || !npc_snap.alive {
        return refuse("actor_dead");
    }
    let first_meeting = !npc_snap.met_player.unwrap_or(false);
    let cur_att = npc_snap
        .attitude
        .as_ref()
        .and_then(Value::as_i64)
        .unwrap_or(0);

    // 1. Check per-verb cooldown stored on `event_store`.
    let cd_flag = format!("verb_cd_{}_{cid}", req.npc_id);
    let cd_key = format!("flag:{}|{cd_flag}", req.actor_id);
    if vdef.cooldown > 0
        && let Some(rec) = req.db.event_store.get_flag(&cd_key)
        && rec.expires_season.is_some_and(|exp| exp > req.abs_season)
    {
        return refuse("verb_on_cooldown");
    }

    // 2. Check authored requirements (`met`, `band_min`, `not_hostile`, `romance_eligible`, etc.).
    let bond_ties = collect_pair_ties(req.db, req.actor_id, req.npc_id);
    if let Some(fail_code) =
        check_requirements(req.db, &actor_snap, &npc_snap, cur_att, &bond_ties, &vdef)
    {
        return refuse(fail_code);
    }

    // 3. Acceptance gate (`always_accept` or attitude-scaled acceptance check).
    let band = npc_attitude_band(cur_att);
    let accept_score = if vdef.always_accept {
        100.0
    } else {
        (cur_att as f64) + vdef.b_v + vdef.sub_b_v
    };
    let accepted = vdef.always_accept || accept_score >= -5.0;
    let result_key = if first_meeting && cid == "greet" {
        "first_meeting"
    } else if accepted {
        "accept"
    } else {
        "refuse"
    };

    // 4. Execute authored accept_effects / refuse_effects strictly via MoneyLedger & WorldDb.
    let effects = if accepted {
        &vdef.accept_effects
    } else {
        &vdef.refuse_effects
    };
    let mut delta_att = 0_i64;
    let mut moved = 0.0_f64;
    let mut eff_ctx = EffCtx {
        vdef: &vdef,
        actor: &actor_snap,
        npc: &npc_snap,
        delta_att: &mut delta_att,
        moved: &mut moved,
    };
    for eff in effects {
        let Some(etype) = eff.get("type").and_then(DataVal::as_str) else {
            continue;
        };
        apply_interaction_effect(req, etype, eff, &mut eff_ctx);
    }

    // Apply default rapport gain on gentle accepted social verbs when formula emitted 0.
    if accepted
        && delta_att == 0
        && vdef.group == "social"
        && npc_snap.last_talk_season != Some(req.abs_season)
    {
        delta_att = 2;
    }

    let new_att = (cur_att + delta_att).clamp(-100, 100);
    if let Some(npc_mut) = req.db.people.get_mut(req.npc_id) {
        npc_mut.attitude = Some(Value::Number(new_att.into()));
        npc_mut.last_talk_season = Some(req.abs_season);
        npc_mut.met_player = Some(
            npc_mut.met_player.unwrap_or(false)
                || req.actor_id == req.db.ledger.player_id().unwrap_or(req.actor_id),
        );
    }
    if vdef.cooldown > 0 {
        req.db.event_store.set_flag(EventFlagRecord {
            id: cd_key,
            kind: "flag".to_owned(),
            scope_id: req.actor_id.to_string(),
            name: cd_flag,
            value: Value::Bool(true),
            expires_season: Some(req.abs_season + i64::from(vdef.cooldown)),
            ..EventFlagRecord::default()
        });
    }

    record_memory(
        req.db,
        req.npc_id,
        json!({
            "yr": req.year,
            "s": req.season,
            "kind": "interaction",
            "verb": cid,
            "result": result_key,
            "other_id": req.actor_id.to_string(),
            "att_delta": delta_att,
        }),
    );

    let line = select_dialogue_line_bilingual(&BilingualLineInput {
        db: req.db,
        dl: req.dialogue,
        speaker: &npc_snap,
        listener_name: &actor_snap.name,
        listener_realm: actor_snap.realm_index,
        verb: &cid,
        result: result_key,
        attitude: new_att,
        bond_ties: &bond_ties,
        param_text: req.param.unwrap_or(""),
        seed_key: &format!("{}:{}:{}:{}", req.year, req.season, req.npc_id, cid),
        locale: req.locale,
    });
    let _ = band;

    InteractionOutcome {
        ok: true,
        reason: if accepted {
            String::new()
        } else {
            "refused".to_owned()
        },
        new_attitude: new_att,
        attitude_delta: delta_att,
        stones_moved: moved,
        line: Some(line),
        event_id: None,
    }
}

fn check_requirements(
    _db: &WorldDb,
    actor: &PersonRecord,
    npc: &PersonRecord,
    cur_att: i64,
    bond_ties: &[String],
    vdef: &InteractionVerbDef,
) -> Option<&'static str> {
    let cur_band = npc_attitude_band(cur_att);
    for r in &vdef.requirements {
        let Some(rt) = r.get("type").and_then(DataVal::as_str) else {
            continue;
        };
        match rt {
            "met" if !npc.met_player.unwrap_or(false) => return Some("not_met"),
            "not_hostile" if cur_band == "hostile" => return Some("hostile"),
            "band_min" => {
                let want = r.get("band").and_then(DataVal::as_str).unwrap_or("neutral");
                if band_rank(cur_band) < band_rank(want) {
                    return Some("attitude_too_low");
                }
            }
            "neither_has_dao_lu" => {
                if actor.spouse_id.as_deref().is_some_and(|s| !s.is_empty())
                    || npc.spouse_id.as_deref().is_some_and(|s| !s.is_empty())
                    || bond_ties.iter().any(|t| t == "dao_lu")
                {
                    return Some("already_has_dao_lu");
                }
            }
            "romance_eligible" | "dual_cultivation_eligible" => {
                if actor.is_beast || npc.is_beast {
                    return Some("ineligible_pair");
                }
                if shares_su_do_relation(&actor.id, actor, &npc.id, npc, false, None, None) {
                    return Some("su_do_exclusion");
                }
            }
            "realm_below_player" if npc.realm_index >= actor.realm_index => {
                return Some("realm_too_high");
            }
            "realm_at_most_player" if npc.realm_index > actor.realm_index => {
                return Some("realm_too_high");
            }
            _ => {}
        }
    }
    None
}

struct EffCtx<'a> {
    vdef: &'a InteractionVerbDef,
    actor: &'a PersonRecord,
    npc: &'a PersonRecord,
    delta_att: &'a mut i64,
    moved: &'a mut f64,
}

fn apply_interaction_effect(
    req: &mut VerbExecReq<'_>,
    etype: &str,
    eff: &DataVal,
    ec: &mut EffCtx<'_>,
) {
    let vdef = ec.vdef;
    let actor = ec.actor;
    let npc = ec.npc;
    let delta_att: &mut i64 = ec.delta_att;
    let moved: &mut f64 = ec.moved;
    match etype {
        "attitude" => {
            let f = eff.get("formula").and_then(DataVal::as_str).unwrap_or("");
            *delta_att += match f {
                "greet" => 2,
                "charm" => 6,
                "tempt" => 4,
                "exhort" => 3,
                "tea" | "poetry" | "go" => 5,
                _ => eff.get("amount").and_then(DataVal::as_i64).unwrap_or(2),
            };
        }
        "give_gift" => {
            let amt = req
                .param
                .and_then(|s| s.parse::<f64>().ok())
                .unwrap_or(10.0);
            if amt.is_finite() && amt > 0.0 {
                let from = holder_for(req.db, req.actor_id);
                let to = holder_for(req.db, req.npc_id);
                if req.db.ledger.balance(&from) + 1e-9 >= amt
                    && let Ok(paid) = req.db.ledger.transfer(
                        &from,
                        &to,
                        amt,
                        &MoneyCause::Moved("npc_gift".to_owned()),
                    )
                {
                    *moved += paid;
                    *delta_att += ((paid / 25.0).round() as i64).clamp(1, 20);
                }
            }
        }
        "form_bond" => {
            let bond = eff
                .get("bond")
                .and_then(DataVal::as_str)
                .unwrap_or("companion");
            let (op, pk) = match bond {
                "dao_lu" => ("pin_dao_lu", "dao_lu"),
                "brotherhood" | "ket_nghia" => ("pin_ket_nghia", "ket_nghia"),
                "disciple" | "su_do" => ("pin_su_do", "su_do"),
                _ => ("soft_friend", "friend"),
            };
            enqueue_tie_op(
                req.db,
                op,
                req.actor_id,
                req.npc_id,
                json!({ "pk": pk, "season": req.abs_season }),
            );
            if bond == "dao_lu" {
                let (a_s, n_s) = (req.actor_id.to_string(), req.npc_id.to_string());
                if let Some(a) = req.db.people.get_mut(req.actor_id) {
                    a.spouse_id = Some(n_s);
                    a.marital_status = Some("married".to_owned());
                }
                if let Some(n) = req.db.people.get_mut(req.npc_id) {
                    n.spouse_id = Some(a_s);
                    n.marital_status = Some("married".to_owned());
                }
            }
            *delta_att += 8;
        }
        "declare_enmity" => {
            let strength = eff.get("strength").and_then(DataVal::as_i64).unwrap_or(30);
            enqueue_tie_op(
                req.db,
                "soft_enmity",
                req.actor_id,
                req.npc_id,
                json!({ "s": strength, "season": req.abs_season }),
            );
            *delta_att -= 25;
        }
        "tam_ma" => {
            let amt = eff.get("amount").and_then(DataVal::as_f64).unwrap_or(-2.0);
            if let Some(a) = req.db.people.get_mut(req.actor_id) {
                a.tam_ma = (a.tam_ma + amt).max(0.0);
            }
        }
        "grant_insight" => {
            if let Some(a) = req.db.people.get_mut(req.actor_id) {
                a.has_insight = Some(true);
            }
        }
        "run_spar" => {
            *delta_att += eff
                .get("default_att")
                .and_then(DataVal::as_i64)
                .unwrap_or(2);
        }
        "run_threat" => {
            *delta_att += eff
                .get("success_att")
                .and_then(DataVal::as_i64)
                .unwrap_or(-20);
        }
        "wager_stones" => {
            *delta_att += eff.get("att_gain").and_then(DataVal::as_i64).unwrap_or(3);
        }
        "set_flag" => {
            if let Some(f) = eff.get("flag").and_then(DataVal::as_str) {
                req.db.event_store.set_flag(EventFlagRecord {
                    id: format!("flag:{}|{f}_{}", req.actor_id, req.npc_id),
                    kind: "flag".to_owned(),
                    scope_id: req.actor_id.to_string(),
                    name: format!("{f}_{}", req.npc_id),
                    value: Value::Bool(true),
                    expires_season: Some(req.abs_season + 8),
                    ..EventFlagRecord::default()
                });
            }
        }
        _ => {
            let _ = (vdef, actor, npc);
        }
    }
}

fn collect_pair_ties(db: &WorldDb, a: PersonId, b: PersonId) -> Vec<String> {
    let mut out = Vec::new();
    if let Some(tid) = db.tie_by_pair(a, b)
        && let Some(tie) = db.ties.get(tid)
        && let Some(obj) = tie.pin.as_ref().and_then(Value::as_object)
    {
        for (k, v) in obj {
            if !matches!(v, Value::Bool(false) | Value::Null) {
                out.push(k.clone());
            }
        }
    }
    out
}

fn holder_for(db: &WorldDb, pid: PersonId) -> Holder {
    if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    }
}

fn refuse(reason: &str) -> InteractionOutcome {
    InteractionOutcome {
        ok: false,
        reason: reason.to_owned(),
        ..InteractionOutcome::default()
    }
}
