//! `T-102` Auto-Seed Post-Death Observer Watchlist (100% Rust) split from `actions/observer_era.rs`
//! (`<= 780` LOC hard cap).

use std::collections::BTreeSet;

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, SectId};
use sim_state::{SessionState, WorldDb};

use crate::ticker::helpers_state::resolve_known_killer;
use crate::views::Lang;

/// Pre-settlement snapshot of living ties, former sect, and known killer for `T-102`.
#[derive(Debug, Default, Clone)]
pub(crate) struct PostDeathSeedTargets {
    pub killer: Option<PersonId>,
    pub dao_companions: Vec<PersonId>,
    pub children: Vec<PersonId>,
    pub disciples: Vec<PersonId>,
    pub sworn_kin: Vec<PersonId>,
    pub former_sect: Option<SectId>,
}

fn push_living_person(db: &WorldDb, dst: &mut Vec<PersonId>, pid: PersonId, dead_pid: PersonId) {
    if pid != dead_pid
        && !dst.contains(&pid)
        && db.people.get(pid).is_some_and(|p| {
            p.alive
                && !p.is_beast
                && p.extras.get("ascended").and_then(Value::as_bool) != Some(true)
        })
    {
        dst.push(pid);
    }
}

fn value_mentions_id(v: &Value, id_s: &str) -> bool {
    v.as_str() == Some(id_s)
        || [
            "with",
            "id",
            "person_id",
            "pid",
            "master_id",
            "spouse_id",
            "other_id",
        ]
        .iter()
        .any(|k| v.get(*k).and_then(Value::as_str) == Some(id_s))
}

fn extract_id_from_val(v: &Value) -> Option<PersonId> {
    v.as_str()
        .or_else(|| {
            ["with", "id", "person_id", "pid", "other_id", "spouse_id"]
                .iter()
                .find_map(|k| v.get(*k).and_then(Value::as_str))
        })
        .and_then(|s| s.trim().parse::<PersonId>().ok())
}

/// Collects the deceased player's living children, disciples, Dao Companion, sworn kin,
/// former sect, and known killer BEFORE or AFTER `settle_player_death_world_effects` (`T-102`).
#[must_use]
pub(crate) fn collect_post_death_seed_targets(
    db: &WorldDb,
    session: &SessionState,
    dead_pid: PersonId,
) -> PostDeathSeedTargets {
    let mut out = PostDeathSeedTargets::default();
    let dead_s = dead_pid.to_string();
    let dead = db.people.get(dead_pid);

    let killer_known = session.last_death.get("known").and_then(Value::as_bool) != Some(false);
    if killer_known
        && let Some(kpid) = resolve_known_killer(session, dead)
        && kpid != dead_pid
        && db.people.get(kpid).is_some_and(|p| {
            p.alive
                && !p.is_beast
                && p.extras.get("ascended").and_then(Value::as_bool) != Some(true)
        })
    {
        out.killer = Some(kpid);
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
        let Some(other_pid) = other else {
            continue;
        };
        if let Some(pin) = rec.pin.as_ref().and_then(Value::as_object) {
            if pin
                .get("dao_lu")
                .is_some_and(crate::views::is_pin_entry_active)
            {
                push_living_person(db, &mut out.dao_companions, other_pid, dead_pid);
            }
            if pin.get("su_do").and_then(Value::as_str) == Some(dead_s.as_str()) {
                push_living_person(db, &mut out.disciples, other_pid, dead_pid);
            }
            if pin
                .get("ket_nghia")
                .is_some_and(crate::views::is_pin_entry_active)
            {
                push_living_person(db, &mut out.sworn_kin, other_pid, dead_pid);
            }
        }
    }

    if let Some(dp) = dead {
        if let Some(sp) = dp
            .spouse_id
            .as_deref()
            .and_then(|s| s.parse::<PersonId>().ok())
        {
            push_living_person(db, &mut out.dao_companions, sp, dead_pid);
        }
        for v in &dp.past_spouses {
            let reason = v
                .get("reason")
                .or_else(|| v.get("end_reason"))
                .and_then(Value::as_str);
            if matches!(reason, Some("death" | "widowed"))
                && let Some(sp) = extract_id_from_val(v)
            {
                push_living_person(db, &mut out.dao_companions, sp, dead_pid);
            }
        }
        if let Some(arr) = dp.extras.get("past_ket_nghia").and_then(Value::as_array) {
            for v in arr {
                if let Some(kn) = extract_id_from_val(v) {
                    push_living_person(db, &mut out.sworn_kin, kn, dead_pid);
                }
            }
        }
        let sect_str = dp
            .sect_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| dp.last_sect_id.as_deref().filter(|s| !s.is_empty()))
            .or_else(|| {
                session
                    .last_death
                    .get("sect_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            });
        if let Some(sid) = sect_str.and_then(|s| s.parse::<SectId>().ok())
            && db
                .sects
                .get(sid)
                .is_some_and(|s| s.status.as_deref() != Some("fallen") && s.fell_year.is_none())
        {
            out.former_sect = Some(sid);
        }
    }

    let mut living_ids: Vec<PersonId> = db.living().to_vec();
    living_ids.sort_by(|a, b| a.cmp_numeric(*b));
    for pid in living_ids {
        if pid == dead_pid {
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
            push_living_person(db, &mut out.children, pid, dead_pid);
        }
        let was_disciple = p.master_id.as_deref() == Some(dead_s.as_str())
            || p.past_su_do.iter().any(|v| {
                v.get("master_id").and_then(Value::as_str) == Some(dead_s.as_str())
                    || (v.get("role").and_then(Value::as_str) == Some("master")
                        && value_mentions_id(v, &dead_s))
            });
        if was_disciple {
            push_living_person(db, &mut out.disciples, pid, dead_pid);
        }
        let was_spouse = p.spouse_id.as_deref() == Some(dead_s.as_str())
            || p.late_dao_lu
                .as_ref()
                .is_some_and(|v| value_mentions_id(v, &dead_s));
        if was_spouse {
            push_living_person(db, &mut out.dao_companions, pid, dead_pid);
        }
        if p.extras
            .get("past_ket_nghia")
            .and_then(Value::as_array)
            .is_some_and(|arr| arr.iter().any(|v| value_mentions_id(v, &dead_s)))
        {
            push_living_person(db, &mut out.sworn_kin, pid, dead_pid);
        }
    }
    out
}

/// Auto-pins the deceased player's living children, disciples, Dao Companion, sworn kin,
/// former sect, and known killer with **2-star priority**, returning a structured summary string
/// for the detach `ActionAck` toast (`T-102`).
pub(crate) fn apply_post_death_observer_watchlist_seed(
    db: &mut WorldDb,
    watched_targets: &mut OrdMap<String, String>,
    dead_pid: PersonId,
    targets: &PostDeathSeedTargets,
    npc_cap: usize,
    sect_cap: usize,
    locale: &str,
) -> String {
    let lang = Lang::of(locale);
    let dead_s = dead_pid.to_string();
    let mut pinned_people: Vec<(String, &'static str, String)> = Vec::new();
    let mut seen_pids: BTreeSet<String> = BTreeSet::new();
    let mut watched_npc_count = watched_targets
        .values()
        .filter(|k| k.as_str() == "person" || k.as_str() == "npc")
        .count();

    let mut try_pin_person = |pid: PersonId, role: &'static str| {
        let id_s = pid.to_string();
        if !seen_pids.insert(id_s.clone()) {
            return;
        }
        let already = watched_targets.contains_key(&id_s);
        if !already && watched_npc_count >= npc_cap {
            return;
        }
        let name = db
            .people
            .get(pid)
            .map(crate::views::display_person_name)
            .unwrap_or_else(|| id_s.clone());
        watched_targets.insert(id_s.clone(), "person".to_owned());
        if !already {
            watched_npc_count += 1;
        }
        if let Some(p) = db.people.get_mut(pid) {
            p.observer_watched = Some(true);
        }
        pinned_people.push((id_s, role, name));
    };

    if let Some(kpid) = targets.killer {
        try_pin_person(kpid, "killer");
    }
    for &sp in &targets.dao_companions {
        try_pin_person(sp, "dao_companion");
    }
    for &ch in &targets.children {
        try_pin_person(ch, "child");
    }
    for &di in &targets.disciples {
        try_pin_person(di, "disciple");
    }
    for &kn in &targets.sworn_kin {
        try_pin_person(kn, "sworn_kin");
    }

    let mut pinned_sect: Option<(String, String)> = None;
    if let Some(sid) = targets.former_sect {
        let sid_s = sid.to_string();
        let watched_sect_count = watched_targets
            .values()
            .filter(|k| k.as_str() == "sect")
            .count();
        if watched_targets.contains_key(&sid_s) || watched_sect_count < sect_cap {
            let sname = db
                .sects
                .get(sid)
                .map_or_else(|| sid_s.clone(), |s| s.name.clone());
            watched_targets.insert(sid_s.clone(), "sect".to_owned());
            pinned_sect = Some((sid_s, sname));
        }
    }

    let obs = db.world.w_observer_state.get_or_insert_with(OrdMap::new);
    obs.insert(
        "id".to_owned(),
        Value::String("w_observer_state".to_owned()),
    );
    let mut wt_obj = serde_json::Map::new();
    let mut npc_ids: Vec<Value> = Vec::new();
    let mut sect_ids: Vec<Value> = Vec::new();
    for (k, v) in watched_targets.iter() {
        wt_obj.insert(k.clone(), Value::String(v.clone()));
        match v.as_str() {
            "person" | "npc" => npc_ids.push(Value::String(k.clone())),
            "sect" => sect_ids.push(Value::String(k.clone())),
            _ => {}
        }
    }
    obs.insert("watched_targets".to_owned(), Value::Object(wt_obj));
    obs.insert("watchlist_npcs".to_owned(), Value::Array(npc_ids));
    obs.insert("watchlist_sects".to_owned(), Value::Array(sect_ids));
    let mut stars = obs
        .get("watchlist_stars")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    stars.insert(dead_s.clone(), json!(2));
    for (id_s, _, _) in &pinned_people {
        stars.insert(id_s.clone(), json!(2));
    }
    if let Some((ref sid_s, _)) = pinned_sect {
        stars.insert(sid_s.clone(), json!(2));
    }
    obs.insert("watchlist_stars".to_owned(), Value::Object(stars));

    let mut mems = obs
        .get("memorials")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let has_mem = mems.iter().any(|v| {
        v.as_str() == Some(dead_s.as_str())
            || v.get("person_id").and_then(Value::as_str) == Some(dead_s.as_str())
            || v.get("id").and_then(Value::as_str) == Some(dead_s.as_str())
    });
    if !has_mem {
        mems.push(json!({"person_id": dead_s, "star_level": 2}));
        obs.insert("memorials".to_owned(), Value::Array(mems));
    }

    let mut parts: Vec<String> = Vec::new();
    let count_role = |r: &str| pinned_people.iter().filter(|(_, rk, _)| *rk == r).count();
    if let Some((_, _, kname)) = pinned_people.iter().find(|(_, r, _)| *r == "killer") {
        parts.push(match lang {
            Lang::Vi => format!("hung thủ {kname}"),
            Lang::Zh => format!("仇敌 {kname}"),
            Lang::En => format!("killer {kname}"),
        });
    }
    let dc = count_role("dao_companion");
    if dc > 0 {
        parts.push(match lang {
            Lang::Vi => format!("{dc} đạo lữ"),
            Lang::Zh => format!("{dc} 位道侣"),
            Lang::En => {
                if dc == 1 {
                    "1 Dao Companion".to_owned()
                } else {
                    format!("{dc} Dao Companions")
                }
            }
        });
    }
    let ch = count_role("child");
    if ch > 0 {
        parts.push(match lang {
            Lang::Vi => format!("{ch} hậu duệ"),
            Lang::Zh => format!("{ch} 名子嗣"),
            Lang::En => {
                if ch == 1 {
                    "1 child".to_owned()
                } else {
                    format!("{ch} children")
                }
            }
        });
    }
    let di = count_role("disciple");
    if di > 0 {
        parts.push(match lang {
            Lang::Vi => format!("{di} đệ tử"),
            Lang::Zh => format!("{di} 名弟子"),
            Lang::En => {
                if di == 1 {
                    "1 disciple".to_owned()
                } else {
                    format!("{di} disciples")
                }
            }
        });
    }
    let kn = count_role("sworn_kin");
    if kn > 0 {
        parts.push(match lang {
            Lang::Vi => format!("{kn} kết nghĩa"),
            Lang::Zh => format!("{kn} 名结义"),
            Lang::En => format!("{kn} sworn kin"),
        });
    }
    if let Some((_, ref sname)) = pinned_sect {
        parts.push(match lang {
            Lang::Vi => format!("tông môn cũ {sname}"),
            Lang::Zh => format!("旧宗 {sname}"),
            Lang::En => format!("former sect {sname}"),
        });
    }

    let total_pinned = pinned_people.len() + usize::from(pinned_sect.is_some());
    let summary = if total_pinned == 0 {
        String::new()
    } else {
        let joined = parts.join(", ");
        match lang {
            Lang::Vi => format!("Đã tự động ghim {total_pinned} mục tiêu (2★): {joined}."),
            Lang::Zh => format!("已自动星标关注 {total_pinned} 项（2★）：{joined}。"),
            Lang::En => format!("Auto-pinned {total_pinned} targets (2★): {joined}."),
        }
    };
    obs.insert(
        "last_post_death_seed".to_owned(),
        json!({
            "dead_person_id": dead_s,
            "total_pinned": total_pinned,
            "people": pinned_people.iter().map(|(id, role, name)| json!({
                "person_id": id, "role": role, "name": name, "star_level": 2
            })).collect::<Vec<_>>(),
            "sect_id": pinned_sect.as_ref().map(|(id, _)| id),
            "sect_name": pinned_sect.as_ref().map(|(_, n)| n),
            "summary": summary,
        }),
    );
    summary
}
