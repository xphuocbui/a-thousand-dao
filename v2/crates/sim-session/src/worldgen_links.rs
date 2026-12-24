//! Place connectivity linking, sect HQ/region wiring, and regional market seeding.

use serde_json::{Map, Value, json};
use sim_core::{IdKey, OrdMap, PlaceId, RegionId, SectId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{DataVal, GameData, MarketRecord};
use sim_state::{Holder, MarketKey, WorldDb};

use super::{MARKET_CLASSES, SeededTopo, push_map_vec};

/// Links neighbouring province seats AND connects every non-seat place inside a province to its
/// province anchor so no place is left disconnected (full `routes` ingestion lives in `sim-data`).
pub(super) fn wire_place_links_from_provinces(gd: &GameData, db: &mut WorldDb) {
    let km_per_tile = gd.world_map_meta.km_per_tile.max(1.0);
    let road_speed = gd
        .travel_rules
        .speed
        .get("road")
        .and_then(DataVal::as_f64)
        .unwrap_or(54.0)
        .max(1.0);
    let tile_of = |db: &WorldDb, pid: PlaceId| -> [i32; 2] {
        db.places
            .get(pid)
            .and_then(|pl| pl.tile.as_ref()?.as_array())
            .map(|a| {
                [
                    a.first().and_then(Value::as_i64).unwrap_or(0) as i32,
                    a.get(1).and_then(Value::as_i64).unwrap_or(0) as i32,
                ]
            })
            .unwrap_or([0, 0])
    };
    let mut seat_of: OrdMap<String, (PlaceId, [i32; 2])> = OrdMap::new();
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
        // Connect every non-anchor place within this province to its province anchor.
        for pl_s in &pr.places {
            if let Some(pid) = sim_state::parse_prefixed_id::<PlaceId>("l", pl_s)
                && pid != anchor
            {
                let bt = tile_of(db, pid);
                let dx = f64::from(at[0] - bt[0]);
                let dy = f64::from(at[1] - bt[1]);
                let km = ((dx * dx + dy * dy).sqrt() * km_per_tile).max(5.0);
                edges.push((anchor, pid, (km / (road_speed * 2.5)).clamp(0.15, 4.0), km));
            }
        }
    }
    for (_, pr) in db.provinces.iter() {
        let Some(&(a, at)) = seat_of.get(&pr.id) else {
            continue;
        };
        for nb in &pr.neighbours {
            if let Some(&(b, bt)) = seat_of.get(&nb.province)
                && a.get() < b.get()
            {
                let dx = f64::from(at[0] - bt[0]);
                let dy = f64::from(at[1] - bt[1]);
                let km = ((dx * dx + dy * dy).sqrt() * km_per_tile).max(10.0);
                edges.push((a, b, (km / (road_speed * 2.5)).clamp(0.25, 6.0), km));
            }
        }
    }
    for (a, b, seasons, km) in edges {
        if let Some(pa) = db.places.get_mut(a) {
            pa.links.push(PlaceLinkEntry {
                to: format!("l{}", b.get()),
                seasons,
                kind: "road".to_owned(),
                km,
            });
        }
        if let Some(pb) = db.places.get_mut(b) {
            pb.links.push(PlaceLinkEntry {
                to: format!("l{}", a.get()),
                seasons,
                kind: "road".to_owned(),
                km,
            });
        }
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
            regions_by_sect
                .get(&sid)
                .cloned()
                .unwrap_or_else(|| vec![region_ids[idx % region_ids.len()]])
        };
        let primary = held[0];
        let seat_opt = db
            .sects
            .get(sid)
            .and_then(|s| gd.sects.get_by_key(&s.key))
            .and_then(|st| st.extra.get("seat")?.as_i64())
            .and_then(|cid| u32::try_from(cid).ok())
            .and_then(|cid| topo.place_cid_to_id.get(&cid).copied())
            .or_else(|| topo.market_places_by_reg.get(&primary)?.first().copied())
            .or_else(|| topo.places_by_reg.get(&primary)?.first().copied());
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
            sect.region_id = Some(format!("r{}", primary.get()));
            sect.regions = held.iter().map(|r| format!("r{}", r.get())).collect();
            sect.hq_place_id = seat_s;
        }
        if let (Some(seat_lid), Some((arr_name, arr_d))) = (seat_opt, seat_arr)
            && let Some(hq) = db.places.get_mut(seat_lid)
            && let Some(Value::Object(qi)) = hq.qi.as_mut()
        {
            qi.insert(
                "seat_array".to_owned(),
                json!({"name": arr_name, "density": arr_d}),
            );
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
    for (&sid, held) in regions_by_sect.iter() {
        if db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref() == Some("fallen"))
        {
            continue;
        }
        let msid = sid.to_string();
        let mkey = format!("mk:{msid}");
        let mut classes = Map::new();
        for cid in MARKET_CLASSES {
            let kind = cid.trim_end_matches(|c: char| c.is_ascii_digit());
            classes.insert(
                cid.to_owned(),
                json!({"kind": kind, "p": 1.0, "s": 240.0, "bs": 120.0, "d_scale": 1.0, "d_last": 80.0, "supply_last": 85.0}),
            );
        }
        let mut fields = OrdMap::new();
        fields.insert("sect_id".to_owned(), Value::String(msid.clone()));
        fields.insert(
            "regions".to_owned(),
            Value::Array(
                held.iter()
                    .map(|r| json!(format!("r{}", r.get())))
                    .collect(),
            ),
        );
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
