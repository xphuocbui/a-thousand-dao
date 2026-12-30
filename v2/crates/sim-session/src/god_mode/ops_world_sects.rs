//! Sect politics/treasury, storyteller presets, and creative-forge divine operations.

use serde_json::{Value, json};
use sim_core::SectId;
use sim_state::MoneyCause;
use sim_world::sects::wars::{WarRecord, open_war};

use crate::SimHost;
use crate::god_mode::{
    GodModeArgs, VALID_SECT_POLITICS_ACTIONS, VALID_SECT_RELATIONS, abs_season, display,
    log_divine_event_with_data, mark_sect_divine_touched, parse_living_person, parse_place,
    parse_sect, place_key,
};

use super::divine_finish;

#[path = "ops_world_forge.rs"]
mod ops_world_forge;
#[path = "ops_world_shatter.rs"]
mod ops_world_shatter;
pub(super) use ops_world_forge::{
    op_bless_bloodline, op_create_cultivator, op_drop_relic_lure, op_set_storyteller_rules,
};
pub(super) use ops_world_shatter::{op_found_sect, op_shatter_sect};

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

fn ensure_sect_active(host: &SimHost, sid: SectId) -> Result<(), (&'static str, String)> {
    if host
        .db
        .sects
        .get(sid)
        .is_none_or(|s| s.status.as_deref() != Some("active"))
    {
        return Err(("sect_fallen", format!("Sect '{sid}' is not active.")));
    }
    Ok(())
}

fn force_close_wars_between(host: &mut SimHost, sid: SectId, oid: SectId, outcome: &str) {
    let a_s = sid.to_string();
    let b_s = oid.to_string();
    let mut closed = Vec::new();
    if let Some(w_wars) = host.db.world.w_wars.as_mut()
        && let Some(Value::Array(list)) = w_wars.get_mut("wars")
    {
        list.retain(|w| {
            let wa = w
                .get("a")
                .or_else(|| w.get("attacker"))
                .and_then(Value::as_str);
            let wd = w
                .get("d")
                .or_else(|| w.get("defender"))
                .and_then(Value::as_str);
            let hit = (wa == Some(a_s.as_str()) && wd == Some(b_s.as_str()))
                || (wa == Some(b_s.as_str()) && wd == Some(a_s.as_str()));
            if hit {
                closed.push(w.clone());
                false
            } else {
                true
            }
        });
    }
    for (x, y_s) in [(sid, b_s.as_str()), (oid, a_s.as_str())] {
        if let Some(s) = host.db.sects.get_mut(x)
            && let Some(Value::Array(ws)) = s.wars.as_mut()
        {
            ws.retain(|v| v.as_str() != Some(y_s));
        }
    }
    if !closed.is_empty() {
        let wl = host
            .db
            .world
            .w_world_ledgers
            .get_or_insert_with(Default::default);
        let mut hist = wl
            .get("wars")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        for mut w in closed {
            if let Some(obj) = w.as_object_mut() {
                obj.insert("end_year".to_owned(), json!(host.year));
                obj.insert("end_season".to_owned(), json!(host.season));
                obj.insert("outcome".to_owned(), json!(outcome));
            }
            hist.push(w);
        }
        wl.insert("wars".to_owned(), Value::Array(hist));
    }
}

fn sects_are_at_war(host: &SimHost, sid: SectId, oid: SectId) -> bool {
    let a_s = sid.to_string();
    let b_s = oid.to_string();
    if let Some(w_wars) = host.db.world.w_wars.as_ref()
        && let Some(Value::Array(list)) = w_wars.get("wars")
        && list.iter().any(|w| {
            let wa = w
                .get("a")
                .or_else(|| w.get("attacker"))
                .and_then(Value::as_str);
            let wd = w
                .get("d")
                .or_else(|| w.get("defender"))
                .and_then(Value::as_str);
            (wa == Some(a_s.as_str()) && wd == Some(b_s.as_str()))
                || (wa == Some(b_s.as_str()) && wd == Some(a_s.as_str()))
        })
    {
        return true;
    }
    host.db
        .sects
        .get(sid)
        .and_then(|s| s.wars.as_ref()?.as_array())
        .is_some_and(|ws| ws.iter().any(|v| v.as_str() == Some(b_s.as_str())))
}

pub(super) fn op_edit_sect_politics(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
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
    ensure_sect_active(host, sid)?;
    match action {
        "set_relation" => {
            let oid = parse_sect(host, args.secondary_id)?;
            ensure_sect_active(host, oid)?;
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
                    // RC16-5B-14: direct divine war closure + symmetric truce/attitude update
                    // independent of mortal player sect rank/standing.
                    force_close_wars_between(
                        host,
                        sid,
                        oid,
                        if rel == "truce" {
                            "divine_truce"
                        } else {
                            "divine_peace"
                        },
                    );
                    let truce_until = abs_season(host) + 20;
                    for (x, y) in [(sid, oid), (oid, sid)] {
                        if let Some(s) = host.db.sects.get_mut(x) {
                            let y_s = y.to_string();
                            let mut tr = s
                                .truce
                                .as_ref()
                                .and_then(Value::as_object)
                                .cloned()
                                .unwrap_or_default();
                            if rel == "truce" {
                                tr.insert(y_s.clone(), json!(truce_until));
                            } else {
                                tr.remove(&y_s);
                            }
                            s.truce = Some(Value::Object(tr));
                            let mut att = s
                                .attitude
                                .as_ref()
                                .and_then(Value::as_object)
                                .cloned()
                                .unwrap_or_default();
                            let prev = att.get(&y_s).and_then(Value::as_f64).unwrap_or(0.0);
                            att.insert(y_s, json!(prev.max(0.0).clamp(-100.0, 100.0)));
                            s.attitude = Some(Value::Object(att));
                        }
                    }
                }
                "pact" => {
                    force_close_wars_between(host, sid, oid, "divine_pact");
                    for (x, y) in [(sid, oid), (oid, sid)] {
                        if let Some(s) = host.db.sects.get_mut(x) {
                            let y_s = y.to_string();
                            if let Some(tr) = s.truce.as_mut().and_then(Value::as_object_mut) {
                                tr.remove(&y_s);
                            }
                            let mut att = s
                                .attitude
                                .as_ref()
                                .and_then(Value::as_object)
                                .cloned()
                                .unwrap_or_default();
                            let prev = att.get(&y_s).and_then(Value::as_f64).unwrap_or(0.0);
                            att.insert(y_s, json!(prev.max(40.0).clamp(-100.0, 100.0)));
                            s.attitude = Some(Value::Object(att));
                        }
                    }
                }
                "feud" => {
                    // RC14-5B-18: close any active war cleanly before setting relation = "feud".
                    force_close_wars_between(host, sid, oid, "divine_feud");
                    for (x, y) in [(sid, oid), (oid, sid)] {
                        if let Some(s) = host.db.sects.get_mut(x) {
                            let mut att = s
                                .attitude
                                .as_ref()
                                .and_then(Value::as_object)
                                .cloned()
                                .unwrap_or_default();
                            let y_s = y.to_string();
                            let prev = att.get(&y_s).and_then(Value::as_f64).unwrap_or(0.0);
                            att.insert(y_s, json!((prev - 40.0).clamp(-100.0, 100.0)));
                            s.attitude = Some(Value::Object(att));
                        }
                    }
                }
                _ => {}
            }
            set_sect_rel_entry(host, sid, oid, &rel);
            set_sect_rel_entry(host, oid, sid, &rel);
            mark_sect_divine_touched(host, sid);
            mark_sect_divine_touched(host, oid);
            let s_name = display::sect_label(&host.db, sid);
            let o_name = display::sect_label(&host.db, oid);
            let rel_lbl =
                display::sect_relation_label(&rel, crate::views::Lang::of(&host.settings.locale));
            let msg =
                format!("Divine decree set diplomacy between {s_name} and {o_name} to {rel_lbl}.");
            log_divine_event_with_data(
                host,
                "divine_edit_sect_politics",
                Vec::new(),
                msg.clone(),
                None,
                Some(
                    json!({"sect_id": sid.to_string(), "secondary_sect_id": oid.to_string(), "divine": true}),
                ),
            );
            Ok(msg)
        }
        "force_succession" => {
            let explicit = args
                .secondary_id
                .filter(|s| !s.trim().is_empty())
                .map(|s| parse_living_person(host, Some(s)))
                .transpose()?;
            let srec = host.db.sects.get(sid);
            let cur_leader = srec.and_then(|s| s.leader_id.as_deref());
            // RC14-5B-18: reject naming the already-sitting leader as successor.
            if let Some(e) = explicit
                && cur_leader == Some(e.to_string().as_str())
            {
                return Err((
                    "already_leader",
                    format!("{e} is already the sitting leader of {sid}."),
                ));
            }
            let has_cand = explicit.is_some_and(|e| {
                host.db
                    .people
                    .get(e)
                    .is_some_and(|p| p.alive && !p.is_beast && p.parsed_sect_id() == Some(sid))
            }) || (explicit.is_none()
                && host.db.by_sect(sid).iter().any(|&pid| {
                    cur_leader != Some(pid.to_string().as_str())
                        && host
                            .db
                            .people
                            .get(pid)
                            .is_some_and(|p| p.alive && !p.is_beast)
                }));
            if !has_cand {
                return Err((
                    "succession_failed",
                    format!("Sect '{sid}' has no eligible surviving successor."),
                ));
            }
            let chosen = sim_world::sects::succession::force_succession(
                &mut host.db,
                sid,
                explicit,
                "divine_decree",
                host.year,
                host.season,
            )
            .map_err(|e| ("succession_failed", e.to_string()))?;
            mark_sect_divine_touched(host, sid);
            let s_name = display::sect_label(&host.db, sid);
            let msg = match chosen {
                Some(npid) => format!(
                    "Divine decree enthroned {} as leader of {s_name}.",
                    display::person_label(&host.db, npid)
                ),
                None => format!("Divine decree forced leadership succession in {s_name}."),
            };
            log_divine_event_with_data(
                host,
                "divine_edit_sect_politics",
                chosen.map(|p| vec![p.to_string()]).unwrap_or_default(),
                msg.clone(),
                None,
                Some(json!({"sect_id": sid.to_string(), "divine": true})),
            );
            Ok(msg)
        }
        "force_rebellion" => {
            let lord_sid = host
                .db
                .sects
                .get(sid)
                .and_then(|s| s.lord_id.as_deref())
                .and_then(|s| s.parse::<SectId>().ok())
                .ok_or((
                    "not_a_vassal",
                    format!("Sect '{sid}' has no overlord to rebel against."),
                ))?;
            ensure_sect_active(host, lord_sid)?;
            if host
                .db
                .sects
                .get(sid)
                .and_then(|s| s.loyalty_state.as_ref()?.as_str())
                == Some("rebelling")
                || sects_are_at_war(host, sid, lord_sid)
            {
                return Err((
                    "already_rebelling",
                    format!("Sect '{sid}' is already rebelling against '{lord_sid}'."),
                ));
            }
            if let Some(s) = host.db.sects.get_mut(sid) {
                s.loyalty_state = Some(json!("rebelling"));
            }
            open_war(
                &mut host.db,
                &WarRecord {
                    attacker: sid,
                    defender: lord_sid,
                    goal: "rebellion".to_owned(),
                    target_region: None,
                    warscore: 0,
                    goal_threshold: 100,
                    started_year: host.year,
                    started_season: host.season,
                },
            );
            // RC14-5B-18: set mutual `relation = "war"` on rebellion so `sect.relation` matches `w_wars`.
            set_sect_rel_entry(host, sid, lord_sid, "war");
            set_sect_rel_entry(host, lord_sid, sid, "war");
            mark_sect_divine_touched(host, sid);
            mark_sect_divine_touched(host, lord_sid);
            let s_name = display::sect_label(&host.db, sid);
            let l_name = display::sect_label(&host.db, lord_sid);
            let msg = format!("Divine decree incited {s_name} to rebel against {l_name}.");
            log_divine_event_with_data(
                host,
                "divine_edit_sect_politics",
                Vec::new(),
                msg.clone(),
                None,
                Some(json!({"sect_id": sid.to_string(), "divine": true})),
            );
            Ok(msg)
        }
        "set_vassal_loyalty" => {
            if host
                .db
                .sects
                .get(sid)
                .and_then(|s| s.lord_id.as_deref())
                .is_none_or(str::is_empty)
            {
                return Err((
                    "not_a_vassal",
                    format!("Sect '{sid}' is not a vassal sect."),
                ));
            }
            let loy_raw = args.amount.unwrap_or(50.0);
            if !loy_raw.is_finite() {
                return Err((
                    "invalid_amount",
                    "vassal loyalty must be finite.".to_owned(),
                ));
            }
            let loy = loy_raw.clamp(0.0, 100.0);
            if let Some(s) = host.db.sects.get_mut(sid) {
                s.loyalty = Some(loy);
            }
            mark_sect_divine_touched(host, sid);
            let s_name = display::sect_label(&host.db, sid);
            let msg = format!("Divine decree set vassal loyalty of {s_name} to {loy:.0}.");
            log_divine_event_with_data(
                host,
                "divine_edit_sect_politics",
                Vec::new(),
                msg.clone(),
                None,
                Some(json!({"sect_id": sid.to_string(), "divine": true})),
            );
            Ok(msg)
        }
        _ => Err(("invalid_action", format!("Invalid sect action '{action}'."))),
    }
}

pub(super) fn op_edit_sect_treasury(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let sid = parse_sect(host, args.target_id)?;
    ensure_sect_active(host, sid)?;
    let delta = args.amount.unwrap_or(1_000.0);
    if !delta.is_finite() || delta == 0.0 || delta.abs() > 1_000_000.0 {
        return Err(("invalid_amount", format!("Invalid treasury delta {delta}.")));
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
    mark_sect_divine_touched(host, sid);
    let s_name = display::sect_label(&host.db, sid);
    let msg = format!("Divine decree adjusted {s_name} treasury by {delta:+.0} spirit stones.");
    log_divine_event_with_data(
        host,
        "divine_edit_sect_treasury",
        Vec::new(),
        msg.clone(),
        None,
        Some(json!({"sect_id": sid.to_string(), "divine": true})),
    );
    Ok(msg)
}

pub(super) fn op_shift_land_qi(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let lid = parse_place(host, args.target_id)?;
    let mult = args.amount.unwrap_or(1.5);
    if !mult.is_finite() || mult <= 0.0 || mult > 20.0 {
        return Err(("invalid_qi_mult", format!("Invalid qi_mult {mult}.")));
    }
    let reset = args.flag.unwrap_or(false);
    let new_mult = if let Some(pl) = host.db.places.get_mut(lid) {
        if reset {
            pl.extras.shift_remove("qi_mult_divine");
            if let Some(Value::Object(qi)) = pl.qi.as_mut() {
                qi.remove("qi_mult_divine");
                qi.remove("divine_qi_mult");
            }
            1.0
        } else {
            let cur = pl
                .extras
                .get("qi_mult_divine")
                .or_else(|| pl.qi.as_ref()?.get("qi_mult_divine"))
                .or_else(|| pl.qi.as_ref()?.get("divine_qi_mult"))
                .and_then(Value::as_f64)
                .unwrap_or(1.0);
            let m = (cur * mult).clamp(0.25, 5.0);
            // Canonical top-level `qi_mult_divine` (`god_mode_ops.gd:4067`, `RC505-P1-24`).
            pl.extras.insert("qi_mult_divine".to_owned(), json!(m));
            if let Some(Value::Object(qi)) = pl.qi.as_mut() {
                qi.insert("qi_mult_divine".to_owned(), json!(m));
                qi.remove("divine_qi_mult");
            }
            m
        }
    } else {
        1.0
    };
    let pk = place_key(lid);
    let pl_name = display::place_label(&host.db, lid);
    divine_finish(
        host,
        "divine_shift_land_qi",
        Vec::new(),
        format!("Divine decree shifted Qi multiplier at {pl_name} to {new_mult:.2}x."),
        Some(pk),
    )
}
