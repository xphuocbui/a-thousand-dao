//! Weave Fate (5), World & Sects (4), and Creative Forge (6) divine operations.

use serde_json::{Value, json};
use sim_core::PersonId;
use sim_world::ties::add_pinned;
use sim_world::ties::ties_ops::{TiesConfig, cap, ensure_tie_record};

use crate::SimHost;
use crate::views::fight as v_fight;

#[path = "ops_world_sects.rs"]
mod ops_world_sects;
use ops_world_sects::{
    op_bless_bloodline, op_create_cultivator, op_drop_relic_lure, op_edit_sect_politics,
    op_edit_sect_treasury, op_found_sect, op_set_storyteller_rules, op_shatter_sect,
};

use super::{
    GodModeArgs, VALID_CYCLE_IDS, VALID_TIE_KINDS, abs_season, capture_divine_checkpoint,
    log_divine_event, parse_living_person, parse_place, place_key,
};

pub(super) fn exec_world_op(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    match args.op.trim() {
        "trigger_event" => op_trigger_event(host, args, take_checkpoint),
        "trigger_arc" => op_trigger_arc(host, args, take_checkpoint),
        "edit_tie" => op_edit_tie(host, args, take_checkpoint),
        "relocate_npc" => op_relocate_npc(host, args, take_checkpoint),
        "force_duel" => op_force_duel(host, args, take_checkpoint),
        "trigger_world_cycle" => op_trigger_world_cycle(host, args, take_checkpoint),
        "shift_land_qi" => op_shift_land_qi(host, args, take_checkpoint),
        "edit_sect_politics" => op_edit_sect_politics(host, args, take_checkpoint),
        "edit_sect_treasury" => op_edit_sect_treasury(host, args, take_checkpoint),
        "set_storyteller_rules" => op_set_storyteller_rules(host, args, take_checkpoint),
        "create_cultivator" => op_create_cultivator(host, args, take_checkpoint),
        "drop_relic_lure" => op_drop_relic_lure(host, args, take_checkpoint),
        "found_sect" => op_found_sect(host, args, take_checkpoint),
        "shatter_sect" => op_shatter_sect(host, args, take_checkpoint),
        "bless_bloodline" => op_bless_bloodline(host, args, take_checkpoint),
        other => Err(("unknown_god_op", format!("Unknown world op '{other}'."))),
    }
}

pub(super) fn person_loc(host: &SimHost, pid: PersonId) -> Option<String> {
    host.db.people.get(pid).and_then(|p| p.location_id.clone())
}

fn pending_event_json(
    id: &str,
    title: &str,
    text: &str,
    choice_labels: impl Iterator<Item = String>,
) -> Value {
    let choices: Vec<Value> = choice_labels
        .enumerate()
        .map(|(i, label)| json!({"id": format!("c{i}"), "label": label}))
        .collect();
    json!({"id": id, "title": title, "text": text, "choices": choices, "source": "god_mode"})
}

fn op_trigger_event(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let event_id = args.text.map(str::trim).unwrap_or("");
    if event_id.is_empty() {
        return Err((
            "missing_event_id",
            "trigger_event requires event_id.".to_owned(),
        ));
    }
    let pending = host
        .ticker_rt
        .event_engine
        .as_ref()
        .and_then(|eng| {
            eng.templates
                .events
                .get(&event_id.to_owned())
                .or_else(|| eng.templates.pulse_events.get(&event_id.to_owned()))
                .or_else(|| eng.templates.hook_events.get(&event_id.to_owned()))
                .or_else(|| eng.templates.cultivation_events.get(&event_id.to_owned()))
                .map(|ev| {
                    pending_event_json(
                        &ev.id,
                        &ev.title,
                        &ev.text,
                        ev.choices.iter().map(|c| c.label.clone()),
                    )
                })
        })
        .or_else(|| {
            host.game_data.as_deref().and_then(|gd| {
                if let Some(ev) = gd.story_events.get_by_key(event_id) {
                    Some(pending_event_json(
                        &ev.id,
                        &ev.title,
                        &ev.text,
                        ev.choices.iter().map(|c| c.label.clone()),
                    ))
                } else {
                    gd.events_templates
                        .templates
                        .get_by_key(event_id)
                        .map(|ev| {
                            pending_event_json(
                                &ev.id,
                                &ev.title,
                                &ev.text,
                                ev.choices.iter().map(|c| c.label.clone()),
                            )
                        })
                }
            })
        });
    let Some(pending) = pending else {
        return Err((
            "unknown_event_id",
            format!("Unknown event template '{event_id}'."),
        ));
    };
    if take_checkpoint {
        capture_divine_checkpoint(host, "trigger_event");
    }
    if host.db.ledger.player_id() == Some(pid) {
        host.session.pending_event = pending;
    }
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

fn op_trigger_arc(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let arc_family = args.text.map(str::trim).unwrap_or("");
    if arc_family.is_empty() {
        return Err((
            "missing_arc_family",
            "trigger_arc requires arc family.".to_owned(),
        ));
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "trigger_arc");
    }
    if let Some(p) = host.db.people.get_mut(pid) {
        p.extras.insert(
            "forced_arc_family".to_owned(),
            Value::String(arc_family.to_owned()),
        );
    }
    let loc = person_loc(host, pid);
    divine_finish(
        host,
        "divine_trigger_arc",
        vec![pid.to_string()],
        format!("Divine decree initiated arc '{arc_family}' for {pid}."),
        loc,
    )
}

fn op_edit_tie(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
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
    let cfg = TiesConfig::default();
    if kind == "friend" || kind == "rival" || kind == "enmity" || kind == "feud" {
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
    if take_checkpoint {
        capture_divine_checkpoint(host, "edit_tie");
    }
    let s_abs = abs_season(host);
    match kind {
        "clear" => {
            if let Some(tid) = host.db.tie_by_pair(a, b) {
                let _ = host.db.remove_tie(tid);
            }
        }
        "dao_lu" | "ket_nghia" | "su_do" => {
            let _ = add_pinned(&mut host.db, a, b, kind, s_abs);
        }
        soft => {
            let tid = ensure_tie_record(&mut host.db, a, b);
            if let Some(mut rec) = host.db.ties.get(tid).cloned() {
                let s_val = args.amount.unwrap_or(50.0);
                if soft == "feud" {
                    rec.feud = Some(json!({"s": s_val, "set": s_abs, "cause": {"kind": "divine"}}));
                } else {
                    rec.soft = Some(
                        json!({"kind": soft, "s": s_val, "set": s_abs, "cause": {"kind": "divine"}}),
                    );
                }
                host.db.upsert_tie(tid, rec);
            }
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
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let lid = parse_place(host, args.secondary_id.or(args.text))?;
    if take_checkpoint {
        capture_divine_checkpoint(host, "relocate_npc");
    }
    host.db
        .set_person_location(pid, Some(lid))
        .map_err(|e| ("relocate_failed", e.to_string()))?;
    let pk = place_key(lid);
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
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let a = parse_living_person(host, args.target_id)?;
    let b = parse_living_person(host, args.secondary_id)?;
    if a == b {
        return Err((
            "same_person",
            "A duel requires two distinct cultivators.".to_owned(),
        ));
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "force_duel");
    }
    let replay_id = format!("divine_duel_{}", host.next_fight_seq);
    host.next_fight_seq = host.next_fight_seq.saturating_add(1);
    let summary = if let Some(gd) = host.game_data.clone() {
        let mut fake_session = host.session.clone();
        fake_session.player_id = a.to_string();
        match v_fight::run_live_practice_fight(
            replay_id.clone(),
            Some(&b.to_string()),
            host.seed ^ u64::from(host.next_fight_seq),
            &fake_session,
            &host.db,
            &gd,
        ) {
            Ok(playback) => {
                let winner = playback.win_code.clone();
                host.practice_fights
                    .insert(replay_id.clone(), playback.clone());
                host.last_fight = Some(playback);
                format!("forced duel {a} vs {b} (replay={replay_id}, winner={winner})")
            }
            Err(reason) => format!("forced duel {a} vs {b} recorded ({reason})"),
        }
    } else {
        format!("forced duel {a} vs {b} recorded")
    };
    log_divine_event(
        host,
        "divine_force_duel",
        vec![a.to_string(), b.to_string()],
        summary.clone(),
        host.db.people.get(a).and_then(|p| p.location_id.clone()),
    );
    Ok(summary)
}

fn op_trigger_world_cycle(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let cycle_id = args.text.map(str::trim).unwrap_or("").to_ascii_lowercase();
    if !VALID_CYCLE_IDS.contains(&cycle_id.as_str()) {
        return Err((
            "unknown_cycle_id",
            format!("Unknown world cycle '{cycle_id}'."),
        ));
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "trigger_world_cycle");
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
        "region_id": args.target_id.unwrap_or(""),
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

fn op_shift_land_qi(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let lid = parse_place(host, args.target_id)?;
    let mult = args.amount.unwrap_or(1.5);
    if !mult.is_finite() || mult <= 0.0 || mult > 20.0 {
        return Err(("invalid_qi_mult", format!("Invalid qi_mult {mult}.")));
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "shift_land_qi");
    }
    let reset = args.flag.unwrap_or(false);
    let new_density = if let Some(pl) = host.db.places.get_mut(lid) {
        let base = pl
            .qi
            .as_ref()
            .and_then(|q| q.get("land_density"))
            .and_then(Value::as_f64)
            .or(pl.density)
            .unwrap_or(1.0);
        let next = if reset {
            pl.extras
                .get("base_density")
                .and_then(Value::as_f64)
                .unwrap_or(1.0)
        } else {
            (base * mult).clamp(0.1, 10.0)
        };
        let mut qi_obj = pl
            .qi
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        qi_obj.insert("land_density".to_owned(), json!(next));
        pl.qi = Some(Value::Object(qi_obj));
        pl.density = Some(next);
        next
    } else {
        1.0
    };
    let pk = place_key(lid);
    divine_finish(
        host,
        "divine_shift_land_qi",
        Vec::new(),
        format!("Divine decree shifted Qi density at {pk} to {new_density:.2}."),
        Some(pk),
    )
}
