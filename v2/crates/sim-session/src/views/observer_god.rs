//! Live read-only view builders for CharacterFinder, WorldLegends, ObserverDashboard, and GodModeState.

#[path = "observer_god_helpers.rs"]
mod observer_god_helpers;

use std::collections::VecDeque;

use serde_json::Value;
use sim_api::{
    CharacterFinderRowDto, CharacterFinderView, EraTimelineEntryDto, GodModeStateView,
    GreatPowerLegendDto, LegendPersonDto, ObserverDashboardView, ObserverWatchEntryDto,
    WorldLegendsView,
};
use sim_core::{OrdMap, PersonId, PlaceId, SectId, text_norm};
use sim_data::GameData;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use crate::god_mode::{GOD_MODE_OPS, story_seed_catalog};

use self::observer_god_helpers::{
    collect_legend_relics, collect_legend_wars, collect_observer_arcs, collect_observer_memorials,
    era_label, era_summary, structured_era_rows,
};
use super::map_snapshot::can_see_npc_agency;
use super::story::{is_hidden_chronicle, localized_event_text_with_context};
use super::{
    Lang, is_place_visible, len_u32, place_name, resolve_abs_season, resolve_clock_abs_season,
    resolve_portrait_path_with_data, sect_name,
};

/// Query parameters for [`build_character_finder_filtered`] (`RC5C-P0-06`).
pub struct CharacterFinderQuery<'a> {
    pub query: &'a str,
    pub realm_filter: Option<i32>,
    pub sect_filter: Option<&'a str>,
    pub alive_only: bool,
    pub offset: u32,
    pub limit: u32,
    pub person_ids: Option<&'a [String]>,
    pub location_filter: Option<&'a str>,
}

/// Builds paginated [`CharacterFinderView`] supporting 5,000+ cultivators with folded search.
#[must_use]
pub fn build_character_finder(
    query: &str,
    realm_filter: Option<i32>,
    sect_filter: Option<&str>,
    alive_only: bool,
    offset: u32,
    limit: u32,
    db: &WorldDb,
) -> CharacterFinderView {
    build_character_finder_filtered(
        &CharacterFinderQuery {
            query,
            realm_filter,
            sect_filter,
            alive_only,
            offset,
            limit,
            person_ids: None,
            location_filter: None,
        },
        db,
    )
}

/// Builds paginated [`CharacterFinderView`] applying `person_ids` and `location_filter`
/// BEFORE computing `total` and paginating, and excluding spirit beasts unless explicitly
/// requested in `person_ids` (`RC5C-P0-06`, `C-09`).
#[must_use]
pub fn build_character_finder_filtered(
    params: &CharacterFinderQuery<'_>,
    db: &WorldDb,
) -> CharacterFinderView {
    build_character_finder_for(params, db, None, true, None)
}

/// Builds paginated [`CharacterFinderView`] enforcing Mortal FoW on `location_id` /
/// `location_filter` (`RC16-5C-08`) and populating `sex` + `portrait_path` (`RC16-5C-30`).
#[must_use]
pub fn build_character_finder_for(
    params: &CharacterFinderQuery<'_>,
    db: &WorldDb,
    session: Option<&SessionState>,
    is_observer: bool,
    gd: Option<&GameData>,
) -> CharacterFinderView {
    let folded_query = text_norm::fold(params.query.trim());
    let sect_clean = params
        .sect_filter
        .map(str::trim)
        .filter(|s| !s.is_empty() && *s != "all");
    let loc_clean = params
        .location_filter
        .map(str::trim)
        .filter(|s| !s.is_empty());

    let to_power = |raw: f64| {
        gd.map_or(raw, |d| {
            sim_rules::cultivation::ladder::rating_power_number(d, raw) as f64
        })
    };
    let mut matched: Vec<(Option<f64>, CharacterFinderRowDto)> = Vec::new();
    for (id, p) in db.people.iter() {
        let id_str = id.to_string();
        if let Some(ids) = params.person_ids {
            if !ids.iter().any(|x| x == &id_str) {
                continue;
            }
        } else if p.is_beast {
            continue;
        }
        if params.alive_only && !p.alive {
            continue;
        }
        if let Some(rf) = params.realm_filter
            && (p.realm_index as i32) != rf
        {
            continue;
        }
        if let Some(sf) = sect_clean
            && p.sect_id.as_deref() != Some(sf)
        {
            continue;
        }
        let visible_loc = p.location_id.as_deref().filter(|loc| {
            is_observer
                || parse_prefixed_id::<PlaceId>("l", loc)
                    .and_then(|lid| db.places.get(lid))
                    .is_some_and(|pl| is_place_visible(pl, session, db, false))
        });
        if let Some(loc) = loc_clean
            && visible_loc != Some(loc)
        {
            continue;
        }
        let sect_label = sect_name(db, p.sect_id.as_deref());
        if !folded_query.is_empty() {
            let name_hit = text_norm::fold(&p.name).contains(&folded_query);
            let id_hit = id_str.contains(&folded_query);
            let sect_hit = sect_label
                .as_deref()
                .is_some_and(|sn| text_norm::fold(sn).contains(&folded_query));
            let place_hit = visible_loc
                .and_then(|loc| place_name(db, Some(loc)))
                .is_some_and(|pn| text_norm::fold(&pn).contains(&folded_query));
            if !name_hit && !id_hit && !sect_hit && !place_hit {
                continue;
            }
        }
        let raw_elo = db
            .ratings
            .get(&id_str)
            .filter(|r| r.state.as_deref() != Some("gone"))
            .and_then(|r| r.base.map(|b| b + r.offset.unwrap_or(0.0)).or(r.prev));
        matched.push((
            raw_elo,
            CharacterFinderRowDto {
                person_id: id_str,
                name: p.name.clone(),
                realm_index: p.realm_index as i32,
                stage: p.stage as i32,
                age: p.age,
                alive: p.alive,
                sect_name: sect_label,
                sect_id: p.sect_id.clone(),
                location_id: visible_loc.map(str::to_owned),
                rating: raw_elo.map(to_power),
                is_beast: p.is_beast,
                sex: p.gender.clone(),
                portrait_path: resolve_portrait_path_with_data(p, db, gd),
            },
        ));
    }

    // Prioritize exact ID matches before raw Elo so low-ID NPCs (`p1`) never drown behind `p1xxx`
    // (`RC505-P1-39`) while preserving exact sort order before 3sf `power_number` rounding (`RC18-5C-01`).
    matched.sort_by(|(raw_a, a), (raw_b, b)| {
        let a_exact = !folded_query.is_empty() && a.person_id == folded_query;
        let b_exact = !folded_query.is_empty() && b.person_id == folded_query;
        let ra = raw_a.unwrap_or(f64::NEG_INFINITY);
        let rb = raw_b.unwrap_or(f64::NEG_INFINITY);
        b_exact
            .cmp(&a_exact)
            .then_with(|| rb.total_cmp(&ra))
            .then_with(|| b.realm_index.cmp(&a.realm_index))
            .then_with(|| a.person_id.cmp(&b.person_id))
    });

    let total = len_u32(matched.len());
    let applied_limit = params.limit.clamp(1, 500);
    let rows = matched
        .into_iter()
        .skip(params.offset as usize)
        .take(applied_limit as usize)
        .map(|(_, row)| row)
        .collect();

    CharacterFinderView {
        query: folded_query,
        offset: params.offset,
        limit: applied_limit,
        total,
        rows,
    }
}

/// Builds live [`WorldLegendsView`] over `WorldDb::sects`, `WorldDb::people`, and dynamic eras.
#[must_use]
pub fn build_world_legends(year: i32, locale: &str, db: &WorldDb) -> WorldLegendsView {
    build_world_legends_for(year, locale, db, None, true)
}

/// Builds live [`WorldLegendsView`] enforcing Mortal FoW on relics/holders (`RC16-5C-03`) and
/// active-truce exclusion on wars (`RC16-5C-17`).
#[must_use]
pub fn build_world_legends_for(
    year: i32,
    locale: &str,
    db: &WorldDb,
    session: Option<&SessionState>,
    is_observer: bool,
) -> WorldLegendsView {
    let mut active_sect_count = 0_u32;
    let mut fallen_sect_count = 0_u32;
    let mut great_powers = Vec::new();

    for (sid, s) in db.sects.iter() {
        let status = s
            .status
            .clone()
            .or_else(|| s.state.clone())
            .unwrap_or_else(|| "active".to_owned());
        if status == "fallen" || s.fell_year.is_some() {
            fallen_sect_count = fallen_sect_count.saturating_add(1);
        } else {
            active_sect_count = active_sect_count.saturating_add(1);
        }
        // RC18-5C-08 (`IC-W18-M3-06`): restrict `great_powers` to true Great Sects (`kind == "great"`).
        let is_great = match s.kind.as_deref() {
            Some("great") => true,
            Some(_) => false,
            None => s.hegemony_rank.is_some_and(|r| (1..=7).contains(&r)),
        };
        if is_great {
            great_powers.push(GreatPowerLegendDto {
                sect_id: s.id.clone(),
                name: s.name.clone(),
                hegemony_rank: s.hegemony_rank.unwrap_or(99) as i32,
                status,
                member_count: len_u32(db.by_sect(sid).len()),
                alignment: s.alignment.clone().unwrap_or_else(|| "neutral".to_owned()),
            });
        }
    }
    great_powers.sort_by(|a, b| {
        a.hegemony_rank
            .cmp(&b.hegemony_rank)
            .then_with(|| a.sect_id.cmp(&b.sect_id))
    });

    let mut ranked: Vec<(i64, i64, LegendPersonDto)> = db
        .people
        .iter()
        .filter(|(_, p)| {
            !p.is_beast && (p.realm_index >= 3 || (p.death_year.is_some() && p.realm_index >= 2))
        })
        .map(|(id, p)| {
            (
                p.realm_index,
                p.level,
                LegendPersonDto {
                    person_id: id.to_string(),
                    name: p.name.clone(),
                    realm_index: p.realm_index as i32,
                    death_year: p.death_year.map(|y| y as i32),
                    epitaph: p
                        .death_cause
                        .clone()
                        .or_else(|| p.nickname.clone())
                        .unwrap_or_else(|| "Notable Cultivator".to_owned()),
                    age: Some(p.age),
                },
            )
        })
        .collect();
    ranked.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then_with(|| b.1.cmp(&a.1))
            .then_with(|| a.2.person_id.cmp(&b.2.person_id))
    });
    let legends_total = len_u32(ranked.len());
    let fallen_legends_total = len_u32(
        ranked
            .iter()
            .filter(|(_, _, d)| d.death_year.is_some())
            .count(),
    );
    let legends = ranked.into_iter().take(40).map(|(_, _, dto)| dto).collect();

    let lang = Lang::of(locale);
    let mut eras = Vec::new();
    if let Some(ledgers) = db.world.w_world_ledgers.as_ref() {
        let rows = structured_era_rows(ledgers);
        if !rows.is_empty() {
            for (idx, item) in rows.into_iter().enumerate() {
                let eid = item
                    .get("archetype_id")
                    .or_else(|| item.get("era_id"))
                    .or_else(|| item.get("id"))
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or("era");
                let start_y = item
                    .get("start_year")
                    .and_then(Value::as_i64)
                    .map_or(year, |y| y as i32);
                // v1 stores `end_year: -1` (and sentinel `0`) for the still-running era.
                let end_y = item
                    .get("end_year")
                    .and_then(Value::as_i64)
                    .filter(|&y| y > 0)
                    .map(|y| y as i32);
                let name = item
                    .get("name")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or_else(|| era_label(eid, lang));
                eras.push(EraTimelineEntryDto {
                    era_id: if eid == "era" {
                        format!("era_{idx}")
                    } else {
                        eid.to_owned()
                    },
                    name: name.to_owned(),
                    start_year: start_y,
                    end_year: end_y,
                    summary: era_summary(end_y, year, lang),
                });
            }
        } else if let Some(active_id) = ledgers.get("active_era_id").and_then(Value::as_str) {
            let start_year = ledgers
                .get("active_era_start_year")
                .and_then(Value::as_i64)
                .map_or(year, |y| y as i32);
            if let Some(prev) = ledgers
                .get("prev_closed_era_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                let prev_start = ledgers
                    .get("prev_closed_era_start_year")
                    .and_then(Value::as_i64)
                    .map_or(start_year, |y| y as i32);
                eras.push(EraTimelineEntryDto {
                    era_id: prev.to_owned(),
                    name: era_label(prev, lang).to_owned(),
                    start_year: prev_start,
                    end_year: Some(start_year),
                    summary: era_summary(Some(start_year), year, lang),
                });
            }
            eras.push(EraTimelineEntryDto {
                era_id: active_id.to_owned(),
                name: era_label(active_id, lang).to_owned(),
                start_year,
                end_year: None,
                summary: era_summary(None, year, lang),
            });
        }
    }
    if eras.is_empty() {
        eras.push(EraTimelineEntryDto {
            era_id: "current_era".to_owned(),
            name: match lang {
                Lang::Vi => "Kỷ Nguyên Chư Tông",
                Lang::Zh => "诸宗纪元",
                Lang::En => "Age of Contending Sects",
            }
            .to_owned(),
            start_year: year,
            end_year: None,
            summary: match lang {
                Lang::Vi => format!("Sử ký ghi chép đến năm {year}."),
                Lang::Zh => format!("史册记载至第{year}年。"),
                Lang::En => format!("Recorded chronicle through year {year}."),
            },
        });
    }

    let abs_season = session.map_or_else(
        || resolve_clock_abs_season(year, 0, db),
        |s| resolve_abs_season(s, db),
    );
    let wars = collect_legend_wars(year, abs_season, db);
    let relics = collect_legend_relics(db, session, is_observer, lang);

    WorldLegendsView {
        year,
        active_sect_count,
        fallen_sect_count,
        great_powers,
        eras,
        legends,
        legends_total,
        fallen_legends_total,
        wars,
        relics,
    }
}

/// Bundled parameters for [`build_observer_dashboard`] (keeps args `<= 7`, `RC505-P1-39`).
pub struct ObserverDashboardParams<'a> {
    pub year: i32,
    pub season: u32,
    pub observer_mode: bool,
    pub sandbox_enabled: bool,
    pub storyteller_preset: &'a str,
    pub locale: &'a str,
    pub watched_targets: &'a OrdMap<String, String>,
    pub pinned_replays: &'a [String],
    pub db: &'a WorldDb,
}

/// Builds live [`ObserverDashboardView`] over watchlist, pinned replays, and recent events.
#[must_use]
pub fn build_observer_dashboard(params: &ObserverDashboardParams<'_>) -> ObserverDashboardView {
    build_observer_dashboard_for(params, None)
}

/// Builds the dashboard like [`build_observer_dashboard`]; in Mortal play (`observer_mode ==
/// false`) with a `session`, arcs, places, and persons failing FoW gates stay hidden (`RC15-5C-26`,
/// `RC16-5C-08`).
#[must_use]
pub fn build_observer_dashboard_for(
    params: &ObserverDashboardParams<'_>,
    session: Option<&SessionState>,
) -> ObserverDashboardView {
    build_observer_dashboard_with_gd(params, session, None)
}

/// Builds live [`ObserverDashboardView`] with `GameData` for agency FoW thresholds and portrait
/// resolution (`RC16-5C-08`, `RC16-5C-30`, `IC-W16-M1-10`).
#[must_use]
pub fn build_observer_dashboard_with_gd(
    params: &ObserverDashboardParams<'_>,
    session: Option<&SessionState>,
    gd: Option<&GameData>,
) -> ObserverDashboardView {
    let ObserverDashboardParams {
        year,
        season,
        observer_mode,
        sandbox_enabled,
        storyteller_preset,
        locale,
        watched_targets,
        pinned_replays,
        db,
    } = *params;
    let lang = Lang::of(locale);
    let mask = lang.pick("???", "???", "？？？");
    let abs_season = resolve_clock_abs_season(year, season, db);
    let mortal_session = session.filter(|_| !observer_mode);
    let obs_state = db.world.w_observer_state.as_ref();
    let sandbox_latched = obs_state
        .and_then(|m| m.get("sandbox_latched"))
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let star_map = obs_state
        .and_then(|m| m.get("watchlist_stars"))
        .and_then(Value::as_object);

    let mut merged_watched: OrdMap<String, String> = OrdMap::new();
    for (tid, kind) in watched_targets.iter() {
        let norm = if kind == "npc" {
            "person"
        } else {
            kind.as_str()
        };
        merged_watched.insert(tid.clone(), norm.to_owned());
    }
    if let Some(obs) = obs_state {
        for (arr_key, norm_kind) in [("watchlist_npcs", "person"), ("watchlist_sects", "sect")] {
            if let Some(arr) = obs.get(arr_key).and_then(Value::as_array) {
                for v in arr {
                    if let Some(id) = v
                        .as_str()
                        .or_else(|| v.get("id").and_then(Value::as_str))
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                        && !merged_watched.contains_key(id)
                    {
                        merged_watched.insert(id.to_owned(), norm_kind.to_owned());
                    }
                }
            }
        }
    }

    let watched: Vec<ObserverWatchEntryDto> = merged_watched
        .iter()
        .map(|(target_id, target_kind)| {
            let star_level = star_map
                .and_then(|m| m.get(target_id))
                .and_then(|v| {
                    v.as_u64()
                        .or_else(|| v.as_str().and_then(|s| s.parse::<u64>().ok()))
                })
                .map_or(Some(1_u8), |n| Some(n.clamp(1, 2) as u8));
            let (label, detail, alive, portrait_path, place_id) = match target_kind.as_str() {
                "person" | "npc" => target_id
                    .parse::<PersonId>()
                    .ok()
                    .and_then(|pid| db.people.get(pid))
                    .map_or_else(
                        || (target_id.clone(), "missing".to_owned(), None, None, None),
                        |p| {
                            let seen = observer_mode
                                || mortal_session.is_none_or(|sess| {
                                    can_see_npc_agency(p, sess, db, gd, abs_season)
                                });
                            if !seen {
                                (mask.to_owned(), "unknown".to_owned(), None, None, None)
                            } else {
                                let visible_place = p.location_id.as_deref().filter(|loc| {
                                    observer_mode
                                        || parse_prefixed_id::<PlaceId>("l", loc)
                                            .and_then(|lid| db.places.get(lid))
                                            .is_some_and(|pl| {
                                                is_place_visible(pl, mortal_session, db, false)
                                            })
                                });
                                (
                                    p.name.clone(),
                                    if p.alive { "alive" } else { "fallen" }.to_owned(),
                                    Some(p.alive),
                                    resolve_portrait_path_with_data(p, db, gd),
                                    visible_place.map(str::to_owned),
                                )
                            }
                        },
                    ),
                "sect" => target_id
                    .parse::<SectId>()
                    .ok()
                    .and_then(|sid| db.sects.get(sid))
                    .map_or_else(
                        || (target_id.clone(), "missing".to_owned(), None, None, None),
                        |s| {
                            (
                                s.name.clone(),
                                s.status.clone().unwrap_or_else(|| "active".to_owned()),
                                None,
                                None,
                                s.hq_place_id.clone(),
                            )
                        },
                    ),
                "place" => parse_prefixed_id::<PlaceId>("l", target_id)
                    .and_then(|lid| db.places.get(lid))
                    .map_or_else(
                        || (target_id.clone(), "missing".to_owned(), None, None, None),
                        |pl| {
                            if !observer_mode && !is_place_visible(pl, mortal_session, db, false) {
                                (mask.to_owned(), "unknown".to_owned(), None, None, None)
                            } else {
                                (
                                    pl.name.clone(),
                                    pl.kind.clone().unwrap_or_else(|| "site".to_owned()),
                                    None,
                                    None,
                                    Some(pl.id.clone()),
                                )
                            }
                        },
                    ),
                "auction" => db
                    .auctions
                    .iter()
                    .find(|(_, a)| a.id == *target_id)
                    .map_or_else(
                        || (target_id.clone(), "missing".to_owned(), None, None, None),
                        |(_, a)| {
                            let label = if a.place_name.is_empty() {
                                a.place_id.clone()
                            } else {
                                a.place_name.clone()
                            };
                            (
                                label,
                                a.status.clone(),
                                None,
                                None,
                                Some(a.place_id.clone()),
                            )
                        },
                    ),
                _ => (target_id.clone(), target_kind.clone(), None, None, None),
            };
            ObserverWatchEntryDto {
                target_id: target_id.clone(),
                target_kind: if target_kind == "npc" {
                    "person".to_owned()
                } else {
                    target_kind.clone()
                },
                label,
                detail,
                alive,
                star_level,
                portrait_path,
                place_id,
            }
        })
        .collect();

    // Rolling 12-item window avoids allocating a full copy of `db.events` (`RC5C-P3-02`),
    // filtering hidden chronicles and blank entries (`RC17-5C-02`, `IC-W17-M3-06`).
    let mut ring: VecDeque<String> = VecDeque::with_capacity(13);
    for (_, ev) in db.events.iter() {
        if is_hidden_chronicle(ev) {
            continue;
        }
        let text = localized_event_text_with_context(ev, locale, gd, Some(db));
        if text.trim().is_empty() {
            continue;
        }
        if ring.len() == 12 {
            ring.pop_front();
        }
        ring.push_back(text);
    }
    let recent_headlines: Vec<String> = ring.into_iter().rev().collect();

    let milestones: Vec<String> = obs_state
        .and_then(|m| {
            m.get("milestones")
                .or_else(|| m.get("observer_milestones"))
                .and_then(Value::as_array)
        })
        .map(|arr| {
            arr.iter()
                .filter_map(|v| {
                    v.as_str()
                        .or_else(|| v.get("id").and_then(Value::as_str))
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                })
                .collect()
        })
        .unwrap_or_default();

    let arcs = collect_observer_arcs(db, obs_state, mortal_session, gd);
    let memorials = collect_observer_memorials(db, obs_state, &merged_watched);
    let active_war_count = len_u32(
        collect_legend_wars(year, abs_season, db)
            .iter()
            .filter(|w| w.status == "active")
            .count(),
    );
    let active_drama_count = len_u32(arcs.len());
    let active_market_count = len_u32(db.markets.keys().filter(|k| k.starts_with("mk:")).count());

    let mut all_pinned: Vec<String> = pinned_replays.to_vec();
    if let Some(arr) = obs_state
        .and_then(|m| m.get("pinned_replays"))
        .and_then(Value::as_array)
    {
        for v in arr {
            if let Some(s) = v.as_str().map(str::trim).filter(|s| !s.is_empty())
                && !all_pinned.iter().any(|x| x == s)
            {
                all_pinned.push(s.to_owned());
            }
        }
    }

    let active_era_id = db.world.w_world_ledgers.as_ref().and_then(|ledgers| {
        ledgers
            .get("active_era_id")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .or_else(|| {
                // RC15-5C-03: the still-running era is `end_year < 0` / absent, never the `0` sentinel.
                structured_era_rows(ledgers)
                    .into_iter()
                    .rev()
                    .find(|item| {
                        item.get("end_year")
                            .and_then(Value::as_i64)
                            .is_none_or(|y| y <= 0)
                    })
                    .and_then(|item| {
                        item.get("archetype_id")
                            .or_else(|| item.get("era_id"))
                            .or_else(|| item.get("id"))
                            .and_then(Value::as_str)
                            .map(str::trim)
                            .filter(|s| !s.is_empty())
                            .map(str::to_owned)
                    })
            })
    });

    ObserverDashboardView {
        observer_mode,
        year,
        season,
        storyteller_preset: storyteller_preset.to_owned(),
        living_count: len_u32(db.living().len()),
        watched,
        pinned_replays: all_pinned,
        recent_headlines,
        sandbox_enabled: sandbox_enabled || sandbox_latched,
        milestones,
        arcs,
        memorials,
        // IC-W15-M4-06(d): monotonic even after S11 event pruning.
        total_events_count: db
            .events
            .next_id()
            .saturating_sub(1)
            .max(len_u32(db.events.len())),
        active_era_id,
        active_war_count,
        active_drama_count,
        active_market_count,
    }
}

/// Builds live [`GodModeStateView`] surfacing all 25 ops, 10 story seeds, and checkpoint metadata
/// (`IC-W16-M1-04`, `IC-W16-M3-INT-03`).
#[must_use]
pub fn build_god_mode_state(
    host_uid: u64,
    storyteller_preset: &str,
    override_count: usize,
    session: &SessionState,
) -> GodModeStateView {
    let ckpt_meta = crate::god_mode::checkpoint_meta(host_uid, session);
    GodModeStateView {
        sandbox_enabled: session.playthrough_mode == "sandbox",
        has_divine_checkpoint: crate::god_mode::has_divine_checkpoint(host_uid, session),
        storyteller_preset: storyteller_preset.to_owned(),
        override_count: len_u32(override_count),
        supported_ops: GOD_MODE_OPS.iter().map(|&s| s.to_owned()).collect(),
        story_seeds: story_seed_catalog(),
        last_op_summary: crate::god_mode::last_op_summary(session),
        checkpoint_year: ckpt_meta.as_ref().map(|(y, _)| *y),
        checkpoint_decree: ckpt_meta.map(|(_, d)| d),
    }
}
