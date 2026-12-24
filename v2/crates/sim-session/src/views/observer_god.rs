//! Live read-only view builders for CharacterFinder, WorldLegends, ObserverDashboard, and GodModeState.

use sim_api::{
    CharacterFinderRowDto, CharacterFinderView, EraTimelineEntryDto, GodModeStateView,
    GreatPowerLegendDto, LegendPersonDto, ObserverDashboardView, ObserverWatchEntryDto,
    WorldLegendsView,
};
use sim_core::{OrdMap, PersonId, PlaceId, SectId, text_norm};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use crate::god_mode::{GOD_MODE_OPS, story_seed_catalog};

use super::{len_u32, sect_name};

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
    let folded_query = text_norm::fold(query.trim());
    let sect_clean = sect_filter
        .map(str::trim)
        .filter(|s| !s.is_empty() && *s != "all");

    let mut matched = Vec::new();
    for (id, p) in db.people.iter() {
        if alive_only && !p.alive {
            continue;
        }
        if let Some(rf) = realm_filter
            && (p.realm_index as i32) != rf
        {
            continue;
        }
        if let Some(sf) = sect_clean
            && p.sect_id.as_deref() != Some(sf)
        {
            continue;
        }
        if !folded_query.is_empty() {
            let id_str = id.to_string();
            let name_folded = text_norm::fold(&p.name);
            if !name_folded.contains(&folded_query) && !id_str.contains(&folded_query) {
                continue;
            }
        }
        let rating = db
            .ratings
            .get(&id.to_string())
            .and_then(|r| r.base.or(r.prev));
        matched.push(CharacterFinderRowDto {
            person_id: id.to_string(),
            name: p.name.clone(),
            realm_index: p.realm_index as i32,
            stage: p.stage as i32,
            age: p.age,
            alive: p.alive,
            sect_name: sect_name(db, p.sect_id.as_deref()),
            sect_id: p.sect_id.clone(),
            location_id: p.location_id.clone(),
            rating,
        });
    }

    let total = len_u32(matched.len());
    let applied_limit = limit.clamp(1, 500);
    let rows = matched
        .into_iter()
        .skip(offset as usize)
        .take(applied_limit as usize)
        .collect();

    CharacterFinderView {
        query: folded_query,
        offset,
        limit: applied_limit,
        total,
        rows,
    }
}

/// Builds live [`WorldLegendsView`] over `WorldDb::sects`, `WorldDb::people`, and dynamic eras.
#[must_use]
pub fn build_world_legends(year: i32, db: &WorldDb) -> WorldLegendsView {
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
        if s.hegemony_rank.is_some() || s.kind.as_deref() == Some("great") {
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
    great_powers.sort_by_key(|g| g.hegemony_rank);

    let mut legends: Vec<LegendPersonDto> = db
        .people
        .iter()
        .filter(|(_, p)| p.realm_index >= 3 || p.death_year.is_some() && p.realm_index >= 2)
        .take(40)
        .map(|(id, p)| LegendPersonDto {
            person_id: id.to_string(),
            name: p.name.clone(),
            realm_index: p.realm_index as i32,
            death_year: p.death_year.map(|y| y as i32),
            epitaph: p
                .death_cause
                .clone()
                .or_else(|| p.nickname.clone())
                .unwrap_or_else(|| "Notable Cultivator".to_owned()),
        })
        .collect();
    legends.sort_by_key(|a| std::cmp::Reverse(a.realm_index));

    let eras = vec![EraTimelineEntryDto {
        era_id: "current_era".to_owned(),
        name: "Age of Contending Sects".to_owned(),
        start_year: 1200,
        end_year: None,
        summary: format!("Recorded chronicle through year {year}."),
    }];

    WorldLegendsView {
        year,
        active_sect_count,
        fallen_sect_count,
        great_powers,
        eras,
        legends,
    }
}

/// Builds live [`ObserverDashboardView`] over watchlist, pinned replays, and recent events.
#[must_use]
pub fn build_observer_dashboard(
    year: i32,
    season: u32,
    observer_mode: bool,
    storyteller_preset: &str,
    watched_targets: &OrdMap<String, String>,
    pinned_replays: &[String],
    db: &WorldDb,
) -> ObserverDashboardView {
    let watched = watched_targets
        .iter()
        .map(|(target_id, target_kind)| {
            let (label, detail) = match target_kind.as_str() {
                "person" => target_id
                    .parse::<PersonId>()
                    .ok()
                    .and_then(|pid| db.people.get(pid))
                    .map_or_else(
                        || (target_id.clone(), "missing".to_owned()),
                        |p| {
                            (
                                p.name.clone(),
                                if p.alive { "alive" } else { "fallen" }.to_owned(),
                            )
                        },
                    ),
                "sect" => target_id
                    .parse::<SectId>()
                    .ok()
                    .and_then(|sid| db.sects.get(sid))
                    .map_or_else(
                        || (target_id.clone(), "missing".to_owned()),
                        |s| {
                            (
                                s.name.clone(),
                                s.status.clone().unwrap_or_else(|| "active".to_owned()),
                            )
                        },
                    ),
                "place" => parse_prefixed_id::<PlaceId>("l", target_id)
                    .and_then(|lid| db.places.get(lid))
                    .map_or_else(
                        || (target_id.clone(), "missing".to_owned()),
                        |pl| {
                            (
                                pl.name.clone(),
                                pl.kind.clone().unwrap_or_else(|| "site".to_owned()),
                            )
                        },
                    ),
                _ => (target_id.clone(), target_kind.clone()),
            };
            ObserverWatchEntryDto {
                target_id: target_id.clone(),
                target_kind: target_kind.clone(),
                label,
                detail,
            }
        })
        .collect();

    let all_events: Vec<_> = db.events.iter().collect();
    let recent_headlines = all_events
        .into_iter()
        .rev()
        .take(12)
        .map(|(_, ev)| ev.text.clone())
        .collect();

    ObserverDashboardView {
        observer_mode,
        year,
        season,
        storyteller_preset: storyteller_preset.to_owned(),
        living_count: len_u32(db.living().len()),
        watched,
        pinned_replays: pinned_replays.to_vec(),
        recent_headlines,
    }
}

/// Builds live [`GodModeStateView`] surfacing all 25 ops and 10 story seeds.
#[must_use]
pub fn build_god_mode_state(
    storyteller_preset: &str,
    override_count: usize,
    session: &SessionState,
) -> GodModeStateView {
    GodModeStateView {
        sandbox_enabled: session.playthrough_mode == "sandbox",
        has_divine_checkpoint: crate::god_mode::has_divine_checkpoint(session),
        storyteller_preset: storyteller_preset.to_owned(),
        override_count: len_u32(override_count),
        supported_ops: GOD_MODE_OPS.iter().map(|&s| s.to_owned()).collect(),
        story_seeds: story_seed_catalog(),
        last_op_summary: crate::god_mode::last_op_summary(session),
    }
}
