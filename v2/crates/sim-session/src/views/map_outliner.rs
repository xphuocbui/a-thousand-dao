//! Outliner pin resolution split from `map_snapshot.rs` (`<= 780` LOC, `RC15-5C-05`).

use serde_json::Value;
use sim_api::OutlinerEntry;
use sim_core::{IdKey, OrdMap, PersonId, PlaceId, ProvinceId, SectId};
use sim_data::GameData;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use super::{can_see_npc_agency, is_fogged_place, lookup_place_tile};
use crate::views::{Lang, is_place_visible, resolve_abs_season};

/// Bundled read-only context for [`resolve_outliner_entry`].
pub(crate) struct OutlinerCtx<'a> {
    pub db: &'a WorldDb,
    pub game_data: Option<&'a GameData>,
    /// Tiles of places visible to the viewer.
    pub place_tiles: &'a OrdMap<u32, [i32; 2]>,
    pub session: &'a SessionState,
    pub is_observer: bool,
    pub locale: &'a str,
}

/// Resolves one persisted Outliner pin; hidden / undiscovered places and unseen Mortal NPCs never
/// expose their name or tile (`game_query.gd:18571`, `RC15-5C-05`).
pub(crate) fn resolve_outliner_entry(pin: &str, ctx: &OutlinerCtx<'_>) -> OutlinerEntry {
    let OutlinerCtx {
        db,
        game_data,
        place_tiles,
        session,
        is_observer,
        locale,
    } = *ctx;
    let tile_of = |s: Option<&str>| lookup_place_tile(s, place_tiles);
    let note = |title: &str| OutlinerEntry {
        pin_id: pin.to_owned(),
        kind: "note".to_owned(),
        title: title.to_owned(),
        subtitle: None,
        tile: None,
    };
    let (kind, title, subtitle, tile) = if let Ok(pid) = pin.parse::<PersonId>()
        && let Some(p) = db.people.get(pid)
    {
        // Mortal Outliner pins NEVER unlock visibility (`game_query.gd:18571`, `RC16-5C-08`):
        // mask unseen mortal NPC title, live level subtitle, AND tile.
        let seen = is_observer
            || can_see_npc_agency(p, session, db, game_data, resolve_abs_season(session, db));
        if seen {
            (
                "person",
                p.name.clone(),
                Some(format!(
                    "{} {}",
                    Lang::of(locale).pick("Lv.", "Cấp", "等级"),
                    p.level
                )),
                tile_of(p.location_id.as_deref()),
            )
        } else {
            (
                "person",
                Lang::of(locale).pick("???", "???", "？？？").to_owned(),
                None,
                None,
            )
        }
    } else if let Some(vid) = parse_prefixed_id::<ProvinceId>("v", pin)
        && let Some(prov) = db.provinces.get(vid)
    {
        (
            "province",
            prov.name.clone(),
            Some(prov.region_id.clone()),
            tile_of(prov.seat_place.as_deref()),
        )
    } else if let Some(lid) = parse_prefixed_id::<PlaceId>("l", pin)
        && let Some(p) = db.places.get(lid)
    {
        if !is_place_visible(p, Some(session), db, is_observer) {
            return note(pin);
        }
        (
            "place",
            p.name.clone(),
            p.kind.clone(),
            place_tiles.get(&lid.get()).copied(),
        )
    } else if let Some(sp) = parse_prefixed_id::<PlaceId>("l", pin)
        .and_then(|_| game_data.and_then(|gd| gd.places.get_by_key(pin)))
    {
        // RC15-5C-16: secret realms stay masked in the static fallback too.
        if sp.kind == "secret" {
            return note(pin);
        }
        (
            "place",
            sp.name.clone(),
            Some(sp.kind.clone()),
            Some(sp.tile),
        )
    } else if let Ok(sid) = pin.parse::<SectId>()
        && let Some(s) = db.sects.get(sid)
    {
        (
            "sect",
            s.name.clone(),
            s.kind.clone(),
            tile_of(s.hq_place_id.as_deref()),
        )
    } else {
        return note(pin);
    };
    OutlinerEntry {
        pin_id: pin.to_owned(),
        kind: kind.to_owned(),
        title,
        subtitle,
        tile,
    }
}

pub(crate) fn resolve_player_and_abode_tiles(
    session: &SessionState,
    db: &WorldDb,
    all_place_tiles: &OrdMap<u32, [i32; 2]>,
    place_tiles: &OrdMap<u32, [i32; 2]>,
) -> (Option<[i32; 2]>, Option<[i32; 2]>) {
    let Ok(player_id) = session.player_id.parse::<PersonId>() else {
        return (None, None);
    };
    let Some(player) = db.people.get(player_id) else {
        return (None, None);
    };
    // The player always sees where they stand, even inside a secret realm (`game_query.gd::here`).
    let player_tile = lookup_place_tile(player.location_id.as_deref(), all_place_tiles);
    let abode_tile = player
        .abode_slot
        .as_ref()
        .and_then(|slot| {
            let pid = slot
                .get("place_id")
                .or_else(|| slot.get("place"))
                .and_then(Value::as_str);
            if is_fogged_place(pid, db, place_tiles) {
                return None;
            }
            lookup_place_tile(pid, place_tiles).or_else(|| parse_tile_value(slot.get("tile")))
        })
        .or_else(|| {
            let home = player
                .abode_grade
                .filter(|&g| g > 0)
                .and(player.home_id.as_deref());
            lookup_place_tile(home, place_tiles)
        });
    (player_tile, abode_tile)
}

pub(crate) fn non_empty_str(s: &str) -> Option<String> {
    (!s.is_empty()).then(|| s.to_owned())
}

pub(crate) fn non_empty_value_str(v: Option<&Value>) -> Option<String> {
    v.and_then(Value::as_str).and_then(non_empty_str)
}

pub(crate) fn parse_tile_value(value: Option<&Value>) -> Option<[i32; 2]> {
    let arr = value?.as_array().filter(|a| a.len() >= 2)?;
    let n = |v: &Value| {
        v.as_i64()
            .and_then(|x| i32::try_from(x).ok())
            .or_else(|| v.as_f64().map(|f| f as i32))
    };
    Some([n(&arr[0])?, n(&arr[1])?])
}
