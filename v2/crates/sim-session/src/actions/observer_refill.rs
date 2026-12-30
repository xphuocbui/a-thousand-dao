//! `T-080` Watchlist Auto-Refill heir/rival suggestions on death and Run Until cap/scope control.
//!
//! Hosted as a sibling module of `actions/observer.rs` (`<= 780` LOC hard cap).

use std::collections::BTreeSet;

use serde_json::{Value, json};
use sim_api::ObserverRefillCandidateDto;
use sim_core::{OrdMap, PersonId};
use sim_state::WorldDb;

#[path = "observer_run_until.rs"]
mod observer_run_until;
pub(crate) use self::observer_run_until::{
    collect_watchlist_refill_views, finish_observer_tick, handle_observer_pacing_misc_op,
};

use crate::views::Lang;

fn push_cand(
    dst: &mut Vec<ObserverRefillCandidateDto>,
    seen: &mut BTreeSet<String>,
    db: &WorldDb,
    pid: PersonId,
    relation_kind: &'static str,
    reason: String,
) {
    let id_s = pid.to_string();
    if !seen.insert(id_s.clone()) {
        return;
    }
    let Some(p) = db.people.get(pid) else {
        return;
    };
    if !p.alive || p.is_beast || p.extras.get("ascended").and_then(Value::as_bool) == Some(true) {
        return;
    }
    dst.push(ObserverRefillCandidateDto {
        person_id: id_s,
        name: crate::views::display_person_name(p),
        relation_kind: relation_kind.to_owned(),
        realm_index: p.realm_index.clamp(0, 4) as i32,
        reason,
    });
}

/// Collects ranked heir/rival/disciple/Dao Companion replacement candidates for a fallen watched
/// cultivator (`T-080`), ensuring both heir and rival suggestions surface when available.
#[must_use]
pub(crate) fn collect_refill_candidates(
    db: &WorldDb,
    dead_pid: PersonId,
    excluded_ids: &BTreeSet<String>,
    lang: Lang,
) -> Vec<ObserverRefillCandidateDto> {
    let dead_s = dead_pid.to_string();
    let dead = db.people.get(dead_pid);
    let dead_name = dead
        .map(crate::views::display_person_name)
        .unwrap_or_else(|| dead_s.clone());
    let mut heirs: Vec<(i64, PersonId)> = Vec::new();
    let mut rivals: Vec<(i64, bool, PersonId)> = Vec::new();
    let mut disciples: Vec<(i64, PersonId)> = Vec::new();
    let mut spouses: Vec<(i64, PersonId)> = Vec::new();
    let mut peers: Vec<(i64, PersonId)> = Vec::new();

    let killer_id = dead.and_then(|p| {
        p.extras
            .get("last_death_killer")
            .or_else(|| p.extras.get("killer_id"))
            .and_then(Value::as_str)
            .and_then(|s| s.trim().parse::<PersonId>().ok())
    });
    let dead_sect = dead.and_then(|p| {
        p.sect_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| p.last_sect_id.as_deref().filter(|s| !s.is_empty()))
    });

    if let Some(kpid) = killer_id
        && kpid != dead_pid
        && !excluded_ids.contains(&kpid.to_string())
        && let Some(kp) = db.people.get(kpid)
        && kp.alive
        && !kp.is_beast
    {
        rivals.push((kp.realm_index, true, kpid));
    }

    for &tid in db.ties_by_person(dead_pid) {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        let other = if rec.a == dead_s {
            rec.b.parse::<PersonId>().ok()
        } else if rec.b == dead_s {
            rec.a.parse::<PersonId>().ok()
        } else {
            None
        };
        let Some(opid) = other else { continue };
        let opid_s = opid.to_string();
        if opid == dead_pid || excluded_ids.contains(&opid_s) {
            continue;
        }
        let Some(op) = db.people.get(opid) else {
            continue;
        };
        if !op.alive || op.is_beast {
            continue;
        }
        let has_feud = rec
            .feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty());
        if has_feud {
            rivals.push((op.realm_index, false, opid));
        }
        if let Some(pin) = rec.pin.as_ref().and_then(Value::as_object) {
            if pin
                .get("feud")
                .is_some_and(crate::views::is_pin_entry_active)
            {
                rivals.push((op.realm_index, false, opid));
            }
            if pin
                .get("dao_lu")
                .is_some_and(crate::views::is_pin_entry_active)
            {
                spouses.push((op.realm_index, opid));
            }
            if pin.get("su_do").and_then(Value::as_str) == Some(dead_s.as_str()) {
                disciples.push((op.realm_index, opid));
            }
        }
        let is_soft_rival = rec
            .soft
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|sm| {
                sm.keys()
                    .any(|k| matches!(k.as_str(), "rival" | "enmity" | "feud"))
            });
        if is_soft_rival {
            rivals.push((op.realm_index, false, opid));
        }
    }

    for &pid in db.living() {
        if pid == dead_pid || excluded_ids.contains(&pid.to_string()) {
            continue;
        }
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_beast {
            continue;
        }
        if p.parent_id.as_deref() == Some(dead_s.as_str())
            || p.co_parent_id.as_deref() == Some(dead_s.as_str())
        {
            heirs.push((p.realm_index, pid));
        } else if p.master_id.as_deref() == Some(dead_s.as_str()) {
            disciples.push((p.realm_index, pid));
        } else if p.spouse_id.as_deref() == Some(dead_s.as_str())
            || p.late_dao_lu.as_ref().is_some_and(|v| {
                v.as_str() == Some(dead_s.as_str())
                    || v.get("id").and_then(Value::as_str) == Some(dead_s.as_str())
                    || v.get("person_id").and_then(Value::as_str) == Some(dead_s.as_str())
            })
        {
            spouses.push((p.realm_index, pid));
        } else if dead_sect.is_some() && p.sect_id.as_deref() == dead_sect {
            peers.push((p.realm_index, pid));
        }
    }

    heirs.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
    rivals.sort_by(|a, b| {
        b.1.cmp(&a.1)
            .then_with(|| b.0.cmp(&a.0))
            .then_with(|| a.2.cmp_numeric(b.2))
    });
    disciples.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
    spouses.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
    peers.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));

    let mut out = Vec::new();
    let mut seen = BTreeSet::new();
    seen.insert(dead_s);

    // Prioritize at least one heir AND one killer/rival so both perspectives surface cleanly.
    if let Some(&(_, pid)) = heirs.first() {
        push_cand(
            &mut out,
            &mut seen,
            db,
            pid,
            "heir",
            format_refill_candidate_reason("heir", &dead_name, lang),
        );
    }
    if let Some(&(_, is_killer, pid)) = rivals.first() {
        let kind = if is_killer { "killer" } else { "rival" };
        push_cand(
            &mut out,
            &mut seen,
            db,
            pid,
            kind,
            format_refill_candidate_reason(kind, &dead_name, lang),
        );
    }
    for &(_, pid) in disciples.iter().take(2) {
        if out.len() >= 4 {
            break;
        }
        push_cand(
            &mut out,
            &mut seen,
            db,
            pid,
            "disciple",
            format_refill_candidate_reason("disciple", &dead_name, lang),
        );
    }
    for &(_, pid) in spouses.iter().take(1) {
        if out.len() >= 4 {
            break;
        }
        push_cand(
            &mut out,
            &mut seen,
            db,
            pid,
            "dao_lu",
            format_refill_candidate_reason("dao_lu", &dead_name, lang),
        );
    }
    for &(_, pid) in heirs.iter().skip(1) {
        if out.len() >= 4 {
            break;
        }
        push_cand(
            &mut out,
            &mut seen,
            db,
            pid,
            "heir",
            format_refill_candidate_reason("heir", &dead_name, lang),
        );
    }
    for &(_, pid) in peers.iter().take(1) {
        if out.len() >= 4 {
            break;
        }
        push_cand(
            &mut out,
            &mut seen,
            db,
            pid,
            "sect_peer",
            format_refill_candidate_reason("sect_peer", &dead_name, lang),
        );
    }
    out
}

pub(super) fn localize_relation_kind(kind: &str, lang: Lang) -> &'static str {
    match kind {
        "heir" => lang.pick("heir", "hậu duệ", "子嗣"),
        "killer" => lang.pick("killer", "hung thủ", "仇敌"),
        "rival" => lang.pick("rival", "túc địch", "宿敌"),
        "disciple" => lang.pick("disciple", "đệ tử", "弟子"),
        "dao_lu" => lang.pick("Dao Companion", "đạo lữ", "道侣"),
        "sect_peer" => lang.pick("sect peer", "đồng môn", "同宗"),
        _ => lang.pick("successor", "người kế tiếp", "接替者"),
    }
}

pub(super) fn format_refill_candidate_reason(kind: &str, fallen_name: &str, lang: Lang) -> String {
    match kind {
        "heir" => match lang {
            Lang::Vi => format!("Hậu duệ trực hệ của {fallen_name}"),
            Lang::Zh => format!("{fallen_name}的直系子嗣"),
            Lang::En => format!("Living heir of {fallen_name}"),
        },
        "killer" => match lang {
            Lang::Vi => format!("Hung thủ hạ sát {fallen_name}"),
            Lang::Zh => format!("击杀{fallen_name}的仇敌"),
            Lang::En => format!("Slayer of {fallen_name}"),
        },
        "rival" => match lang {
            Lang::Vi => format!("Túc địch của {fallen_name}"),
            Lang::Zh => format!("{fallen_name}的宿敌"),
            Lang::En => format!("Sworn rival of {fallen_name}"),
        },
        "disciple" => match lang {
            Lang::Vi => format!("Đệ tử kế thừa đạo thống của {fallen_name}"),
            Lang::Zh => format!("{fallen_name}的门下弟子"),
            Lang::En => format!("Disciple of {fallen_name}"),
        },
        "dao_lu" => match lang {
            Lang::Vi => format!("Đạo lữ của {fallen_name}"),
            Lang::Zh => format!("{fallen_name}的道侣"),
            Lang::En => format!("Dao Companion of {fallen_name}"),
        },
        _ => match lang {
            Lang::Vi => format!("Đồng môn nổi bật kế tiếp của {fallen_name}"),
            Lang::Zh => format!("{fallen_name}的同宗俊彦"),
            Lang::En => format!("Leading sect peer of {fallen_name}"),
        },
    }
}

pub(super) fn format_refill_explanation(
    fallen_name: &str,
    death_year: Option<i32>,
    chosen: Option<&ObserverRefillCandidateDto>,
    auto_applied: bool,
    alt: Option<&ObserverRefillCandidateDto>,
    lang: Lang,
) -> String {
    let yr = death_year.map_or_else(String::new, |y| format!(" (Y{y})"));
    match (chosen, auto_applied) {
        (Some(c), true) => {
            let ck = localize_relation_kind(&c.relation_kind, lang);
            let alt_hint = alt.map_or_else(String::new, |a| {
                let ak = localize_relation_kind(&a.relation_kind, lang);
                match lang {
                    Lang::Vi => format!("; gợi ý khác: {} ({ak})", a.name),
                    Lang::Zh => format!("；备选：{}（{ak}）", a.name),
                    Lang::En => format!("; also consider {} ({ak})", a.name),
                }
            });
            match lang {
                Lang::Vi => format!(
                    "Đã thay {fallen_name}{yr} bằng {} ({ck}){alt_hint}.",
                    c.name
                ),
                Lang::Zh => format!(
                    "已由{}（{ck}）接替陨落的{fallen_name}{yr}{alt_hint}。",
                    c.name
                ),
                Lang::En => format!(
                    "Auto-refilled fallen {fallen_name}{yr} with {} ({ck}){alt_hint}.",
                    c.name
                ),
            }
        }
        (Some(c), false) => {
            let ck = localize_relation_kind(&c.relation_kind, lang);
            match lang {
                Lang::Vi => format!(
                    "{fallen_name}{yr} đã vẫn lạc — gợi ý theo dõi {} ({ck}).",
                    c.name
                ),
                Lang::Zh => format!("{fallen_name}{yr}已陨落——建议改观{}（{ck}）。", c.name),
                Lang::En => format!(
                    "{fallen_name}{yr} fell — suggested replacement: {} ({ck}).",
                    c.name
                ),
            }
        }
        (None, _) => match lang {
            Lang::Vi => format!("{fallen_name}{yr} đã vẫn lạc (không còn hậu duệ hoặc túc địch)."),
            Lang::Zh => format!("{fallen_name}{yr}已陨落（暂无直系子嗣或宿敌可接替）。"),
            Lang::En => format!("{fallen_name}{yr} fell (no living heir or rival available)."),
        },
    }
}

/// Runs on Observer ticks (`req.observer_only`) to move newly fallen watched cultivators to
/// `memorials`, evict corpses from live watchlist slots, auto-refill the top living heir/rival
/// replacement (within `watchlist_npcs` cap), and record structured explanations (`T-080`).
pub(crate) fn auto_refill_fallen_watched_tick(
    db: &mut WorldDb,
    gd: Option<&sim_data::GameData>,
    cur_year: i32,
) {
    let npc_cap = gd
        .and_then(|g| g.observer_mode.caps.get("watchlist_npcs"))
        .and_then(sim_data::DataVal::as_i64)
        .map_or(32_usize, |v| v.max(1) as usize);
    let Some(obs_ro) = db.world.w_observer_state.as_ref() else {
        return;
    };
    let auto_disabled = obs_ro
        .get("auto_refill_disabled")
        .and_then(Value::as_bool)
        .unwrap_or(false);

    let mut watched_npcs: Vec<String> = Vec::new();
    if let Some(arr) = obs_ro.get("watchlist_npcs").and_then(Value::as_array) {
        for v in arr {
            if let Some(id) = v
                .as_str()
                .or_else(|| v.get("id").and_then(Value::as_str))
                .or_else(|| v.get("person_id").and_then(Value::as_str))
                .map(str::trim)
                .filter(|s| !s.is_empty())
                && !watched_npcs.iter().any(|x| x == id)
            {
                watched_npcs.push(id.to_owned());
            }
        }
    }
    if let Some(wt) = obs_ro.get("watched_targets").and_then(Value::as_object) {
        for (id, kind) in wt {
            if matches!(kind.as_str(), Some("person" | "npc"))
                && !watched_npcs.iter().any(|x| x == id)
            {
                watched_npcs.push(id.clone());
            }
        }
    }
    if watched_npcs.is_empty() {
        return;
    }

    let already_noticed: BTreeSet<String> = obs_ro
        .get("watchlist_refill_notices")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|v| v.get("fallen_person_id").and_then(Value::as_str))
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let dismissed: BTreeSet<String> = obs_ro
        .get("dismissed_refills")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();

    let mut already_memorial: BTreeSet<String> = obs_ro
        .get("memorials")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|v| {
                    v.as_str()
                        .or_else(|| v.get("person_id").and_then(Value::as_str))
                        .or_else(|| v.get("id").and_then(Value::as_str))
                })
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    if let Some(dp) = obs_ro
        .get("last_post_death_seed")
        .and_then(|v| v.get("dead_person_id"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        already_memorial.insert(dp.to_owned());
    }

    let newly_dead: Vec<PersonId> = watched_npcs
        .iter()
        .filter(|id| {
            !already_noticed.contains(*id)
                && !dismissed.contains(*id)
                && !already_memorial.contains(*id)
        })
        .filter_map(|id| id.parse::<PersonId>().ok())
        .filter(|&pid| db.people.get(pid).is_some_and(|p| !p.alive && !p.is_beast))
        .collect();
    let stale_memorial_corpses: Vec<PersonId> = watched_npcs
        .iter()
        .filter(|id| already_memorial.contains(*id))
        .filter_map(|id| id.parse::<PersonId>().ok())
        .filter(|&pid| db.people.get(pid).is_some_and(|p| !p.alive && !p.is_beast))
        .collect();
    if newly_dead.is_empty() && stale_memorial_corpses.is_empty() {
        return;
    }

    let mut excluded: BTreeSet<String> = watched_npcs.iter().cloned().collect();
    let mut living_watched = watched_npcs
        .iter()
        .filter(|id| {
            id.parse::<PersonId>()
                .ok()
                .and_then(|pid| db.people.get(pid))
                .is_some_and(|p| p.alive)
        })
        .count();

    let mut new_notices: Vec<Value> = Vec::new();
    let mut new_pins: Vec<(PersonId, i64)> = Vec::new();
    let mut new_memorials: Vec<(String, i64)> = Vec::new();
    let star_map = obs_ro
        .get("watchlist_stars")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();

    for dead_pid in newly_dead {
        let dead_s = dead_pid.to_string();
        let prev_star = star_map
            .get(&dead_s)
            .and_then(Value::as_i64)
            .unwrap_or(2)
            .clamp(1, 2);
        new_memorials.push((dead_s.clone(), prev_star));
        let fallen_rec = db.people.get(dead_pid);
        let fallen_name = fallen_rec
            .map(crate::views::display_person_name)
            .unwrap_or_else(|| dead_s.clone());
        let death_year = fallen_rec
            .and_then(|p| p.death_year)
            .map(|y| y as i32)
            .or(Some(cur_year));
        let cands = collect_refill_candidates(db, dead_pid, &excluded, Lang::En);
        let chosen = cands.first();
        let auto_applied = !auto_disabled && chosen.is_some() && living_watched < npc_cap;
        if auto_applied
            && let Some(c) = chosen
            && let Ok(cpid) = c.person_id.parse::<PersonId>()
        {
            new_pins.push((cpid, prev_star.max(2)));
            excluded.insert(c.person_id.clone());
            living_watched += 1;
        }
        let explanation = format_refill_explanation(
            &fallen_name,
            death_year,
            chosen,
            auto_applied,
            cands.get(1),
            Lang::En,
        );
        new_notices.push(json!({
            "fallen_person_id": dead_s,
            "fallen_person_name": fallen_name,
            "death_year": death_year,
            "auto_applied": auto_applied,
            "replacement_id": chosen.map(|c| c.person_id.as_str()),
            "replacement_name": chosen.map(|c| c.name.as_str()),
            "replacement_kind": chosen.map(|c| c.relation_kind.as_str()),
            "explanation": explanation,
            "suggestions": cands.iter().map(|c| json!({
                "person_id": c.person_id,
                "name": c.name,
                "relation_kind": c.relation_kind,
                "realm_index": c.realm_index,
                "reason": c.reason,
            })).collect::<Vec<_>>(),
        }));
    }

    let mut evict_dead: BTreeSet<String> = new_memorials.iter().map(|(s, _)| s.clone()).collect();
    for pid in stale_memorial_corpses {
        evict_dead.insert(pid.to_string());
    }
    for dead_s in &evict_dead {
        if let Ok(dpid) = dead_s.parse::<PersonId>()
            && let Some(p) = db.people.get_mut(dpid)
        {
            p.observer_watched = None;
        }
    }
    for &(cpid, _) in &new_pins {
        if let Some(p) = db.people.get_mut(cpid) {
            p.observer_watched = Some(true);
        }
    }
    let obs = db.world.w_observer_state.get_or_insert_with(OrdMap::new);
    if !new_memorials.is_empty() {
        let mut mems = obs
            .get("memorials")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        for (dead_s, st) in new_memorials {
            let has = mems.iter().any(|v| {
                v.as_str() == Some(dead_s.as_str())
                    || v.get("person_id").and_then(Value::as_str) == Some(dead_s.as_str())
                    || v.get("id").and_then(Value::as_str) == Some(dead_s.as_str())
            });
            if !has {
                mems.push(json!({"person_id": dead_s, "star_level": st}));
            }
        }
        obs.insert("memorials".to_owned(), Value::Array(mems));
    }

    if !new_pins.is_empty() || !evict_dead.is_empty() {
        let mut wt = obs
            .get("watched_targets")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let mut npcs = obs
            .get("watchlist_npcs")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        let mut stars = obs
            .get("watchlist_stars")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        for dead_s in &evict_dead {
            wt.remove(dead_s);
        }
        npcs.retain(|v| {
            let id_s = v
                .as_str()
                .or_else(|| v.get("person_id").and_then(Value::as_str))
                .or_else(|| v.get("id").and_then(Value::as_str));
            id_s.is_none_or(|s| !evict_dead.contains(s))
        });
        for (cpid, st) in new_pins {
            let cs = cpid.to_string();
            wt.insert(cs.clone(), Value::String("person".to_owned()));
            if !npcs.iter().any(|v| v.as_str() == Some(cs.as_str())) {
                npcs.push(Value::String(cs.clone()));
            }
            stars.insert(cs, json!(st));
        }
        obs.insert("watched_targets".to_owned(), Value::Object(wt));
        obs.insert("watchlist_npcs".to_owned(), Value::Array(npcs));
        obs.insert("watchlist_stars".to_owned(), Value::Object(stars));
    }

    if !new_notices.is_empty() {
        let mut notices = obs
            .get("watchlist_refill_notices")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        notices.extend(new_notices);
        if notices.len() > 24 {
            let drop_n = notices.len() - 24;
            notices.drain(0..drop_n);
        }
        obs.insert("watchlist_refill_notices".to_owned(), Value::Array(notices));
    }
}
