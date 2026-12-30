//! Outliner pin resolution, player home/sect anchors, and single-source route-graph travel ETAs
//! split from `map_snapshot.rs` (`<= 780` LOC, `RC15-5C-05`, `T-108`).

#[path = "map_outliner_pins.rs"]
mod pins;

use std::cmp::Ordering;
use std::collections::{BTreeMap, BinaryHeap};

use serde_json::Value;
use sim_api::OutlinerEntry;
use sim_core::{IdKey, OrdMap, PersonId, PlaceId, ProvinceId, SectId};
use sim_data::GameData;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use self::pins::{
    gp_stage_count, is_province_building_pin, resolve_beast_entry, resolve_beast_pin,
    resolve_colony_pin, resolve_quest_place_id, resolve_quest_title, resolve_work_pin,
};
use super::{can_see_npc_agency, is_fogged_place, lookup_place_tile, non_empty_trim};
use crate::views::{Lang, is_place_visible, resolve_abs_season, resolve_portrait_path_with_data};

/// Resolved map anchors & server route-graph ETAs for the active player (`T-108`).
#[derive(Debug, Default, Clone)]
pub(crate) struct PlayerMapAnchors {
    pub player_loc: Option<String>,
    pub player_tile: Option<[i32; 2]>,
    pub abode_tile: Option<[i32; 2]>,
    pub abode_place_id: Option<String>,
    pub abode_place_name: Option<String>,
    pub abode_eta_seasons: Option<f64>,
    pub sect_seat_place_id: Option<String>,
    pub sect_seat_name: Option<String>,
    pub sect_seat_tile: Option<[i32; 2]>,
    pub sect_seat_eta_seasons: Option<f64>,
    pub route_dists: BTreeMap<u32, f64>,
    pub speed_ratio: f64,
    pub eff_sp: f64,
    pub talisman_boost: Option<(f64, f64)>,
}

/// Bundled read-only context for [`resolve_outliner_entry`].
pub(crate) struct OutlinerCtx<'a> {
    pub db: &'a WorldDb,
    pub game_data: Option<&'a GameData>,
    /// Tiles of places visible to the viewer.
    pub place_tiles: &'a OrdMap<u32, [i32; 2]>,
    pub session: &'a SessionState,
    pub is_observer: bool,
    pub locale: &'a str,
    pub anchors: &'a PlayerMapAnchors,
}

#[derive(Copy, Clone, PartialEq)]
struct RouteStep {
    cost: f64,
    place_id: PlaceId,
}

impl Eq for RouteStep {}

impl Ord for RouteStep {
    fn cmp(&self, other: &Self) -> Ordering {
        other
            .cost
            .total_cmp(&self.cost)
            .then_with(|| self.place_id.get().cmp(&other.place_id.get()))
    }
}

impl PartialOrd for RouteStep {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

/// Single-source Dijkstra over visible `PlaceRecord::links` from `from_place`
/// (`T-108`, `RC-W4R3-01` Vector C, `RC-W4R3-08`).
#[must_use]
pub(crate) fn compute_route_distances(
    db: &WorldDb,
    from_place: Option<&str>,
    visible_tiles: &OrdMap<u32, [i32; 2]>,
) -> BTreeMap<u32, f64> {
    let mut dist: BTreeMap<u32, f64> = BTreeMap::new();
    let Some(src) = from_place
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
    else {
        return dist;
    };
    let mut heap = BinaryHeap::new();
    dist.insert(src.get(), 0.0);
    heap.push(RouteStep {
        cost: 0.0,
        place_id: src,
    });
    while let Some(RouteStep { cost, place_id }) = heap.pop() {
        if cost > dist.get(&place_id.get()).copied().unwrap_or(f64::INFINITY) + 1e-9 {
            continue;
        }
        let Some(pl) = db.places.get(place_id) else {
            continue;
        };
        for link in &pl.links {
            let Some(next_id) = parse_prefixed_id::<PlaceId>("l", &link.to) else {
                continue;
            };
            if !visible_tiles.contains_key(&next_id.get()) {
                continue;
            }
            let step = if link.seasons.is_finite() {
                link.seasons.max(0.05)
            } else {
                1.0
            };
            let next_cost = cost + step;
            if next_cost + 1e-9 < dist.get(&next_id.get()).copied().unwrap_or(f64::INFINITY) {
                dist.insert(next_id.get(), next_cost);
                heap.push(RouteStep {
                    cost: next_cost,
                    place_id: next_id,
                });
            }
        }
    }
    dist
}

/// Resolves server route-graph ETA in seasons from `anchors.player_loc` to `to_place`
/// matching `ticker/turn_verbs.rs` realm flight speed, `0.05` link floor, disconnected
/// `tiles / eff_sp`, and armed travel talisman compression (`T-108`, `RC-W4R3-08`).
#[must_use]
pub(super) fn route_eta_seasons(
    anchors: &PlayerMapAnchors,
    to_place: Option<&str>,
    to_tile: Option<[i32; 2]>,
) -> Option<f64> {
    let from_str = anchors
        .player_loc
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let to_str = to_place.map(str::trim).filter(|s| !s.is_empty());
    let mut raw_opt: Option<f64> = None;
    if let (Some(f), Some(t)) = (from_str, to_str) {
        if f == t {
            return Some(0.0);
        }
        if let Some(tid) = parse_prefixed_id::<PlaceId>("l", t)
            && let Some(&cost) = anchors.route_dists.get(&tid.get())
            && cost.is_finite()
        {
            raw_opt = Some(if anchors.speed_ratio < 1.0 {
                cost * anchors.speed_ratio
            } else {
                cost
            });
        }
    }
    let mut raw = match raw_opt {
        Some(v) => v,
        None => {
            let (Some(a), Some(b)) = (anchors.player_tile, to_tile) else {
                return None;
            };
            if a == b {
                return Some(0.0);
            }
            let dx = f64::from(a[0] - b[0]);
            let dy = f64::from(a[1] - b[1]);
            (dx * dx + dy * dy).sqrt() / anchors.eff_sp.max(10.0)
        }
    };
    if let Some((spd_pct, max_s)) = anchors.talisman_boost {
        raw = crate::ticker::turn_verbs::compress_travel_talisman(raw, spd_pct, max_s);
    }
    Some(((raw * 10.0).round() / 10.0).max(0.1))
}

fn resolve_place_display_name(
    db: &WorldDb,
    gd: Option<&GameData>,
    place_id: Option<&str>,
) -> Option<String> {
    let pid_s = place_id.map(str::trim).filter(|s| !s.is_empty())?;
    parse_prefixed_id::<PlaceId>("l", pid_s)
        .and_then(|lid| db.places.get(lid))
        .map(|pl| pl.name.clone())
        .filter(|n| !n.trim().is_empty())
        .or_else(|| {
            gd.and_then(|d| d.places.get_by_key(pid_s))
                .map(|sp| sp.name.clone())
                .filter(|n| !n.trim().is_empty())
        })
}

/// Resolves player location tile, true abode place/name/tile/ETA, sect seat place/name/tile/ETA,
/// and the single-source route-graph distance table (`T-108`).
pub(crate) fn resolve_player_map_anchors(
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
    all_place_tiles: &OrdMap<u32, [i32; 2]>,
    place_tiles: &OrdMap<u32, [i32; 2]>,
) -> PlayerMapAnchors {
    let Ok(player_id) = session.player_id.parse::<PersonId>() else {
        return PlayerMapAnchors::default();
    };
    let Some(player) = db.people.get(player_id) else {
        return PlayerMapAnchors::default();
    };
    let player_loc = player
        .location_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let player_tile = lookup_place_tile(player_loc.as_deref(), all_place_tiles);
    let route_dists = compute_route_distances(db, player_loc.as_deref(), place_tiles);
    let realm_idx = player.realm_index.max(0) as usize;
    let (road_sp, eff_sp, _, _, _) =
        crate::ticker::turn_verbs::travel_speed_params(game_data, realm_idx);
    let speed_ratio = if realm_idx >= 1 {
        (road_sp / eff_sp).clamp(0.05, 1.0)
    } else {
        1.0
    };
    let talisman_boost =
        crate::ticker::turn_verbs::armed_travel_talisman_boost(db, game_data, player_id);

    let mut slot_fogged = false;
    let (abode_place_id, abode_tile, abode_slot_name) =
        if let Some(slot) = player.abode_slot.as_ref() {
            let pid = slot
                .get("place_id")
                .or_else(|| slot.get("place"))
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty());
            if is_fogged_place(pid, db, place_tiles) {
                slot_fogged = true;
                (None, None, None)
            } else {
                let tile = lookup_place_tile(pid, place_tiles)
                    .or_else(|| parse_tile_value(slot.get("tile")));
                let sname = slot
                    .get("place_name")
                    .or_else(|| slot.get("name"))
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned);
                (pid.map(str::to_owned), tile, sname)
            }
        } else {
            (None, None, None)
        };
    let (abode_place_id, abode_tile) =
        if slot_fogged || abode_tile.is_some() || abode_place_id.is_some() {
            (abode_place_id, abode_tile)
        } else {
            let home = player
                .home_id
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty() && !is_fogged_place(Some(*s), db, place_tiles))
                .filter(|h| player_has_home_grade(player, h, db));
            (
                home.map(str::to_owned),
                lookup_place_tile(home, place_tiles),
            )
        };
    let abode_place_name =
        resolve_place_display_name(db, game_data, abode_place_id.as_deref()).or(abode_slot_name);

    let (sect_seat_place_id, sect_seat_name, sect_seat_tile) = player
        .parsed_sect_id()
        .and_then(|sid| db.sects.get(sid))
        .filter(|s| sim_world::sects::is_sect_active(s))
        .map_or((None, None, None), |sect| {
            let hq = sect
                .hq_place_id
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty() && !is_fogged_place(Some(*s), db, place_tiles));
            let Some(hq_id) = hq else {
                return (None, None, None);
            };
            let tile = lookup_place_tile(Some(hq_id), place_tiles);
            let name = resolve_place_display_name(db, game_data, Some(hq_id))
                .or_else(|| (!sect.name.trim().is_empty()).then(|| sect.name.clone()));
            (Some(hq_id.to_owned()), name, tile)
        });

    let mut anchors = PlayerMapAnchors {
        player_loc,
        player_tile,
        abode_tile,
        abode_place_id,
        abode_place_name,
        abode_eta_seasons: None,
        sect_seat_place_id,
        sect_seat_name,
        sect_seat_tile,
        sect_seat_eta_seasons: None,
        route_dists,
        speed_ratio,
        eff_sp,
        talisman_boost,
    };
    anchors.abode_eta_seasons = route_eta_seasons(
        &anchors,
        anchors.abode_place_id.as_deref(),
        anchors.abode_tile,
    );
    anchors.sect_seat_eta_seasons = route_eta_seasons(
        &anchors,
        anchors.sect_seat_place_id.as_deref(),
        anchors.sect_seat_tile,
    );
    anchors
}

/// Resolves one persisted Outliner pin; hidden / undiscovered places and unseen Mortal NPCs never
/// expose their name, tile, or ETA (`game_query.gd:18571`, `RC15-5C-05`, `T-108`).
pub(crate) fn resolve_outliner_entry(pin: &str, ctx: &OutlinerCtx<'_>) -> OutlinerEntry {
    let OutlinerCtx {
        db,
        game_data,
        place_tiles,
        session,
        is_observer,
        locale,
        anchors,
    } = *ctx;
    let tile_of = |s: Option<&str>| lookup_place_tile(s, place_tiles);
    let note = |title: &str| OutlinerEntry {
        pin_id: pin.to_owned(),
        kind: "note".to_owned(),
        title: title.to_owned(),
        subtitle: None,
        tile: None,
        stage: None,
        stage_count: None,
        seasons_left: None,
        alive: None,
        attitude: None,
        urgent: false,
        portrait_path: None,
        eta_seasons: None,
        place_id: None,
        status_tag: None,
    };

    if let Some(rest) = pin.strip_prefix("beast:") {
        return resolve_beast_pin(pin, rest, ctx).unwrap_or_else(|| note(pin));
    }
    if let Some(rest) = pin
        .strip_prefix("colony:")
        .or_else(|| pin.strip_prefix("insect:"))
    {
        return resolve_colony_pin(pin, rest, true, ctx).unwrap_or_else(|| note(pin));
    }
    if let Some(rest) = pin
        .strip_prefix("work:")
        .or_else(|| pin.strip_prefix("abode_work:"))
        .or_else(|| pin.strip_prefix("gp:"))
    {
        return resolve_work_pin(pin, rest, ctx).unwrap_or_else(|| note(pin));
    }
    if pin.starts_with("works:") || is_province_building_pin(pin) {
        return resolve_work_pin(pin, pin, ctx).unwrap_or_else(|| note(pin));
    }

    let mut stage = None;
    let mut stage_count = None;
    let mut seasons_left = None;
    let mut alive = None;
    let mut attitude = None;
    let mut urgent = false;
    let mut portrait_path = None;
    let mut place_id: Option<String> = None;
    let mut status_tag: Option<String> = None;

    let (kind, title, subtitle, tile) = if let Ok(pid) = pin.parse::<PersonId>()
        && let Some(p) = db.people.get(pid)
    {
        if p.is_beast {
            return resolve_beast_entry(pin, p, ctx);
        }
        // Mortal Outliner pins NEVER unlock visibility (`game_query.gd:18571`, `RC16-5C-08`):
        // mask unseen mortal NPC title, live level subtitle, tile, and ETA.
        let seen = is_observer
            || can_see_npc_agency(p, session, db, game_data, resolve_abs_season(session, db));
        if seen {
            alive = Some(p.alive);
            attitude = p
                .attitude
                .as_ref()
                .and_then(Value::as_i64)
                .map(|a| a as i32);
            urgent = !p.alive || attitude.is_some_and(|a| a <= -50);
            portrait_path = resolve_portrait_path_with_data(p, db, game_data);
            let p_tile = tile_of(p.location_id.as_deref());
            if p_tile.is_some() {
                place_id = p.location_id.clone();
            }
            status_tag = Some(
                if !p.alive {
                    "dead"
                } else if attitude.is_some_and(|a| a <= -30) {
                    "hostile"
                } else if attitude.is_some_and(|a| a >= 30) {
                    "friendly"
                } else {
                    "neutral"
                }
                .to_owned(),
            );
            (
                "person",
                crate::views::display_person_name(p),
                Some(format!(
                    "{} {}",
                    Lang::of(locale).pick("Lv.", "Cấp", "等级"),
                    p.level
                )),
                p_tile,
            )
        } else {
            (
                "person",
                Lang::of(locale).pick("???", "???", "？？？").to_owned(),
                None,
                None,
            )
        }
    } else if let Some(q) = db.quests.get(&pin.to_owned()) {
        if !is_observer
            && !session.player_id.is_empty()
            && q.fields
                .get("person_id")
                .or_else(|| q.fields.get("player_id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .is_some_and(|owner| owner != session.player_id)
        {
            return note(pin);
        }
        let abs_s = resolve_abs_season(session, db);
        let cur_s = q
            .fields
            .get("stage")
            .and_then(|v| {
                v.as_i64()
                    .or_else(|| v.as_str().and_then(|s| s.trim().parse::<i64>().ok()))
            })
            .unwrap_or(0) as i32;
        let tpl = q
            .fields
            .get("template_id")
            .and_then(Value::as_str)
            .and_then(|tid| game_data.and_then(|gd| gd.quest_templates.get_by_key(tid)));
        let tot_s = q
            .fields
            .get("stages")
            .and_then(Value::as_array)
            .map(|a| a.len() as i32)
            .filter(|&n| n > 0)
            .or_else(|| {
                q.fields
                    .get("total_stages")
                    .and_then(Value::as_i64)
                    .map(|n| n as i32)
                    .filter(|&n| n > 0)
            })
            .or_else(|| tpl.map(|t| t.stages.len() as i32).filter(|&n| n > 0));
        let dl = q
            .fields
            .get("deadline")
            .or_else(|| q.fields.get("deadline_season"))
            .and_then(Value::as_i64)
            .map(|d| (d - abs_s).max(0) as i32);
        let qstatus = q
            .fields
            .get("status")
            .and_then(Value::as_str)
            .map(str::to_owned);
        let is_terminal = matches!(
            qstatus.as_deref(),
            Some("completed" | "failed" | "expired" | "abandoned")
        );
        stage = Some(cur_s);
        stage_count = tot_s;
        seasons_left = dl;
        urgent = !is_terminal && dl.is_some_and(|rem| rem <= 2);
        let qtitle = resolve_quest_title(&q.fields, tpl, pin, db, game_data, locale);
        status_tag = Some(if urgent {
            "urgent".to_owned()
        } else {
            qstatus.clone().unwrap_or_else(|| "active".to_owned())
        });
        let qplace = resolve_quest_place_id(&q.fields, cur_s.max(0) as usize, ctx, abs_s);
        let qtile = tile_of(qplace.as_deref());
        if qtile.is_some() {
            place_id = qplace;
        }
        ("quest", qtitle, qstatus, qtile)
    } else if let Some(vid) = parse_prefixed_id::<ProvinceId>("v", pin)
        && let Some(prov) = db.provinces.get(vid)
    {
        let ptile = tile_of(prov.seat_place.as_deref());
        if ptile.is_some() {
            place_id = prov.seat_place.clone();
        }
        (
            "province",
            prov.name.clone(),
            Some(prov.region_id.clone()),
            ptile,
        )
    } else if let Some(lid) = parse_prefixed_id::<PlaceId>("l", pin)
        && let Some(p) = db.places.get(lid)
    {
        if !is_place_visible(p, Some(session), db, is_observer) {
            return note(pin);
        }
        if let Some(gp) = db.great_projects.get(&p.id) {
            stage = Some(gp.stage as i32);
            stage_count = Some(gp_stage_count(game_data, gp));
            seasons_left = Some(gp.seasons_left.max(0) as i32);
            urgent = gp.damaged_stage > 0 || gp.unpaid_seasons > 0;
            status_tag = Some(
                if gp.damaged_stage > 0 {
                    "damaged"
                } else if gp.unpaid_seasons > 0 {
                    "unpaid"
                } else if gp.work_phase == "completed" {
                    "completed"
                } else {
                    "building"
                }
                .to_owned(),
            );
        }
        let ptile = place_tiles.get(&lid.get()).copied();
        if ptile.is_some() {
            place_id = Some(p.id.clone());
        }
        ("place", p.name.clone(), p.kind.clone(), ptile)
    } else if let Some(sp) = parse_prefixed_id::<PlaceId>("l", pin)
        .and_then(|_| game_data.and_then(|gd| gd.places.get_by_key(pin)))
    {
        // RC15-5C-16: secret realms stay masked in the static fallback too.
        if sp.kind == "secret" {
            return note(pin);
        }
        place_id = Some(pin.to_owned());
        (
            "place",
            sp.name.clone(),
            Some(sp.kind.clone()),
            Some(sp.tile),
        )
    } else if let Ok(sid) = pin.parse::<SectId>()
        && let Some(s) = db.sects.get(sid)
    {
        let stile = tile_of(s.hq_place_id.as_deref());
        if stile.is_some() {
            place_id = s.hq_place_id.clone();
        }
        ("sect", s.name.clone(), s.kind.clone(), stile)
    } else if let Some(col_entry) = resolve_colony_pin(pin, pin, false, ctx) {
        return col_entry;
    } else {
        return note(pin);
    };
    let eta_seasons = if tile.is_some() || place_id.is_some() {
        route_eta_seasons(anchors, place_id.as_deref(), tile)
    } else {
        None
    };
    OutlinerEntry {
        pin_id: pin.to_owned(),
        kind: kind.to_owned(),
        title,
        subtitle,
        tile,
        stage,
        stage_count,
        seasons_left,
        alive,
        attitude,
        urgent,
        portrait_path,
        eta_seasons,
        place_id,
        status_tag,
    }
}

fn player_has_home_grade(player: &sim_data::PersonRecord, home_id: &str, db: &WorldDb) -> bool {
    if player.abode_grade.is_some_and(|g| g > 0)
        || player
            .extras
            .get("residence_grade")
            .and_then(Value::as_i64)
            .is_some_and(|g| g > 0)
    {
        return true;
    }
    let Some(qi) = parse_prefixed_id::<PlaceId>("l", home_id)
        .and_then(|lid| db.places.get(lid))
        .and_then(|pl| pl.qi.as_ref())
    else {
        return false;
    };
    qi.get("residences")
        .and_then(|r| r.get(&player.id))
        .and_then(|e| e.get("grade"))
        .and_then(Value::as_i64)
        .is_some_and(|g| g > 0)
        || qi
            .get("abode")
            .and_then(|a| a.get("grade"))
            .and_then(Value::as_i64)
            .is_some_and(|g| g > 0)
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

pub(super) fn collect_arc_role_ids(db: &WorldDb) -> OrdMap<&str, ()> {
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
