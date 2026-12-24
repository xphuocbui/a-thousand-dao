//! Live `WorldDb` + `GameData` builders for Wave 2E `MapSnapshot`, `TooltipDetail`, and `OutlinerEntry` DTOs.

use serde_json::Value;
use sim_api::{
    FrontendBlock, MapPlacePin, MapProvinceCell, MapSnapshotView, MapTravelerCluster,
    OutlinerEntry, SettingsView, TooltipView, TravelerScope,
};
use sim_core::{Breakdown, IdKey, OrdMap, PersonId, PlaceId, ProvinceId, SectId};
use sim_data::GameData;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

/// Maximum number of persisted pins rendered in the Outliner rail (`ui_contract.json`).
pub const OUTLINER_PINS_MAX: usize = 12;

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
    let active_lens = if lens.trim().is_empty() {
        "sect_realms"
    } else {
        lens.trim()
    };

    let sect_slot_map = build_sect_color_slots(db, game_data);
    let mut seat_places: OrdMap<u32, ()> = OrdMap::new();
    let mut provinces =
        build_province_cells(db, game_data, active_lens, &sect_slot_map, &mut seat_places);
    provinces.sort_by_key(|c| c.id);

    let mut places = build_place_pins(db, game_data, &seat_places);
    places.sort_by_key(|p| p.id);

    let place_tile_by_id = build_place_tile_index(&places);
    let travelers = build_traveler_clusters(frontend, session, db, &place_tile_by_id);

    let (player_tile, abode_tile) = resolve_player_and_abode_tiles(session, db, &place_tile_by_id);
    let outliner_items = build_outliner_entries(frontend, db, game_data, &place_tile_by_id);

    MapSnapshotView {
        year,
        season,
        lens: active_lens.to_owned(),
        provinces,
        places,
        travelers,
        player_tile,
        abode_tile,
        outliner_items,
    }
}

/// Builds a structured [`TooltipView`] resolving glossary terms, stats, Dao/combat defs, and live entities.
#[must_use]
pub fn build_tooltip_detail(
    raw_key: &str,
    settings: &SettingsView,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> TooltipView {
    let key = raw_key.trim();
    if let Some(tip) = resolve_entity_tooltip(key, db, game_data) {
        return tip;
    }
    if let Some(gd) = game_data
        && let Some(tip) = resolve_static_tooltip(key, &settings.locale, gd)
    {
        return tip;
    }
    TooltipView {
        key: key.to_owned(),
        title: humanize_key(key),
        subtitle: Some("Reference".to_owned()),
        body_markup: format!(
            "No detailed entry registered for [[{key}|{}]].",
            humanize_key(key)
        ),
        breakdown: None,
        wiki_slug: Some(key.to_owned()),
    }
}

/// Canonical Great Sect color slot order matching `world_continent.json` and `ui_hud.json`.
const CANONICAL_GREAT_SECT_KEYS: [&str; 7] = [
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

fn build_province_cells(
    db: &WorldDb,
    game_data: Option<&GameData>,
    lens: &str,
    sect_slots: &OrdMap<String, u8>,
    seat_places: &mut OrdMap<u32, ()>,
) -> Vec<MapProvinceCell> {
    if !db.provinces.is_empty() {
        let mut raw_metrics: Vec<f64> = Vec::with_capacity(db.provinces.len());
        let mut intermediates = Vec::with_capacity(db.provinces.len());
        for (pid, prov) in db.provinces.iter() {
            let seat_place_id = prov
                .seat_place
                .as_deref()
                .and_then(|s| parse_prefixed_id::<PlaceId>("l", s));
            if let Some(spid) = seat_place_id {
                seat_places.insert(spid.get(), ());
            }
            let seat_place = seat_place_id.and_then(|id| db.places.get(id));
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
            let owner_sect_id = seat_place
                .and_then(|p| non_empty_value_str(p.holder.as_ref()))
                .or_else(|| seat_place.and_then(|p| non_empty_value_str(p.territory.as_ref())))
                .or_else(|| seat_place.and_then(|p| p.sect_id.as_deref().and_then(non_empty_str)))
                .or_else(|| region_holder.clone());

            let qi = seat_place
                .and_then(|p| {
                    p.qi.as_ref()
                        .and_then(|q| q.get("land_density"))
                        .and_then(Value::as_f64)
                        .or(p.density)
                })
                .unwrap_or(0.0);
            let pop = prov.population.unwrap_or(0.0);
            let tax = prov.production_total.unwrap_or(0.0);
            // Realm tint & border color_slot strictly follow region holder (v1 _bake_politics parity),
            // eliminating foreign enclave blotches inside Great Sect realms while keeping seat owner for tooltips.
            let color_slot = region_holder
                .as_deref()
                .and_then(|sid| sect_slots.get(&sid.to_owned()).copied())
                .unwrap_or(0);
            let metric = match lens {
                "qi_density" => qi,
                "population" => pop,
                "tax_base" => tax,
                _ => f64::from(color_slot),
            };
            raw_metrics.push(metric.max(0.0));
            intermediates.push((
                pid.get(),
                region_num,
                owner_sect_id,
                color_slot,
                metric.max(0.0),
                prov.name.clone(),
            ));
        }
        let max_metric = raw_metrics
            .iter()
            .copied()
            .fold(0.0_f64, f64::max)
            .max(1e-9);
        return intermediates
            .into_iter()
            .map(|(id, region_id, owner_sect_id, color_slot, m, name)| {
                let metric_norm = if lens == "sect_realms" {
                    if color_slot > 0 { 1.0 } else { 0.0 }
                } else {
                    (m / max_metric).clamp(0.0, 1.0)
                };
                MapProvinceCell {
                    id,
                    region_id,
                    owner_sect_id,
                    color_slot,
                    metric_norm,
                    name,
                }
            })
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
            let holder = region
                .map(|r| r.holder.as_str())
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let color_slot = holder
                .as_deref()
                .and_then(|h| sect_slots.get(&h.to_owned()).copied())
                .unwrap_or(0);
            let metric_norm = if lens == "qi_density" {
                prov.seat_place
                    .and_then(|sp| gd.places.get_by_key(&format!("l{sp}")))
                    .map_or(0.0, |p| (f64::from(p.density) / 4.0).clamp(0.0, 1.0))
            } else if color_slot > 0 {
                1.0
            } else {
                0.0
            };
            MapProvinceCell {
                id: prov.id,
                region_id: prov.region_id,
                owner_sect_id: holder,
                color_slot,
                metric_norm,
                name: prov.name.clone(),
            }
        })
        .collect()
}

fn build_place_pins(
    db: &WorldDb,
    game_data: Option<&GameData>,
    seat_places: &OrdMap<u32, ()>,
) -> Vec<MapPlacePin> {
    if !db.places.is_empty() {
        return db
            .places
            .iter()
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
                }
            })
            .collect();
    }

    let Some(gd) = game_data else {
        return Vec::new();
    };
    gd.places
        .iter()
        .map(|(_did, _k, p)| MapPlacePin {
            id: p.id,
            name: p.name.clone(),
            kind: p.kind.clone(),
            region_id: p.region_id,
            province_id: None,
            tile: p.tile,
            owner_sect_id: (!p.holder.is_empty()).then(|| p.holder.clone()),
            is_seat: seat_places.contains_key(&p.id),
            has_market: false,
            is_famous: false,
        })
        .collect()
}

fn build_place_tile_index(places: &[MapPlacePin]) -> OrdMap<u32, [i32; 2]> {
    let mut out = OrdMap::new();
    for p in places {
        out.insert(p.id, p.tile);
    }
    out
}

fn build_traveler_clusters(
    frontend: &FrontendBlock,
    session: &SessionState,
    db: &WorldDb,
    place_tiles: &OrdMap<u32, [i32; 2]>,
) -> Vec<MapTravelerCluster> {
    let scope = if session.playthrough_mode == "observer" {
        frontend.map_traveler_filter.observer
    } else {
        frontend.map_traveler_filter.mortal
    };
    if scope == TravelerScope::Off {
        return Vec::new();
    }

    let mut watched: OrdMap<String, ()> = OrdMap::new();
    for pin in &frontend.outliner_pins {
        watched.insert(pin.clone(), ());
    }

    let mut clusters: OrdMap<(i32, i32), MapTravelerCluster> = OrdMap::new();
    for &pid in db.living() {
        let Some(person) = db.people.get(pid) else {
            continue;
        };
        let is_watched = watched.contains_key(&person.id);
        if scope == TravelerScope::Watched && !is_watched {
            continue;
        }
        let place_id = person
            .location_id
            .as_deref()
            .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
            .map(IdKey::get);
        let Some(tile) = place_id.and_then(|id| place_tiles.get(&id).copied()) else {
            continue;
        };
        let key = (tile[0], tile[1]);
        if let Some(cluster) = clusters.get_mut(&key) {
            cluster.count = cluster.count.saturating_add(1);
            cluster.has_watched = cluster.has_watched || is_watched;
        } else {
            clusters.insert(
                key,
                MapTravelerCluster {
                    tile,
                    place_id,
                    count: 1,
                    sample_person_id: Some(person.id.clone()),
                    sample_name: person.name.clone(),
                    has_watched: is_watched,
                },
            );
        }
    }
    let mut out: Vec<MapTravelerCluster> = clusters.values().cloned().collect();
    out.sort_by_key(|c| (c.tile[0], c.tile[1]));
    out
}

fn resolve_player_and_abode_tiles(
    session: &SessionState,
    db: &WorldDb,
    place_tiles: &OrdMap<u32, [i32; 2]>,
) -> (Option<[i32; 2]>, Option<[i32; 2]>) {
    let Ok(player_id) = session.player_id.parse::<PersonId>() else {
        return (None, None);
    };
    let Some(player) = db.people.get(player_id) else {
        return (None, None);
    };
    let player_tile = player
        .location_id
        .as_deref()
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        .and_then(|id| place_tiles.get(&id.get()).copied());
    let abode_tile = player
        .abode_slot
        .as_ref()
        .and_then(|slot| {
            slot.get("place_id")
                .or_else(|| slot.get("place"))
                .and_then(Value::as_str)
                .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
                .and_then(|id| place_tiles.get(&id.get()).copied())
                .or_else(|| parse_tile_value(slot.get("tile")))
        })
        .or_else(|| {
            player
                .abode_grade
                .filter(|&g| g > 0)
                .and(player.home_id.as_deref())
                .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
                .and_then(|id| place_tiles.get(&id.get()).copied())
        });
    (player_tile, abode_tile)
}

fn build_outliner_entries(
    frontend: &FrontendBlock,
    db: &WorldDb,
    game_data: Option<&GameData>,
    place_tiles: &OrdMap<u32, [i32; 2]>,
) -> Vec<OutlinerEntry> {
    frontend
        .outliner_pins
        .iter()
        .take(OUTLINER_PINS_MAX)
        .map(|pin| resolve_outliner_entry(pin, db, game_data, place_tiles))
        .collect()
}

fn resolve_outliner_entry(
    pin: &str,
    db: &WorldDb,
    game_data: Option<&GameData>,
    place_tiles: &OrdMap<u32, [i32; 2]>,
) -> OutlinerEntry {
    if let Ok(pid) = pin.parse::<PersonId>()
        && let Some(p) = db.people.get(pid)
    {
        let tile = p
            .location_id
            .as_deref()
            .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
            .and_then(|id| place_tiles.get(&id.get()).copied());
        return OutlinerEntry {
            pin_id: pin.to_owned(),
            kind: "person".to_owned(),
            title: p.name.clone(),
            subtitle: Some(format!("Lv. {}", p.level)),
            tile,
        };
    }
    if let Some(vid) = parse_prefixed_id::<ProvinceId>("v", pin)
        && let Some(prov) = db.provinces.get(vid)
    {
        let tile = prov
            .seat_place
            .as_deref()
            .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
            .and_then(|id| place_tiles.get(&id.get()).copied());
        return OutlinerEntry {
            pin_id: pin.to_owned(),
            kind: "province".to_owned(),
            title: prov.name.clone(),
            subtitle: Some(prov.region_id.clone()),
            tile,
        };
    }
    if let Some(lid) = parse_prefixed_id::<PlaceId>("l", pin) {
        if let Some(place) = db.places.get(lid) {
            return OutlinerEntry {
                pin_id: pin.to_owned(),
                kind: "place".to_owned(),
                title: place.name.clone(),
                subtitle: place.kind.clone(),
                tile: place_tiles.get(&lid.get()).copied(),
            };
        }
        if let Some(sp) = game_data.and_then(|gd| gd.places.get_by_key(pin)) {
            return OutlinerEntry {
                pin_id: pin.to_owned(),
                kind: "place".to_owned(),
                title: sp.name.clone(),
                subtitle: Some(sp.kind.clone()),
                tile: Some(sp.tile),
            };
        }
    }
    if let Ok(sid) = pin.parse::<SectId>()
        && let Some(sect) = db.sects.get(sid)
    {
        return OutlinerEntry {
            pin_id: pin.to_owned(),
            kind: "sect".to_owned(),
            title: sect.name.clone(),
            subtitle: sect.kind.clone(),
            tile: None,
        };
    }
    OutlinerEntry {
        pin_id: pin.to_owned(),
        kind: "note".to_owned(),
        title: pin.to_owned(),
        subtitle: None,
        tile: None,
    }
}

fn resolve_entity_tooltip(
    key: &str,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> Option<TooltipView> {
    let raw = key
        .strip_prefix("prov:")
        .or_else(|| key.strip_prefix("place:"))
        .or_else(|| key.strip_prefix("person:"))
        .or_else(|| key.strip_prefix("sect:"))
        .unwrap_or(key);

    if let Some(vid) = parse_prefixed_id::<ProvinceId>("v", raw)
        && let Some(prov) = db.provinces.get(vid)
    {
        let mut bd = Breakdown::new("province.metrics");
        bd.base("population", prov.population.unwrap_or(0.0));
        bd.add("tax_base", prov.production_total.unwrap_or(0.0));
        let subtitle = format!("Province · {}", prov.region_id);
        let body_markup = format!(
            "{} holds {} places in [[{}|{}]].",
            prov.name,
            prov.places.len(),
            prov.region_id,
            prov.region_id
        );
        return Some(TooltipView {
            key: key.to_owned(),
            title: prov.name.clone(),
            subtitle: Some(subtitle),
            body_markup,
            breakdown: Some(bd),
            wiki_slug: Some(format!("province/{}", prov.id)),
        });
    }
    if let Ok(pid) = raw.parse::<PersonId>()
        && let Some(p) = db.people.get(pid)
    {
        let sect_link = p
            .sect_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .map(|sid| format!(" · [[{sid}|{sid}]]"))
            .unwrap_or_default();
        let realm_name = game_data
            .and_then(|gd| {
                let idx = usize::try_from(p.realm_index.max(0)).ok()?;
                gd.realms.iter().nth(idx).map(|(_, _, r)| r.name.clone())
            })
            .unwrap_or_else(|| format!("Realm {}", p.realm_index));
        return Some(TooltipView {
            key: key.to_owned(),
            title: p.name.clone(),
            subtitle: Some(format!("{realm_name} · Lv. {}", p.level)),
            body_markup: format!("Age {:.0}{sect_link}.", p.age),
            breakdown: None,
            wiki_slug: Some(format!("person/{}", p.id)),
        });
    }
    if let Some(lid) = parse_prefixed_id::<PlaceId>("l", raw)
        && let Some(place) = db.places.get(lid)
    {
        return Some(TooltipView {
            key: key.to_owned(),
            title: place.name.clone(),
            subtitle: place.kind.clone(),
            body_markup: format!(
                "Density {:.2} · Danger {:.1}.",
                place.density.unwrap_or(0.0),
                place.danger.unwrap_or(0.0)
            ),
            breakdown: None,
            wiki_slug: Some(format!("place/{}", place.id)),
        });
    }
    if let Ok(sid) = raw.parse::<SectId>()
        && let Some(sect) = db.sects.get(sid)
    {
        return Some(TooltipView {
            key: key.to_owned(),
            title: sect.name.clone(),
            subtitle: sect.kind.clone(),
            body_markup: format!("Sect key: [[{}|{}]].", sect.key, sect.key),
            breakdown: None,
            wiki_slug: Some(format!("sect/{}", sect.id)),
        });
    }
    None
}

fn resolve_static_tooltip(key: &str, locale: &str, gd: &GameData) -> Option<TooltipView> {
    let clean = key
        .strip_prefix("glossary:")
        .or_else(|| key.strip_prefix("stat:"))
        .or_else(|| key.strip_prefix("art:"))
        .or_else(|| key.strip_prefix("effect:"))
        .or_else(|| key.strip_prefix("way:"))
        .or_else(|| key.strip_prefix("realm:"))
        .unwrap_or(key);

    if let Some(term) = gd.glossary.get_by_key(clean) {
        let title = match locale {
            "vi" if !term.vi.is_empty() => term.vi.clone(),
            "zh_CN" if !term.zh_cn.is_empty() => term.zh_cn.clone(),
            _ if !term.en_rich_format.is_empty() => term.en_rich_format.clone(),
            _ => term.en.clone(),
        };
        return Some(TooltipView {
            key: key.to_owned(),
            title,
            subtitle: Some(format!("Glossary · Tier {}", term.tier)),
            body_markup: term.context_notes.clone(),
            breakdown: None,
            wiki_slug: Some(format!("glossary/{}", term.id)),
        });
    }
    if let Some(label) = gd.character_stat_labels.labels.get(&clean.to_owned()) {
        return Some(TooltipView {
            key: key.to_owned(),
            title: label.name.clone(),
            subtitle: Some(format!("Stat · {}", label.unit)),
            body_markup: format!("Derived character statistic (`{}`).", label.key),
            breakdown: None,
            wiki_slug: Some(format!("stat/{}", label.key)),
        });
    }
    if let Some(eff) = gd.combat_effects.get_by_key(clean) {
        return Some(TooltipView {
            key: key.to_owned(),
            title: eff.key.clone(),
            subtitle: Some(format!("Combat Effect · {}", eff.source)),
            body_markup: eff.rule.clone(),
            breakdown: None,
            wiki_slug: Some(format!("effect/{}", eff.key)),
        });
    }
    if let Some(art) = gd.combat_arts.get_by_key(clean) {
        return Some(TooltipView {
            key: key.to_owned(),
            title: art.name.clone(),
            subtitle: Some(format!("Art · {} · {:.1}s", art.element, art.cooldown)),
            body_markup: format!("Group: {}", art.group),
            breakdown: None,
            wiki_slug: Some(format!("art/{}", art.id)),
        });
    }
    if let Some(way) = gd.dao_ways.get_by_key(clean) {
        return Some(TooltipView {
            key: key.to_owned(),
            title: way.title.clone(),
            subtitle: Some(format!("Way · {}", way.category)),
            body_markup: way.summary.clone(),
            breakdown: None,
            wiki_slug: Some(format!("way/{}", way.id)),
        });
    }
    if let Some(realm) = gd.realms.get_by_key(clean) {
        return Some(TooltipView {
            key: key.to_owned(),
            title: realm.name.clone(),
            subtitle: Some(format!("Levels {}–{}", realm.levels[0], realm.levels[1])),
            body_markup: format!("Base lifespan: {} years.", realm.lifespan),
            breakdown: None,
            wiki_slug: Some(format!("realm/{}", realm.id)),
        });
    }
    if let Some(prov) = gd.provinces.get_by_key(clean) {
        return Some(TooltipView {
            key: key.to_owned(),
            title: prov.name.clone(),
            subtitle: Some(format!("Province · r{}", prov.region_id)),
            body_markup: prov.gloss.clone(),
            breakdown: None,
            wiki_slug: Some(format!("province/v{}", prov.id)),
        });
    }
    None
}

fn non_empty_str(s: &str) -> Option<String> {
    (!s.is_empty()).then(|| s.to_owned())
}

fn non_empty_value_str(v: Option<&Value>) -> Option<String> {
    v.and_then(Value::as_str).and_then(non_empty_str)
}

fn parse_tile_value(value: Option<&Value>) -> Option<[i32; 2]> {
    let arr = value?.as_array()?;
    if arr.len() < 2 {
        return None;
    }
    let to_i32 = |v: &Value| -> Option<i32> {
        v.as_i64()
            .and_then(|n| i32::try_from(n).ok())
            .or_else(|| v.as_f64().map(|f| f as i32))
    };
    Some([to_i32(&arr[0])?, to_i32(&arr[1])?])
}

fn humanize_key(key: &str) -> String {
    key.replace(['_', ':', '-'], " ")
}
