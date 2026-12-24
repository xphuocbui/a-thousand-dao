//! Full 36-verb interaction engine driven by `npc_interactions.json` and `npc_dialogue_lines.json`.

use serde_json::{Value, json};
use sim_core::PersonId;
use sim_data::{
    DataVal, EventFlagRecord, GameData, InteractionVerbDef, NpcDialogueLinesDef,
    NpcInteractionsDef, PersonRecord,
};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::memories::record_memory;

use crate::data_cache::enqueue_story_tie_op;
use crate::interaction::dialogue_voice::{
    BilingualLineInput, npc_attitude_band, select_dialogue_line_bilingual,
};
use crate::interaction::reqs::check_requirements;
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
    let cached = if gd.npc_dialogue_lines.lines.is_empty() {
        crate::data_cache::get_cached_story_data()
    } else {
        None
    };
    let dialogue = cached
        .as_deref()
        .map_or(&gd.npc_dialogue_lines, |c| &c.npc_dialogue_lines);
    exec_verb_from_data(&mut VerbExecReq {
        db,
        interactions: &gd.npc_interactions,
        dialogue,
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

    // 1. Check co-location, per-season limit (`2` per person unless `bypass_season_limit`), and per-verb cooldown.
    if !actor_snap.location_id.is_none()
        && !npc_snap.location_id.is_none()
        && actor_snap.location_id != npc_snap.location_id
    {
        return refuse("not_same_place");
    }
    let talk_cnt_key = format!(
        "flag:{}|talk_cnt_{}_{}",
        req.actor_id, req.npc_id, req.abs_season
    );
    if !vdef.bypass_season_limit {
        let cur_cnt = req
            .db
            .event_store
            .get_flag(&talk_cnt_key)
            .and_then(|r| r.value.as_u64())
            .unwrap_or(0);
        if cur_cnt >= 2 {
            return refuse("season_interaction_limit");
        }
    }
    let cd_flag = format!("verb_cd_{}_{cid}", req.npc_id);
    let cd_key = format!("flag:{}|{cd_flag}", req.actor_id);
    if vdef.cooldown > 0
        && let Some(rec) = req.db.event_store.get_flag(&cd_key)
        && rec.expires_season.is_some_and(|exp| exp > req.abs_season)
    {
        return refuse("verb_on_cooldown");
    }

    // 2. Check authored requirements (`met`, `band_min`, `not_hostile`, `romance_eligible`, + all 8 extended checks).
    let bond_ties = collect_pair_ties(req.db, req.actor_id, req.npc_id);
    if let Some(fail_code) =
        check_requirements(req.db, &actor_snap, &npc_snap, cur_att, &bond_ties, &vdef)
    {
        return refuse(fail_code);
    }

    // 3. Acceptance gate (`always_accept` or attitude-scaled acceptance using `sub_b_v_map`).
    let band = npc_attitude_band(cur_att);
    let sub_bonus = req
        .param
        .and_then(|p| vdef.sub_b_v_map.get(&p.to_owned()).copied())
        .unwrap_or(vdef.sub_b_v);
    let accept_score = if vdef.always_accept {
        100.0
    } else {
        (cur_att as f64) + vdef.b_v + sub_bonus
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
        if !accepted
            && eff
                .get("when_hostile_only")
                .and_then(DataVal::as_bool)
                .unwrap_or(false)
            && band != "hostile"
        {
            continue;
        }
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
    if !vdef.bypass_season_limit {
        let next_cnt = req
            .db
            .event_store
            .get_flag(&talk_cnt_key)
            .and_then(|r| r.value.as_u64())
            .unwrap_or(0)
            + 1;
        req.db.event_store.set_flag(EventFlagRecord {
            id: talk_cnt_key,
            kind: "var".to_owned(),
            scope_id: req.actor_id.to_string(),
            name: format!("talk_cnt_{}_{}", req.npc_id, req.abs_season),
            value: Value::Number(next_cnt.into()),
            expires_season: Some(req.abs_season + 1),
            ..EventFlagRecord::default()
        });
    }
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
            let tier = eff
                .get("tier")
                .and_then(DataVal::as_i64)
                .unwrap_or(1)
                .max(1);
            *delta_att += match f {
                "greet" => 2,
                "charm" => 6,
                "charm_tier" => 4 + 3 * tier,
                // `gift` formula gain is already applied directly inside `give_gift` (zero double-count).
                "gift" => 0,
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
            let raw_op = match bond {
                "dao_lu" => "pin_dao_lu",
                "brotherhood" | "ket_nghia" => "pin_ket_nghia",
                "disciple" | "su_do" => "pin_su_do",
                _ => "soft_friend",
            };
            enqueue_story_tie_op(
                req.db,
                raw_op,
                req.actor_id,
                req.npc_id,
                15,
                req.abs_season,
                "interaction_bond",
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
            enqueue_story_tie_op(
                req.db,
                "soft_enmity",
                req.actor_id,
                req.npc_id,
                strength,
                req.abs_season,
                "interaction_enmity",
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
            let stake = eff.get("amount").and_then(DataVal::as_f64).unwrap_or(15.0);
            let h = sim_core::fnv1a_32_str(&format!(
                "wager:{}:{}:{}",
                req.actor_id, req.npc_id, req.abs_season
            ));
            let actor_won = h.is_multiple_of(2);
            let (from, to) = if actor_won {
                (
                    holder_for(req.db, req.npc_id),
                    holder_for(req.db, req.actor_id),
                )
            } else {
                (
                    holder_for(req.db, req.actor_id),
                    holder_for(req.db, req.npc_id),
                )
            };
            let pay = stake.min(req.db.ledger.balance(&from).max(0.0));
            if pay > 0.0
                && let Ok(p) = req.db.ledger.transfer(
                    &from,
                    &to,
                    pay,
                    &MoneyCause::Moved("npc_wager".to_owned()),
                )
            {
                *moved += p;
            }
            *delta_att += eff.get("att_gain").and_then(DataVal::as_i64).unwrap_or(3);
        }
        "set_flag" => {
            if let Some(f) = eff.get("flag").and_then(DataVal::as_str) {
                let ttl = eff
                    .get("ttl_seasons")
                    .or_else(|| eff.get("expires_seasons"))
                    .and_then(DataVal::as_i64)
                    .unwrap_or(8);
                let scope = eff
                    .get("scope")
                    .and_then(DataVal::as_str)
                    .unwrap_or(&req.actor_id.to_string())
                    .to_owned();
                let exp = if ttl >= 0 { req.abs_season + ttl } else { -1 };
                req.db.event_store.set_flag(EventFlagRecord {
                    id: format!("flag:{scope}|{f}_{}", req.npc_id),
                    kind: "flag".to_owned(),
                    scope_id: scope,
                    name: format!("{f}_{}", req.npc_id),
                    value: Value::Bool(true),
                    expires_season: Some(exp),
                    ..EventFlagRecord::default()
                });
            }
        }
        "log_deed" => {
            let kind = eff
                .get("kind")
                .and_then(DataVal::as_str)
                .unwrap_or(&vdef.id);
            record_memory(
                req.db,
                req.actor_id,
                json!({ "yr": req.year, "s": req.season, "kind": kind, "other_id": req.npc_id.to_string() }),
            );
        }
        "grant_season_buff" => {
            let bk = eff
                .get("buff")
                .and_then(DataVal::as_str)
                .unwrap_or("season_buff");
            let dur = eff
                .get("seasons")
                .and_then(DataVal::as_i64)
                .unwrap_or(2)
                .max(1);
            req.db.event_store.set_flag(EventFlagRecord {
                id: format!("flag:{}|buff_{bk}", req.actor_id),
                kind: "flag".to_owned(),
                scope_id: req.actor_id.to_string(),
                name: format!("buff_{bk}"),
                value: Value::Bool(true),
                expires_season: Some(req.abs_season + dur),
                ..EventFlagRecord::default()
            });
        }
        "share_news" | "drink_rumour" | "describe_person" | "ask_history_lore" => {
            record_memory(
                req.db,
                req.actor_id,
                json!({ "yr": req.year, "kind": etype, "other_id": req.npc_id.to_string() }),
            );
            *delta_att += 1;
        }
        "guide_place" => {
            if let Some(loc) = npc.location_id.as_deref()
                && let Some(p) = req.db.people.get_mut(req.actor_id)
            {
                let mut rev = p
                    .extras
                    .get("revealed_places")
                    .and_then(Value::as_array)
                    .cloned()
                    .unwrap_or_default();
                let lv = Value::String(loc.to_owned());
                if !rev.contains(&lv) {
                    rev.push(lv);
                    p.extras
                        .insert("revealed_places".to_owned(), Value::Array(rev));
                }
            }
            *delta_att += 2;
        }
        "sect_intro" | "clan_invoke_bonus" => {
            *delta_att += 4;
            if let Some(sid) = npc.parsed_sect_id() {
                let _ =
                    sim_world::sects::members::change_standing(req.db, sid, req.actor_id, 5.0, 0.0);
            }
        }
        "haggle_flag" => {
            req.db.event_store.set_flag(EventFlagRecord {
                id: format!("flag:{}|haggle_{}", req.actor_id, req.npc_id),
                kind: "flag".to_owned(),
                scope_id: req.actor_id.to_string(),
                name: format!("haggle_{}", req.npc_id),
                value: Value::Bool(true),
                expires_season: Some(req.abs_season + 4),
                ..EventFlagRecord::default()
            });
        }
        "copy_manual" => {
            if let Some((tk, tv)) = npc.techniques.iter().next()
                && let Some(a) = req.db.people.get_mut(req.actor_id)
                && !a.techniques.contains_key(tk)
            {
                a.techniques.insert(tk.clone(), tv.clone());
            }
        }
        "loan_issue" | "trade_curio_debt" => {
            let amt = eff
                .get("amount")
                .and_then(DataVal::as_f64)
                .unwrap_or(50.0)
                .max(1.0);
            let from = holder_for(req.db, req.npc_id);
            let to = holder_for(req.db, req.actor_id);
            let paid = req
                .db
                .ledger
                .transfer(
                    &from,
                    &to,
                    amt.min(req.db.ledger.balance(&from).max(0.0)),
                    &MoneyCause::Moved("npc_loan".to_owned()),
                )
                .unwrap_or(0.0);
            if paid > 0.0 {
                *moved += paid;
                enqueue_story_tie_op(
                    req.db,
                    "debt",
                    req.actor_id,
                    req.npc_id,
                    (paid / 10.0).round() as i64,
                    req.abs_season,
                    etype,
                );
            }
        }
        "loan_repay" => {
            let amt = eff
                .get("amount")
                .and_then(DataVal::as_f64)
                .unwrap_or(50.0)
                .max(1.0);
            let from = holder_for(req.db, req.actor_id);
            let to = holder_for(req.db, req.npc_id);
            if let Ok(paid) = req.db.ledger.transfer(
                &from,
                &to,
                amt.min(req.db.ledger.balance(&from).max(0.0)),
                &MoneyCause::Moved("loan_repay".to_owned()),
            ) {
                *moved += paid;
                sim_world::ties::enqueue_tie_op(
                    req.db,
                    "repay",
                    req.actor_id,
                    req.npc_id,
                    json!({ "debtor": req.actor_id.to_string(), "creditor": req.npc_id.to_string() }),
                );
                *delta_att += 6;
            }
        }
        "ask_work" => {
            if let Some(cached) = crate::data_cache::get_cached_story_data() {
                let templates = &cached.quest_templates;
                let loc = actor.location_id.as_deref().unwrap_or("");
                if let Some(offer) = crate::quests::generate_offer(
                    req.db,
                    &crate::quests::QuestOfferParams {
                        templates,
                        source: "person",
                        place_id: loc,
                        issuer_id: &req.npc_id.to_string(),
                        sect_id: npc.sect_id.as_deref().unwrap_or(""),
                        applicant_realm: actor.realm_index,
                        seed: u64::from(sim_core::fnv1a_32_str(&format!(
                            "aw:{}:{}",
                            req.actor_id, req.abs_season
                        ))),
                        abs_season: req.abs_season,
                        offer_idx: req.db.quests.len() as i64,
                        exclude_template_ids: &[],
                    },
                ) {
                    req.db.event_store.set_flag(EventFlagRecord {
                        id: format!("flag:{}|offered_quest_{}", req.actor_id, offer.id),
                        kind: "flag".to_owned(),
                        scope_id: req.actor_id.to_string(),
                        name: format!("offered_quest_{}", offer.id),
                        value: serde_json::to_value(&offer).unwrap_or(Value::Null),
                        expires_season: Some(req.abs_season + 4),
                        ..EventFlagRecord::default()
                    });
                }
            }
        }
        "open_trade" | "open_provoke" => {
            req.db.event_store.set_flag(EventFlagRecord {
                id: format!("flag:{}|{etype}_{}", req.actor_id, req.npc_id),
                kind: "flag".to_owned(),
                scope_id: req.actor_id.to_string(),
                name: format!("{etype}_{}", req.npc_id),
                value: Value::Bool(true),
                expires_season: Some(req.abs_season + 1),
                ..EventFlagRecord::default()
            });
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
