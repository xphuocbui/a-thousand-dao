//! Weave Fate (5), World & Sects (4), and Creative Forge (6) divine operations.

use serde_json::{Value, json};
use sim_core::{IdKey, ItemId, PersonId, SectId};
use sim_data::{ItemRecord, PersonRecord, SectRecord};
use sim_state::MoneyCause;
use sim_world::sects::wars::{DiplomacyAction, WarRecord, diplomacy_action, open_war};
use sim_world::ties::add_pinned;
use sim_world::ties::ties_ops::{TiesConfig, cap, ensure_tie_record};

use crate::SimHost;
use crate::actions::observer::VALID_STORYTELLER_PRESETS;
use crate::views::fight as v_fight;

use super::{
    GodModeArgs, VALID_CYCLE_IDS, VALID_SECT_POLITICS_ACTIONS, VALID_SECT_RELATIONS,
    VALID_TIE_KINDS, abs_season, capture_divine_checkpoint, log_divine_event, parse_living_person,
    parse_place, parse_sect, place_key,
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

fn person_loc(host: &SimHost, pid: PersonId) -> Option<String> {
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
    if take_checkpoint {
        capture_divine_checkpoint(host, "trigger_event");
    }
    if host.db.ledger.player_id() == Some(pid) {
        let pending = host
            .game_data
            .as_deref()
            .and_then(|gd| {
                if let Some(ev) = gd.story_events.get_by_key(event_id) {
                    Some(pending_event_json(&ev.id, &ev.title, &ev.text, ev.choices.iter().map(|c| c.label.clone())))
                } else {
                    gd.events_templates.templates.get_by_key(event_id).map(|ev| {
                        pending_event_json(&ev.id, &ev.title, &ev.text, ev.choices.iter().map(|c| c.label.clone()))
                    })
                }
            })
            .unwrap_or_else(|| json!({
                "id": event_id,
                "title": format!("Divine Decree: {event_id}"),
                "text": format!("Heaven moves around {pid}."),
                "choices": [{"id": "accept", "label": "Accept"}, {"id": "refuse", "label": "Decline"}],
                "source": "god_mode",
            }));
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

fn divine_finish(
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
                rec.extras.insert(
                    soft.to_owned(),
                    json!({"s": args.amount.unwrap_or(50.0), "set": s_abs, "divine": true}),
                );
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
        .get(&"forced_cycles".to_owned())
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
            1.0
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

fn set_sect_rel_entry(host: &mut SimHost, sid: SectId, oid: SectId, rel: &str) {
    if let Some(s) = host.db.sects.get_mut(sid) {
        let mut rels = s
            .relation
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        rels.insert(oid.to_string(), Value::String(rel.to_owned()));
        s.relation = Some(Value::Object(rels));
    }
}

fn op_edit_sect_politics(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let raw_text = args.text.map(str::trim).unwrap_or("");
    let (action, rel_opt) = match raw_text.split_once(':') {
        Some((a, r)) => (a.trim(), Some(r.trim())),
        None => (raw_text, None),
    };
    if !VALID_SECT_POLITICS_ACTIONS.contains(&action) {
        return Err(("invalid_action", format!("Invalid sect action '{action}'.")));
    }
    let sid = parse_sect(host, args.target_id)?;
    if take_checkpoint {
        capture_divine_checkpoint(host, "edit_sect_politics");
    }
    match action {
        "set_relation" => {
            let oid = parse_sect(host, args.secondary_id)?;
            if sid == oid {
                return Err((
                    "invalid_args",
                    "Two distinct sects are required.".to_owned(),
                ));
            }
            let rel = rel_opt.unwrap_or("pact").to_ascii_lowercase();
            if !VALID_SECT_RELATIONS.contains(&rel.as_str()) {
                return Err(("invalid_relation", format!("Invalid relation '{rel}'.")));
            }
            match rel.as_str() {
                "war" => open_war(
                    &mut host.db,
                    &WarRecord {
                        attacker: sid,
                        defender: oid,
                        goal: "hegemony".to_owned(),
                        target_region: None,
                        warscore: 0,
                        goal_threshold: 100,
                        started_year: host.year,
                        started_season: host.season,
                    },
                ),
                "truce" | "peace" => {
                    let _ = diplomacy_action(&mut host.db, sid, oid, DiplomacyAction::ProposeTruce);
                }
                _ => {
                    let _ =
                        diplomacy_action(&mut host.db, sid, oid, DiplomacyAction::SendPactEnvoy);
                }
            }
            set_sect_rel_entry(host, sid, oid, &rel);
            set_sect_rel_entry(host, oid, sid, &rel);
            divine_finish(
                host,
                "divine_edit_sect_politics",
                Vec::new(),
                format!("Divine decree set relation {sid} <-> {oid} = {rel}."),
                None,
            )
        }
        "force_succession" => {
            let nl = args
                .secondary_id
                .and_then(|s| s.parse::<PersonId>().ok())
                .filter(|&p| host.db.people.get(p).is_some_and(|r| r.alive));
            if let Some(s) = host.db.sects.get_mut(sid) {
                s.leader_id = nl.map(|p| p.to_string());
            }
            divine_finish(
                host,
                "divine_edit_sect_politics",
                nl.map(|p| vec![p.to_string()]).unwrap_or_default(),
                format!("Divine decree forced succession in {sid}."),
                None,
            )
        }
        "force_rebellion" => {
            if let Some(s) = host.db.sects.get_mut(sid) {
                s.extras
                    .insert("loyalty_state".to_owned(), json!("rebelling"));
            }
            divine_finish(
                host,
                "divine_edit_sect_politics",
                Vec::new(),
                format!("Divine decree incited rebellion in {sid}."),
                None,
            )
        }
        "set_vassal_loyalty" => {
            let loy = args.amount.unwrap_or(50.0).clamp(0.0, 100.0);
            if let Some(s) = host.db.sects.get_mut(sid) {
                s.extras.insert("loyalty".to_owned(), json!(loy));
            }
            divine_finish(
                host,
                "divine_edit_sect_politics",
                Vec::new(),
                format!("Divine decree set vassal loyalty of {sid} to {loy:.0}."),
                None,
            )
        }
        _ => Err(("invalid_action", format!("Invalid sect action '{action}'."))),
    }
}

fn op_edit_sect_treasury(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let sid = parse_sect(host, args.target_id)?;
    let delta = args.amount.unwrap_or(1_000.0);
    if !delta.is_finite() || delta.abs() > 1_000_000_000.0 {
        return Err(("invalid_amount", format!("Invalid treasury delta {delta}.")));
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "edit_sect_treasury");
    }
    let holder = sim_state::Holder::Sect(sid);
    if delta >= 0.0 {
        let _ = host
            .db
            .ledger
            .mint(&holder, delta, &MoneyCause::Custom("god_mode".to_owned()))
            .map_err(|e| ("ledger_error", e.to_string()))?;
    } else {
        let bal = host.db.ledger.balance(&holder).max(0.0);
        let burn_amt = (-delta).min(bal);
        if burn_amt > 0.0 {
            let _ = host
                .db
                .ledger
                .burn(
                    &holder,
                    burn_amt,
                    &MoneyCause::Custom("god_mode".to_owned()),
                )
                .map_err(|e| ("ledger_error", e.to_string()))?;
        }
    }
    divine_finish(
        host,
        "divine_edit_sect_treasury",
        Vec::new(),
        format!("Divine decree adjusted {sid} treasury by {delta:+.0} LT."),
        None,
    )
}

fn op_set_storyteller_rules(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let preset = args.text.or(args.target_id).map(str::trim).unwrap_or("");
    if !VALID_STORYTELLER_PRESETS.contains(&preset) {
        return Err((
            "invalid_preset",
            format!("Invalid storyteller preset '{preset}'."),
        ));
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "set_storyteller_rules");
    }
    host.storyteller_preset = preset.to_owned();
    divine_finish(
        host,
        "divine_storyteller_rules",
        Vec::new(),
        format!("Divine decree shifted storyteller preset to '{preset}'."),
        None,
    )
}

fn op_create_cultivator(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let lid = parse_place(host, args.secondary_id.or(args.target_id))?;
    let name = args
        .text
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("Heaven-Born Wanderer");
    if take_checkpoint {
        capture_divine_checkpoint(host, "create_cultivator");
    }
    let raw_pid = host.db.alloc_id("people");
    let Some(pid) = PersonId::from_raw(raw_pid) else {
        return Err(("alloc_failed", "Person ID allocation failed.".to_owned()));
    };
    let realm = args
        .amount
        .map_or(0_i64, |r| (r.floor() as i64).clamp(0, 4));
    let mut rec = PersonRecord {
        id: pid.to_string(),
        name: name.to_owned(),
        alive: true,
        age: 18.0,
        realm_index: realm,
        stage: 0,
        level: (realm * 3 + 1).max(1),
        level_peak: (realm * 3 + 1).max(1),
        vitality: 1.0,
        location_id: Some(place_key(lid)),
        ..PersonRecord::default()
    };
    rec.extras
        .insert("god_created".to_owned(), Value::Bool(true));
    host.db.upsert_person(pid, rec);
    let _ = host.db.set_person_location(pid, Some(lid));
    let pk = place_key(lid);
    divine_finish(
        host,
        "divine_create_cultivator",
        vec![pid.to_string()],
        format!("Divine decree birthed cultivator {name} ({pid}) at {pk}."),
        Some(pk),
    )
}

fn op_drop_relic_lure(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let lid = parse_place(host, args.target_id)?;
    let name = args
        .text
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("Fallen Heaven Relic");
    if take_checkpoint {
        capture_divine_checkpoint(host, "drop_relic_lure");
    }
    let raw_iid = host.db.alloc_id("items");
    let Some(iid) = ItemId::from_raw(raw_iid) else {
        return Err(("alloc_failed", "Item ID allocation failed.".to_owned()));
    };
    let mut rec = ItemRecord {
        id: iid.to_string(),
        name: Some(name.to_owned()),
        kind: Some("artifact".to_owned()),
        owner_id: None,
        tier: Some(args.amount.map_or(3, |t| (t.floor() as i64).clamp(1, 5))),
        grade: Some(2),
        unique: Some(true),
        qty: Some(1.0),
        value: Some(1_500.0),
        ..ItemRecord::default()
    };
    rec.lost = Some(true);
    rec.extras
        .insert("place_id".to_owned(), Value::String(place_key(lid)));
    rec.extras
        .insert("relic_lure".to_owned(), Value::Bool(true));
    host.db.upsert_item(iid, rec);
    host.db
        .world
        .w_meta
        .get_or_insert_with(Default::default)
        .insert("has_relic_lure".to_owned(), Value::Bool(true));
    let pk = place_key(lid);
    divine_finish(
        host,
        "divine_relic_lure",
        Vec::new(),
        format!("A radiant relic '{name}' ({iid}) descended upon {pk}."),
        Some(pk),
    )
}

fn op_found_sect(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let lid = parse_place(host, args.secondary_id)?;
    let founder_pid = parse_living_person(host, args.target_id)?;
    let f_str = founder_pid.to_string();
    let already_leads = host.db.sects.iter().any(|(_, s)| {
        s.status.as_deref().unwrap_or("active") == "active"
            && s.leader_id.as_deref() == Some(f_str.as_str())
    });
    if already_leads {
        return Err((
            "founder_already_sect_leader",
            format!("{founder_pid} already leads an active sect."),
        ));
    }
    let sect_name = args
        .text
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("Celestial Mandate Sect");
    if take_checkpoint {
        capture_divine_checkpoint(host, "found_sect");
    }
    let raw_sid = host.db.alloc_id("sects");
    let Some(sid) = SectId::from_raw(raw_sid) else {
        return Err(("alloc_failed", "Sect ID allocation failed.".to_owned()));
    };
    let s_str = sid.to_string();
    let region_id = host.db.places.get(lid).and_then(|p| p.region_id.clone());
    let sect = SectRecord {
        id: s_str.clone(),
        key: s_str.clone(),
        name: sect_name.to_owned(),
        status: Some("active".to_owned()),
        kind: Some("minor".to_owned()),
        alignment: Some("neutral".to_owned()),
        hq_place_id: Some(place_key(lid)),
        region_id,
        leader_id: Some(f_str.clone()),
        members: vec![f_str],
        founded_year: Some(i64::from(host.year)),
        ..SectRecord::default()
    };
    host.db.sects.insert_with_id(sid, sect);
    let _ = host.db.set_person_sect(founder_pid, Some(sid));
    if let Some(p) = host.db.people.get_mut(founder_pid) {
        p.sect_rank = Some("tong_chu".to_owned());
    }
    if let Some(pl) = host.db.places.get_mut(lid) {
        pl.holder = Some(Value::String(s_str.clone()));
    }
    let start_treasury = args.amount.unwrap_or(5_000.0).clamp(0.0, 1_000_000.0);
    if start_treasury > 0.0 {
        let _ = host.db.ledger.mint(
            &sim_state::Holder::Sect(sid),
            start_treasury,
            &MoneyCause::Custom("god_mode".to_owned()),
        );
    }
    let pk = place_key(lid);
    divine_finish(
        host,
        "divine_found_sect",
        vec![founder_pid.to_string()],
        format!("Divine decree founded sect '{sect_name}' ({sid}) at {pk} led by {founder_pid}."),
        Some(pk),
    )
}

fn op_shatter_sect(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let sid = parse_sect(host, args.target_id)?;
    let s_str = sid.to_string();
    if take_checkpoint {
        capture_divine_checkpoint(host, "shatter_sect");
    }
    let abs_s = abs_season(host);
    let (hq, sect_name, held_regions, held_places) = if let Some(s) = host.db.sects.get_mut(sid) {
        s.status = Some("fallen".to_owned());
        s.fell_year = Some(i64::from(host.year));
        s.extras.insert("fell_abs_season".to_owned(), json!(abs_s));
        s.leader_id = None;
        let regs = s.regions.clone();
        let hq = s.hq_place_id.clone();
        let nm = s.name.clone();
        let pls: Vec<String> = host
            .db
            .places
            .iter()
            .filter(|(_, pl)| pl.holder.as_ref().and_then(Value::as_str) == Some(s_str.as_str()))
            .map(|(_, pl)| pl.id.clone())
            .collect();
        (hq, nm, regs, pls)
    } else {
        (None, s_str.clone(), Vec::new(), Vec::new())
    };
    // Release held territories cleanly via `map_change::transfer` (fires `on_holder_changed`).
    let mut transfer_all = |targets: Vec<String>| {
        for t in targets {
            let _ = sim_world::provinces::map_change::transfer(
                &mut host.db,
                &t,
                "",
                host.year,
                host.season,
                sim_world::provinces::map_change::CAUSE_GOD_SHATTER,
            );
        }
    };
    transfer_all(held_regions);
    transfer_all(held_places);
    // Close active wars referencing the shattered sect while preserving loyalist `sect_id` (Mutation Bug #6).
    if let Some(w_wars) = host.db.world.w_wars.as_mut()
        && let Some(Value::Array(list)) = w_wars.get_mut(&"wars".to_owned())
    {
        list.retain(|w| {
            w.get("a").and_then(Value::as_str) != Some(s_str.as_str())
                && w.get("d").and_then(Value::as_str) != Some(s_str.as_str())
        });
    }
    log_divine_event(
        host,
        "divine_shatter_sect",
        Vec::new(),
        format!("Divine wrath shattered {sect_name} ({sid})."),
        hq,
    );
    Ok(format!("shattered sect {sid} ({sect_name})"))
}

fn op_bless_bloodline(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let lineage = args
        .text
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("Blessed Lineage");
    if take_checkpoint {
        capture_divine_checkpoint(host, "bless_bloodline");
    }
    if let Some(p) = host.db.people.get_mut(pid) {
        p.extras.insert(
            "blessed_bloodline".to_owned(),
            json!({
                "lineage_name": lineage,
                "cult_bonus": 0.15,
                "bt_bonus": 0.08,
                "blessed_year": host.year,
            }),
        );
    }
    let loc = person_loc(host, pid);
    log_divine_event(
        host,
        "divine_bless_bloodline",
        vec![pid.to_string()],
        format!("Divine decree blessed the bloodline '{lineage}' of {pid}."),
        loc,
    );
    Ok(format!("blessed bloodline '{lineage}' on {pid}"))
}
