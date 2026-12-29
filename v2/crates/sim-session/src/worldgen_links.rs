//! Place connectivity linking, sect HQ/region wiring, and regional market seeding.

use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, IdKey, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{DataVal, GameData, MarketRecord, NamedItemDef};
use sim_state::{Holder, MarketKey, WorldDb};

use super::super::WORLD_START_YEAR;
use super::super::worldgen_history::place_str;
use super::{MARKET_CLASSES, SeededTopo, push_map_vec};

/// Parses a JSON number as a tile coordinate, accepting both integers and finite floats
/// (`RC14-5B-04`: JSON/GDScript round-trips serialize tile coordinates like `[147.0, 95.0]`).
pub(crate) fn value_to_tile_i32(v: &Value) -> Option<i32> {
    if let Some(i) = v.as_i64() {
        return i32::try_from(i).ok();
    }
    let f = v.as_f64()?;
    if !f.is_finite() {
        return None;
    }
    let r = f.round();
    if r < f64::from(i32::MIN) || r > f64::from(i32::MAX) {
        return None;
    }
    Some(r as i32)
}

/// Parses a 2-element `[x, y]` tile JSON array into `[i32; 2]`.
pub(crate) fn tile_xy_value(v: Option<&Value>) -> Option<[i32; 2]> {
    let arr = v?.as_array()?;
    if arr.len() < 2 {
        return None;
    }
    Some([value_to_tile_i32(&arr[0])?, value_to_tile_i32(&arr[1])?])
}

/// Parses a [`DataVal`] number as a tile coordinate, accepting integers and finite floats.
pub(crate) fn dataval_to_tile_i32(v: &DataVal) -> Option<i32> {
    if let Some(i) = v.as_i64() {
        return i32::try_from(i).ok();
    }
    let f = v.as_f64()?;
    if !f.is_finite() {
        return None;
    }
    let r = f.round();
    if r < f64::from(i32::MIN) || r > f64::from(i32::MAX) {
        return None;
    }
    Some(r as i32)
}

/// Parses a 2-element `[x, y]` `DataVal` list into `[i32; 2]`.
pub(crate) fn tile_xy_dataval(v: Option<&DataVal>) -> Option<[i32; 2]> {
    let arr = v?.as_list()?;
    if arr.len() < 2 {
        return None;
    }
    Some([dataval_to_tile_i32(&arr[0])?, dataval_to_tile_i32(&arr[1])?])
}

/// Resolves seasons-per-year and canonical start year from `GameData`.
pub(crate) fn start_year_and_spy(gd: &GameData) -> (i64, i64) {
    let spy = gd
        .cultivation_realms_meta
        .sections
        .get("cultivation")
        .and_then(|s| s.get("seasons_per_year"))
        .and_then(DataVal::as_i64)
        .unwrap_or(4)
        .max(1);
    let start_year = if gd.world_history.start_year > 0 {
        i64::from(gd.world_history.start_year)
    } else {
        i64::from(WORLD_START_YEAR)
    };
    (start_year, spy)
}

/// Seeds canonical `db.world.w_clock` at Y1200 S0 (`season == start_year * spy`, `RC14-5B-02`).
pub(crate) fn init_world_clock(gd: &GameData, db: &mut WorldDb) {
    let (start_year, spy) = start_year_and_spy(gd);
    let abs_s = start_year * spy;
    let mut ck = OrdMap::new();
    ck.insert("id".to_owned(), Value::String("w_clock".to_owned()));
    ck.insert("year".to_owned(), json!(start_year));
    ck.insert("season".to_owned(), json!(abs_s));
    ck.insert("season_i".to_owned(), json!(0));
    db.world.w_clock = Some(ck);
}

/// Initializes canonical `db.world.w_observer_state` on observer-mode start (`RC14-5B-17`, `RC16-5B-01`).
pub(crate) fn init_observer_state(db: &mut WorldDb, is_sandbox: bool) {
    let mut obs = OrdMap::new();
    obs.insert(
        "id".to_owned(),
        Value::String("w_observer_state".to_owned()),
    );
    let mode = if is_sandbox {
        "OBSERVER_GOD"
    } else {
        "OBSERVER_READONLY"
    };
    obs.insert("session_mode".to_owned(), Value::String(mode.to_owned()));
    obs.insert("readonly_observer".to_owned(), Value::Bool(!is_sandbox));
    obs.insert("sandbox_latched".to_owned(), Value::Bool(is_sandbox));
    obs.insert("watched_targets".to_owned(), json!({}));
    obs.insert("pinned_replays".to_owned(), json!([]));
    db.world.w_observer_state = Some(obs);
}

fn upsert_link(db: &mut WorldDb, from: PlaceId, to: PlaceId, seasons: f64, kind: &str, km: f64) {
    let to_s = format!("l{}", to.get());
    let Some(pl) = db.places.get_mut(from) else {
        return;
    };
    if let Some(ex) = pl.links.iter_mut().find(|l| l.to == to_s) {
        if seasons < ex.seasons {
            ex.seasons = seasons;
            ex.kind = kind.to_owned();
            ex.km = km;
        }
        return;
    }
    pl.links.push(PlaceLinkEntry {
        to: to_s,
        seasons,
        kind: kind.to_owned(),
        km,
    });
}

/// Imports authored continent `routes` (`world_builder.gd:227-246`) using exact `trip_seasons`
/// pricing, then connects any still-isolated place to its province anchor.
pub(super) fn wire_place_links_from_provinces(
    gd: &GameData,
    db: &mut WorldDb,
    place_cid_to_id: &OrdMap<u32, PlaceId>,
) {
    let km_per_tile = gd.world_map_meta.km_per_tile.max(1.0);
    let road_speed = gd
        .travel_rules
        .speed
        .get("road")
        .and_then(DataVal::as_f64)
        .unwrap_or(54.0)
        .max(1.0);
    let sea_speed = gd
        .travel_rules
        .speed
        .get("sea")
        .and_then(DataVal::as_f64)
        .unwrap_or(road_speed)
        .max(1.0);
    let speed_floor = gd
        .travel_rules
        .config
        .get("travel_speed_floor")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25)
        .max(0.05);
    let has_authored_routes = !gd.world_map_meta.routes.is_empty();
    for rt in &gd.world_map_meta.routes {
        let (Some(a_cid), Some(b_cid)) = (
            rt.get("a")
                .and_then(DataVal::as_i64)
                .and_then(|v| u32::try_from(v).ok()),
            rt.get("b")
                .and_then(DataVal::as_i64)
                .and_then(|v| u32::try_from(v).ok()),
        ) else {
            continue;
        };
        let (Some(&a), Some(&b)) = (place_cid_to_id.get(&a_cid), place_cid_to_id.get(&b_cid))
        else {
            continue;
        };
        let kind = rt.get("kind").and_then(DataVal::as_str).unwrap_or("road");
        let v = if kind == "lane" {
            sea_speed
        } else {
            road_speed
        };
        let cost = rt
            .get("cost")
            .or_else(|| rt.get("tiles"))
            .and_then(DataVal::as_f64)
            .unwrap_or(1.0);
        // Mirrors `continent_data.gd:108` (`maxf(travel_speed_floor, 1.0 + travel_speed_pct / 100.0)`)
        // evaluated at baseline `travel_speed_pct = 0.0` for static route edge costs.
        let speed_mult = speed_floor.max(1.0 + 0.0);
        let t = ((cost / (v * speed_mult)) * 1000.0).round() / 1000.0;
        let km = rt
            .get("km")
            .and_then(DataVal::as_f64)
            .unwrap_or(cost * km_per_tile);
        upsert_link(db, a, b, t.max(0.001), kind, km);
        upsert_link(db, b, a, t.max(0.001), kind, km);
    }
    let tile_of = |db: &WorldDb, pid: PlaceId| -> Option<[i32; 2]> {
        tile_xy_value(db.places.get(pid).and_then(|pl| pl.tile.as_ref()))
    };
    let mut seat_of: OrdMap<String, (PlaceId, Option<[i32; 2]>)> = OrdMap::new();
    let mut edges: Vec<(PlaceId, PlaceId, f64, f64)> = Vec::new();
    for (_, pr) in db.provinces.iter() {
        let anchor_opt = pr
            .seat_place
            .as_deref()
            .and_then(|sp| sim_state::parse_prefixed_id::<PlaceId>("l", sp))
            .or_else(|| {
                pr.places
                    .first()
                    .and_then(|sp| sim_state::parse_prefixed_id::<PlaceId>("l", sp))
            });
        let Some(anchor) = anchor_opt else { continue };
        let at = tile_of(db, anchor);
        seat_of.insert(pr.id.clone(), (anchor, at));
        // Connect unlinked non-anchor places inside this province (or all if no authored routes).
        for pl_s in &pr.places {
            if let Some(pid) = sim_state::parse_prefixed_id::<PlaceId>("l", pl_s)
                && pid != anchor
                && (!has_authored_routes || db.places.get(pid).is_some_and(|p| p.links.is_empty()))
            {
                let bt = tile_of(db, pid);
                let km = match (at, bt) {
                    (Some(a), Some(b)) => {
                        let dx = f64::from(a[0] - b[0]);
                        let dy = f64::from(a[1] - b[1]);
                        ((dx * dx + dy * dy).sqrt() * km_per_tile).max(5.0)
                    }
                    _ => 10.0,
                };
                edges.push((anchor, pid, (km / (road_speed * 2.5)).clamp(0.15, 4.0), km));
            }
        }
    }
    if !has_authored_routes {
        for (_, pr) in db.provinces.iter() {
            let Some(&(a, at)) = seat_of.get(&pr.id) else {
                continue;
            };
            for nb in &pr.neighbours {
                if let Some(&(b, bt)) = seat_of.get(&nb.province)
                    && a.get() < b.get()
                {
                    let km = match (at, bt) {
                        (Some(at_xy), Some(bt_xy)) => {
                            let dx = f64::from(at_xy[0] - bt_xy[0]);
                            let dy = f64::from(at_xy[1] - bt_xy[1]);
                            ((dx * dx + dy * dy).sqrt() * km_per_tile).max(10.0)
                        }
                        _ => 20.0,
                    };
                    edges.push((a, b, (km / (road_speed * 2.5)).clamp(0.25, 6.0), km));
                }
            }
        }
    }
    for (a, b, seasons, km) in edges {
        upsert_link(db, a, b, seasons, "road", km);
        upsert_link(db, b, a, seasons, "road", km);
    }
}

pub(crate) fn wire_sect_hqs_and_markets(
    gd: &GameData,
    db: &mut WorldDb,
    region_ids: &[RegionId],
    region_holder_sect: &OrdMap<RegionId, SectId>,
    topo: &SeededTopo,
) -> Vec<SectId> {
    let mut regions_by_sect: OrdMap<SectId, Vec<RegionId>> = OrdMap::new();
    for (&rid, &sid) in region_holder_sect.iter() {
        push_map_vec(&mut regions_by_sect, sid, rid);
    }
    let first_pl = topo
        .places_by_reg
        .iter()
        .find_map(|(_, ps)| ps.first().copied())
        .map(|p| format!("l{}", p.get()));
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    for (idx, sid) in sect_ids.into_iter().enumerate() {
        let is_fallen = db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref() == Some("fallen"));
        if is_fallen {
            // Preserve fallen sect's ruin `hq_place_id` and derive its `region_id` from that ruin.
            let ruin_reg = db
                .sects
                .get(sid)
                .and_then(|s| s.hq_place_id.as_deref())
                .and_then(|ps| sim_state::parse_prefixed_id::<PlaceId>("l", ps))
                .and_then(|lid| db.places.get(lid))
                .and_then(|pl| pl.region_id.clone());
            if let Some(s) = db.sects.get_mut(sid) {
                s.region_id = ruin_reg;
            }
            continue;
        }
        let authored_regs: Vec<RegionId> = db
            .sects
            .get(sid)
            .and_then(|s| gd.sects.get_by_key(&s.key))
            .and_then(|st| st.extra.get("regions")?.as_list())
            .map(|l| {
                l.iter()
                    .filter_map(|v| {
                        v.as_i64()
                            .and_then(|id| RegionId::from_u32(id.max(1) as u32))
                    })
                    .collect()
            })
            .unwrap_or_default();
        let held = if !authored_regs.is_empty() {
            authored_regs
        } else {
            regions_by_sect.get(&sid).cloned().unwrap_or_default()
        };
        let primary_opt = held.first().copied();
        let seat_opt = db
            .sects
            .get(sid)
            .and_then(|s| gd.sects.get_by_key(&s.key))
            .and_then(|st| st.extra.get("seat")?.as_i64())
            .and_then(|cid| u32::try_from(cid).ok())
            .and_then(|cid| topo.place_cid_to_id.get(&cid).copied())
            .or_else(|| {
                primary_opt.and_then(|p| topo.market_places_by_reg.get(&p)?.first().copied())
            })
            .or_else(|| primary_opt.and_then(|p| topo.places_by_reg.get(&p)?.first().copied()))
            .or_else(|| {
                (!region_ids.is_empty())
                    .then(|| region_ids[idx % region_ids.len()])
                    .and_then(|r| topo.places_by_reg.get(&r)?.first().copied())
            });
        let seat_reg = seat_opt
            .and_then(|lid| db.places.get(lid))
            .and_then(|pl| pl.region_id.clone());
        let seat_s = seat_opt
            .map(|p| format!("l{}", p.get()))
            .or_else(|| first_pl.clone());
        let seat_arr = db.sects.get(sid).and_then(|s| {
            let sd = s
                .extras
                .get("seat_array_density")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let sn = s
                .extras
                .get("seat_array")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            (sd > 0.0).then_some((sn, sd))
        });
        if let Some(sect) = db.sects.get_mut(sid) {
            // Unlanded minor sects keep `sect.regions` empty and derive `region_id` from HQ.
            sect.region_id = primary_opt.map(|p| format!("r{}", p.get())).or(seat_reg);
            sect.regions = held.iter().map(|r| format!("r{}", r.get())).collect();
            sect.hq_place_id = seat_s;
        }
        if let Some(seat_lid) = seat_opt
            && let Some(hq) = db.places.get_mut(seat_lid)
        {
            hq.sect_id = Some(sid.to_string());
            if let Some((arr_name, arr_d)) = seat_arr
                && let Some(Value::Object(qi)) = hq.qi.as_mut()
            {
                qi.insert(
                    "seat_array".to_owned(),
                    json!({"name": arr_name, "density": arr_d}),
                );
            }
        }
    }
    let m_cfg = gd.economy.sections.get("money");
    let pool_start = m_cfg
        .and_then(|m| m.get("pool_start"))
        .and_then(DataVal::as_f64)
        .unwrap_or(45_000.0);
    let stash_start = m_cfg
        .and_then(|m| m.get("stash_start"))
        .and_then(DataVal::as_f64)
        .unwrap_or(2_000.0);
    let mut market_sect_ids = Vec::new();
    let active_great_sids: Vec<SectId> = db
        .sects
        .iter()
        .filter(|(_, s)| {
            s.status.as_deref() != Some("fallen") && s.kind.as_deref() == Some("great")
        })
        .map(|(id, _)| id)
        .collect();
    for sid in active_great_sids {
        // Drive `mk:<sid>` from resolved `sect.regions` (falling back to `regions_by_sect`) (`RC505-P2-07`).
        let held_strs: Vec<String> = db
            .sects
            .get(sid)
            .map(|s| s.regions.clone())
            .filter(|v| !v.is_empty())
            .or_else(|| {
                regions_by_sect
                    .get(&sid)
                    .map(|rs| rs.iter().map(|r| format!("r{}", r.get())).collect())
            })
            .unwrap_or_default();
        if held_strs.is_empty() {
            continue;
        }
        let msid = sid.to_string();
        let mkey = format!("mk:{msid}");
        let mut classes = Map::new();
        for cid in MARKET_CLASSES {
            let kind = cid.trim_end_matches(|c: char| c.is_ascii_digit());
            // Tier-1 classes open with a token shelf; the rest start empty and take their
            // `c_ref` cover from `calibrate_markets` on the first economy tick.
            let row = if cid.ends_with('1') {
                json!({"kind": kind, "p": 1.0, "s": 240.0, "bs": 120.0, "d_scale": 1.0, "d_last": 80.0, "supply_last": 85.0})
            } else {
                json!({"kind": kind, "p": 1.0, "s": 0.0, "bs": 0.0, "d_scale": 1.0})
            };
            classes.insert(cid.to_owned(), row);
        }
        let mut fields = OrdMap::new();
        fields.insert("sect_id".to_owned(), Value::String(msid.clone()));
        insert_market_hub_fields(gd, db, sid, &held_strs, &mut fields);
        fields.insert("classes".to_owned(), Value::Object(classes));
        fields.insert("fill".to_owned(), json!([1.0, 1.0, 1.0, 1.0, 1.0]));
        fields.insert("season".to_owned(), json!(0));
        fields.insert("turnover".to_owned(), json!(0.0));
        fields.insert("turnover_player".to_owned(), json!(0.0));
        fields.insert("pool_start_of_season".to_owned(), json!(pool_start));
        db.markets
            .insert(mkey.clone(), MarketRecord { id: mkey, fields });
        db.ledger
            .seed_balance(&Holder::Pool(MarketKey(msid.clone())), pool_start);
        db.ledger
            .seed_balance(&Holder::Stash(MarketKey(msid)), stash_start);
        market_sect_ids.push(sid);
    }
    market_sect_ids
}

/// Tile of place `lid` as finite `(x, y)` floats.
fn place_tile_f64(db: &WorldDb, lid: PlaceId) -> Option<(f64, f64)> {
    let [x, y] = tile_xy_value(db.places.get(lid)?.tile.as_ref())?;
    Some((f64::from(x), f64::from(y)))
}

/// Fills Turn-1 `hub_place_id`, `hub_tile`, `primary_market_place_id` and dict `regions`
/// (`world_economy.gd::build`, `market.gd::resolve_primary_market_place`, `RC15-5B-26`).
fn insert_market_hub_fields(
    gd: &GameData,
    db: &WorldDb,
    sid: SectId,
    held: &[String],
    fields: &mut OrdMap<String, Value>,
) {
    let hub = db
        .sects
        .get(sid)
        .and_then(|s| s.hq_place_id.as_deref())
        .and_then(|s| sim_state::parse_prefixed_id::<PlaceId>("l", s))
        .filter(|&lid| db.places.get(lid).is_some());
    let hub_tile = hub.and_then(|lid| place_tile_f64(db, lid));
    let (hx, hy) = hub_tile.unwrap_or((0.0, 0.0));
    let dist_sq = |t: Option<(f64, f64)>| {
        t.map_or(f64::INFINITY, |(x, y)| {
            (x - hx) * (x - hx) + (y - hy) * (y - hy)
        })
    };
    let w_place = gd
        .economy
        .sections
        .get("shop")
        .and_then(|s| s.get("w_place"));
    let weight = |kind: Option<&str>| kind.and_then(|k| w_place?.get(k)?.as_f64()).unwrap_or(1.0);
    let is_market = |lid: PlaceId| db.places.get(lid).is_some_and(|pl| pl.market == Some(true));
    // Primary market: the hub when it trades, else the heaviest, then nearest, then lowest id.
    let primary = hub.filter(|&lid| is_market(lid)).or_else(|| {
        db.places
            .iter()
            .filter(|(lid, pl)| {
                is_market(*lid)
                    && pl
                        .region_id
                        .as_deref()
                        .is_some_and(|r| held.iter().any(|h| h == r))
            })
            .map(|(lid, pl)| {
                (
                    weight(pl.kind.as_deref()),
                    dist_sq(place_tile_f64(db, lid)),
                    lid,
                )
            })
            .min_by(|a, b| {
                b.0.total_cmp(&a.0)
                    .then_with(|| a.1.total_cmp(&b.1))
                    .then_with(|| a.2.get().cmp(&b.2.get()))
            })
            .map(|(_, _, lid)| lid)
    });
    let place_ref = |lid: Option<PlaceId>| {
        Value::String(lid.map_or_else(String::new, |l| format!("l{}", l.get())))
    };
    fields.insert("hub_place_id".to_owned(), place_ref(hub));
    fields.insert("hub_tile".to_owned(), json!([hx, hy]));
    fields.insert("primary_market_place_id".to_owned(), place_ref(primary));
    let mut regions = Map::new();
    for rid in held {
        let centre = sim_state::parse_prefixed_id::<RegionId>("r", rid)
            .and_then(|r| db.regions.get(r))
            .and_then(|r| tile_xy_value(r.centre_tile.as_ref()))
            .map(|[x, y]| (f64::from(x), f64::from(y)));
        let d2 = dist_sq(centre);
        let d = if d2.is_finite() {
            sim_core::gmath::sqrt(d2).round()
        } else {
            0.0
        };
        regions.insert(rid.clone(), json!({"d": d, "acc": 1.0}));
    }
    fields.insert("regions".to_owned(), Value::Object(regions));
}

/// Seeds `w_clock`, `w_meta` (including `world_schema_migration = 2` and `ledger`), `w_world_ledgers`,
/// `w_storyteller_rules` (via `storyteller_rules_for_preset_with_gd`), `w_observer_state`, `w_npc_arcs`,
/// and `w_wars` (`RC14-5B-02`, `RC14-5B-17`).
pub(crate) fn seed_world_ledgers(
    gd: &GameData,
    db: &mut WorldDb,
    seed: u64,
    storyteller_preset: &str,
    bm_places: &[PlaceId],
    world_ledger: &Map<String, Value>,
    observer_start: bool,
) {
    if db.world.w_clock.is_none() {
        init_world_clock(gd, db);
    }
    let rules = crate::ticker::helpers_cycles::storyteller_rules_for_preset_with_gd(
        Some(gd),
        storyteller_preset,
    );
    let canon_preset = rules
        .get("preset")
        .and_then(Value::as_str)
        .unwrap_or("standard")
        .to_owned();
    let seed_str = seed.to_string();
    let mut meta_map = OrdMap::new();
    meta_map.insert("id".to_owned(), Value::String("w_meta".to_owned()));
    meta_map.insert("builder".to_owned(), Value::String("continent".to_owned()));
    meta_map.insert("seed".to_owned(), Value::String(seed_str.clone()));
    meta_map.insert("start_year".to_owned(), json!(i64::from(WORLD_START_YEAR)));
    meta_map.insert("world_schema_migration".to_owned(), json!(2));
    meta_map.insert(
        "data_version".to_owned(),
        Value::String(gd.w_meta.world_history_data_version.clone()),
    );
    meta_map.insert(
        "map_version".to_owned(),
        Value::String(gd.w_meta.map_version.clone()),
    );
    meta_map.insert(
        "provinces_version".to_owned(),
        json!(gd.w_meta.provinces_version),
    );
    meta_map.insert(
        "world_data_version".to_owned(),
        json!(gd.w_meta.world_data_version),
    );
    meta_map.insert("ledger".to_owned(), Value::Object(world_ledger.clone()));
    db.world.w_meta = Some(meta_map);

    let init_series = sim_story::agency::dynamic_ages::build_initial_annual_series(
        db,
        WORLD_START_YEAR,
        "great_compact",
    );
    let ledgers = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    ledgers.insert(
        "active_era_id".to_owned(),
        Value::String("great_compact".to_owned()),
    );
    ledgers.insert("active_era_start_year".to_owned(), json!(WORLD_START_YEAR));
    ledgers.insert(
        "storyteller_preset".to_owned(),
        Value::String(canon_preset.clone()),
    );
    ledgers.insert("annual_accum".to_owned(), json!({"year": WORLD_START_YEAR}));
    ledgers.insert("annual_series".to_owned(), init_series);
    if !ledgers.contains_key("ruins") {
        ledgers.insert("ruins".to_owned(), json!([]));
    }
    ledgers.insert(
        "great_powers".to_owned(),
        json!({"streaks": {}, "hegemony_ratio": 1.0, "hegemon_id": ""}),
    );
    ledgers.insert(
        "w_meta".to_owned(),
        json!({
            "id": "w_meta",
            "builder": "continent",
            "seed": seed_str,
            "start_year": i64::from(WORLD_START_YEAR),
            "world_schema_migration": 2,
            "data_version": gd.w_meta.world_history_data_version,
            "map_version": gd.w_meta.map_version,
            "provinces_version": gd.w_meta.provinces_version,
            "world_data_version": gd.w_meta.world_data_version,
            "world_history_data_version": gd.w_meta.world_history_data_version,
            "storyteller_preset": canon_preset,
        }),
    );
    // Seed real black-market shadow lots at the 3 continental Hắc Thị hubs.
    let mut lots = Vec::new();
    for (i, (_, _, ndef)) in gd
        .named_items
        .iter()
        .filter(|(_, _, n)| !n.unique)
        .take(6)
        .enumerate()
    {
        let hub = bm_places
            .get(i % bm_places.len().max(1))
            .map(|l| format!("l{}", l.get()))
            .unwrap_or_default();
        lots.push(json!({
            "id": format!("slot_{}", i + 1),
            "item_id": ndef.id,
            "name": ndef.name,
            "place_id": hub,
            "price": (180.0 * f64::from(ndef.grade.max(1))).round(),
        }));
    }
    ledgers.insert("shadow_lots".to_owned(), Value::Array(lots));
    // Populate canonical `world:w_storyteller_rules` from chosen preset.
    db.world.w_storyteller_rules = Some(rules);
    if observer_start {
        init_observer_state(db, canon_preset == "sandbox");
    }
    // Start with zero fabricated arcs and zero fabricated conquest wars (authored world only).
    let mut arc_map = OrdMap::new();
    // Canonical arc store keys with lifetime counters (`IC-W15-M3-01`, `RC15-5B-32`).
    arc_map.insert("active".to_owned(), Value::Array(Vec::new()));
    arc_map.insert("recent_closed_ids".to_owned(), Value::Array(Vec::new()));
    arc_map.insert("closed_total".to_owned(), json!(0));
    arc_map.insert("fallback_timeout_total".to_owned(), json!(0));
    db.world.w_npc_arcs = Some(arc_map);
    let mut war_map = OrdMap::new();
    war_map.insert("wars".to_owned(), Value::Array(Vec::new()));
    db.world.w_wars = Some(war_map);
    // RC16-5B-13 / IC-W16-M2-07: Y1200 DaoLineages bootstrap (`world_builder.gd:110`).
    crate::ticker::lineage_boot::bootstrap_initial_lineages(db, WORLD_START_YEAR);
}

/// Resolves a lost relic's placement site (`world_builder.gd:1782-1813`; float-tolerant `RC14-5B-04`).
pub(crate) fn resolve_lost_relic_place(
    db: &WorldDb,
    place_cid_to_id: &OrdMap<u32, PlaceId>,
    slot_places: &OrdMap<String, String>,
    wild_pool: &[PlaceId],
    rng: &mut GodotPcg32,
    extra: &OrdMap<String, DataVal>,
) -> Option<String> {
    if let Some(slot_key) = extra
        .get("slot")
        .and_then(DataVal::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        && let Some(spid) = slot_places.get(&slot_key.to_owned())
        && sim_state::parse_prefixed_id::<PlaceId>("l", spid)
            .is_some_and(|lid| db.places.get(lid).is_some())
    {
        return Some(spid.clone());
    }
    if let Some(cid) = extra
        .get("place")
        .and_then(DataVal::as_i64)
        .and_then(|v| u32::try_from(v).ok())
        && let Some(p) = place_str(place_cid_to_id, cid)
    {
        return Some(p);
    }
    if let Some(fs_name) = extra
        .get("famous_site")
        .and_then(DataVal::as_str)
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty())
    {
        let bare = fs_name.strip_prefix("site.").unwrap_or(&fs_name);
        if let Some((lid, _)) = db.places.iter().find(|(_, pl)| {
            pl.famous_site_key.as_deref().is_some_and(|k| {
                let kl = k.to_ascii_lowercase();
                kl == fs_name || kl.strip_prefix("site.").unwrap_or(&kl) == bare
            }) || pl.name.to_ascii_lowercase() == bare
        }) {
            return Some(format!("l{}", lid.get()));
        }
    }
    if let Some([tx, ty]) = tile_xy_dataval(extra.get("tile")) {
        let mut best: Option<(i64, i64, String)> = None;
        for &lid in wild_pool {
            let Some(pl) = db.places.get(lid) else {
                continue;
            };
            let Some([px, py]) = tile_xy_value(pl.tile.as_ref()) else {
                continue;
            };
            let dx = i64::from(px) - i64::from(tx);
            let dy = i64::from(py) - i64::from(ty);
            let d2 = dx * dx + dy * dy;
            let cid = pl.continent_id.unwrap_or(i64::MAX);
            let pl_id = format!("l{}", lid.get());
            let key = (d2, cid, pl_id);
            if best.as_ref().is_none_or(|b| key < *b) {
                best = Some(key);
            }
        }
        if let Some((_, _, pl_id)) = best {
            return Some(pl_id);
        }
    }
    (!wild_pool.is_empty()).then(|| {
        format!(
            "l{}",
            wild_pool[rng.rand_bounded(wild_pool.len() as u32) as usize].get()
        )
    })
}

/// Resolves an authored relic holder strictly to a living non-beast person (`world_builder.gd:1600-1612`).
pub(crate) fn resolve_living_holder(
    db: &WorldDb,
    cast_key_to_id: &OrdMap<String, PersonId>,
    key: &str,
) -> Option<String> {
    if key.is_empty() {
        return None;
    }
    let &pid = cast_key_to_id.get(&key.to_owned())?;
    db.people
        .get(pid)
        .is_some_and(|p| p.alive && !p.is_beast)
        .then(|| pid.to_string())
}

/// Extracts placement metadata (`slot`/`place`/`famous_site`/`tile`) from a [`NamedItemDef`].
pub(crate) fn named_item_location_meta(ndef: &NamedItemDef) -> OrdMap<String, DataVal> {
    let mut meta = OrdMap::new();
    if !ndef.slot.trim().is_empty() {
        meta.insert("slot".to_owned(), DataVal::Str(ndef.slot.clone()));
    }
    match &ndef.place {
        DataVal::Int(n) => {
            meta.insert("place".to_owned(), DataVal::Int(*n));
        }
        DataVal::Str(s) if !s.trim().is_empty() => {
            meta.insert("famous_site".to_owned(), DataVal::Str(s.clone()));
        }
        _ => {}
    }
    if let DataVal::Map(sh) = &ndef.spawn_hint {
        for k in ["slot", "place", "famous_site", "tile"] {
            if !meta.contains_key(k)
                && let Some(v) = sh.get(k)
            {
                meta.insert(k.to_owned(), v.clone());
            }
        }
    }
    meta
}
