//! Synthetic `"call_favour"` interaction verb (`RC15-4B-P1-03`, `interaction_service.gd:1959-2075`).

use serde_json::{Value, json};
use sim_data::{DataVal, EventFlagRecord};
use sim_world::memories::record_memory;

use crate::interaction::dialogue_voice::{
    BilingualLineInput, select_dialogue_line_bilingual_with_lore,
};
use crate::interaction::service::InteractionOutcome;
use crate::interaction::verb_manuals::collect_pair_ties;
use crate::interaction::verb_prevalidate::{
    apply_clan_ripple, apply_favour_boon, callable_favour_kinds, favour_call_cooldown_seasons,
    settle_called_favour,
};
use crate::interaction::verbs::VerbExecReq;

/// Executes synthetic `"call_favour"`, redeeming NPC-owed favours, gratitude debts, or mercy (`RC15-4B-P1-03`).
pub(super) fn exec_call_favour(req: &mut VerbExecReq<'_>) -> InteractionOutcome {
    let (Some(actor), Some(npc)) = (
        req.db.people.get(req.actor_id).cloned(),
        req.db.people.get(req.npc_id).cloned(),
    ) else {
        return refuse("person_not_found");
    };
    if !actor.alive || !npc.alive {
        return refuse("actor_dead");
    }
    if actor.is_beast || npc.is_beast {
        return refuse("target_is_beast");
    }
    let a_loc = actor.location_id.as_deref().unwrap_or("");
    let n_loc = npc.location_id.as_deref().unwrap_or("");
    if a_loc.is_empty() || a_loc != n_loc {
        return refuse("not_same_place");
    }
    if npc.met_player != Some(true) {
        return refuse("not_met");
    }
    let talk_key = format!(
        "flag:{}|talk_cnt_{}_{}",
        req.actor_id, req.npc_id, req.abs_season
    );
    let cur_cnt = req
        .db
        .event_store
        .get_flag(&talk_key)
        .and_then(|r| r.value.as_u64())
        .unwrap_or(0);
    if cur_cnt >= 2 {
        return refuse("season_interaction_limit");
    }
    let cd_flag = format!("verb_cd_{}_call_favour", req.npc_id);
    let cd_key = format!("flag:{}|{cd_flag}", req.actor_id);
    if req
        .db
        .event_store
        .get_flag(&cd_key)
        .is_some_and(|r| r.expires_season.is_some_and(|e| e > req.abs_season))
    {
        return refuse("verb_on_cooldown");
    }
    let favours = callable_favour_kinds(req.db, req.actor_id, req.npc_id, req.abs_season);
    if favours.is_empty() {
        return refuse("no_callable_favour");
    }
    let raw_p = req.param.map(str::trim).unwrap_or("");
    let (want_kind, want_boon) = match raw_p.split_once(':') {
        Some((k, b)) => (k.trim(), b.trim()),
        None if matches!(raw_p, "favour" | "debt" | "spared") => (raw_p, ""),
        None => ("", raw_p),
    };
    let picked = favours
        .iter()
        .copied()
        .find(|&k| !want_kind.is_empty() && k == want_kind)
        .unwrap_or(favours[0]);
    let call_cd = favour_call_cooldown_seasons();
    let (npc_sect, actor_sect) = (
        npc.sect_id.as_deref().unwrap_or(""),
        actor.sect_id.as_deref().unwrap_or(""),
    );
    let npc_sect_active = npc.parsed_sect_id().is_some_and(|sid| {
        req.db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
    });
    let boon = if !want_boon.is_empty() {
        want_boon
    } else if !npc_sect.is_empty() && actor_sect != npc_sect && npc_sect_active {
        "sect_intro"
    } else {
        "insight"
    };
    let moved = match apply_favour_boon(req, &actor, &npc, boon, call_cd) {
        Ok(m) => m,
        Err(reason) => return refuse(reason),
    };
    settle_called_favour(req.db, req.actor_id, req.npc_id, picked, req.abs_season);
    let mi_luc = actor
        .thien_phu
        .as_ref()
        .and_then(|tp| tp.get("mi_luc"))
        .unwrap_or(50.0);
    let k_ch = req
        .interactions
        .knobs
        .get("k_ch")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.01);
    let delta_att = ((2.0 * (1.0 + k_ch * (mi_luc - 50.0)).max(0.0)) + 0.5).floor() as i64;
    let new_att =
        (crate::events::conditions_custom::attitude_of(&npc) + delta_att).clamp(-100, 100);
    if let Some(nmut) = req.db.people.get_mut(req.npc_id) {
        nmut.attitude = Some(Value::Number(new_att.into()));
        nmut.last_talk_season = Some(req.abs_season);
    }
    if picked != "spared" {
        apply_clan_ripple(
            req.db,
            req.interactions,
            req.actor_id,
            req.npc_id,
            6,
            req.abs_season,
        );
    }
    let scope_s = req.actor_id.to_string();
    req.db.event_store.set_flag(EventFlagRecord {
        id: talk_key,
        kind: "flag".to_owned(),
        scope_id: scope_s.clone(),
        name: format!("talk_cnt_{}_{}", req.npc_id, req.abs_season),
        value: Value::Number((cur_cnt + 1).into()),
        expires_season: Some(req.abs_season + 1),
        ..EventFlagRecord::default()
    });
    req.db.event_store.set_flag(EventFlagRecord {
        id: cd_key,
        kind: "flag".to_owned(),
        scope_id: scope_s.clone(),
        name: cd_flag,
        value: Value::Bool(true),
        expires_season: Some(req.abs_season + call_cd),
        ..EventFlagRecord::default()
    });
    record_memory(
        req.db,
        req.npc_id,
        json!({"yr": req.year, "s": req.season, "kind": "interaction", "verb": "call_favour", "result": "accept", "other_id": scope_s, "att_delta": delta_att}),
    );
    let post_npc = req.db.people.get(req.npc_id).unwrap_or(&npc);
    let post_ties = collect_pair_ties(req.db, req.actor_id, req.npc_id);
    let line = select_dialogue_line_bilingual_with_lore(
        &BilingualLineInput {
            db: req.db,
            dl: req.dialogue,
            speaker: post_npc,
            listener_id: Some(req.actor_id),
            listener_name: &actor.name,
            listener_realm: actor.realm_index,
            verb: "help",
            result: "accept",
            attitude: new_att,
            bond_ties: &post_ties,
            target_cast_key: "",
            param_text: boon,
            seed_key: &format!("{}:{}:{}:call_favour", req.year, req.season, req.npc_id),
            locale: req.locale,
        },
        None,
    );
    InteractionOutcome {
        ok: true,
        reason: String::new(),
        new_attitude: new_att,
        attitude_delta: delta_att,
        stones_moved: moved,
        line: Some(line),
        event_id: None,
    }
}

fn refuse(reason: &str) -> InteractionOutcome {
    InteractionOutcome {
        ok: false,
        reason: reason.to_owned(),
        ..InteractionOutcome::default()
    }
}
