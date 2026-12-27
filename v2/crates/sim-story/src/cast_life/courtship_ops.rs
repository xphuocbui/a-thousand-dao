//! Courtship mutation and logging helpers extracted from `cast_life::courtship`
//! so every file stays well below 780 LOC.

use serde_json::{Value, json};
use sim_core::{EventId, OrdMap, PersonId, SectId};
use sim_data::{EventFlagRecord, EventRecord};
use sim_state::WorldDb;
use sim_world::tick_ctx::{NewsEntry, TickCtx};

use crate::cast_life::marriages::can_pair_marry_ex;
use crate::data_cache::{StoryTieOpts, enqueue_story_tie_op_opts};
use crate::story_facts::set_synchronous_dao_lu;

pub(super) fn apply_courtship_ties(
    db: &mut WorldDb,
    pa: PersonId,
    pb: PersonId,
    player_id: Option<PersonId>,
    branch: &Value,
    abs_season: i64,
    is_parted: bool,
) {
    let mut items = Vec::new();
    for key in ["tie_delta", "ties_add"] {
        match branch.get(key) {
            Some(Value::Array(arr)) => items.extend(arr.iter()),
            Some(obj @ Value::Object(_)) => items.push(obj),
            _ => {}
        }
    }
    for td in items {
        let kind = td
            .get("kind")
            .and_then(Value::as_str)
            .unwrap_or(if is_parted { "rival" } else { "friend" });
        let delta = td
            .get("delta")
            .or_else(|| td.get("s"))
            .and_then(Value::as_i64)
            .unwrap_or(if is_parted { -15 } else { 20 });
        let allow_vow_break = td
            .get("allow_vow_break")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let allow_taboo = td
            .get("allow_taboo")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let deed = td.get("deed").and_then(Value::as_bool).unwrap_or(false);
        let norm = kind.strip_prefix("pin_").unwrap_or(kind);
        if norm == "dao_lu" {
            // Enforce single/mourning/vow guards before synchronously syncing spouse fields.
            if !can_pair_marry_ex(db, pa, pb, player_id, allow_vow_break) {
                continue;
            }
            set_synchronous_dao_lu(db, pa, pb);
        }
        enqueue_story_tie_op_opts(
            db,
            kind,
            pa,
            pb,
            StoryTieOpts {
                strength: delta,
                abs_season,
                cause_kind: "cast_courtship",
                allow_taboo,
                authored: true,
                allow_vow_break,
                deed,
            },
        );
    }
}

pub(super) fn apply_courtship_leave_sect(
    db: &mut WorldDb,
    pa: PersonId,
    pb: PersonId,
    cast_index: &OrdMap<String, Vec<PersonId>>,
    branch: &Value,
    year: i32,
    season: u32,
) {
    let items: Vec<&Value> = match branch.get("leave_sect") {
        Some(Value::Array(arr)) => arr.iter().collect(),
        Some(obj @ Value::Object(_)) => vec![obj],
        _ => return,
    };
    for ls in items {
        let actor_spec = ls.get("actor").and_then(Value::as_str).unwrap_or("");
        let target = match actor_spec {
            "a" => Some(pa),
            "b" => Some(pb),
            other if !other.is_empty() => find_living_by_key_or_id(db, cast_index, other),
            _ => None,
        };
        let Some(pid) = target else {
            continue;
        };
        let clear_vow = ls
            .get("clear_vow")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let old_sect = db
            .people
            .get(pid)
            .and_then(sim_data::PersonRecord::parsed_sect_id);
        let prev_sid = db
            .people
            .get(pid)
            .and_then(|p| p.sect_id.clone())
            .filter(|s| !s.is_empty());
        let prev_rank = db
            .people
            .get(pid)
            .and_then(|p| p.sect_rank.clone())
            .filter(|s| !s.is_empty());
        // Detach via `WorldDb::set_person_sect` FIRST so `by_sect` stays consistent (RC04-P0-04).
        if db.set_person_sect(pid, None).is_err() {
            continue;
        }
        if let Some(p) = db.people.get_mut(pid) {
            if let Some(ps) = prev_sid {
                p.former_sect_id = Some(ps.clone());
                p.last_sect_id = Some(ps);
            }
            if let Some(pr) = prev_rank {
                p.last_sect_rank = Some(pr);
            }
            p.sect_rank = None;
            p.authored_rank = None;
            // Match v1 `cast_life_engine.gd:2171`: only clear `"vowed"`, never `"solitary"`.
            if clear_vow
                && p.marital_status
                    .as_deref()
                    .is_some_and(|ms| ms.trim().eq_ignore_ascii_case("vowed"))
            {
                p.marital_status = Some("single".to_owned());
            }
        }
        let mut need_succession = None;
        if let Some(sid) = old_sect
            && let Some(s) = db.sects.get_mut(sid)
        {
            let pid_s = pid.to_string();
            s.members.retain(|m| m != &pid_s);
            if s.leader_id.as_deref() == Some(pid_s.as_str()) {
                s.leader_id = None;
                need_succession = Some(sid);
            }
        }
        if let Some(sid) = need_succession {
            let _ =
                sim_world::sects::succession::force_succession(db, sid, None, "left", year, season);
        }
        db.mark_hook_dirty(pid);
    }
}

pub(super) fn apply_sect_att_delta(db: &mut WorldDb, sa_s: &str, sb_s: &str, delta: f64) {
    let (Ok(sa), Ok(sb)) = (sa_s.parse::<SectId>(), sb_s.parse::<SectId>()) else {
        return;
    };
    for (src, dst) in [(sa, sb_s.to_owned()), (sb, sa_s.to_owned())] {
        if let Some(s) = db.sects.get_mut(src) {
            let mut att = s
                .attitude
                .as_ref()
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            let cur = att.get(&dst).and_then(Value::as_f64).unwrap_or(0.0);
            att.insert(dst, json!((cur + delta).clamp(-100.0, 100.0)));
            s.attitude = Some(Value::Object(att));
        }
    }
}

pub(super) fn apply_flag_list(db: &mut WorldDb, flags: &[String], set: bool) {
    for f in flags {
        if f.is_empty() {
            continue;
        }
        let id = format!("flag:world|{f}");
        if set {
            db.event_store.set_flag(EventFlagRecord {
                id,
                kind: "flag".to_owned(),
                scope_id: "world".to_owned(),
                name: f.clone(),
                value: Value::Bool(true),
                expires_season: Some(-1),
                ..EventFlagRecord::default()
            });
        } else {
            db.event_store.remove_flag(&id);
        }
    }
}

pub(super) struct CourtshipLogSpec<'a> {
    pub(super) arc_id: &'a str,
    pub(super) stage: u32,
    pub(super) branch_id: &'a str,
    pub(super) branch: &'a Value,
    pub(super) pa: PersonId,
    pub(super) pb: PersonId,
    pub(super) sa: &'a str,
    pub(super) sb: &'a str,
    pub(super) grant_dao_lu: bool,
    pub(super) outcome: &'a str,
}

pub(super) fn log_courtship_event(
    db: &mut WorldDb,
    ctx: &mut TickCtx,
    spec: &CourtshipLogSpec<'_>,
) -> Option<EventId> {
    let CourtshipLogSpec {
        arc_id,
        stage,
        branch_id,
        branch,
        pa,
        pb,
        sa,
        sb,
        grant_dao_lu,
        outcome,
    } = *spec;
    let eid = EventId::from_u32(db.alloc_id("events"))?;
    let a_name = db
        .people
        .get(pa)
        .map_or_else(|| pa.to_string(), |p| p.name.clone());
    let b_name = db
        .people
        .get(pb)
        .map_or_else(|| pb.to_string(), |p| p.name.clone());
    let sect_name = |sid_s: &str| {
        sid_s
            .parse::<SectId>()
            .ok()
            .and_then(|id| db.sects.get(id))
            .map_or_else(|| sid_s.to_owned(), |s| s.name.clone())
    };
    let pl_id = db
        .people
        .get(pa)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let pl_name = crate::data_cache::parse_place_id_any(&pl_id)
        .and_then(|pid| db.places.get(pid))
        .map_or_else(|| pl_id.clone(), |pl| pl.name.clone());
    let fill = |raw: &str| {
        raw.replace("{a}", &a_name)
            .replace("{b}", &b_name)
            .replace("{sect_a}", &sect_name(sa))
            .replace("{sect_b}", &sect_name(sb))
            .replace("{place}", &pl_name)
    };
    let head_vi = fill(
        branch
            .get("headline_vi")
            .and_then(Value::as_str)
            .unwrap_or(""),
    );
    let head_en = fill(
        branch
            .get("headline_en")
            .and_then(Value::as_str)
            .unwrap_or(""),
    );
    let body_vi = fill(branch.get("text_vi").and_then(Value::as_str).unwrap_or(""));
    let body_en = fill(branch.get("text_en").and_then(Value::as_str).unwrap_or(""));
    let text = if !head_en.is_empty() {
        head_en.clone()
    } else if !head_vi.is_empty() {
        head_vi.clone()
    } else {
        format!("{a_name} & {b_name} ({arc_id} s{stage})")
    };
    let mut tp = OrdMap::new();
    if !head_vi.is_empty() {
        tp.insert("vi".to_owned(), Value::String(head_vi));
    }
    if !head_en.is_empty() {
        tp.insert("en".to_owned(), Value::String(head_en));
    }
    if !body_vi.is_empty() {
        tp.insert("body_vi".to_owned(), Value::String(body_vi));
    }
    if !body_en.is_empty() {
        tp.insert("body_en".to_owned(), Value::String(body_en));
    }
    let people = vec![Value::String(pa.to_string()), Value::String(pb.to_string())];
    db.upsert_event(
        eid,
        EventRecord {
            id: eid.to_string(),
            year: i64::from(ctx.year),
            season: i64::from(ctx.season),
            event_type: Some(if grant_dao_lu {
                "dao_lu".to_owned()
            } else {
                "cast_courtship".to_owned()
            }),
            kind: Some(arc_id.to_owned()),
            text: text.clone(),
            text_params: (!tp.is_empty()).then_some(tp),
            news: Some(true),
            people,
            places: (!pl_id.is_empty())
                .then_some(vec![Value::String(pl_id)])
                .unwrap_or_default(),
            data: Some(json!({
                "courtship": true,
                "courtship_id": arc_id,
                "stage": stage,
                "branch_id": branch_id,
                "outcome": outcome,
            })),
            ..EventRecord::default()
        },
    );
    ctx.news.push(NewsEntry {
        category: "cast_life".to_owned(),
        text_markup: text,
        entity_ids: vec![pa.to_string(), pb.to_string()],
    });
    Some(eid)
}

pub(super) fn read_val_str_list(v: Option<&Value>) -> Vec<String> {
    v.and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

pub(super) fn read_str_list(map: &OrdMap<String, Value>, key: &str) -> Vec<String> {
    read_val_str_list(map.get(&key.to_owned()))
}

pub(super) fn find_living_by_key_or_id(
    db: &WorldDb,
    cast_index: &OrdMap<String, Vec<PersonId>>,
    key: &str,
) -> Option<PersonId> {
    if let Ok(pid) = key.parse::<PersonId>() {
        return db
            .people
            .get(pid)
            .filter(|p| p.alive && !p.is_player)
            .map(|_| pid);
    }
    cast_index.get(key).and_then(|pids| {
        pids.iter()
            .copied()
            .find(|&pid| db.people.get(pid).is_some_and(|p| p.alive && !p.is_player))
    })
}
