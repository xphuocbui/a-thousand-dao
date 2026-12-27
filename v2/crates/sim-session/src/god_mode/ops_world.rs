//! Weave Fate (5), World & Sects (4), and Creative Forge (6) divine operations.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, RegionId};
use sim_state::parse_prefixed_id;
use sim_world::demographics::{DeathRequest, npc_death};
use sim_world::ties::ties_ops::{SoftWrite, cap, master_of, set_feud_at, write_soft};
use sim_world::ties::{add_pinned, end_record, has_pin};

use crate::SimHost;
use crate::views::fight as v_fight;

#[path = "ops_world_sects.rs"]
mod ops_world_sects;
use ops_world_sects::{
    op_bless_bloodline, op_create_cultivator, op_drop_relic_lure, op_edit_sect_politics,
    op_edit_sect_treasury, op_found_sect, op_set_storyteller_rules, op_shatter_sect,
    op_shift_land_qi,
};

use super::{
    GodModeArgs, VALID_CYCLE_IDS, VALID_TIE_KINDS, abs_season, log_divine_event,
    mark_person_divine_touched, parse_living_person, parse_place, place_key,
};

pub(super) fn exec_world_op(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    match args.op.trim() {
        "trigger_event" => op_trigger_event(host, args),
        "trigger_arc" => op_trigger_arc(host, args),
        "edit_tie" => op_edit_tie(host, args),
        "relocate_npc" => op_relocate_npc(host, args),
        "force_duel" => op_force_duel(host, args),
        "trigger_world_cycle" => op_trigger_world_cycle(host, args),
        "shift_land_qi" => op_shift_land_qi(host, args),
        "edit_sect_politics" => op_edit_sect_politics(host, args),
        "edit_sect_treasury" => op_edit_sect_treasury(host, args),
        "set_storyteller_rules" => op_set_storyteller_rules(host, args),
        "create_cultivator" => op_create_cultivator(host, args),
        "drop_relic_lure" => op_drop_relic_lure(host, args),
        "found_sect" => op_found_sect(host, args),
        "shatter_sect" => op_shatter_sect(host, args),
        "bless_bloodline" => op_bless_bloodline(host, args),
        other => Err(("unknown_god_op", format!("Unknown world op '{other}'."))),
    }
}

pub(super) fn person_loc(host: &SimHost, pid: PersonId) -> Option<String> {
    host.db.people.get(pid).and_then(|p| p.location_id.clone())
}

fn op_trigger_event(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let event_id = args.text.map(str::trim).unwrap_or("");
    if event_id.is_empty() {
        return Err((
            "missing_event_id",
            "trigger_event requires event_id.".to_owned(),
        ));
    }
    if host.db.ledger.player_id() != Some(pid) {
        return Err((
            "unsupported_npc_event",
            "trigger_event currently targets the embodied player only.".to_owned(),
        ));
    }
    // RC5B-P1-16 / HO601-16: strictly materialize live event from `event_engine.templates`
    // (respecting `gd.templates_released` and never synthesizing inert fallback choices).
    let live_ev = host.ticker_rt.event_engine.as_ref().and_then(|eng| {
        eng.templates.get_event(event_id).map(|tpl| {
            sim_story::events::stories::materialize_event(
                &host.db,
                tpl,
                &pid.to_string(),
                "",
                "",
                &tpl.kind,
                "",
            )
        })
    });
    let Some(ev) = live_ev else {
        return Err((
            "unknown_event_id",
            format!("Unknown or unavailable event template '{event_id}'."),
        ));
    };
    let pending = sim_story::events::pulse::live_event_to_pending_json(&ev);
    sim_story::events::pulse::store_pending_event(&mut host.db, &ev);
    host.session.pending_event = pending;
    let loc = person_loc(host, pid);
    log_divine_event(
        host,
        "divine_trigger_event",
        vec![pid.to_string()],
        format!("Divine decree triggered event '{event_id}' for {pid}."),
        loc,
    );
    Ok(format!("triggered event '{event_id}' for {pid}"))
}

pub(super) fn divine_finish(
    host: &mut SimHost,
    et: &str,
    people: Vec<String>,
    msg: String,
    loc: Option<String>,
) -> Result<String, (&'static str, String)> {
    log_divine_event(host, et, people, msg.clone(), loc);
    Ok(msg)
}

fn is_actor_claimed_now(host: &SimHost, pid: PersonId, abs_s: i64) -> bool {
    if host.ticker_rt.claims.is_claimed(pid, None) {
        return true;
    }
    let pid_s = pid.to_string();
    host.db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims")?.as_object()?.get(&pid_s))
        .is_some_and(|entry| {
            let until = entry
                .get("until_season")
                .or_else(|| entry.get("until"))
                .and_then(Value::as_i64)
                .unwrap_or(abs_s);
            until > abs_s
        })
}

fn next_unique_divine_arc_id(host: &SimHost, s_abs: i64, pid: PersonId) -> String {
    let base = format!("arc_divine_{s_abs}_{pid}");
    let mut seq = 1_u32;
    loop {
        let cand = format!("{base}_{seq}");
        let exists = host.db.world.w_npc_arcs.as_ref().is_some_and(|m| {
            ["active", "arcs"].iter().any(|k| {
                m.get(*k).and_then(Value::as_array).is_some_and(|arr| {
                    arr.iter().any(|v| {
                        v.get("arc_id").and_then(Value::as_str) == Some(cand.as_str())
                            || v.get("id").and_then(Value::as_str) == Some(cand.as_str())
                    })
                })
            })
        });
        if !exists {
            return cand;
        }
        seq = seq.saturating_add(1);
    }
}

fn op_trigger_arc(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let is_player = host.db.ledger.player_id() == Some(pid)
        || host.db.people.get(pid).is_some_and(|p| p.is_player);
    if is_player {
        return Err((
            "cannot_target_player",
            "Emergent NPC arcs cannot target the embodied player.".to_owned(),
        ));
    }
    let arc_family = args.text.map(str::trim).unwrap_or("");
    if arc_family.is_empty() {
        return Err((
            "missing_arc_family",
            "trigger_arc requires arc family.".to_owned(),
        ));
    }
    // RC14-5B-11: canonical v1 8 emergent arc families.
    const CANONICAL_ARC_FAMILIES: &[&str] = &[
        "blood_vendetta",
        "forbidden_bond",
        "relic_scramble",
        "mentor_betrayal",
        "prodigy_rivalry",
        "sect_schism",
        "fallen_sect_revival",
        "hermit_inheritance",
    ];
    let valid_family = host.game_data.as_deref().map_or_else(
        || CANONICAL_ARC_FAMILIES.contains(&arc_family),
        |gd| {
            if gd.npc_emergent_arcs.families.is_empty() {
                CANONICAL_ARC_FAMILIES.contains(&arc_family)
            } else {
                gd.npc_emergent_arcs
                    .families
                    .get_by_key(arc_family)
                    .is_some()
                    || gd
                        .npc_emergent_arcs
                        .families
                        .iter()
                        .any(|(_, _, f)| f.id == arc_family)
            }
        },
    );
    if !valid_family {
        return Err((
            "unknown_arc_family",
            format!("Unknown emergent arc family '{arc_family}'."),
        ));
    }
    let s_abs = abs_season(host);
    if is_actor_claimed_now(host, pid, s_abs) {
        return Err((
            "actor_already_claimed",
            format!("{pid} is already committed to an active arc or milestone."),
        ));
    }
    let hard_max = host.ticker_rt.agency_cfg.arc_hard_max.max(1);
    let active_count = host
        .db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("active")?.as_array())
        .map_or(0, Vec::len);
    if active_count >= hard_max {
        return Err((
            "arc_cap_reached",
            format!("Active emergent arcs ({active_count}) already at cap ({hard_max})."),
        ));
    }
    let sec_pid = args
        .secondary_id
        .filter(|s| !s.trim().is_empty())
        .map(|s| parse_living_person(host, Some(s)))
        .transpose()?;
    let pid_s = pid.to_string();
    let loc = person_loc(host, pid);
    // RC14-5B-11 (`IC-W14-M4-02`): when `secondary_id` is omitted, set `forced_arc_family` so
    // `sim-story/src/agency/arcs.rs:455` picks an eligible partner cleanly (never `lead_b: ""`).
    let Some(pid_b) = sec_pid else {
        if let Some(p) = host.db.people.get_mut(pid) {
            p.extras.insert(
                "forced_arc_family".to_owned(),
                Value::String(arc_family.to_owned()),
            );
        }
        mark_person_divine_touched(host, pid);
        return divine_finish(
            host,
            "divine_trigger_arc",
            vec![pid_s],
            format!("Divine decree queued arc '{arc_family}' for {pid}."),
            loc,
        );
    };
    if pid_b == pid {
        return Err((
            "same_person",
            "An emergent arc requires two distinct cultivators.".to_owned(),
        ));
    }
    let b_is_player = host.db.ledger.player_id() == Some(pid_b)
        || host.db.people.get(pid_b).is_some_and(|p| p.is_player);
    if b_is_player {
        return Err((
            "cannot_target_player",
            "Emergent NPC arcs cannot target the embodied player.".to_owned(),
        ));
    }
    if is_actor_claimed_now(host, pid_b, s_abs) {
        return Err((
            "actor_already_claimed",
            format!("{pid_b} is already committed to an active arc or milestone."),
        ));
    }
    let pid_b_s = pid_b.to_string();
    let variant_id = host
        .game_data
        .as_deref()
        .and_then(|gd| gd.npc_emergent_arcs.families.get_by_key(arc_family))
        .and_then(|f| f.variants.first().map(|v| v.id.clone()))
        .unwrap_or_else(|| format!("{arc_family}_v1"));
    let arc_id = next_unique_divine_arc_id(host, s_abs, pid);
    let stage_max = host.ticker_rt.agency_cfg.arc_stage_max_seasons.max(12);
    let until_season = s_abs + stage_max;
    let arc_map = host.db.world.w_npc_arcs.get_or_insert_with(OrdMap::new);
    let mut active = arc_map
        .get("active")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    active.push(json!({
        "arc_id": arc_id,
        "family": arc_family,
        "variant_id": variant_id,
        "stage": 1,
        "state": "SEEDED",
        "roles": { "lead_a": pid_s, "lead_b": pid_b_s },
        "stage_entered_season": s_abs,
        "divine": true,
    }));
    arc_map.insert("active".to_owned(), Value::Array(active));
    let mut arcs = arc_map
        .get("arcs")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    arcs.push(json!({
        "id": arc_id,
        "arc_id": arc_id,
        "family": arc_family,
        "variant_id": variant_id,
        "state": "SEEDED",
        "lead_a": pid_s,
        "lead_b": pid_b_s,
        "stage": 1,
        "stage_started_season": s_abs,
        "divine": true,
    }));
    arc_map.insert("arcs".to_owned(), Value::Array(arcs));
    let mut claims = arc_map
        .get("actor_claims")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    let claim_obj = json!({
        "owner": "arc",
        "ref_id": arc_id,
        "until_season": until_season,
    });
    claims.insert(pid_s.clone(), claim_obj.clone());
    claims.insert(pid_b_s.clone(), claim_obj);
    arc_map.insert("actor_claims".to_owned(), Value::Object(claims));
    let _ = host.ticker_rt.claims.try_claim(pid, &arc_id, until_season);
    let _ = host
        .ticker_rt
        .claims
        .try_claim(pid_b, &arc_id, until_season);
    for lead in [pid, pid_b] {
        if let Some(p) = host.db.people.get_mut(lead) {
            let ag = p.agent.get_or_insert_with(|| json!({}));
            if let Some(obj) = ag.as_object_mut() {
                obj.insert("arc_id".to_owned(), Value::String(arc_id.clone()));
            }
        }
        mark_person_divine_touched(host, lead);
    }
    divine_finish(
        host,
        "divine_trigger_arc",
        vec![pid_s, pid_b_s],
        format!("Divine decree initiated arc '{arc_family}' for {pid} & {pid_b}."),
        loc,
    )
}

fn op_edit_tie(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let a = parse_living_person(host, args.target_id)?;
    let b = parse_living_person(host, args.secondary_id)?;
    if a == b {
        return Err((
            "same_person",
            "Cannot create a tie with oneself.".to_owned(),
        ));
    }
    let kind = args.text.map(str::trim).unwrap_or("");
    if !VALID_TIE_KINDS.contains(&kind) {
        return Err(("invalid_tie_kind", format!("Invalid tie_kind '{kind}'.")));
    }
    let cfg = host.ticker_rt.ties_cfg.clone();
    // Rule 7: pinned ties (including `"feud"`) bypass soft-tie `cap` (`RC505-P1-24`).
    if matches!(kind, "friend" | "rival" | "enmity") {
        let existing_pair = host.db.tie_by_pair(a, b).is_some();
        if !existing_pair {
            let a_count = host.db.ties_by_person(a).len();
            let b_count = host.db.ties_by_person(b).len();
            let a_cap = cap(&cfg, &host.db, a);
            let b_cap = cap(&cfg, &host.db, b);
            if a_count >= a_cap || b_count >= b_cap {
                return Err(("no room", "no room".to_owned()));
            }
        }
    }
    let b_s = b.to_string();
    let blocked = match kind {
        "dao_lu" => {
            has_pin(&host.db, a, b, "su_do")
                || has_pin(&host.db, a, b, "ket_nghia")
                || has_pin(&host.db, a, b, "kin")
        }
        "ket_nghia" => has_pin(&host.db, a, b, "dao_lu") || has_pin(&host.db, a, b, "su_do"),
        "su_do" => {
            has_pin(&host.db, a, b, "dao_lu")
                || has_pin(&host.db, a, b, "ket_nghia")
                || master_of(&host.db, b).is_some_and(|m| m != a)
                || host
                    .db
                    .tie_by_pair(a, b)
                    .and_then(|tid| host.db.ties.get(tid))
                    .and_then(|t| t.pin.as_ref()?.get("su_do")?.as_str())
                    == Some(b_s.as_str())
        }
        _ => false,
    };
    if blocked {
        return Err((
            "tie_blocked",
            format!("Tie '{kind}' blocked by mutual exclusion."),
        ));
    }
    let s_raw = args.amount.unwrap_or(50.0);
    if !s_raw.is_finite() {
        return Err(("invalid_amount", "Tie strength must be finite.".to_owned()));
    }
    let s_units = (s_raw.round() as i64).clamp(1, 100);
    // Validate `add_pinned` past-tie taboo BEFORE capturing checkpoint (`RC505-P1-24`).
    if matches!(kind, "su_do" | "ket_nghia")
        && let (Some(pa), Some(pb)) = (host.db.people.get(a), host.db.people.get(b))
    {
        let a_s = a.to_string();
        let b_s = b.to_string();
        let has_taboo = |p: &sim_data::PersonRecord, other: &str| {
            p.past_spouses
                .iter()
                .chain(&p.past_su_do)
                .any(|v| v.get("with").and_then(Value::as_str) == Some(other))
        };
        if has_taboo(pa, &b_s) || has_taboo(pb, &a_s) {
            return Err((
                "tie_blocked",
                format!("Tie '{kind}' blocked by past-tie taboo."),
            ));
        }
    }
    let s_abs = abs_season(host);
    match kind {
        "clear" => {
            if let Some(tid) = host.db.tie_by_pair(a, b) {
                end_record(&mut host.db, tid, "divine_clear", s_abs);
            }
        }
        "dao_lu" | "ket_nghia" | "su_do" => {
            if !add_pinned(&mut host.db, a, b, kind, s_abs) {
                return Err(("tie_blocked", format!("Tie '{kind}' could not be pinned.")));
            }
        }
        "feud" => {
            set_feud_at(
                &mut host.db,
                a,
                b,
                false,
                0,
                json!({"kind": "divine"}),
                s_abs,
            );
        }
        soft => {
            write_soft(
                &cfg,
                &mut host.db,
                &SoftWrite {
                    holder: a,
                    other: b,
                    kind: soft.to_owned(),
                    delta_units: s_units,
                    season: s_abs,
                    outside_cap: false,
                    deed: true,
                    floor: true,
                    cause: json!({"kind": "divine"}),
                },
            );
        }
    }
    log_divine_event(
        host,
        "divine_edit_tie",
        vec![a.to_string(), b.to_string()],
        format!("Divine decree reshaped tie ({kind}) between {a} and {b}."),
        host.db.people.get(a).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("edited tie ({kind}) between {a} and {b}"))
}

fn op_relocate_npc(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let lid = parse_place(host, args.secondary_id.or(args.text))?;
    host.db
        .set_person_location(pid, Some(lid))
        .map_err(|e| ("relocate_failed", e.to_string()))?;
    // RC16-5B-14: clear active travel state, mark hook dirty, and update player map discovery.
    if let Some(p) = host.db.people.get_mut(pid) {
        p.extras.shift_remove("travel_job");
        if let Some(ag) = p.agent.as_mut().and_then(Value::as_object_mut) {
            ag.remove("travel");
            let is_travel = ag
                .get("state")
                .and_then(Value::as_str)
                .is_some_and(|s| matches!(s, "TRAVELING" | "traveling" | "STATE_TRAVELING"));
            if is_travel {
                ag.insert(
                    "state".to_owned(),
                    Value::String("IDLE_CULTIVATING".to_owned()),
                );
            }
        }
    }
    host.db.mark_hook_dirty(pid);
    mark_person_divine_touched(host, pid);
    let pk = place_key(lid);
    if host.db.ledger.player_id() == Some(pid) {
        let gd_opt = host.game_data.clone();
        crate::ticker::helpers_state::mark_person_visited_and_known_with_gd(
            &mut host.db,
            &mut host.session,
            gd_opt.as_deref(),
            pid,
            &pk,
        );
    }
    divine_finish(
        host,
        "divine_relocate_npc",
        vec![pid.to_string()],
        format!("Divine decree relocated {pid} to {pk}."),
        Some(pk),
    )
}

fn op_force_duel(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let a = parse_living_person(host, args.target_id)?;
    let b = parse_living_person(host, args.secondary_id)?;
    if a == b {
        return Err((
            "same_person",
            "A duel requires two distinct cultivators.".to_owned(),
        ));
    }
    // RC16-5B-15: reject embodied player directly matching oracle `god_mode_ops.gd:3737-3742`.
    if host.db.ledger.player_id().is_some_and(|p| p == a || p == b) {
        return Err((
            "cannot_target_embodied_player",
            "Detach to Observer Mode first; cannot force a duel targeting the embodied player."
                .to_owned(),
        ));
    }
    let Some(gd) = host.game_data.clone() else {
        return Err((
            "no_data",
            "GameData required to run forced duel.".to_owned(),
        ));
    };
    let replay_id = format!("divine_duel_{}", host.next_fight_seq);
    let fight_seed = host.seed ^ u64::from(host.next_fight_seq.saturating_add(1));
    let mut fake_session = host.session.clone();
    fake_session.player_id = a.to_string();
    let graphs = crate::views::fight::fight_compile::CompileGraphs {
        dao_graph: host
            .ticker_rt
            .cached_dao_graph
            .as_deref()
            .or(host.cached_dao_graph.as_deref()),
        mastery_idx: host
            .ticker_rt
            .cached_mastery_idx
            .as_deref()
            .or(host.cached_mastery_index.as_deref()),
        way_catalog: host.ticker_rt.cached_way_catalog.as_deref(),
        equip_config: host.ticker_rt.cached_equip_config.as_deref(),
        cong_phap_config: host.ticker_rt.cached_cong_phap_config.as_deref(),
        trait_effects: host.ticker_rt.cached_trait_effects.as_deref(),
    };
    let playback = v_fight::run_live_practice_fight_with_graphs(
        replay_id.clone(),
        Some(&b.to_string()),
        fight_seed,
        &fake_session,
        &host.db,
        &gd,
        graphs,
    )
    .map_err(|reason| ("duel_failed", reason))?;
    host.next_fight_seq = host.next_fight_seq.saturating_add(1);
    host.session.next_fight_seq = host.next_fight_seq;
    let winner = playback.win_code.clone();
    host.practice_fights
        .insert(replay_id.clone(), playback.clone());
    // RC16-5B-15: bound `practice_fights` FIFO to 32 entries alongside `replay_descriptors`.
    while host.practice_fights.len() > 32 {
        let Some(oldest) = host.practice_fights.keys().next().cloned() else {
            break;
        };
        let _ = host.practice_fights.shift_remove(&oldest);
    }
    host.last_fight = Some(playback);
    // RC5B-P1-16: apply world outcome (lethal death when `args.flag == Some(true)` + replay record).
    let lethal = args.flag == Some(true);
    let (win_pid, lose_pid) = match winner.as_str() {
        "A" => (Some(a), Some(b)),
        "B" => (Some(b), Some(a)),
        _ => (None, None),
    };
    let mut lethal_killed = false;
    if lethal
        && let Some(loser) = lose_pid
        && host.db.ledger.player_id() != Some(loser)
    {
        let _ = npc_death(
            &mut host.db,
            &DeathRequest {
                person_id: loser,
                year: host.year,
                season: host.season,
                cause: "forced_duel",
                cause_key: "duel",
                killer: win_pid,
                heir: None,
                next_player_id: None,
            },
        );
        host.db.mark_hook_dirty(loser);
        let s_abs = abs_season(host);
        let _ =
            sim_world::ties::tie_tick::run_s8b_ties(&mut host.db, &host.ticker_rt.ties_cfg, s_abs);
        lethal_killed = true;
    } else if let Some(loser) = lose_pid
        && let Some(p) = host.db.people.get_mut(loser)
    {
        p.vitality = (p.vitality - 0.15).clamp(0.1, 1.0);
    }
    let obs = host
        .db
        .world
        .w_observer_state
        .get_or_insert_with(OrdMap::new);
    let mut descriptors = obs
        .get("replay_descriptors")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let winner_id_s = win_pid.map(|p| p.to_string()).unwrap_or_default();
    descriptors.push(json!({
        "replay_id": replay_id,
        "replay_kind": "forced_duel",
        "kind": "forced_duel",
        "situation": "divine_duel",
        "fight_seed": fight_seed,
        "a_id": a.to_string(),
        "b_id": b.to_string(),
        "winner_id": winner_id_s,
        "a": a.to_string(),
        "b": b.to_string(),
        "winner": winner,
        "lethal": lethal_killed,
        "year": host.year,
        "season": host.season,
    }));
    if descriptors.len() > 32 {
        let drop_n = descriptors.len() - 32;
        descriptors.drain(0..drop_n);
    }
    obs.insert("replay_descriptors".to_owned(), Value::Array(descriptors));
    let summary = format!("forced duel {a} vs {b} (replay={replay_id}, winner={winner})");
    log_divine_event(
        host,
        if lethal_killed {
            "tick_duel_kill"
        } else {
            "divine_force_duel"
        },
        vec![a.to_string(), b.to_string()],
        summary.clone(),
        host.db.people.get(a).and_then(|p| p.location_id.clone()),
    );
    Ok(summary)
}

fn op_trigger_world_cycle(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let cycle_id = args.text.map(str::trim).unwrap_or("").to_ascii_lowercase();
    if !VALID_CYCLE_IDS.contains(&cycle_id.as_str()) {
        return Err((
            "unknown_cycle_id",
            format!("Unknown world cycle '{cycle_id}'."),
        ));
    }
    let region_id = args.target_id.map(str::trim).unwrap_or("");
    if !region_id.is_empty() {
        let valid_reg = parse_prefixed_id::<RegionId>("r", region_id)
            .is_some_and(|rid| host.db.regions.get(rid).is_some());
        if !valid_reg {
            return Err(("unknown_region", format!("Unknown region '{region_id}'.")));
        }
    }
    let ledger = host
        .db
        .world
        .w_world_ledgers
        .get_or_insert_with(Default::default);
    let mut cycles = ledger
        .get("forced_cycles")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    cycles.push(json!({
        "cycle_id": cycle_id,
        "region_id": region_id,
        "year": host.year,
        "season": host.season,
    }));
    ledger.insert("forced_cycles".to_owned(), Value::Array(cycles));
    divine_finish(
        host,
        "divine_world_cycle",
        Vec::new(),
        format!("Divine decree ignited world cycle '{cycle_id}'."),
        None,
    )
}
