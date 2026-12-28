//! Legend wars/relics and observer arc/memorial collection helpers split from `observer_god.rs`
//! (`<= 780` LOC hard cap, `RC5C-P1-01`, `C-09`).

use serde_json::Value;
use sim_api::{LegendWarDto, ObserverWatchlistItemDto};
use sim_core::{OrdMap, PersonId};
use sim_data::GameData;
use sim_state::{SessionState, WorldDb};

use super::super::{Lang, place_name, sect_name};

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
        let end_year = w
            .get("end_year")
            .and_then(Value::as_i64)
            .filter(|&y| y > 0)
            .map(|y| y as i32);
        let opt_str = |keys: &[&str]| -> Option<String> {
            keys.iter()
                .find_map(|&k| w.get(k).and_then(Value::as_str))
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        };
        let ordinal_name = opt_str(&["ordinal_name", "name", "title"]);
        let outcome = opt_str(&["outcome", "result"]);
        let treaty_kind = opt_str(&["treaty_kind", "treaty"]);
        let casualties = w
            .get("casualties")
            .or_else(|| w.get("deaths"))
            .and_then(Value::as_u64)
            .map(|n| n.min(u64::from(u32::MAX)) as u32);
        let str_list = |key: &str, resolve_place: bool| -> Option<Vec<String>> {
            let arr = w.get(key).and_then(Value::as_array)?;
            let v: Vec<String> = arr
                .iter()
                .filter_map(|item| {
                    let raw = item
                        .as_str()
                        .or_else(|| item.get("name").and_then(Value::as_str))
                        .or_else(|| item.get("id").and_then(Value::as_str))?
                        .trim();
                    if raw.is_empty() {
                        return None;
                    }
                    if resolve_place {
                        Some(place_name(db, Some(raw)).unwrap_or_else(|| raw.to_owned()))
                    } else if let Ok(pid) = raw.parse::<PersonId>()
                        && let Some(p) = db.people.get(pid)
                    {
                        Some(p.name.clone())
                    } else {
                        Some(raw.to_owned())
                    }
                })
                .collect();
            (!v.is_empty()).then_some(v)
        };
        let commanders = str_list("commanders", false);
        let transferred_places = str_list("transferred_places", true);
        let cause_ref = opt_str(&["cause_ref", "casus_belli", "cause"]);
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
                    end_year,
                    ordinal_name,
                    outcome,
                    treaty_kind,
                    casualties,
                    commanders,
                    transferred_places,
                    cause_ref,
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
                                end_year: None,
                                ordinal_name: None,
                                outcome: None,
                                treaty_kind: None,
                                casualties: None,
                                commanders: None,
                                transferred_places: None,
                                cause_ref: None,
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
        let star_level = obs_state
            .and_then(|m| m.get("watchlist_stars"))
            .and_then(Value::as_object)
            .and_then(|sm| sm.get(&id))
            .and_then(|v| {
                v.as_u64()
                    .or_else(|| v.as_str().and_then(|s| s.parse::<u64>().ok()))
            })
            .map(|n| n.clamp(1, 2) as u8)
            .unwrap_or_else(|| if watched_arc_ids.contains_key(&id) { 2 } else { 1 });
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
            let star_level = obs_state
                .and_then(|m| m.get("watchlist_stars"))
                .and_then(Value::as_object)
                .and_then(|sm| sm.get(tid))
                .and_then(|v| {
                    v.as_u64()
                        .or_else(|| v.as_str().and_then(|s| s.parse::<u64>().ok()))
                })
                .map_or(2, |s| s.clamp(1, 2) as u8);
            seen.insert(
                tid.clone(),
                ObserverWatchlistItemDto {
                    id: tid.clone(),
                    name: p.name.clone(),
                    subtitle: p.death_cause.clone().unwrap_or_else(|| "Fallen".to_owned()),
                    star_level,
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
