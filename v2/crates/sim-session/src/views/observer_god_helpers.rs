//! Legend wars/relics and observer arc/memorial collection helpers split from `observer_god.rs`
//! (`<= 780` LOC hard cap, `RC5C-P1-01`, `C-09`).

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::{LegendRelicDto, LegendWarDto, ObserverWatchlistItemDto};
use sim_core::{OrdMap, PersonId, PlaceId, SectId};
use sim_data::GameData;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use super::super::{Lang, is_place_visible, item_template_id, sect_name};

pub(super) fn collect_legend_wars(year: i32, abs_season: i64, db: &WorldDb) -> Vec<LegendWarDto> {
    let mut by_id: OrdMap<String, LegendWarDto> = OrdMap::new();
    let mut push_war = |w: &Value, default_status: &str, idx: usize| {
        let attacker_id = w
            .get("a")
            .or_else(|| w.get("attacker"))
            .or_else(|| w.get("attacker_id"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let defender_id = w
            .get("d")
            .or_else(|| w.get("defender"))
            .or_else(|| w.get("defender_id"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        if attacker_id.is_empty() && defender_id.is_empty() {
            return;
        }
        let war_id = w
            .get("id")
            .or_else(|| w.get("war_id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| format!("war:{attacker_id}:{defender_id}:{idx}"));
        let raw_status = w
            .get("status")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .unwrap_or(default_status);
        // RC16-5C-17: wars between sects under an active truce are never reported as `"active"`.
        let status = if raw_status == "active"
            && !attacker_id.is_empty()
            && !defender_id.is_empty()
            && crate::host_views::sects_have_active_truce(
                db,
                &attacker_id,
                &defender_id,
                abs_season,
            ) {
            "truce".to_owned()
        } else {
            raw_status.to_owned()
        };
        let start_year = w
            .get("start_year")
            .or_else(|| w.get("year"))
            .and_then(Value::as_i64)
            .map_or(year, |y| y as i32);
        let attacker_name =
            sect_name(db, Some(&attacker_id)).unwrap_or_else(|| attacker_id.clone());
        let defender_name =
            sect_name(db, Some(&defender_id)).unwrap_or_else(|| defender_id.clone());
        if !by_id.contains_key(&war_id) {
            by_id.insert(
                war_id.clone(),
                LegendWarDto {
                    war_id,
                    attacker_id,
                    attacker_name,
                    defender_id,
                    defender_name,
                    status,
                    start_year,
                },
            );
        }
    };

    if let Some(arr) = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
    {
        for (idx, w) in arr.iter().enumerate() {
            push_war(w, "active", idx);
        }
    }
    if let Some(arr) = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
    {
        for (idx, w) in arr.iter().enumerate() {
            push_war(w, "ended", idx);
        }
    }
    if by_id.is_empty() {
        for (_, s) in db.sects.iter() {
            if let Some(rel) = s.relation.as_ref().and_then(Value::as_object) {
                for (other_id, v) in rel {
                    if v.as_str() == Some("war")
                        && s.id < *other_id
                        && !crate::host_views::sects_have_active_truce(
                            db, &s.id, other_id, abs_season,
                        )
                    {
                        let war_id = format!("war:{}:{other_id}", s.id);
                        by_id.insert(
                            war_id.clone(),
                            LegendWarDto {
                                war_id,
                                attacker_id: s.id.clone(),
                                attacker_name: s.name.clone(),
                                defender_id: other_id.clone(),
                                defender_name: sect_name(db, Some(other_id))
                                    .unwrap_or_else(|| other_id.clone()),
                                status: "active".to_owned(),
                                start_year: year,
                            },
                        );
                    }
                }
            }
        }
    }
    let mut wars: Vec<LegendWarDto> = by_id.values().cloned().collect();
    wars.sort_by(|a, b| {
        let a_act = a.status == "active";
        let b_act = b.status == "active";
        b_act
            .cmp(&a_act)
            .then_with(|| b.start_year.cmp(&a.start_year))
            .then_with(|| a.war_id.cmp(&b.war_id))
    });
    wars
}

fn person_encountered_by_player(p: &sim_data::PersonRecord) -> bool {
    if p.is_player || p.met_player == Some(true) {
        return true;
    }
    if p.extras.get("encountered").and_then(Value::as_bool) == Some(true) {
        return true;
    }
    let att = p
        .attitude
        .as_ref()
        .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
        .unwrap_or(0);
    att != 0
}

fn unknown_holder_label(lang: Lang) -> String {
    lang.pick(
        "Unknown / Unencountered",
        "Chưa rõ / Chưa gặp",
        "未知 / 尚未谋面",
    )
    .to_owned()
}

/// Resolves `(holder_id, holder_name, masked)` applying strict Mortal FoW when `!is_observer`
/// (`RC16-5C-03`, `query_chronicle.gd:6158-6201`).
fn resolve_holder_display_fow(
    db: &WorldDb,
    raw_holder: Option<&str>,
    session: Option<&SessionState>,
    is_observer: bool,
    lang: Lang,
) -> (Option<String>, Option<String>, bool) {
    let Some(h) = raw_holder.map(str::trim).filter(|s| !s.is_empty()) else {
        return (None, None, false);
    };
    if let Ok(pid) = h.parse::<PersonId>()
        && let Some(p) = db.people.get(pid)
    {
        if !is_observer && !person_encountered_by_player(p) {
            return (None, Some(unknown_holder_label(lang)), true);
        }
        return (Some(p.id.clone()), Some(p.name.clone()), false);
    }
    let sect_clean = h.strip_prefix("sect:").unwrap_or(h);
    if let Ok(sid) = sect_clean.parse::<SectId>()
        && let Some(s) = db.sects.get(sid)
    {
        return (Some(s.id.clone()), Some(s.name.clone()), false);
    }
    let place_candidate = h
        .strip_prefix("place:")
        .or_else(|| h.strip_prefix("showcase:"))
        .or_else(|| {
            h.strip_prefix("claim:")
                .and_then(|rest| rest.split(':').next())
        })
        .unwrap_or(h);
    if let Some(lid) = parse_prefixed_id::<PlaceId>("l", place_candidate)
        && let Some(pl) = db.places.get(lid)
    {
        if !is_observer && !is_place_visible(pl, session, db, false) {
            return (None, Some(unknown_holder_label(lang)), true);
        }
        return (Some(pl.id.clone()), Some(pl.name.clone()), false);
    }
    (Some(h.to_owned()), None, false)
}

pub(super) fn collect_legend_relics(
    db: &WorldDb,
    session: Option<&SessionState>,
    is_observer: bool,
    lang: Lang,
) -> Vec<LegendRelicDto> {
    let mut by_id: OrdMap<String, LegendRelicDto> = OrdMap::new();
    let mut chronicled_keys: BTreeSet<String> = BTreeSet::new();
    // RC15-5C-04 & RC16-5C-03: v1 stores `artifacts` as a dict keyed by `item_id` or `named` key;
    // inspect `sect_id`/`sect_name` alongside `person_id`/`person_name` and enforce Mortal FoW.
    let entries: Vec<(Option<&str>, &Value)> = match db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get("artifacts"))
    {
        Some(Value::Object(m)) => {
            let mut kv: Vec<(&String, &Value)> = m.iter().collect();
            kv.sort_by(|a, b| a.0.cmp(b.0));
            kv.into_iter().map(|(k, v)| (Some(k.as_str()), v)).collect()
        }
        Some(Value::Array(arr)) => arr.iter().map(|v| (None, v)).collect(),
        _ => Vec::new(),
    };
    {
        for (idx, (key, a)) in entries.into_iter().enumerate() {
            let relic_id = a
                .get("item_id")
                .or_else(|| a.get("id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .or(key)
                .map_or_else(|| format!("relic_{idx}"), str::to_owned);
            chronicled_keys.insert(relic_id.clone());
            if let Some(k) = key.filter(|s| !s.is_empty()) {
                chronicled_keys.insert(k.to_owned());
            }
            for alias_k in ["named", "template_id", "template", "item_id", "key"] {
                if let Some(ak) = a
                    .get(alias_k)
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                {
                    chronicled_keys.insert(ak.to_owned());
                }
            }
            let name = a
                .get("name")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or(&relic_id)
                .to_owned();
            // Latest event naming a person OR sect holder (`RC16-5C-03`).
            let last_holder_event = a.get("events").and_then(Value::as_array).and_then(|evs| {
                evs.iter().rev().find(|e| {
                    !["person_id", "person_name", "sect_id", "sect_name"]
                        .iter()
                        .all(|k| e.get(*k).and_then(Value::as_str).is_none_or(str::is_empty))
                })
            });
            let raw_holder = a
                .get("holder_id")
                .or_else(|| a.get("owner_id"))
                .or_else(|| a.get("holder"))
                .or_else(|| a.get("sect_id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .or_else(|| {
                    last_holder_event
                        .and_then(|e| e.get("person_id").or_else(|| e.get("sect_id")))
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                });
            let (holder_id, resolved_name, masked) =
                resolve_holder_display_fow(db, raw_holder, session, is_observer, lang);
            let holder_name = if masked {
                resolved_name
            } else {
                [
                    a.get("holder_name"),
                    a.get("person_name"),
                    a.get("sect_name"),
                ]
                .into_iter()
                .flatten()
                .filter_map(Value::as_str)
                .find(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| {
                    last_holder_event
                        .and_then(|e| e.get("person_name").or_else(|| e.get("sect_name")))
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                })
                .or(resolved_name)
            };
            let grade = a
                .get("grade")
                .or_else(|| a.get("rarity"))
                .and_then(Value::as_i64)
                .unwrap_or(4) as i32;
            by_id.insert(
                relic_id.clone(),
                LegendRelicDto {
                    relic_id,
                    name,
                    holder_name,
                    holder_id,
                    grade,
                },
            );
        }
    }
    let chronicled: BTreeSet<String> = by_id.keys().cloned().collect();
    for (_, it) in db.items.iter() {
        if it
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
            || it.lost == Some(true)
        {
            continue;
        }
        let is_named = it.named.as_deref().is_some_and(|s| !s.is_empty());
        let is_unique =
            it.unique == Some(true) || it.rarity.unwrap_or(0) >= 5 || it.grade.unwrap_or(0) >= 4;
        if !(is_named && is_unique) && it.unique != Some(true) {
            continue;
        }
        // RC16-5C-03: deduplicate against chronicled relics AND already-accepted items by `id`, `named`, and `template_id`.
        if by_id.contains_key(&it.id)
            || chronicled_keys.contains(&it.id)
            || it
                .named
                .as_deref()
                .is_some_and(|n| chronicled_keys.contains(n))
            || item_template_id(it).is_some_and(|t| chronicled_keys.contains(t))
        {
            continue;
        }
        chronicled_keys.insert(it.id.clone());
        if let Some(n) = it.named.as_deref().filter(|s| !s.is_empty()) {
            chronicled_keys.insert(n.to_owned());
        }
        if let Some(t) = item_template_id(it).filter(|s| !s.is_empty()) {
            chronicled_keys.insert(t.to_owned());
        }
        let (holder_id, holder_name, _masked) =
            resolve_holder_display_fow(db, it.owner_id.as_deref(), session, is_observer, lang);
        by_id.insert(
            it.id.clone(),
            LegendRelicDto {
                relic_id: it.id.clone(),
                name: it
                    .name
                    .clone()
                    .filter(|s| !s.is_empty())
                    .or_else(|| it.named.clone())
                    .unwrap_or_else(|| it.id.clone()),
                holder_name,
                holder_id,
                grade: it.grade.or(it.rarity).unwrap_or(4).max(0) as i32,
            },
        );
    }
    let by_grade = |a: &LegendRelicDto, b: &LegendRelicDto| {
        b.grade
            .cmp(&a.grade)
            .then_with(|| a.relic_id.cmp(&b.relic_id))
    };
    // RC15-5C-04: the 64-row cap trims only plain unique items, never a chronicled relic.
    let (mut relics, mut others): (Vec<LegendRelicDto>, Vec<LegendRelicDto>) = by_id
        .values()
        .cloned()
        .partition(|r| chronicled.contains(&r.relic_id));
    others.sort_by(by_grade);
    others.truncate(64_usize.saturating_sub(relics.len()));
    relics.append(&mut others);
    relics.sort_by(by_grade);
    relics
}

fn extract_arc_role_pid(arc: &Value, key: &str) -> Option<PersonId> {
    let raw = arc
        .get("roles")
        .and_then(|r| r.get(key))
        .or_else(|| arc.get(key))?;
    let id_str = raw.as_str().or_else(|| {
        raw.as_object().and_then(|m| {
            m.get("pid")
                .or_else(|| m.get("person_id"))
                .or_else(|| m.get("id"))
                .and_then(Value::as_str)
        })
    })?;
    id_str.trim().parse::<PersonId>().ok()
}

pub(super) fn collect_observer_arcs(
    db: &WorldDb,
    obs_state: Option<&OrdMap<String, Value>>,
    mortal_session: Option<&SessionState>,
    gd: Option<&GameData>,
) -> Vec<ObserverWatchlistItemDto> {
    let mut watched_arc_ids: OrdMap<String, ()> = OrdMap::new();
    if let Some(arr) = obs_state
        .and_then(|m| m.get("watchlist_arcs"))
        .and_then(Value::as_array)
    {
        for v in arr {
            if let Some(id) = v
                .as_str()
                .or_else(|| v.get("arc_id").and_then(Value::as_str))
                .or_else(|| v.get("id").and_then(Value::as_str))
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                watched_arc_ids.insert(id.to_owned(), ());
            }
        }
    }
    let Some(w_arcs) = db.world.w_npc_arcs.as_ref() else {
        return Vec::new();
    };
    let arr = w_arcs
        .get("active")
        .and_then(Value::as_array)
        .filter(|a| !a.is_empty())
        .or_else(|| w_arcs.get("arcs").and_then(Value::as_array));
    let Some(list) = arr else {
        return Vec::new();
    };
    let mut out = Vec::new();
    for (idx, arc) in list.iter().enumerate() {
        let state = arc
            .get("state")
            .or_else(|| arc.get("status"))
            .and_then(Value::as_str)
            .unwrap_or("active");
        // v1 `arcs.gd` writes uppercase `RESOLVED` / `FALLBACK_RESOLVED` (`RC15-5C-26`).
        if crate::views::map_snapshot::is_arc_closed(arc) {
            continue;
        }
        let id = arc
            .get("arc_id")
            .or_else(|| arc.get("id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| format!("arc_{idx}"));
        let family = arc
            .get("family")
            .or_else(|| arc.get("variant_id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .unwrap_or(&id);
        let stage = arc.get("stage").and_then(Value::as_i64).unwrap_or(0);
        let lead_a = extract_arc_role_pid(arc, "lead_a").and_then(|pid| db.people.get(pid));
        let lead_b = extract_arc_role_pid(arc, "lead_b").and_then(|pid| db.people.get(pid));
        let lead_name = lead_a.or(lead_b).map(|p| p.name.as_str());
        if let Some(sess) = mortal_session {
            // RC16-5C-08: Mortal FoW checks BOTH `lead_a` and `lead_b` with live `gd`.
            let abs = crate::views::resolve_abs_season(sess, db);
            let visible = [lead_a, lead_b]
                .into_iter()
                .flatten()
                .any(|p| crate::views::map_snapshot::can_see_npc_agency(p, sess, db, gd, abs));
            if !visible {
                continue;
            }
        }
        let subtitle = match lead_name {
            Some(ln) => format!("{ln} · Stage {stage} ({state})"),
            None => format!("Stage {stage} ({state})"),
        };
        let star_level = if watched_arc_ids.contains_key(&id) {
            2
        } else {
            1
        };
        let name = family.replace('_', " ");
        out.push(ObserverWatchlistItemDto {
            id,
            name,
            subtitle,
            star_level,
        });
    }
    out.sort_by(|a, b| {
        b.star_level
            .cmp(&a.star_level)
            .then_with(|| a.id.cmp(&b.id))
    });
    out
}

pub(super) fn collect_observer_memorials(
    db: &WorldDb,
    obs_state: Option<&OrdMap<String, Value>>,
    merged_watched: &OrdMap<String, String>,
) -> Vec<ObserverWatchlistItemDto> {
    let mut seen: OrdMap<String, ObserverWatchlistItemDto> = OrdMap::new();
    if let Some(arr) = obs_state
        .and_then(|m| m.get("memorials"))
        .and_then(Value::as_array)
    {
        for v in arr {
            let Some(id) = v
                .as_str()
                .or_else(|| v.get("person_id").and_then(Value::as_str))
                .or_else(|| v.get("id").and_then(Value::as_str))
                .map(str::trim)
                .filter(|s| !s.is_empty())
            else {
                continue;
            };
            let p = id
                .parse::<PersonId>()
                .ok()
                .and_then(|pid| db.people.get(pid));
            let name = v
                .get("name")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| p.map(|r| r.name.clone()))
                .unwrap_or_else(|| id.to_owned());
            let subtitle = v
                .get("epitaph")
                .or_else(|| v.get("death_cause"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| p.and_then(|r| r.death_cause.clone()))
                .unwrap_or_else(|| "Fallen".to_owned());
            let star_level = v
                .get("star_level")
                .and_then(Value::as_u64)
                .map_or(2, |s| s.clamp(1, 2) as u8);
            seen.insert(
                id.to_owned(),
                ObserverWatchlistItemDto {
                    id: id.to_owned(),
                    name,
                    subtitle,
                    star_level,
                },
            );
        }
    }
    for (tid, kind) in merged_watched.iter() {
        if kind != "person" || seen.contains_key(tid) {
            continue;
        }
        if let Ok(pid) = tid.parse::<PersonId>()
            && let Some(p) = db.people.get(pid)
            && !p.alive
        {
            seen.insert(
                tid.clone(),
                ObserverWatchlistItemDto {
                    id: tid.clone(),
                    name: p.name.clone(),
                    subtitle: p.death_cause.clone().unwrap_or_else(|| "Fallen".to_owned()),
                    star_level: 1,
                },
            );
        }
    }
    let mut out: Vec<ObserverWatchlistItemDto> = seen.values().cloned().collect();
    out.sort_by(|a, b| {
        b.star_level
            .cmp(&a.star_level)
            .then_with(|| a.id.cmp(&b.id))
    });
    out
}

/// Era archetype display name per locale (RC15-5C-22).
pub(super) fn era_label(id: &str, lang: Lang) -> &str {
    match (id, lang) {
        ("warring_sects", Lang::Vi) => "Loạn Thế Chư Tông",
        ("immortal_ascendance", Lang::Vi) => "Thịnh Thế Tiên Đạo",
        ("golden_trade", Lang::Vi) => "Hoàng Kim Thương Lộ",
        ("demon_tide", Lang::Vi) => "Ma Triều Loạn Khởi",
        ("waning_qi", Lang::Vi) => "Mạt Pháp Linh Khí",
        ("great_compact", Lang::Vi) => "Đại Ước Thái Bình",
        ("warring_sects", Lang::Zh) => "诸宗乱世",
        ("immortal_ascendance", Lang::Zh) => "仙道盛世",
        ("golden_trade", Lang::Zh) => "黄金商路",
        ("demon_tide", Lang::Zh) => "魔潮乱起",
        ("waning_qi", Lang::Zh) => "末法灵气",
        ("great_compact", Lang::Zh) => "太平大约",
        ("warring_sects", Lang::En) => "Age of Warring Sects",
        ("immortal_ascendance", Lang::En) => "Age of Immortal Ascendance",
        ("golden_trade", Lang::En) => "Golden Trade Era",
        ("demon_tide", Lang::En) => "Demon Tide Era",
        ("waning_qi", Lang::En) => "Age of Waning Qi",
        ("great_compact", Lang::En) => "Era of the Great Compact",
        _ => id,
    }
}

/// One-line era summary (end_year == None means the era is still running).
pub(super) fn era_summary(end_year: Option<i32>, year: i32, lang: Lang) -> String {
    match (end_year, lang) {
        (Some(ey), Lang::Vi) => format!("Khép lại năm {ey}."),
        (Some(ey), Lang::Zh) => format!("于第{ey}年落幕。"),
        (Some(ey), Lang::En) => format!("Concluded in year {ey}."),
        (None, Lang::Vi) => format!("Kỷ nguyên hiện hành tính đến năm {year}."),
        (None, Lang::Zh) => format!("当前纪元，记至第{year}年。"),
        (None, Lang::En) => format!("Current era recorded through year {year}."),
    }
}

/// Structured era rows from the world ledgers (RC15-5C-03): prefers dynamic_eras, then
/// era_history, then eras; keeps only objects that are real era records (never secret /
/// hidden chronicle rows or the raw positional-array rows v1 mixes into eras).
pub(super) fn structured_era_rows(ledgers: &OrdMap<String, Value>) -> Vec<&Value> {
    let is_era = |v: &&Value| {
        let Some(m) = v.as_object() else {
            return false;
        };
        if m.get("secret").and_then(Value::as_bool) == Some(true) {
            return false;
        }
        let kind = m.get("kind").and_then(Value::as_str);
        if matches!(kind, Some("hidden" | "secret")) {
            return false;
        }
        m.contains_key("archetype_id") || m.contains_key("ordinal") || kind == Some("boundary")
    };
    for key in ["dynamic_eras", "era_history", "eras"] {
        if let Some(arr) = ledgers.get(key).and_then(Value::as_array) {
            let rows: Vec<&Value> = arr.iter().filter(is_era).collect();
            if !rows.is_empty() {
                return rows;
            }
        }
    }
    Vec::new()
}
