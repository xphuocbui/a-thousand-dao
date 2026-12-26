//! Real unseen news, regional rumour, person-deed, and history-lore retrieval for
//! `share_news`, `drink_rumour`, `describe_person`, and `ask_history_lore` (`RC4B-P2-14`).

use serde_json::{Value, json};
use sim_core::PersonId;
use sim_data::{DataVal, EventRecord, PersonRecord};
use sim_state::WorldDb;
use sim_world::memories::record_memory;

use crate::interaction::season_tick::compute_npc_opinion;
use crate::interaction::verb_effects::EffCtx;
use crate::interaction::verbs::VerbExecReq;

/// Retrieved bilingual lore/news/description snippet returned to `verbs.rs` for `outcome.line`.
#[derive(Debug, Default, Clone)]
pub(super) struct LoreSnippet {
    pub(super) text_vi: String,
    pub(super) text_en: String,
    pub(super) history_text: String,
}

fn read_seen_list(actor: &PersonRecord, key: &str) -> Vec<String> {
    actor
        .extras
        .get(key)
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

fn push_seen_ids(db: &mut WorldDb, actor_id: PersonId, key: &str, ids: &[String]) {
    if ids.is_empty() {
        return;
    }
    if let Some(p) = db.people.get_mut(actor_id) {
        let mut arr = p
            .extras
            .get(key)
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        for id in ids {
            if !arr.iter().any(|v| v.as_str() == Some(id.as_str())) {
                arr.push(Value::String(id.clone()));
            }
        }
        p.extras.insert(key.to_owned(), Value::Array(arr));
    }
}

fn is_hidden_chronicle(ev: &EventRecord) -> bool {
    ev.data
        .as_ref()
        .and_then(|d| d.get("hidden"))
        .and_then(Value::as_bool)
        == Some(true)
        || ev.extras.get("hidden").and_then(Value::as_bool) == Some(true)
}

fn event_bilingual_text(ev: &EventRecord) -> (String, String) {
    let base = ev.text.trim().trim_end_matches('.');
    let vi = ev
        .text_params
        .as_ref()
        .and_then(|tp| tp.get("vi"))
        .and_then(Value::as_str)
        .or_else(|| {
            ev.data
                .as_ref()
                .and_then(|d| d.get("headline_vi").or_else(|| d.get("text_vi")))
                .and_then(Value::as_str)
        })
        .map(|s| s.trim().trim_end_matches('.'))
        .filter(|s| !s.is_empty())
        .unwrap_or(base)
        .to_owned();
    let en = ev
        .text_params
        .as_ref()
        .and_then(|tp| tp.get("en"))
        .and_then(Value::as_str)
        .or_else(|| {
            ev.data
                .as_ref()
                .and_then(|d| d.get("headline_en").or_else(|| d.get("text_en")))
                .and_then(Value::as_str)
        })
        .map(|s| s.trim().trim_end_matches('.'))
        .filter(|s| !s.is_empty())
        .unwrap_or(base)
        .to_owned();
    (vi, en)
}

fn ev_mentions_str(list: &[Value], needle: &str) -> bool {
    !needle.is_empty() && list.iter().any(|v| v.as_str() == Some(needle))
}

/// Checks `ev.data` and `ev.extras` sect fields (`EventRecord` has no top-level `sects`, `RC15-4B-P2-08`).
fn ev_mentions_sect(ev: &EventRecord, sect_id: &str) -> bool {
    if sect_id.is_empty() {
        return false;
    }
    if let Some(data) = ev.data.as_ref().and_then(Value::as_object) {
        for key in [
            "sect_id",
            "host_sect_id",
            "sect",
            "attacker",
            "defender",
            "attacker_id",
            "defender_id",
        ] {
            if data.get(key).and_then(Value::as_str) == Some(sect_id) {
                return true;
            }
        }
        if data
            .get("sects")
            .and_then(Value::as_array)
            .is_some_and(|arr| ev_mentions_str(arr, sect_id))
        {
            return true;
        }
    }
    if ev.extras.get("sect_id").and_then(Value::as_str) == Some(sect_id) {
        return true;
    }
    ev.extras
        .get("sects")
        .and_then(Value::as_array)
        .is_some_and(|arr| ev_mentions_str(arr, sect_id))
}

fn pull_unseen_news(
    req: &mut VerbExecReq<'_>,
    actor: &PersonRecord,
    npc: &PersonRecord,
) -> Option<(String, String, String)> {
    let seen_ev = read_seen_list(actor, "seen_news_events");
    let npc_place = npc.location_id.as_deref().unwrap_or("");
    let npc_sect = npc.sect_id.as_deref().unwrap_or("");
    let all_evs: Vec<&EventRecord> = req.db.events.iter().map(|(_, ev)| ev).collect();
    for ev in all_evs.into_iter().rev() {
        if ev.id.is_empty() || seen_ev.iter().any(|s| s == &ev.id) || is_hidden_chronicle(ev) {
            continue;
        }
        let etype = ev.event_type.as_deref().unwrap_or("");
        if etype.starts_with("interaction_") || etype == "player_born" {
            continue;
        }
        let ev_abs = ev.year * 4 + ev.season;
        if ev_abs > req.abs_season {
            continue;
        }
        let is_scripted = ev
            .data
            .as_ref()
            .and_then(|d| d.get("scripted"))
            .and_then(Value::as_bool)
            == Some(true);
        let is_news = ev.news == Some(true) || is_scripted;
        let max_age = if is_news { 8 } else { 4 };
        if req.abs_season - ev_abs > max_age {
            continue;
        }
        let relevant = is_news
            || ev_mentions_str(&ev.places, npc_place)
            || ev.place.as_ref().and_then(Value::as_str) == Some(npc_place)
            || ev_mentions_sect(ev, npc_sect);
        if !relevant {
            continue;
        }
        let (vi, en) = event_bilingual_text(ev);
        if vi.is_empty() && en.is_empty() {
            continue;
        }
        let eid = ev.id.clone();
        push_seen_ids(
            req.db,
            req.actor_id,
            "seen_news_events",
            std::slice::from_ref(&eid),
        );
        return Some((eid, vi, en));
    }

    // Fallback: unseen authored regional rumour matching speaker's sect/region.
    let seen_rr = read_seen_list(actor, "seen_regional_rumours");
    let speaker_sect_key = npc
        .parsed_sect_id()
        .and_then(|sid| req.db.sects.get(sid))
        .map_or("", |s| s.key.as_str());
    let region_id = npc
        .location_id
        .as_deref()
        .and_then(crate::data_cache::parse_place_id_any)
        .and_then(|pl| req.db.places.get(pl))
        .and_then(|pl| pl.region_id.as_deref())
        .and_then(|r| r.strip_prefix('r'))
        .and_then(|d| d.parse::<u32>().ok());
    let closed_stories: Vec<String> = req
        .db
        .event_store
        .stories
        .values()
        .filter(|s| s.status != "active")
        .map(|s| s.story_id.clone())
        .collect();
    let world_flags: Vec<String> = req
        .db
        .event_store
        .flags
        .values()
        .filter(|f| {
            f.scope_id == "world"
                && crate::events::conditions::has_flag_active(
                    req.db,
                    "world",
                    &f.name,
                    req.abs_season,
                )
        })
        .map(|f| f.name.clone())
        .collect();

    let picked = req.dialogue.regional_rumours.iter().find(|r| {
        if r.id.is_empty()
            || r.text.trim().is_empty()
            || seen_rr.iter().any(|s| s == &r.id)
            || (!r.story_id.is_empty() && closed_stories.iter().any(|s| s == &r.story_id))
        {
            return false;
        }
        let local = (!r.sect_key.is_empty() && r.sect_key == speaker_sect_key)
            || (r.region_id != 0 && region_id == Some(r.region_id));
        let req_ok = r
            .requires_flags
            .iter()
            .all(|f| world_flags.iter().any(|wf| wf == f));
        let forb_ok = !r
            .forbidden_flags
            .iter()
            .any(|f| world_flags.iter().any(|wf| wf == f));
        local && req_ok && forb_ok
    });
    if let Some(rr) = picked {
        let rrid = rr.id.clone();
        let vi = rr.text.trim().trim_end_matches('.').to_owned();
        let cached = crate::data_cache::get_cached_story_data();
        let fallback_ov = crate::data_cache::get_dialogue_overlays();
        let overlays = cached
            .as_deref()
            .map_or(fallback_ov.as_ref(), |c| &c.dialogue_overlays);
        let en = overlays
            .en
            .as_ref()
            .and_then(|ov| ov.regional_rumours.iter().find(|x| x.id == rrid))
            .map(|x| x.text.trim().trim_end_matches('.').to_owned())
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| vi.clone());
        push_seen_ids(
            req.db,
            req.actor_id,
            "seen_regional_rumours",
            std::slice::from_ref(&rrid),
        );
        return Some((rrid, vi, en));
    }
    None
}

/// Handles `share_news` for `news` and `command_mortals`.
pub(super) fn apply_share_news(req: &mut VerbExecReq<'_>, eff: &DataVal, ec: &mut EffCtx<'_>) {
    let source = eff.get("source").and_then(DataVal::as_str).unwrap_or("");
    if let Some((_id, vi, en)) = pull_unseen_news(req, ec.actor, ec.npc) {
        *ec.lore_snippet = Some(LoreSnippet {
            text_vi: vi,
            text_en: en,
            history_text: String::new(),
        });
        record_memory(
            req.db,
            req.actor_id,
            json!({ "yr": req.year, "kind": "share_news", "other_id": req.npc_id.to_string() }),
        );
    } else if ec.vdef.id == "news" && source.is_empty() {
        *ec.result_override = Some("nothing_new");
    } else {
        let pl_name = ec
            .actor
            .location_id
            .as_deref()
            .and_then(crate::data_cache::parse_place_id_any)
            .and_then(|pid| req.db.places.get(pid))
            .map_or("this region", |pl| pl.name.as_str());
        *ec.lore_snippet = Some(LoreSnippet {
            text_vi: format!("Tình hình quanh {pl_name} tạm yên ổn."),
            text_en: format!("All remains calm around {pl_name}."),
            history_text: String::new(),
        });
        record_memory(
            req.db,
            req.actor_id,
            json!({ "yr": req.year, "kind": "share_news", "other_id": req.npc_id.to_string() }),
        );
    }
}

/// Handles `drink_rumour` (`drink_with`), rolling deterministic `chance` to leak unseen news.
pub(super) fn apply_drink_rumour(req: &mut VerbExecReq<'_>, eff: &DataVal, ec: &mut EffCtx<'_>) {
    let chance = eff.get("chance").and_then(DataVal::as_f64).unwrap_or(0.5);
    let triggered = if chance >= 1.0 {
        true
    } else if chance <= 0.0 {
        false
    } else {
        let wseed = req
            .db
            .world
            .w_meta
            .as_ref()
            .and_then(|m| m.get("seed"))
            .and_then(Value::as_u64)
            .unwrap_or(0);
        let mut rng = sim_core::GodotPcg32::keyed(
            wseed,
            &format!(
                "drink_rumour:{}:{}:{}",
                req.actor_id, req.npc_id, req.abs_season
            ),
        );
        f64::from(rng.randf()) < chance
    };
    if triggered && let Some((_id, vi, en)) = pull_unseen_news(req, ec.actor, ec.npc) {
        *ec.lore_snippet = Some(LoreSnippet {
            text_vi: vi,
            text_en: en,
            history_text: String::new(),
        });
    }
    record_memory(
        req.db,
        req.actor_id,
        json!({ "yr": req.year, "kind": "drink_rumour", "other_id": req.npc_id.to_string() }),
    );
}

/// Handles `describe_person` (`about`), returning person profile, opinion, and latest unseen deed.
pub(super) fn apply_describe_person(req: &mut VerbExecReq<'_>, ec: &mut EffCtx<'_>) {
    let target_pid = req
        .param
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(|raw| {
            raw.parse::<PersonId>().ok().or_else(|| {
                req.db
                    .people
                    .iter()
                    .find(|(_, p)| p.cast_key.as_deref() == Some(raw) || p.name == raw)
                    .map(|(id, _)| id)
            })
        })
        .filter(|&pid| pid != req.actor_id && pid != req.npc_id)
        .or_else(|| {
            req.db.ties_by_person(req.actor_id).iter().find_map(|&tid| {
                req.db
                    .ties
                    .get(tid)
                    .and_then(|t| sim_world::ties::ties_ops::other_endpoint(t, req.actor_id))
                    .filter(|&oid| {
                        oid != req.npc_id
                            && req
                                .db
                                .people
                                .get(oid)
                                .is_some_and(|p| p.alive && !p.is_beast)
                    })
            })
        });
    let Some(tpid) = target_pid else {
        *ec.result_override = Some("nothing_new");
        return;
    };
    let Some(target) = req.db.people.get(tpid).cloned() else {
        *ec.result_override = Some("nothing_new");
        return;
    };
    let t_str = tpid.to_string();
    let seen_deeds = read_seen_list(ec.actor, "seen_person_deeds");
    let deed = req
        .db
        .events
        .iter()
        .map(|(_, ev)| ev)
        .collect::<Vec<_>>()
        .into_iter()
        .rev()
        .find(|ev| {
            !ev.id.is_empty()
                && !seen_deeds.iter().any(|s| s == &ev.id)
                && !is_hidden_chronicle(ev)
                && !ev.text.trim().is_empty()
                && ev_mentions_str(&ev.people, &t_str)
        })
        .map(|ev| {
            let (vi, en) = event_bilingual_text(ev);
            (ev.id.clone(), vi, en)
        });
    if let Some((ref eid, _, _)) = deed {
        push_seen_ids(
            req.db,
            req.actor_id,
            "seen_person_deeds",
            std::slice::from_ref(eid),
        );
    }
    push_seen_ids(
        req.db,
        req.actor_id,
        "rumour_seen_people",
        std::slice::from_ref(&t_str),
    );
    let sect_name_vi = target
        .parsed_sect_id()
        .and_then(|sid| req.db.sects.get(sid))
        .map(|s| s.name.trim())
        .filter(|s| !s.is_empty())
        .unwrap_or("Tán tu");
    let sect_name_en = target
        .parsed_sect_id()
        .and_then(|sid| req.db.sects.get(sid))
        .map(|s| s.name.trim())
        .filter(|s| !s.is_empty())
        .unwrap_or("Rogue Cultivator");
    let place_name = target
        .location_id
        .as_deref()
        .and_then(crate::data_cache::parse_place_id_any)
        .and_then(|pl| req.db.places.get(pl))
        .map_or("", |pl| pl.name.as_str());
    let op = compute_npc_opinion(req.db, ec.npc, &target, req.abs_season).round() as i64;
    let (mut vi, mut en) = if place_name.is_empty() {
        (
            format!("{} ({sect_name_vi}, ấn tượng {op:+})", target.name),
            format!("{} ({sect_name_en}, opinion {op:+})", target.name),
        )
    } else {
        (
            format!(
                "{} ({sect_name_vi}, tại {place_name}, ấn tượng {op:+})",
                target.name
            ),
            format!(
                "{} ({sect_name_en}, at {place_name}, opinion {op:+})",
                target.name
            ),
        )
    };
    if let Some((_, d_vi, d_en)) = deed {
        if !d_vi.is_empty() {
            vi = format!("{vi}: {d_vi}.");
        }
        if !d_en.is_empty() {
            en = format!("{en}: {d_en}.");
        }
    }
    *ec.lore_snippet = Some(LoreSnippet {
        text_vi: vi,
        text_en: en,
        history_text: String::new(),
    });
    record_memory(
        req.db,
        req.actor_id,
        json!({ "yr": req.year, "kind": "describe_person", "other_id": req.npc_id.to_string(), "target_id": t_str }),
    );
}

/// Handles `ask_history_lore` (`ask_history`), pulling up to `max_events` unseen historical records.
pub(super) fn apply_ask_history_lore(
    req: &mut VerbExecReq<'_>,
    eff: &DataVal,
    ec: &mut EffCtx<'_>,
) {
    let max_events = eff
        .get("max_events")
        .and_then(DataVal::as_i64)
        .unwrap_or(2)
        .clamp(1, 5) as usize;
    let seen = read_seen_list(ec.actor, "seen_history_events");
    let npc_id_str = req.npc_id.to_string();
    let npc_sect = ec.npc.sect_id.as_deref().unwrap_or("");
    let npc_place = ec.npc.location_id.as_deref().unwrap_or("");
    let all_evs: Vec<&EventRecord> = req.db.events.iter().map(|(_, ev)| ev).collect();
    let mut picked_ids = Vec::new();
    let mut lines_vi = Vec::new();
    let mut lines_en = Vec::new();
    for ev in all_evs.into_iter().rev() {
        if ev.id.is_empty()
            || seen.iter().any(|s| s == &ev.id)
            || picked_ids.iter().any(|s| s == &ev.id)
            || is_hidden_chronicle(ev)
        {
            continue;
        }
        let etype = ev.event_type.as_deref().unwrap_or("");
        if etype.starts_with("interaction_") || etype == "player_born" {
            continue;
        }
        let is_world_lore = ev.news == Some(true)
            || ev
                .data
                .as_ref()
                .and_then(|d| d.get("scripted"))
                .and_then(Value::as_bool)
                == Some(true);
        let relevant = ev_mentions_str(&ev.people, &npc_id_str)
            || ev_mentions_sect(ev, npc_sect)
            || ev_mentions_str(&ev.places, npc_place)
            || ev.place.as_ref().and_then(Value::as_str) == Some(npc_place)
            || is_world_lore;
        if !relevant {
            continue;
        }
        let (vi, en) = event_bilingual_text(ev);
        if vi.is_empty() && en.is_empty() {
            continue;
        }
        picked_ids.push(ev.id.clone());
        lines_vi.push(vi);
        lines_en.push(en);
        if picked_ids.len() >= max_events {
            break;
        }
    }
    if picked_ids.is_empty() {
        *ec.result_override = Some("nothing_new");
        return;
    }
    push_seen_ids(req.db, req.actor_id, "seen_history_events", &picked_ids);
    let summary_vi = lines_vi.join("; ");
    let summary_en = lines_en.join("; ");
    let history_text = if req.locale.starts_with("en") {
        summary_en.clone()
    } else {
        summary_vi.clone()
    };
    *ec.lore_snippet = Some(LoreSnippet {
        text_vi: summary_vi,
        text_en: summary_en,
        history_text,
    });
    record_memory(
        req.db,
        req.actor_id,
        json!({ "yr": req.year, "kind": "ask_history_lore", "other_id": npc_id_str }),
    );
}
