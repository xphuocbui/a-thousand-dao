//! Live `WorldDb` + `GameData` builders for `MapSnapshot`, `TooltipDetail`, and `OutlinerEntry` DTOs.

use serde_json::Value;
use sim_api::{FrontendBlock, MapPlacePin, MapProvinceCell, MapSnapshotView};
use sim_core::{IdKey, OrdMap, PlaceId, ProvinceId, SectId};
use sim_data::GameData;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use crate::views::map_snapshot::{
    OutlinerCtx, TravelerClusterParams, build_all_place_tiles, build_localized_map_labels,
    build_traveler_clusters, diplomatic_tier_for_sect, filter_visible_place_tiles, non_empty_str,
    non_empty_value_str, parse_tile_value, province_qi_and_market, resolve_outliner_entry,
    resolve_player_map_anchors,
};
pub use crate::views::tooltips::build_tooltip_detail;
use crate::views::{is_truce_active, resolve_clock_abs_season};

/// Normalizes any Web UI, v1 oracle, or alias map lens slug into one of the 10 canonical slugs
/// (`IC-07` / `IC-12`, `RC5C-P0-05`).
#[must_use]
pub(crate) fn normalize_map_lens(raw: &str) -> &'static str {
    match raw.trim().to_ascii_lowercase().as_str() {
        "sect_realms" | "sects" | "political" | "politics" | "" => "sect_realms",
        "geography" | "terrain" | "biomes" | "biome" => "geography",
        "qi_density" | "qi" | "density" => "qi_density",
        "population" => "population",
        "tax_base" | "production" | "development" | "dev" => "tax_base",
        "great_projects" | "works" | "projects" | "titans_relics" => "great_projects",
        "danger_beasts" | "danger" | "beasts" | "qi_danger" | "legacy_ruins" => "danger_beasts",
        "trade_routes" | "trade" | "goods" | "economy" | "market_auctions" => "trade_routes",
        "diplomatic" | "diplomatic_war" | "wars" | "diplomacy" => "diplomatic",
        "calamity" | "calamities" | "era" | "live_dramas" => "calamity",
        _ => "sect_realms",
    }
}

/// Maximum number of persisted pins rendered in the Outliner rail (`ui_contract.json`).
pub const OUTLINER_PINS_MAX: usize = 12;

/// Bundled parameters for [`build_map_snapshot_with_watched`] (removes banned `#[allow]`, `RC505-P0-21`, `RC505-P1-33`).
pub struct MapSnapshotParams<'a> {
    pub year: i32,
    pub season: u32,
    pub lens: &'a str,
    pub locale: &'a str,
    pub observer_mode: bool,
    pub frontend: &'a FrontendBlock,
    pub watched_targets: &'a OrdMap<String, String>,
    pub session: &'a SessionState,
    pub db: &'a WorldDb,
    pub game_data: Option<&'a GameData>,
}

/// Builds a live [`MapSnapshotView`] backed by `WorldDb` and (when attached) `GameData`.
#[must_use]
pub fn build_map_snapshot(
    year: i32,
    season: u32,
    lens: &str,
    frontend: &FrontendBlock,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> MapSnapshotView {
    let empty: OrdMap<String, String> = OrdMap::new();
    let observer_mode = session.playthrough_mode == "observer" || session.player_id.is_empty();
    build_map_snapshot_with_watched(&MapSnapshotParams {
        year,
        season,
        lens,
        locale: "en",
        observer_mode,
        frontend,
        watched_targets: &empty,
        session,
        db,
        game_data,
    })
}

/// Builds a live [`MapSnapshotView`] honoring host `observer_mode`, `locale`, and `watched_targets`
/// (`RC505-P0-21`, `RC505-P1-33`, `RC14-5C-01`, `RC14-5C-14`, `RC14-5C-33`).
#[must_use]
pub fn build_map_snapshot_with_watched(params: &MapSnapshotParams<'_>) -> MapSnapshotView {
    let MapSnapshotParams {
        year,
        season,
        lens,
        locale,
        observer_mode,
        frontend,
        watched_targets,
        session,
        db,
        game_data,
    } = *params;
    let active_lens = normalize_map_lens(lens);
    let abs_season = resolve_clock_abs_season(year, season, db);
    let is_observer = observer_mode || session.player_id.is_empty();

    let focus_sect_id = (!is_observer)
        .then(|| {
            session
                .player_id
                .parse::<sim_core::PersonId>()
                .ok()
                .and_then(|pid| db.people.get(pid))
                .and_then(|p| p.sect_id.as_deref())
                .filter(|s| !s.is_empty())
        })
        .flatten();
    let sect_slot_map = build_sect_color_slots(db, game_data);
    let mut seat_places: OrdMap<u32, ()> = OrdMap::new();
    let mut provinces = build_province_cells(
        db,
        game_data,
        active_lens,
        abs_season,
        focus_sect_id,
        &sect_slot_map,
        &mut seat_places,
    );
    provinces.sort_by_key(|c| c.id);

    let all_place_tiles = build_all_place_tiles(db, game_data);
    // Fog of war: hidden / undiscovered places never leak coordinates (`RC15-5C-05/06/34`).
    let place_tiles = filter_visible_place_tiles(&all_place_tiles, session, db, is_observer);
    let mut places = build_place_pins(db, game_data, &seat_places, session, is_observer);
    places.sort_by_key(|p| p.id);

    let travelers = build_traveler_clusters(&TravelerClusterParams {
        is_observer,
        abs_season,
        frontend,
        watched_targets,
        session,
        db,
        game_data,
        all_place_tiles: &all_place_tiles,
        place_tiles: &place_tiles,
    });

    let anchors =
        resolve_player_map_anchors(session, db, game_data, &all_place_tiles, &place_tiles);
    let outliner_items = frontend
        .outliner_pins
        .iter()
        .take(OUTLINER_PINS_MAX)
        .map(|pin| {
            resolve_outliner_entry(
                pin,
                &OutlinerCtx {
                    db,
                    game_data,
                    place_tiles: &place_tiles,
                    session,
                    is_observer,
                    locale,
                    anchors: &anchors,
                },
            )
        })
        .collect();

    let (sect_labels, region_labels) = build_localized_map_labels(locale, db, game_data);

    MapSnapshotView {
        year,
        season,
        lens: active_lens.to_owned(),
        provinces,
        places,
        travelers,
        player_tile: anchors.player_tile,
        abode_tile: anchors.abode_tile,
        outliner_items,
        sect_labels,
        region_labels,
        abode_place_id: anchors.abode_place_id,
        abode_place_name: anchors.abode_place_name,
        abode_eta_seasons: anchors.abode_eta_seasons,
        sect_seat_place_id: anchors.sect_seat_place_id,
        sect_seat_name: anchors.sect_seat_name,
        sect_seat_tile: anchors.sect_seat_tile,
        sect_seat_eta_seasons: anchors.sect_seat_eta_seasons,
    }
}

/// Canonical Great Sect color slot order matching `world_continent.json` and `ui_hud.json`.
pub(crate) const CANONICAL_GREAT_SECT_KEYS: [&str; 7] = [
    "thien_xu",
    "tung_dao",
    "lac_ha",
    "thinh_vu",
    "bang_tam",
    "thuy_vi",
    "phuong_minh",
];

fn build_sect_color_slots(db: &WorldDb, game_data: Option<&GameData>) -> OrdMap<String, u8> {
    let mut slots: OrdMap<String, u8> = OrdMap::new();
    let mut next_primary: u8 = 1;
    for gkey in CANONICAL_GREAT_SECT_KEYS {
        slots.insert(gkey.to_owned(), next_primary);
        next_primary = next_primary.saturating_add(1);
    }
    if let Some(gd) = game_data {
        for gkey in &gd.world_map_meta.great_sect_keys {
            if next_primary > 9 {
                break;
            }
            if slots.get(gkey).is_none() {
                slots.insert(gkey.clone(), next_primary);
                next_primary = next_primary.saturating_add(1);
            }
        }
    }
    let mut sect_ids: Vec<(u32, String, String, bool)> = db
        .sects
        .iter()
        .map(|(sid, rec)| {
            let is_great = rec.kind.as_deref() == Some("great");
            (sid.get(), sid.to_string(), rec.key.clone(), is_great)
        })
        .collect();
    sect_ids.sort_by_key(|t| t.0);

    for (_num, sid, key, is_great) in &sect_ids {
        if let Some(&existing) = slots.get(key) {
            slots.insert(sid.clone(), existing);
            continue;
        }
        if *is_great && next_primary <= 9 {
            slots.insert(key.clone(), next_primary);
            slots.insert(sid.clone(), next_primary);
            next_primary = next_primary.saturating_add(1);
        }
    }

    let mut ext_cursor: u8 = 0;
    for (_num, sid, key, _is_great) in sect_ids {
        if slots.get(&sid).is_none() {
            if let Some(&existing) = slots.get(&key) {
                slots.insert(sid, existing);
            } else {
                let slot = 10_u8.saturating_add(ext_cursor % 4);
                ext_cursor = ext_cursor.saturating_add(1);
                slots.insert(key, slot);
                slots.insert(sid, slot);
            }
        }
    }
    slots
}

pub(crate) fn sects_have_active_truce(
    db: &WorldDb,
    a_id: &str,
    b_id: &str,
    abs_season: i64,
) -> bool {
    let check = |sid_s: &str, other: &str| {
        sid_s
            .parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .and_then(|s| s.truce.as_ref().and_then(Value::as_object))
            .and_then(|t| t.get(other))
            .is_some_and(|tv| is_truce_active(tv, abs_season))
    };
    check(a_id, b_id) || check(b_id, a_id)
}

/// Shared truce-aware active-war sect set used by both `MapSnapshot` and `world_summary()` (`RC5C-P0-05`, `RC5C-P3-02`).
#[must_use]
pub(crate) fn collect_war_sect_ids(db: &WorldDb, abs_season: i64) -> OrdMap<String, ()> {
    let mut out = OrdMap::new();
    if let Some(wars) = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
    {
        for w in wars {
            let active = w
                .get("status")
                .and_then(Value::as_str)
                .is_none_or(|st| st == "active");
            if !active {
                continue;
            }
            let a = w.get("a").and_then(Value::as_str).unwrap_or("");
            let d = w.get("d").and_then(Value::as_str).unwrap_or("");
            if !a.is_empty() && !d.is_empty() && sects_have_active_truce(db, a, d, abs_season) {
                continue;
            }
            if !a.is_empty() {
                out.insert(a.to_owned(), ());
            }
            if !d.is_empty() {
                out.insert(d.to_owned(), ());
            }
        }
    }
    for (_, s) in db.sects.iter() {
        if s.status.as_deref() == Some("fallen")
            || s.state.as_deref() == Some("fallen")
            || s.fell_year.is_some()
        {
            continue;
        }
        let truce = s.truce.as_ref().and_then(Value::as_object);
        if s.relation
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|rel| {
                rel.iter().any(|(other, v)| {
                    let active_truce = truce
                        .and_then(|t| t.get(other))
                        .is_some_and(|tv| is_truce_active(tv, abs_season))
                        || sects_have_active_truce(db, &s.id, other, abs_season);
                    v.as_str() == Some("war") && !active_truce
                })
            })
        {
            out.insert(s.id.clone(), ());
        }
    }
    out
}

/// Shared world-calamity check used by both `MapSnapshot` (`"calamity"` lens) and `world_summary()` (`RC5C-P0-05`).
#[must_use]
pub(crate) fn is_calamity_active(db: &WorldDb, abs_season: i64) -> bool {
    if let Some(rec) = db.world.extras.get("w_evergreen_cycles")
        && let Some(cycles) = rec
            .get("state")
            .and_then(|s| s.get("active_cycles"))
            .or_else(|| rec.get("active_cycles"))
            .and_then(Value::as_array)
        && cycles.iter().any(|c| {
            let is_calamity = matches!(
                c.get("kind")
                    .or_else(|| c.get("cycle_id"))
                    .and_then(Value::as_str),
                Some("beast_tide" | "demonic_incursion")
            );
            let not_expired = c
                .get("expires_season")
                .or_else(|| c.get("end_season"))
                .or_else(|| c.get("until_season"))
                .and_then(Value::as_i64)
                .is_none_or(|exp| exp > abs_season);
            let not_ended = c
                .get("status")
                .and_then(Value::as_str)
                .is_none_or(|st| !matches!(st, "ended" | "expired" | "resolved"));
            is_calamity && not_expired && not_ended
        })
    {
        return true;
    }
    if let Some(ledgers) = db.world.w_world_ledgers.as_ref() {
        if ledgers.get("active_era_id").and_then(Value::as_str) == Some("demon_tide") {
            return true;
        }
        if ledgers
            .get("active_calamity")
            .and_then(Value::as_str)
            .is_some_and(|s| !s.is_empty())
            || ledgers
                .get("active_calamities")
                .and_then(Value::as_array)
                .is_some_and(|a| !a.is_empty())
            || ledgers.get("beast_tide_active").and_then(Value::as_bool) == Some(true)
            || ledgers
                .get("demonic_incursion_active")
                .and_then(Value::as_bool)
                == Some(true)
        {
            return true;
        }
    }
    db.event_store.flags.values().any(|f| {
        matches!(
            f.name.as_str(),
            "beast_tide_active" | "demonic_incursion_active"
        ) && f.expires_season.is_none_or(|exp| exp > abs_season)
            && f.value != Value::Bool(false)
    })
}

fn biome_metric_slot(seat: Option<&sim_data::PlaceRecord>) -> f64 {
    let Some(pl) = seat else {
        return 0.0;
    };
    let kind = pl.kind.as_deref().unwrap_or("");
    let temp = pl.temp_c.unwrap_or(18.0);
    let rain = pl.rain_mm.unwrap_or(800.0);
    if pl.coast.as_ref().and_then(Value::as_bool) == Some(true)
        || pl.port.as_ref().and_then(Value::as_bool) == Some(true)
    {
        0.15
    } else if pl.river.as_ref().and_then(Value::as_bool) == Some(true) {
        0.30
    } else if temp <= 5.0 {
        0.45
    } else if temp >= 28.0 || kind == "lava_vent" {
        0.90
    } else if rain >= 1200.0 {
        0.60
    } else {
        0.75
    }
}

/// True when a Great Project is finished. v1 writes the sentinel `completed_year: 0` on unfinished
/// projects, so only a positive year counts (`RC15-5C-08`).
fn is_gp_completed(gp: &sim_data::GreatProjectRecord) -> bool {
    gp.work_phase == "completed" || gp.completed_year.is_some_and(|y| y > 0)
}

fn is_gp_visible_on_map(gp: &sim_data::GreatProjectRecord) -> bool {
    gp.stage >= 1 || is_gp_completed(gp)
}

/// Deterministic 95th-percentile reference ceiling (floored at `1.0`) for skewed province metrics.
fn percentile_95(values: &[f64]) -> f64 {
    if values.is_empty() {
        return 1.0;
    }
    let mut sorted: Vec<f64> = values.iter().copied().map(|v| v.max(0.0)).collect();
    sorted.sort_by(f64::total_cmp);
    let idx = (sorted.len().saturating_sub(1) * 95) / 100;
    sorted.get(idx).copied().unwrap_or(1.0).max(1.0)
}

fn build_province_cells(
    db: &WorldDb,
    game_data: Option<&GameData>,
    lens: &str,
    abs_season: i64,
    focus_sect_id: Option<&str>,
    sect_slots: &OrdMap<String, u8>,
    seat_places: &mut OrdMap<u32, ()>,
) -> Vec<MapProvinceCell> {
    if !db.provinces.is_empty() {
        let war_sects = if lens == "diplomatic" {
            collect_war_sect_ids(db, abs_season)
        } else {
            OrdMap::new()
        };
        let calamity_active = if lens == "calamity" {
            is_calamity_active(db, abs_season)
        } else {
            false
        };
        let mut gp_score_by_prov: OrdMap<String, f64> = OrdMap::new();
        if lens == "great_projects" {
            for gp in db.great_projects.values() {
                if !is_gp_visible_on_map(gp) {
                    continue;
                }
                let weight = if is_gp_completed(gp) {
                    (gp.stage.max(1) as f64) + 2.0
                } else {
                    gp.stage as f64
                };
                let cur = gp_score_by_prov
                    .get(&gp.province_id)
                    .copied()
                    .unwrap_or(0.0);
                gp_score_by_prov.insert(gp.province_id.clone(), cur + weight);
            }
        }
        let mut max_metric = 1e-9_f64;
        let mut rows = Vec::with_capacity(db.provinces.len());
        for (pid, prov) in db.provinces.iter() {
            let seat_id = prov
                .seat_place
                .as_deref()
                .and_then(|s| parse_prefixed_id::<PlaceId>("l", s));
            if let Some(spid) = seat_id {
                seat_places.insert(spid.get(), ());
            }
            let seat = seat_id.and_then(|id| db.places.get(id));
            let region = prov
                .region_id
                .parse()
                .ok()
                .and_then(|rid| db.regions.get(rid));
            let region_num = prov
                .region_id
                .strip_prefix('r')
                .and_then(|s| s.parse::<u32>().ok())
                .unwrap_or(0);
            let region_holder = region.and_then(|r| non_empty_value_str(r.holder.as_ref()));
            let owner_sect_id = seat
                .and_then(|p| {
                    non_empty_value_str(p.holder.as_ref())
                        .or_else(|| non_empty_value_str(p.territory.as_ref()))
                        .or_else(|| p.sect_id.as_deref().and_then(non_empty_str))
                })
                .or_else(|| region_holder.clone());
            let (qi, has_mkt) = province_qi_and_market(db, prov, seat);
            // Derive `color_slot` from resolved `owner_sect_id` (fallback `region_holder`, `IC-07`).
            let color_slot = owner_sect_id
                .as_deref()
                .and_then(|sid| sect_slots.get(sid).copied())
                .or_else(|| {
                    region_holder
                        .as_deref()
                        .and_then(|sid| sect_slots.get(sid).copied())
                })
                .unwrap_or(0);
            let m = match lens {
                "qi_density" => qi,
                "population" => prov.population.unwrap_or(0.0),
                "tax_base" => prov.production_total.unwrap_or(0.0),
                "great_projects" => {
                    let from_table = gp_score_by_prov.get(&prov.id).copied().unwrap_or(0.0);
                    let from_places: f64 = prov
                        .places
                        .iter()
                        .filter(|ps| db.great_projects.get(*ps).is_some_and(is_gp_visible_on_map))
                        .count() as f64;
                    from_table.max(from_places)
                }
                "diplomatic" => {
                    let s1 = owner_sect_id.as_deref().map_or(0.0, |sid| {
                        diplomatic_tier_for_sect(db, sid, focus_sect_id, &war_sects, abs_season)
                    });
                    let s2 = region_holder.as_deref().map_or(0.0, |sid| {
                        diplomatic_tier_for_sect(db, sid, focus_sect_id, &war_sects, abs_season)
                    });
                    s1.max(s2)
                }
                "trade_routes" => {
                    prov.infra.unwrap_or(0.0) + prov.production_total.unwrap_or(0.0) * 0.1
                }
                "danger_beasts" => prov
                    .places
                    .iter()
                    .filter_map(|ps| parse_prefixed_id::<PlaceId>("l", ps))
                    .filter_map(|lid| db.places.get(lid))
                    .filter_map(|p| p.danger)
                    .fold(seat.and_then(|p| p.danger).unwrap_or(0.0), f64::max),
                "geography" => biome_metric_slot(seat),
                "calamity" => {
                    let scars = seat
                        .and_then(|p| p.scars.as_ref())
                        .map_or(0.0, |v| v.len() as f64);
                    let base = if calamity_active { 0.5 } else { 0.0 };
                    (base + scars * 0.25).min(1.0)
                }
                _ => f64::from(color_slot),
            }
            .max(0.0);
            max_metric = max_metric.max(m);
            rows.push((
                pid.get(),
                region_num,
                owner_sect_id,
                region_holder,
                color_slot,
                m,
                has_mkt,
                prov,
            ));
        }
        let p95_metric = if matches!(lens, "trade_routes" | "tax_base") {
            let vals: Vec<f64> = rows.iter().map(|r| r.5).collect();
            percentile_95(&vals)
        } else {
            1.0
        };
        let p95_log_denom = p95_metric.ln_1p().max(1e-9);
        return rows
            .into_iter()
            .map(
                |(id, region_id, owner_sect_id, region_holder_id, color_slot, m, has_mkt, prov)| {
                    let metric_norm = match lens {
                        "sect_realms" => f64::from(u8::from(color_slot > 0)),
                        "diplomatic" | "geography" | "calamity" => m.clamp(0.0, 1.0),
                        "danger_beasts" => (m / 10.0).clamp(0.0, 1.0),
                        "tax_base" => {
                            if m <= 0.0 {
                                0.0
                            } else {
                                (m.ln_1p() / p95_log_denom).clamp(0.0, 1.0)
                            }
                        }
                        "trade_routes" => {
                            let flow_norm = (m.ln_1p() / p95_log_denom).clamp(0.0, 1.0);
                            let acc_norm =
                                (prov.access.unwrap_or(1.0).max(0.0) / 1.25).clamp(0.0, 1.0);
                            let mkt_uplift = if has_mkt { 0.15 } else { 0.0 };
                            (flow_norm * 0.65 + acc_norm * 0.20 + mkt_uplift).clamp(0.0, 1.0)
                        }
                        _ => (m / max_metric).clamp(0.0, 1.0),
                    };
                    MapProvinceCell {
                        id,
                        region_id,
                        owner_sect_id,
                        color_slot,
                        metric_norm,
                        name: prov.name.clone(),
                        region_holder_id,
                    }
                },
            )
            .collect();
    }

    let Some(gd) = game_data else {
        return Vec::new();
    };
    gd.provinces
        .iter()
        .map(|(_did, _k, prov)| {
            if let Some(sp) = prov.seat_place {
                seat_places.insert(sp, ());
            }
            let region = gd.regions.get_by_key(&format!("r{}", prov.region_id));
            let region_holder_id = region
                .map(|r| r.holder.as_str())
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let seat_opt = prov
                .seat_place
                .and_then(|sp| gd.places.get_by_key(&format!("l{sp}")));
            let owner_sect_id = seat_opt
                .map(|p| p.holder.as_str())
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| region_holder_id.clone());
            let color_slot = owner_sect_id
                .as_deref()
                .and_then(|h| sect_slots.get(h).copied())
                .or_else(|| {
                    region_holder_id
                        .as_deref()
                        .and_then(|h| sect_slots.get(h).copied())
                })
                .unwrap_or(0);
            let metric_norm = match lens {
                "qi_density" => {
                    seat_opt.map_or(0.0, |p| (f64::from(p.density) / 4.0).clamp(0.0, 1.0))
                }
                "danger_beasts" => {
                    seat_opt.map_or(0.0, |p| (f64::from(p.danger) / 10.0).clamp(0.0, 1.0))
                }
                "geography" => seat_opt.map_or(0.5, |p| {
                    if p.kind == "port" || p.kind == "coast" {
                        0.15
                    } else if p.kind == "lava_vent" {
                        0.90
                    } else {
                        0.60
                    }
                }),
                "trade_routes" => {
                    let is_mkt = seat_opt.is_some_and(|p| p.kind == "market" || p.kind == "town");
                    if is_mkt { 0.8 } else { 0.2 }
                }
                "population" | "tax_base" | "great_projects" | "diplomatic" | "calamity" => 0.0,
                _ => f64::from(u8::from(color_slot > 0)),
            };
            MapProvinceCell {
                id: prov.id,
                region_id: prov.region_id,
                owner_sect_id,
                color_slot,
                metric_norm,
                name: prov.name.clone(),
                region_holder_id,
            }
        })
        .collect()
}

fn build_place_pins(
    db: &WorldDb,
    game_data: Option<&GameData>,
    seat_places: &OrdMap<u32, ()>,
    session: &SessionState,
    is_observer: bool,
) -> Vec<MapPlacePin> {
    if !db.places.is_empty() {
        return db
            .places
            .iter()
            .filter(|(_, p)| crate::views::is_place_visible(p, Some(session), db, is_observer))
            .map(|(pid, p)| {
                let static_place = game_data.and_then(|gd| gd.places.get_by_key(&p.id));
                let tile = parse_tile_value(p.tile.as_ref())
                    .or_else(|| static_place.map(|sp| sp.tile))
                    .unwrap_or([0, 0]);
                let region_id = p
                    .region_id
                    .as_deref()
                    .and_then(|r| r.strip_prefix('r'))
                    .and_then(|s| s.parse::<u32>().ok())
                    .or_else(|| static_place.map(|sp| sp.region_id))
                    .unwrap_or(0);
                let province_id = p
                    .province_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id::<ProvinceId>("v", s))
                    .map(IdKey::get);
                let owner_sect_id = non_empty_value_str(p.holder.as_ref())
                    .or_else(|| non_empty_value_str(p.territory.as_ref()))
                    .or_else(|| p.sect_id.as_deref().and_then(non_empty_str));
                let gp = db.great_projects.get(&p.id);
                let project_key = gp.map(|g| g.kind.clone()).filter(|s| !s.is_empty());
                let project_stage = gp.map(|g| g.stage as i32);
                let project_completed = gp.map(is_gp_completed);
                let has_teleport_array = p.array.as_ref().is_some_and(|v| {
                    v.as_bool() == Some(true)
                        || v.get("teleport").and_then(Value::as_bool) == Some(true)
                });
                MapPlacePin {
                    id: pid.get(),
                    name: p.name.clone(),
                    kind: p.kind.clone().unwrap_or_default(),
                    region_id,
                    province_id,
                    tile,
                    owner_sect_id,
                    is_seat: seat_places.contains_key(&pid.get()),
                    has_market: p.market.unwrap_or(false),
                    is_famous: p.famous.unwrap_or(false),
                    project_key,
                    project_stage,
                    project_completed,
                    has_teleport_array,
                }
            })
            .collect();
    }

    let Some(gd) = game_data else {
        return Vec::new();
    };
    gd.places
        .iter()
        // RC15-5C-16: secret realms never appear in the static fallback.
        .filter(|(_did, _k, p)| p.kind != "secret")
        .map(|(_did, _k, p)| MapPlacePin {
            id: p.id,
            name: p.name.clone(),
            kind: p.kind.clone(),
            region_id: p.region_id,
            province_id: None,
            tile: p.tile,
            owner_sect_id: (!p.holder.is_empty()).then(|| p.holder.clone()),
            is_seat: seat_places.contains_key(&p.id),
            has_market: p.kind == "market" || p.kind == "town",
            is_famous: p.kind == "famous",
            project_key: None,
            project_stage: None,
            project_completed: None,
            has_teleport_array: false,
        })
        .collect()
}
