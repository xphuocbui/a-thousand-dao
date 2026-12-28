//! Map traveler clusters, fog-of-war checks, and outliner pin helpers split from
//! `host_views.rs` (`<= 780` LOC, `RC505-P1-33`).

#[path = "map_outliner.rs"]
mod map_outliner;

pub(crate) use map_outliner::{
    OutlinerCtx, non_empty_str, non_empty_value_str, parse_tile_value, resolve_outliner_entry,
    resolve_player_and_abode_tiles,
};

use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::{FrontendBlock, MapTravelerCluster, TravelerScope};
use sim_core::{IdKey, OrdMap, PlaceId, SectId};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use crate::host_views::{CANONICAL_GREAT_SECT_KEYS, sects_have_active_truce};
use crate::views::{canonical_sect_rank_slug, is_place_visible};

/// Bundled parameters for [`build_traveler_clusters`] (zero `#[allow]`).
pub(crate) struct TravelerClusterParams<'a> {
    pub is_observer: bool,
    pub abs_season: i64,
    pub frontend: &'a FrontendBlock,
    pub watched_targets: &'a OrdMap<String, String>,
    pub session: &'a SessionState,
    pub db: &'a WorldDb,
    pub game_data: Option<&'a GameData>,
    /// Every place tile, including fogged ones (only used to mask raw route coordinates).
    pub all_place_tiles: &'a OrdMap<u32, [i32; 2]>,
    /// Tiles of places visible to the viewer.
    pub place_tiles: &'a OrdMap<u32, [i32; 2]>,
}

/// Builds a tile coordinate index over ALL `db.places` (for internal coordinate resolution).
pub(crate) fn build_all_place_tiles(
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> OrdMap<u32, [i32; 2]> {
    let mut out = OrdMap::new();
    if !db.places.is_empty() {
        for (pid, p) in db.places.iter() {
            let tile = parse_tile_value(p.tile.as_ref())
                .or_else(|| game_data.and_then(|gd| gd.places.get_by_key(&p.id).map(|sp| sp.tile)))
                .unwrap_or([0, 0]);
            out.insert(pid.get(), tile);
        }
    } else if let Some(gd) = game_data {
        for (_, _, p) in gd.places.iter() {
            out.insert(p.id, p.tile);
        }
    }
    out
}

/// Restricts `all_tiles` to places passing `is_place_visible` so hidden secret realms and
/// undiscovered Mortal places never leak through travelers, outliner pins, or the abode tile
/// (`RC15-5C-05`, `RC15-5C-06`, `RC15-5C-34`).
pub(crate) fn filter_visible_place_tiles(
    all_tiles: &OrdMap<u32, [i32; 2]>,
    session: &SessionState,
    db: &WorldDb,
    is_observer: bool,
) -> OrdMap<u32, [i32; 2]> {
    all_tiles
        .iter()
        .filter(|(id, _)| {
            PlaceId::from_u32(**id)
                .and_then(|pid| db.places.get(pid))
                .is_none_or(|p| is_place_visible(p, Some(session), db, is_observer))
        })
        .map(|(k, v)| (*k, *v))
        .collect()
}

/// True when `place_ref` names a live `db.places` row that is absent from the visible tile index.
pub(super) fn is_fogged_place(
    place_ref: Option<&str>,
    db: &WorldDb,
    visible_tiles: &OrdMap<u32, [i32; 2]>,
) -> bool {
    place_ref
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        .is_some_and(|lid| db.places.get(lid).is_some() && !visible_tiles.contains_key(&lid.get()))
}

/// Builds locale-aware `sect_labels` and `region_labels` (`RC14-5C-14`, `IC-W14-M3-05`):
/// for `zh_CN`, prefers Hanzi `name_han` and never emits canonical Hán-Việt strings that shadow
/// `map_labels.ts` Hanzi fallbacks.
pub(crate) fn build_localized_map_labels(
    locale: &str,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> (BTreeMap<String, String>, BTreeMap<String, String>) {
    let is_zh = locale.trim().to_ascii_lowercase().starts_with("zh");
    let mut sect_labels: BTreeMap<String, String> = BTreeMap::new();
    if !db.sects.is_empty() {
        for (_, s) in db.sects.iter() {
            if is_zh {
                let han = s
                    .name_han
                    .as_deref()
                    .map(str::trim)
                    .filter(|h| !h.is_empty())
                    .or_else(|| {
                        game_data
                            .and_then(|gd| gd.sects.get_by_key(&s.key))
                            .map(|d| d.name_han.trim())
                            .filter(|h| !h.is_empty())
                    });
                if let Some(h) = han {
                    sect_labels.insert(s.id.clone(), h.to_owned());
                } else {
                    let is_canonical = CANONICAL_GREAT_SECT_KEYS.contains(&s.key.as_str())
                        || game_data.is_some_and(|gd| gd.sects.get_by_key(&s.key).is_some());
                    if !is_canonical {
                        sect_labels.insert(s.id.clone(), s.name.clone());
                    }
                }
            } else {
                sect_labels.insert(s.id.clone(), s.name.clone());
            }
        }
    } else if let Some(gd) = game_data {
        for (_, k, s) in gd.sects.iter() {
            if is_zh {
                let h = s.name_han.trim();
                if !h.is_empty() {
                    sect_labels.insert(k.to_owned(), h.to_owned());
                }
            } else {
                sect_labels.insert(k.to_owned(), s.name.clone());
            }
        }
    }
    let mut region_labels: BTreeMap<String, String> = BTreeMap::new();
    if !db.regions.is_empty() {
        for (_, r) in db.regions.iter() {
            if is_zh {
                let han = r
                    .name_han
                    .as_deref()
                    .map(str::trim)
                    .filter(|h| !h.is_empty())
                    .or_else(|| {
                        game_data
                            .and_then(|gd| gd.regions.get_by_key(&r.id))
                            .map(|d| d.name_han.trim())
                            .filter(|h| !h.is_empty())
                    });
                if let Some(h) = han {
                    region_labels.insert(r.id.clone(), h.to_owned());
                } else {
                    let is_canon_region =
                        r.id.strip_prefix('r')
                            .and_then(|n| n.parse::<u32>().ok())
                            .is_some_and(|n| (1..=20).contains(&n));
                    if !is_canon_region {
                        region_labels.insert(r.id.clone(), r.name.clone());
                    }
                }
            } else {
                region_labels.insert(r.id.clone(), r.name.clone());
            }
        }
    } else if let Some(gd) = game_data {
        for (_, k, r) in gd.regions.iter() {
            if is_zh {
                let h = r.name_han.trim();
                if !h.is_empty() {
                    region_labels.insert(k.to_owned(), h.to_owned());
                }
            } else {
                region_labels.insert(k.to_owned(), r.name.clone());
            }
        }
    }
    (sect_labels, region_labels)
}

/// Computes the 4-tier diplomatic lens value (`war=1.0, feud=0.65, ally=0.35, neutral=0.0`,
/// `RC14-5C-33`, `IC-W14-M3-05`) relative to `focus_sect_id` (or world state when absent).
pub(crate) fn diplomatic_tier_for_sect(
    db: &WorldDb,
    sect_id: &str,
    focus_sect_id: Option<&str>,
    war_sects: &OrdMap<String, ()>,
    abs_season: i64,
) -> f64 {
    let is_fallen = |s: &sim_data::SectRecord| {
        s.status.as_deref() == Some("fallen")
            || s.state.as_deref() == Some("fallen")
            || s.fell_year.is_some()
    };
    let pair_war = |a: &str, b: &str| -> bool {
        if a == b || sects_have_active_truce(db, a, b, abs_season) {
            return false;
        }
        let in_w = db
            .world
            .w_wars
            .as_ref()
            .and_then(|m| m.get("wars"))
            .and_then(Value::as_array)
            .is_some_and(|arr| {
                arr.iter().any(|w| {
                    let active = w
                        .get("status")
                        .and_then(Value::as_str)
                        .is_none_or(|st| st == "active");
                    let wa = w.get("a").and_then(Value::as_str).unwrap_or("");
                    let wd = w.get("d").and_then(Value::as_str).unwrap_or("");
                    active && ((wa == a && wd == b) || (wa == b && wd == a))
                })
            });
        if in_w {
            return true;
        }
        let rel_war = |s1: &str, s2: &str| {
            s1.parse::<SectId>()
                .ok()
                .and_then(|id| db.sects.get(id))
                .filter(|s| !is_fallen(s))
                .and_then(|s| s.relation.as_ref().and_then(|r| r.get(s2)))
                .and_then(Value::as_str)
                == Some("war")
        };
        rel_war(a, b) || rel_war(b, a)
    };
    let pair_rel = |a: &str, b: &str| -> Option<&str> {
        let lookup = |s1: &str, s2: &str| {
            s1.parse::<SectId>()
                .ok()
                .and_then(|id| db.sects.get(id))
                .filter(|s| !is_fallen(s))
                .and_then(|s| s.relation.as_ref().and_then(|r| r.get(s2)))
                .and_then(Value::as_str)
        };
        lookup(a, b).or_else(|| lookup(b, a))
    };
    let is_lord_or_vassal = |a: &str, b: &str| -> bool {
        let check = |child: &str, lord: &str| {
            child
                .parse::<SectId>()
                .ok()
                .and_then(|id| db.sects.get(id))
                .filter(|s| !is_fallen(s))
                .is_some_and(|s| s.lord_id.as_deref() == Some(lord))
        };
        check(a, b) || check(b, a)
    };

    if let Some(focus) = focus_sect_id {
        if focus == sect_id {
            return if war_sects.contains_key(focus) {
                1.0
            } else {
                0.35
            };
        }
        if pair_war(focus, sect_id) {
            return 1.0;
        }
        if sects_have_active_truce(db, focus, sect_id, abs_season) {
            return 0.0;
        }
        if matches!(pair_rel(focus, sect_id), Some("feud" | "rival")) {
            return 0.65;
        }
        if matches!(pair_rel(focus, sect_id), Some("ally" | "pact"))
            || is_lord_or_vassal(focus, sect_id)
        {
            return 0.35;
        }
        return 0.0;
    }

    if war_sects.contains_key(sect_id) {
        return 1.0;
    }
    let Some(sec) = sect_id
        .parse::<SectId>()
        .ok()
        .and_then(|id| db.sects.get(id))
        .filter(|s| !is_fallen(s))
    else {
        return 0.0;
    };
    let mut best = 0.0_f64;
    if let Some(rel) = sec.relation.as_ref().and_then(Value::as_object) {
        for (other, v) in rel {
            if sects_have_active_truce(db, sect_id, other, abs_season) {
                continue;
            }
            match v.as_str() {
                Some("feud" | "rival") => best = best.max(0.65),
                Some("ally" | "pact") => best = best.max(0.35),
                _ => {}
            }
        }
    }
    if best < 0.35
        && (sec.lord_id.as_deref().is_some_and(|l| !l.is_empty())
            || db
                .sects
                .iter()
                .any(|(_, o)| !is_fallen(o) && o.lord_id.as_deref() == Some(sect_id)))
    {
        best = 0.35;
    }
    best
}

/// Maximum number of traveler clusters returned on one map snapshot (v1 map legibility cap).
pub(crate) const MAX_TRAVELER_CLUSTERS: usize = 64;

fn rumour_seen_season_for(session: &SessionState, db: &WorldDb, p: &PersonRecord) -> i64 {
    let mut best = -1_i64;
    let extract = |val: &Value| -> Option<i64> {
        val.as_i64()
            .or_else(|| val.as_f64().map(|f| f as i64))
            .or_else(|| {
                val.get("season")
                    .or_else(|| val.get("season_index"))
                    .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
            })
    };
    if let Some(entry) = session
        .knowledge
        .get("rumour_seen")
        .and_then(|m| m.get(&p.id))
        && let Some(s) = extract(entry)
    {
        best = best.max(s);
    }
    if let Some(entry) = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("rumour_seen"))
        .and_then(|m| m.get(&p.id))
        && let Some(s) = extract(entry)
    {
        best = best.max(s);
    }
    if let Some(rv) = p.extras.get("rumour_seen_season")
        && let Some(s) = extract(rv)
    {
        best = best.max(s);
    }
    best
}

/// Canonical v1 `can_see_npc_agency` (`game_query.gd:18572-18604`, `RC14-5C-02`):
/// Mortal Outliner pins NEVER unlock visibility; requires `attitude >= reveal_att` (default 30)
/// or a rumour recorded within `rumour_window_seasons` (default 8).
pub(crate) fn can_see_npc_agency(
    person: &PersonRecord,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
    abs_season: i64,
) -> bool {
    // RC16-5C-27 (`game_query.gd:18578-18579`): the player is always visible to themselves.
    if person.is_player || (!session.player_id.is_empty() && person.id == session.player_id) {
        return true;
    }
    let reveal_att = game_data
        .and_then(|gd| gd.npc_agency.config.get("ambition_reveal_attitude"))
        .and_then(DataVal::as_i64)
        .unwrap_or(30);
    let rumour_win = game_data
        .and_then(|gd| gd.npc_agency.config.get("rumour_window_seasons"))
        .and_then(DataVal::as_i64)
        .unwrap_or(8);
    let att = person
        .attitude
        .as_ref()
        .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
        .unwrap_or(0);
    if att >= reveal_att {
        return true;
    }
    let seen = rumour_seen_season_for(session, db, person);
    if seen >= 0 {
        let delta = abs_season - seen;
        if delta >= 0 && delta <= rumour_win {
            return true;
        }
    }
    false
}

/// Builds clustered NPC traveler pins honoring `observer_mode`, strict v1 Mortal agency FoW
/// (`RC14-5C-02`), imported `origin_id`/`dest_id`/`route_step_id` routes & non-dest position
/// (`RC14-5C-03`), player exclusion, and `MAX_TRAVELER_CLUSTERS` (`RC505-P1-33`).
pub(crate) fn build_traveler_clusters(
    params: &TravelerClusterParams<'_>,
) -> Vec<MapTravelerCluster> {
    let TravelerClusterParams {
        is_observer,
        abs_season,
        frontend,
        watched_targets,
        session,
        db,
        game_data,
        all_place_tiles,
        place_tiles,
    } = *params;
    let scope = if is_observer {
        frontend.map_traveler_filter.observer
    } else {
        frontend.map_traveler_filter.mortal
    };
    if scope == TravelerScope::Off {
        return Vec::new();
    }

    let visible_tiles: std::collections::BTreeSet<[i32; 2]> =
        place_tiles.values().copied().collect();
    // Raw `[x, y]` waypoints are masked too when they sit on a fogged place (`RC15-5C-06`).
    let fogged_tiles: std::collections::BTreeSet<[i32; 2]> = all_place_tiles
        .iter()
        .filter(|(id, _)| !place_tiles.contains_key(*id))
        .map(|(_, t)| *t)
        .filter(|t| !visible_tiles.contains(t))
        .collect();
    // RC16-5C-08 (`game_query.gd:19039-19040, 19081-19086`): in Observer mode, populate
    // `TravelerScope::Watched` from observer watchlists & `p.observer_watched` ONLY, never merging
    // Mortal `frontend.outliner_pins`.
    let mut watched: OrdMap<&str, ()> = if is_observer {
        OrdMap::new()
    } else {
        frontend
            .outliner_pins
            .iter()
            .map(|p| (p.as_str(), ()))
            .collect()
    };
    for (tid, kind) in watched_targets.iter() {
        if matches!(kind.as_str(), "person" | "npc" | "") {
            watched.insert(tid.as_str(), ());
        }
    }
    if let Some(arr) = db
        .world
        .extras
        .get("watched_targets")
        .and_then(|m| m.get("people"))
        .and_then(Value::as_array)
    {
        for v in arr {
            if let Some(id) = non_empty_trim(v.as_str()) {
                watched.insert(id, ());
            }
        }
    }
    if is_observer {
        if let Some(arr) = db
            .world
            .w_observer_state
            .as_ref()
            .and_then(|m| m.get("watchlist_npcs"))
            .and_then(Value::as_array)
        {
            for v in arr {
                let raw = v.as_str().or_else(|| v.get("id").and_then(Value::as_str));
                if let Some(id) = non_empty_trim(raw) {
                    watched.insert(id, ());
                }
            }
        }
        for &pid in db.living() {
            if let Some(p) = db.people.get(pid)
                && p.observer_watched == Some(true)
            {
                watched.insert(p.id.as_str(), ());
            }
        }
    }
    let arc_ids = if scope == TravelerScope::ArcLeads {
        collect_arc_role_ids(db)
    } else {
        OrdMap::new()
    };
    let (mut active_sects, mut active_leaders) = (OrdMap::new(), OrdMap::new());
    if scope == TravelerScope::Elites {
        for (_, s) in db.sects.iter() {
            if s.status.as_deref() == Some("fallen")
                || s.state.as_deref() == Some("fallen")
                || s.fell_year.is_some()
            {
                continue;
            }
            if let Some(id) = non_empty_trim(Some(&s.id)) {
                active_sects.insert(id, ());
            }
            if let Some(lid) = non_empty_trim(s.leader_id.as_deref()) {
                active_leaders.insert(lid, ());
            }
        }
    }
    let mut clusters: OrdMap<(i32, i32), MapTravelerCluster> = OrdMap::new();
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if p.is_beast || (!session.player_id.is_empty() && p.id == session.player_id) {
            continue;
        }
        // Exclude stationary NPCs: only actively traveling NPCs appear as map travelers (`RC5C-P1-07`).
        let Some(travel) = p
            .agent
            .as_ref()
            .and_then(|a| a.get("travel"))
            .and_then(Value::as_object)
            .filter(|m| !m.is_empty())
        else {
            continue;
        };
        let is_watched = watched.contains_key(p.id.as_str());
        let include = match scope {
            TravelerScope::Off => false,
            TravelerScope::Watched => is_watched || !is_observer,
            TravelerScope::All => true,
            TravelerScope::ArcLeads => {
                let agent_arc = p.agent.as_ref().and_then(|a| a.get("arc_id"));
                arc_ids.contains_key(p.id.as_str())
                    || non_empty_trim(agent_arc.and_then(Value::as_str)).is_some()
            }
            TravelerScope::Elites => {
                let sid = non_empty_trim(p.sect_id.as_deref());
                let rank_slug = p
                    .sect_rank
                    .as_deref()
                    .map(canonical_sect_rank_slug)
                    .unwrap_or_default();
                let is_master =
                    rank_slug == "tong_chu" && sid.is_some_and(|id| active_sects.contains_key(id));
                p.realm_index >= 4 || active_leaders.contains_key(p.id.as_str()) || is_master
            }
        };
        if !include {
            continue;
        }
        // Strict v1 Mortal FoW (`RC14-5C-02`): pinning an NPC NEVER skips agency visibility.
        if !is_observer && !can_see_npc_agency(p, session, db, game_data, abs_season) {
            continue;
        }
        // Never expose travelers currently inside fogged / hidden places (`RC15-5C-06`).
        if is_fogged_place(p.location_id.as_deref(), db, place_tiles) {
            continue;
        }
        let origin_str = non_empty_trim(
            travel
                .get("origin")
                .or_else(|| travel.get("origin_id"))
                .or_else(|| travel.get("from"))
                .and_then(Value::as_str),
        )
        .or_else(|| non_empty_trim(p.location_id.as_deref()));
        let dest_str = non_empty_trim(
            travel
                .get("dest")
                .or_else(|| travel.get("dest_id"))
                .or_else(|| travel.get("to"))
                .or_else(|| travel.get("target"))
                .and_then(Value::as_str),
        );
        let step_str = non_empty_trim(travel.get("route_step_id").and_then(Value::as_str));
        let origin_tile = lookup_place_tile(origin_str, place_tiles);
        let dest_tile = lookup_place_tile(dest_str, place_tiles);
        let step_tile = lookup_place_tile(step_str, place_tiles);
        // Never teleport in-transit travelers onto `dest_tile` (`RC14-5C-03`, `game_query.gd:18874-18883`).
        let travel_tile = step_tile
            .or_else(|| parse_tile_value(travel.get("tile")).filter(|t| !fogged_tiles.contains(t)))
            .or_else(|| parse_tile_value(travel.get("cur")).filter(|t| !fogged_tiles.contains(t)))
            .or(origin_tile);
        let place_id = step_str
            .or(origin_str)
            .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
            .filter(|lid| place_tiles.contains_key(&lid.get()))
            .map(IdKey::get);
        let Some(tile) = travel_tile else {
            continue;
        };
        let mut route_tiles: Vec<[i32; 2]> = travel
            .get("route")
            .or_else(|| travel.get("path"))
            .and_then(Value::as_array)
            .map(|arr| {
                arr.iter()
                    .filter_map(|v| {
                        parse_tile_value(Some(v))
                            .filter(|t| !fogged_tiles.contains(t))
                            .or_else(|| lookup_place_tile(v.as_str(), place_tiles))
                    })
                    .collect()
            })
            .unwrap_or_default();
        if route_tiles.is_empty() {
            if let Some(ot) = origin_tile {
                route_tiles.push(ot);
            }
            if let Some(dt) = dest_tile
                && route_tiles.last().copied() != Some(dt)
            {
                route_tiles.push(dt);
            }
        }
        let realm_tier = p.realm_index.clamp(0, 4) as u8;
        let agency_vis = is_observer || can_see_npc_agency(p, session, db, game_data, abs_season);
        let dest_name = agency_vis
            .then(|| dest_str.and_then(|d| crate::views::place_name(db, Some(d))))
            .flatten();
        let eta_seasons = agency_vis
            .then(|| travel.get("eta").or_else(|| travel.get("seasons_left")).and_then(Value::as_u64).map(|n| n as u32))
            .flatten();
        let goal_label = agency_vis
            .then(|| p.agent.as_ref().and_then(|a| a.get("goal").or_else(|| a.get("state"))).and_then(Value::as_str).map(str::to_owned))
            .flatten();
        let key = (tile[0], tile[1]);
        if let Some(c) = clusters.get_mut(&key) {
            c.count = c.count.saturating_add(1);
            c.member_ids.push(p.id.clone());
            if is_watched && !c.has_watched {
                c.sample_person_id = Some(p.id.clone());
                c.sample_name = p.name.clone();
            }
            c.has_watched = c.has_watched || is_watched;
            c.agency_visible = c.agency_visible || agency_vis;
            c.lead_realm_tier = Some(c.lead_realm_tier.map_or(realm_tier, |t| t.max(realm_tier)));
            if c.route_tiles.is_empty() && !route_tiles.is_empty() {
                c.route_tiles = route_tiles;
            }
        } else {
            clusters.insert(
                key,
                MapTravelerCluster {
                    tile,
                    place_id,
                    count: 1,
                    sample_person_id: Some(p.id.clone()),
                    sample_name: p.name.clone(),
                    has_watched: is_watched,
                    lead_realm_tier: Some(realm_tier),
                    route_tiles,
                    member_ids: vec![p.id.clone()],
                    dest_name,
                    eta_seasons,
                    goal_label,
                    agency_visible: agency_vis,
                },
            );
        }
    }
    let mut out: Vec<MapTravelerCluster> = clusters.values().cloned().collect();
    out.sort_by(|a, b| {
        b.has_watched
            .cmp(&a.has_watched)
            .then_with(|| b.count.cmp(&a.count))
            .then_with(|| (a.tile[0], a.tile[1]).cmp(&(b.tile[0], b.tile[1])))
    });
    out.truncate(MAX_TRAVELER_CLUSTERS);
    out.sort_by_key(|c| (c.tile[0], c.tile[1]));
    out
}

pub(crate) fn non_empty_trim(s: Option<&str>) -> Option<&str> {
    s.map(str::trim).filter(|s| !s.is_empty())
}

pub(crate) fn lookup_place_tile(
    loc: Option<&str>,
    place_tiles: &OrdMap<u32, [i32; 2]>,
) -> Option<[i32; 2]> {
    place_tiles
        .get(&parse_prefixed_id::<PlaceId>("l", loc?)?.get())
        .copied()
}

/// Aggregates province `qi` density and `has_market` across `seat` and all `prov.places`
/// so seatless provinces keep live Qi density and `+0.15` market uplift (`P1-S2`).
pub(crate) fn province_qi_and_market(
    db: &WorldDb,
    prov: &sim_data::ProvinceRecord,
    seat: Option<&sim_data::PlaceRecord>,
) -> (f64, bool) {
    let place_qi = |p: &sim_data::PlaceRecord| -> Option<f64> {
        p.qi.as_ref()
            .and_then(|q| q.get("land_density"))
            .and_then(Value::as_f64)
            .or(p.density)
            .filter(|v| v.is_finite())
    };
    let mut qi = seat.and_then(place_qi).unwrap_or(0.0);
    let mut has_mkt = seat.and_then(|p| p.market) == Some(true);
    for ps in &prov.places {
        let Some(pl) = parse_prefixed_id::<PlaceId>("l", ps).and_then(|lid| db.places.get(lid))
        else {
            continue;
        };
        if let Some(q) = place_qi(pl) {
            qi = qi.max(q);
        }
        if pl.market == Some(true) {
            has_mkt = true;
        }
    }
    (qi, has_mkt)
}

/// True when an NPC arc record is in any closed state, regardless of letter case.
pub(crate) fn is_arc_closed(arc: &Value) -> bool {
    arc.get("state")
        .or_else(|| arc.get("status"))
        .and_then(Value::as_str)
        .is_some_and(|st| {
            matches!(
                st.to_ascii_lowercase().as_str(),
                "closed" | "ended" | "resolved" | "fallback_resolved" | "cancelled"
            )
        })
}

fn collect_arc_role_ids(db: &WorldDb) -> OrdMap<&str, ()> {
    let mut out = OrdMap::new();
    let Some(w_arcs) = db.world.w_npc_arcs.as_ref() else {
        return out;
    };
    fn push_id<'a>(dst: &mut OrdMap<&'a str, ()>, v: &'a Value) {
        let s = v.get("pid").or_else(|| v.get("id")).unwrap_or(v).as_str();
        if let Some(id) = non_empty_trim(s) {
            dst.insert(id, ());
        }
    }
    if let Some(arcs) = w_arcs.get("arcs").and_then(Value::as_array) {
        for arc in arcs {
            // Case-insensitive: `arcs.rs` writes `RESOLVED` / `FALLBACK_RESOLVED` (`RC15-5C-26`).
            if is_arc_closed(arc) {
                continue;
            }
            for field in ["lead_a", "lead_b"] {
                if let Some(v) = arc.get(field) {
                    push_id(&mut out, v);
                }
            }
            if let Some(actors) = arc.get("actors").and_then(Value::as_array) {
                for v in actors {
                    push_id(&mut out, v);
                }
            }
        }
    }
    if let Some(arcs) = w_arcs.get("active").and_then(Value::as_array) {
        for arc in arcs {
            let iter: Vec<&Value> = match arc.get("roles") {
                Some(Value::Object(m)) => m
                    .values()
                    .flat_map(|v| v.as_array().map_or_else(|| vec![v], |a| a.iter().collect()))
                    .collect(),
                Some(Value::Array(a)) => a.iter().collect(),
                _ => continue,
            };
            for v in iter {
                push_id(&mut out, v);
            }
        }
    }
    out
}
