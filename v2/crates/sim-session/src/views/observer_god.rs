//! Live read-only view builders for CharacterFinder, WorldLegends, ObserverDashboard, and GodModeState.

#[path = "observer_finder_helpers.rs"]
mod observer_finder_helpers;
#[path = "observer_god_helpers.rs"]
mod observer_god_helpers;
#[path = "observer_legends_helpers.rs"]
mod observer_legends_helpers;
#[path = "observer_relics_helpers.rs"]
mod observer_relics_helpers;

pub use self::observer_finder_helpers::{
    CharacterFinderQuery, build_character_finder, build_character_finder_filtered,
    build_character_finder_for,
};

use serde_json::Value;
use sim_api::{
    EraTimelineEntryDto, GodModeStateView, GreatPowerLegendDto, LegendPersonDto,
    ObserverDashboardView, ObserverWatchEntryDto, WorldLegendsView,
};
use sim_core::{OrdMap, PersonId, PlaceId, SectId};
use sim_data::GameData;
use sim_state::{Holder, SessionState, WorldDb, parse_prefixed_id};

use crate::god_mode::{GOD_MODE_OPS, story_seed_catalog_localized};

use self::observer_god_helpers::{
    collect_legend_wars, collect_observer_arcs, collect_observer_memorials, era_label, era_summary,
    structured_era_rows,
};
pub(crate) use self::observer_legends_helpers::extract_annual_series;
use self::observer_legends_helpers::{
    collect_legend_landmarks, collect_observer_telemetry, collect_top_lineages,
    extract_era_modifiers, extract_sect_tenures, resolve_active_era_info,
};
use self::observer_relics_helpers::collect_legend_relics;
use super::map_snapshot::can_see_npc_agency;
use super::observer_pulse::collect_recent_pulse;
use super::{
    Lang, is_place_visible, len_u32, resolve_abs_season, resolve_clock_abs_season,
    resolve_portrait_path_with_data,
};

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
            let (power_score, reg_count) = sim_story::agency::dynamic_ages::compute_power_score(db, sid);
            let regions = len_u32(reg_count.max(s.regions.len()));
            let treasury = db.ledger.balance(&Holder::Sect(sid)).max(0.0);
            let tenures = extract_sect_tenures(db, s, year);
            great_powers.push(GreatPowerLegendDto {
                sect_id: s.id.clone(),
                name: s.name.clone(),
                hegemony_rank: s.hegemony_rank.unwrap_or(99) as i32,
                status: status.clone(),
                member_count: len_u32(db.by_sect(sid).len()),
                alignment: s.alignment.clone().unwrap_or_else(|| "neutral".to_owned()),
                power_score: Some(power_score),
                regions: Some(regions),
                treasury: Some(treasury),
                standing: Some(status),
                founded_year: s.founded_year.map(|y| y as i32),
                fell_year: s.fell_year.map(|y| y as i32),
                tenures: (!tenures.is_empty()).then_some(tenures),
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
                let era_key = if eid == "era" {
                    format!("era_{idx}")
                } else {
                    eid.to_owned()
                };
                let name_hv = item
                    .get("name_hv")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or_else(|| era_label(eid, Lang::Vi))
                    .to_owned();
                let name_han = item
                    .get("name_han")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or_else(|| era_label(eid, Lang::Zh))
                    .to_owned();
                let years_active = (end_y.unwrap_or(year) - start_y).max(0);
                let modifiers = extract_era_modifiers(eid, Some(item));
                eras.push(EraTimelineEntryDto {
                    era_id: era_key,
                    name: name.to_owned(),
                    start_year: start_y,
                    end_year: end_y,
                    summary: era_summary(end_y, year, lang),
                    name_hv: Some(name_hv),
                    name_han: Some(name_han),
                    years_active: Some(years_active),
                    modifiers: Some(modifiers),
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
                    name_hv: Some(era_label(prev, Lang::Vi).to_owned()),
                    name_han: Some(era_label(prev, Lang::Zh).to_owned()),
                    years_active: Some((start_year - prev_start).max(0)),
                    modifiers: Some(extract_era_modifiers(prev, None)),
                });
            }
            eras.push(EraTimelineEntryDto {
                era_id: active_id.to_owned(),
                name: era_label(active_id, lang).to_owned(),
                start_year,
                end_year: None,
                summary: era_summary(None, year, lang),
                name_hv: Some(era_label(active_id, Lang::Vi).to_owned()),
                name_han: Some(era_label(active_id, Lang::Zh).to_owned()),
                years_active: Some((year - start_year).max(0)),
                modifiers: Some(extract_era_modifiers(active_id, None)),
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
            name_hv: Some("Kỷ Nguyên Chư Tông".to_owned()),
            name_han: Some("诸宗纪元".to_owned()),
            years_active: Some(0),
            modifiers: Some(Vec::new()),
        });
    }

    let abs_season = session.map_or_else(
        || resolve_clock_abs_season(year, 0, db),
        |s| resolve_abs_season(s, db),
    );
    let season = session
        .map(|s| s.season.max(0) as u32)
        .or_else(|| {
            db.world
                .w_clock
                .as_ref()
                .and_then(|c| c.get("season_i").or_else(|| c.get("season")))
                .and_then(Value::as_i64)
                .map(|s| s.rem_euclid(4) as u32)
        })
        .unwrap_or(0);
    let wars = collect_legend_wars(year, abs_season, db);
    let relics = collect_legend_relics(db, session, is_observer, lang);
    let p0 = great_powers
        .first()
        .and_then(|g| g.power_score)
        .unwrap_or(0.0);
    let p1 = great_powers
        .get(1)
        .and_then(|g| g.power_score)
        .unwrap_or(0.0);
    let hegemony_ratio = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("hegemony_ratio"))
        .and_then(Value::as_f64)
        .or_else(|| (p1 > 0.0).then_some(p0 / p1));
    let hegemon_id = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("hegemon_id"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| {
            hegemony_ratio
                .filter(|&r| r >= 1.5)
                .and_then(|_| great_powers.first().map(|g| g.sect_id.clone()))
        });
    let annual_series = extract_annual_series(db);
    let landmarks = collect_legend_landmarks(db);
    let top_lineages = collect_top_lineages(db);
    let mortal_sess = session.filter(|_| !is_observer);
    let arcs = collect_observer_arcs(db, db.world.w_observer_state.as_ref(), mortal_sess, None);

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
        season: Some(season),
        hegemon_id,
        hegemony_ratio,
        annual_series,
        landmarks: Some(landmarks),
        top_lineages: Some(top_lineages),
        arcs: Some(arcs),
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
                .map_or(Some(2_u8), |n| Some(n.clamp(1, 2) as u8));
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
    // filtering hidden chronicles and blank entries (`RC17-5C-02`, `IC-W17-M3-06`) while
    // preserving true event `year`/`season`/`event_type`/`sect_id`/`place_id`.
    let (recent_headlines, recent_pulse_entries) =
        collect_recent_pulse(db, locale, gd, mortal_session);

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

    let era_info = resolve_active_era_info(db, year, lang);
    let living_count = len_u32(db.living().len());
    let tel = collect_observer_telemetry(db, obs_state, living_count);

    ObserverDashboardView {
        observer_mode,
        year,
        season,
        storyteller_preset: storyteller_preset.to_owned(),
        living_count,
        watched,
        pinned_replays: all_pinned,
        recent_headlines,
        recent_pulse_entries: Some(recent_pulse_entries),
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
        active_era_id: era_info.id,
        active_war_count,
        active_drama_count,
        active_market_count,
        active_era_name: era_info.name,
        active_era_start_year: era_info.start_year,
        active_era_years_active: era_info.years_active,
        active_era_modifiers: era_info.modifiers,
        living_delta: Some(tel.living_delta),
        climax_arc_count: Some(tel.climax_arc_count),
        active_auction_count: Some(tel.active_auction_count),
        decree_count: Some(tel.decree_count),
        prior_hosts: Some(tel.prior_hosts),
        ripple_log: Some(tel.ripple_log),
    }
}

/// Builds live [`GodModeStateView`] surfacing all 27 ops, 10 story seeds, and multi-slot
/// divine checkpoint metadata (`IC-W16-M1-04`, `IC-W16-M3-INT-03`, Wave 28).
#[must_use]
pub fn build_god_mode_state(
    host_uid: u64,
    storyteller_preset: &str,
    override_count: usize,
    session: &SessionState,
) -> GodModeStateView {
    let year = session
        .year
        .clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32;
    let season = u32::try_from(session.season.max(0)).unwrap_or(0);
    build_god_mode_state_at(
        host_uid,
        year,
        season,
        storyteller_preset,
        override_count,
        session,
        None,
    )
}

/// Parameter bundle for localized [`build_god_mode_state_for`] (`T-125`, `RC-055`).
pub struct GodModeStateParams<'a> {
    pub host_uid: u64,
    pub year: i32,
    pub season: u32,
    pub storyteller_preset: &'a str,
    pub override_count: usize,
    pub session: &'a SessionState,
    pub db: Option<&'a WorldDb>,
    pub locale: &'a str,
}

/// Builds live [`GodModeStateView`] using explicit host `(year, season)` so cooldown matches
/// `checkpoint_cooldown_remaining` identically (`A#14`).
#[must_use]
pub fn build_god_mode_state_at(
    host_uid: u64,
    year: i32,
    season: u32,
    storyteller_preset: &str,
    override_count: usize,
    session: &SessionState,
    db: Option<&WorldDb>,
) -> GodModeStateView {
    build_god_mode_state_for(&GodModeStateParams {
        host_uid,
        year,
        season,
        storyteller_preset,
        override_count,
        session,
        db,
        locale: "en",
    })
}

/// Builds live localized [`GodModeStateView`] honoring `locale` for story seed titles/summaries
/// (`T-125`, `RC-055`).
#[must_use]
pub fn build_god_mode_state_for(params: &GodModeStateParams<'_>) -> GodModeStateView {
    let checkpoints =
        crate::god_mode::list_divine_checkpoints_for(params.host_uid, params.session);
    let newest = checkpoints.first();
    let cur_abs_season = params
        .year
        .saturating_mul(4)
        .saturating_add(i32::try_from(params.season).unwrap_or(0));
    let cooldown = crate::god_mode::checkpoint_cooldown_remaining_for(
        params.host_uid,
        params.session,
        cur_abs_season,
    );
    let sandbox_enabled = params.db.map_or_else(
        || params.session.playthrough_mode == "sandbox",
        |world| crate::god_mode::is_sandbox_authorized(params.session, world),
    );
    GodModeStateView {
        sandbox_enabled,
        has_divine_checkpoint: newest.is_some(),
        storyteller_preset: params.storyteller_preset.to_owned(),
        override_count: len_u32(params.override_count),
        supported_ops: GOD_MODE_OPS.iter().map(|&s| s.to_owned()).collect(),
        story_seeds: story_seed_catalog_localized(params.locale),
        last_op_summary: crate::god_mode::last_op_summary(params.session),
        checkpoint_year: newest.map(|c| c.year),
        checkpoint_decree: newest.map(|c| c.decree_label.clone()),
        checkpoints: Some(checkpoints),
        max_checkpoint_slots: Some(crate::god_mode::MAX_DIVINE_CHECKPOINT_SLOTS as u8),
        checkpoint_cooldown_seasons: Some(cooldown),
        checkpoint_min_interval_seasons: Some(
            crate::god_mode::DIVINE_CHECKPOINT_MIN_INTERVAL_SEASONS as u32,
        ),
    }
}
