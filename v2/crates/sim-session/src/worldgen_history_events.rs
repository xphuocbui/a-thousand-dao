//! Authored events, famous sites, fallen sects, hidden slots, and tile secrets hydration
//! (extracted from `worldgen_history.rs`).

use serde_json::{Map, Value, json};
use sim_core::{
    EventId, IdKey, OrdMap, PersonId, PlaceId, ProvinceId, SectId, TieId, fnv1a_32_str,
};
use sim_data::{DataVal, EventRecord, GameData, HistoryPersonDef, PlaceRecord, TieRecord};
use sim_state::WorldDb;
use sim_world::economy::data_val_to_json;
use sim_world::ties::add_pinned_opts;
use sim_world::ties::ties_ops::{SoftWrite, TiesConfig, set_feud_at, write_debt, write_soft};

use super::super::worldgen_topo::worldgen_links::{
    init_world_clock, start_year_and_spy, tile_xy_dataval, tile_xy_value,
};
use super::super::worldgen_topo::worldgen_sites::derive_place_climate;
use super::place_str;

fn slot_pick(seed: u64, kind: &str, slot_id: &str, n: usize) -> usize {
    if n <= 1 {
        return 0;
    }
    (fnv1a_32_str(&format!("{seed}:{kind}:{slot_id}")) as usize) % n
}

/// Finds the nearest province to `tile` in `reg_cid` (falling back across all provinces),
/// tie-breaking by lowest province ID (`RC14-5B-17`).
fn nearest_province_id(gd: &GameData, tile: [i32; 2], reg_cid: u32) -> Option<ProvinceId> {
    let mut best_in_reg: Option<(i64, u32)> = None;
    let mut best_any: Option<(i64, u32)> = None;
    for (_, _, pdef) in gd.provinces.iter() {
        let dx = i64::from(pdef.centre[0]) - i64::from(tile[0]);
        let dy = i64::from(pdef.centre[1]) - i64::from(tile[1]);
        let key = (dx * dx + dy * dy, pdef.id);
        if pdef.region_id == reg_cid && best_in_reg.is_none_or(|b| key < b) {
            best_in_reg = Some(key);
        }
        if best_any.is_none_or(|b| key < b) {
            best_any = Some(key);
        }
    }
    best_in_reg
        .or(best_any)
        .and_then(|(_, pid)| ProvinceId::from_u32(pid))
}

/// Hydrates all 1,011 authored historical events, 14 famous sites (with nearest-province wiring),
/// 28 hidden slots (deterministic `slot_pick` + hidden `PlaceRecord` + `cycle` for `secret_realm`),
/// 11 fallen sects, and tile secrets, returning the populated `w_meta["ledger"]` map (`RC14-5B-17`).
pub(crate) fn hydrate_history_events_and_secrets(
    gd: &GameData,
    db: &mut WorldDb,
    seed: u64,
    cast_key_to_id: &OrdMap<String, PersonId>,
    sect_key_to_id: &OrdMap<String, SectId>,
    place_cid_to_id: &OrdMap<u32, PlaceId>,
) -> Map<String, Value> {
    for he in &gd.world_history.events {
        let Some(eid) = EventId::from_u32(db.alloc_id("events")) else {
            continue;
        };
        let mut people: Vec<Value> = he
            .people
            .iter()
            .filter_map(|pk| cast_key_to_id.get(pk).map(|p| json!(p.to_string())))
            .collect();
        people.extend(
            he.sects
                .iter()
                .filter_map(|sk| sect_key_to_id.get(sk).map(|s| json!(s.to_string()))),
        );
        let places = he
            .place
            .and_then(|cid| place_str(place_cid_to_id, cid))
            .map(|p| vec![Value::String(p)])
            .unwrap_or_default();
        let text = if !he.text_en.is_empty() {
            he.text_en.clone()
        } else {
            he.text_vi.clone()
        };
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(he.year),
                season: 0,
                event_type: Some(he.kind.clone()),
                kind: Some(he.kind.clone()),
                text,
                news: Some(he.tier >= 2 || he.famous),
                people,
                places,
                data: Some(json!({
                    "history_id": he.id, "tier": he.tier, "authored": true,
                    "text_vi": he.text_vi, "text_en": he.text_en, "famous": he.famous,
                })),
                ..EventRecord::default()
            },
        );
    }

    struct BlessedLand {
        name: String,
        tiles: Vec<[i32; 2]>,
        d_d: f64,
        element: String,
        push: f64,
        slot: String,
        active: bool,
    }
    let parse_tile_list = |dv: Option<&DataVal>, fallback: [i32; 2]| -> Vec<[i32; 2]> {
        dv.and_then(DataVal::as_list)
            .map(|l| l.iter().filter_map(|t| tile_xy_dataval(Some(t))).collect())
            .filter(|v: &Vec<[i32; 2]>| !v.is_empty())
            .unwrap_or_else(|| vec![fallback])
    };
    let kinds_cfg = gd
        .world_generation
        .sections
        .get("continent")
        .and_then(|c| c.get("kinds"))
        .and_then(DataVal::as_map);
    let mut world_ledger: Map<String, Value> = Map::new();
    let mut lands: Vec<BlessedLand> = Vec::new();
    for site in &gd.world_history.famous_sites {
        // RC15-5B-09: only an AUTHORED opening schedule becomes a `cycle` (3 of 14 famous sites).
        let cycle_val = site.extra.get("cycle").map(data_val_to_json);
        // Emit all 14 `famous_sites` as standalone places (`world_builder.gd:694-733`) with `"site."` prefix.
        let raw_fs_key = site
            .extra
            .get("key")
            .or_else(|| site.extra.get("id"))
            .and_then(DataVal::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| site.name.trim());
        let fs_key = if raw_fs_key.starts_with("site.") {
            raw_fs_key.to_owned()
        } else {
            format!("site.{raw_fs_key}")
        };
        let place_type = kinds_cfg
            .and_then(|m| m.get(&site.kind)?.get("type")?.as_str())
            .unwrap_or("son")
            .to_owned();
        let site_reg_cid = site.region.max(1);
        let site_prid = nearest_province_id(gd, site.tile, site_reg_cid);
        if let Some(pl_id) = PlaceId::from_u32(db.alloc_id("places")) {
            let pl_str = format!("l{}", pl_id.get());
            let mut extras = OrdMap::new();
            extras.insert("famous_lore".to_owned(), Value::String(site.lore.clone()));
            let holder = sect_key_to_id
                .get(&site.holder)
                .map(|s| json!(s.to_string()));
            let qi = site.extra.get("qi").map(data_val_to_json);
            // `GameData` ships no tile climate grid, so special sites take their region's mean.
            let (temp_c, rain_mm) = derive_place_climate(gd, site_reg_cid, 0.0, &site.extra);
            db.upsert_place(
                pl_id,
                PlaceRecord {
                    id: pl_str.clone(),
                    name: site.name.clone(),
                    name_han: (!site.name_han.is_empty()).then(|| site.name_han.clone()),
                    gloss: (!site.gloss.is_empty()).then(|| site.gloss.clone()),
                    place_type: Some(place_type),
                    kind: Some(site.kind.clone()),
                    region_id: Some(format!("r{site_reg_cid}")),
                    province_id: site_prid.map(|pr| format!("v{}", pr.get())),
                    tile: Some(json!([site.tile[0], site.tile[1]])),
                    density: Some(site.density.max(0.5)),
                    danger: Some(site.danger.max(1.0)),
                    market: Some(false),
                    bounties: Some(false),
                    holder,
                    famous: Some(true),
                    famous_site_key: Some(fs_key),
                    qi,
                    cycle: cycle_val,
                    temp_c: Some(temp_c),
                    rain_mm: Some(rain_mm),
                    lore: (!site.lore.is_empty()).then(|| Value::String(site.lore.clone())),
                    extras,
                    ..PlaceRecord::default()
                },
            );
            if let Some(rid) = sim_core::RegionId::from_u32(site_reg_cid)
                && let Some(r) = db.regions.get_mut(rid)
            {
                r.places.push(pl_str.clone());
            }
            if let Some(prid) = site_prid
                && let Some(pr) = db.provinces.get_mut(prid)
                && !pr.places.iter().any(|p| p == &pl_str)
            {
                pr.places.push(pl_str);
            }
        }
        if site.kind == "blessed_land" {
            lands.push(BlessedLand {
                name: site.name.clone(),
                tiles: parse_tile_list(site.extra.get("tile_list"), site.tile),
                d_d: site
                    .extra
                    .get("dD3")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.0),
                element: site.element.clone(),
                push: site
                    .extra
                    .get("push")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.0),
                slot: String::new(),
                active: true,
            });
        }
    }

    let ledgers = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    let fallen: Vec<Value> = gd
        .world_history
        .fallen_sects
        .iter()
        .map(|(_, _, fs)| {
            json!({
                "key": fs.key, "name": fs.name, "name_han": fs.name_han, "gloss": fs.gloss,
                "founded": fs.founded, "fell": fs.fell, "cause": fs.cause,
                "ruin_place_id": fs.ruin.and_then(|c| place_str(place_cid_to_id, c)),
                "last_head": fs.last_head,
            })
        })
        .collect();
    ledgers.insert("fallen_sects".to_owned(), Value::Array(fallen));

    let mut hidden: Vec<Value> = Vec::with_capacity(gd.world_history.hidden_slots.len());
    for (_, _, hs) in gd.world_history.hidden_slots.iter() {
        let pick = slot_pick(seed, "slot", &hs.slot, hs.candidates.len());
        let tile = hs.candidates.get(pick).copied().unwrap_or([0, 0]);
        let reg_cid = hs.regions.get(pick).copied().unwrap_or(1).max(1);
        let cq = hs
            .extra
            .get("candidate_qi")
            .and_then(DataVal::as_list)
            .and_then(|l| l.get(pick));
        let kind = if hs.kind.starts_with("blessed") {
            "blessed_land"
        } else {
            hs.kind.as_str()
        };
        let density = cq
            .and_then(|c| c.get("density")?.as_f64())
            .unwrap_or(1.0)
            .max(0.5);
        let danger = cq
            .and_then(|c| c.get("danger")?.as_f64())
            .unwrap_or(1.0)
            .max(1.0);
        let qi = cq.and_then(|c| c.get("qi")).map(data_val_to_json);
        let cycle_val = hs.extra.get("cycle").map(data_val_to_json);
        let (temp_c, rain_mm) = derive_place_climate(gd, reg_cid, 0.0, &hs.extra);
        let place_type = kinds_cfg
            .and_then(|m| m.get(kind)?.get("type")?.as_str())
            .unwrap_or("son")
            .to_owned();
        let slot_prid = nearest_province_id(gd, tile, reg_cid);
        let mut place_id_str = String::new();
        if let Some(pl_id) = PlaceId::from_u32(db.alloc_id("places")) {
            place_id_str = format!("l{}", pl_id.get());
            db.upsert_place(
                pl_id,
                PlaceRecord {
                    id: place_id_str.clone(),
                    name: if hs.name.is_empty() {
                        hs.slot.clone()
                    } else {
                        hs.name.clone()
                    },
                    name_han: (!hs.name_han.is_empty()).then(|| hs.name_han.clone()),
                    place_type: Some(place_type),
                    kind: Some(kind.to_owned()),
                    region_id: Some(format!("r{reg_cid}")),
                    province_id: slot_prid.map(|pr| format!("v{}", pr.get())),
                    tile: Some(json!([tile[0], tile[1]])),
                    density: Some(density),
                    danger: Some(danger),
                    market: Some(false),
                    bounties: Some(false),
                    qi,
                    cycle: cycle_val,
                    temp_c: Some(temp_c),
                    rain_mm: Some(rain_mm),
                    hidden: Some(true),
                    hidden_h: Some(json!(hs.hidden_h)),
                    hidden_slot_id: Some(Value::String(hs.slot.clone())),
                    slot: Some(Value::String(hs.slot.clone())),
                    owner_key: (!hs.owner.is_empty()).then(|| Value::String(hs.owner.clone())),
                    origin_event: (!hs.origin.is_empty()).then(|| Value::String(hs.origin.clone())),
                    lore: (!hs.lore.is_empty()).then(|| Value::String(hs.lore.clone())),
                    ..PlaceRecord::default()
                },
            );
            if let Some(rid) = sim_core::RegionId::from_u32(reg_cid)
                && let Some(r) = db.regions.get_mut(rid)
            {
                r.places.push(place_id_str.clone());
            }
            if let Some(prid) = slot_prid
                && let Some(pr) = db.provinces.get_mut(prid)
                && !pr.places.iter().any(|p| p == &place_id_str)
            {
                pr.places.push(place_id_str.clone());
            }
        }
        if kind == "blessed_land" {
            let tiles = hs
                .extra
                .get("tile_lists")
                .and_then(DataVal::as_list)
                .and_then(|l| l.get(pick));
            lands.push(BlessedLand {
                name: if hs.name.is_empty() {
                    hs.slot.clone()
                } else {
                    hs.name.clone()
                },
                tiles: parse_tile_list(tiles, tile),
                d_d: hs.extra.get("dD3").and_then(DataVal::as_f64).unwrap_or(0.0),
                element: hs
                    .extra
                    .get("element")
                    .and_then(DataVal::as_str)
                    .unwrap_or("")
                    .to_owned(),
                push: hs
                    .extra
                    .get("push")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.0),
                slot: hs.slot.clone(),
                active: false,
            });
        }
        world_ledger.insert(
            hs.slot.clone(),
            json!({
                "family": "slot",
                "slot": hs.slot,
                "kind": hs.kind,
                "tile": [tile[0], tile[1]],
                "candidate": pick,
                "origin": hs.origin,
                "name": hs.name,
                "name_han": hs.name_han,
                "lore": hs.lore,
                "place_id": place_id_str,
            }),
        );
        hidden.push(json!({
            "slot": hs.slot, "kind": hs.kind, "name": hs.name, "name_han": hs.name_han,
            "lore": hs.lore, "hidden_h": hs.hidden_h, "owner": hs.owner,
            "place_id": place_id_str, "tile": [tile[0], tile[1]], "candidate": pick,
            "regions": hs.regions, "candidates": hs.candidates, "discovered": false,
        }));
    }
    // Stamp `qi["layer3"]` onto every place covered by the 25 blessed lands (`world_builder.gd:790-810`).
    if !lands.is_empty() {
        let el_names = gd
            .world_generation
            .sections
            .get("continent")
            .and_then(|c| c.get("element_names"))
            .and_then(DataVal::as_map);
        let mut by_tile: OrdMap<[i32; 2], Vec<PlaceId>> = OrdMap::new();
        for (pid, pl) in db.places.iter() {
            if let Some(key) = tile_xy_value(pl.tile.as_ref()) {
                if let Some(v) = by_tile.get_mut(&key) {
                    v.push(pid);
                } else {
                    by_tile.insert(key, vec![pid]);
                }
            }
        }
        for land in &lands {
            let mut push_map = serde_json::Map::new();
            let el_key = el_names
                .and_then(|m| m.get(&land.element))
                .and_then(DataVal::as_str)
                .unwrap_or(match land.element.as_str() {
                    "Wood" => "moc",
                    "Fire" => "hoa",
                    "Earth" => "tho",
                    "Metal" => "kim",
                    "Water" => "thuy",
                    "Wind" => "phong",
                    "Thunder" => "loi",
                    "Darkness" | "Poison" => "am",
                    "Light" => "quang",
                    "Ice" => "bang",
                    _ => "",
                });
            if !el_key.is_empty() {
                push_map.insert(el_key.to_owned(), json!(land.push));
            }
            let entry = json!({
                "name": land.name,
                "dD": land.d_d,
                "push": Value::Object(push_map),
                "slot": land.slot,
                "active": land.active,
            });
            for tile_xy in &land.tiles {
                if let Some(pids) = by_tile.get(tile_xy) {
                    for &pid in pids {
                        if let Some(pl) = db.places.get_mut(pid) {
                            let mut qi = pl
                                .qi
                                .as_ref()
                                .and_then(Value::as_object)
                                .cloned()
                                .unwrap_or_default();
                            let mut l3 = qi
                                .get("layer3")
                                .and_then(Value::as_array)
                                .cloned()
                                .unwrap_or_default();
                            l3.push(entry.clone());
                            qi.insert("layer3".to_owned(), Value::Array(l3));
                            pl.qi = Some(Value::Object(qi));
                        }
                    }
                }
            }
        }
    }
    let ledgers = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    ledgers.insert("hidden_slots".to_owned(), Value::Array(hidden));

    let mut secrets: Vec<Value> = gd
        .world_history
        .tile_secrets
        .iter()
        .map(|(_, _, ts)| {
            let pick = slot_pick(seed, "tile_secret", &ts.slot, ts.candidates.len());
            let tile = ts.candidates.get(pick).copied().unwrap_or([0, 0]);
            world_ledger.insert(
                ts.slot.clone(),
                json!({
                    "family": "tile_secret",
                    "slot": ts.slot,
                    "kind": ts.kind,
                    "tile": [tile[0], tile[1]],
                    "candidate": pick,
                    "region": ts.region,
                    "name": ts.name,
                    "lore": ts.lore,
                }),
            );
            json!({
                "slot": ts.slot, "kind": ts.kind, "region": ts.region, "name": ts.name,
                "lore": ts.lore, "hidden_h": ts.hidden_h, "tile": [tile[0], tile[1]],
                "candidate": pick, "candidates": ts.candidates, "discovered": false,
            })
        })
        .collect();
    for (k, ts) in gd.world_history.legacy_tile_secrets.iter() {
        let pick = slot_pick(seed, "tile_secret", k, ts.candidates.len());
        let tile = ts.candidates.get(pick).copied().unwrap_or([0, 0]);
        world_ledger.insert(
            k.clone(),
            json!({
                "family": "tile_secret",
                "slot": k,
                "kind": ts.kind,
                "tile": [tile[0], tile[1]],
                "candidate": pick,
                "region": ts.region,
                "name": ts.name,
                "lore": ts.lore,
                "legacy": true,
            }),
        );
        secrets.push(json!({
            "slot": k, "kind": ts.kind, "region": ts.region, "name": ts.name,
            "lore": ts.lore, "hidden_h": ts.hidden_h, "tile": [tile[0], tile[1]],
            "candidate": pick, "candidates": ts.candidates, "legacy": true, "discovered": false,
        }));
    }
    ledgers.insert("tile_secrets".to_owned(), Value::Array(secrets));
    world_ledger
}

fn wire_master_disciple_tie(
    db: &mut WorldDb,
    disciple: PersonId,
    master: PersonId,
    abs_s: i64,
) -> bool {
    if disciple == master {
        return false;
    }
    if let Some(d) = db.people.get(disciple)
        && let Some(ex_s) = d.master_id.as_deref().filter(|s| !s.is_empty())
        && ex_s != master.to_string()
        && ex_s
            .parse::<PersonId>()
            .ok()
            .is_some_and(|ex| db.people.get(ex).is_some())
    {
        return false;
    }
    let was_new = db.tie_by_pair(disciple, master).is_none();
    let both_alive = db
        .people
        .get(master)
        .is_some_and(|p| p.alive && !p.is_beast)
        && db
            .people
            .get(disciple)
            .is_some_and(|p| p.alive && !p.is_beast);
    if both_alive {
        if !add_pinned_opts(db, master, disciple, "su_do", abs_s, true) {
            return false;
        }
    } else {
        // Preserve dead-actor authored `master_id` links (`RC505-P1-16`, 120/1,414 links).
        let (lo, hi) = if master.get() <= disciple.get() {
            (master, disciple)
        } else {
            (disciple, master)
        };
        let tid = match db.tie_by_pair(master, disciple) {
            Some(ex) => ex,
            None => {
                let Some(nid) = TieId::from_u32(db.alloc_id("ties")) else {
                    return false;
                };
                nid
            }
        };
        let mut rec = db.ties.get(tid).cloned().unwrap_or_else(|| TieRecord {
            id: tid.to_string(),
            a: lo.to_string(),
            b: hi.to_string(),
            ..TieRecord::default()
        });
        let mut pin = rec
            .pin
            .take()
            .and_then(|v| v.as_object().cloned())
            .unwrap_or_default();
        pin.insert("su_do".to_owned(), Value::String(master.to_string()));
        rec.pin = Some(Value::Object(pin));
        db.upsert_tie(tid, rec);
        if let Some(d) = db.people.get_mut(disciple) {
            d.master_id = Some(master.to_string());
        }
    }
    was_new
}

/// Hydrates all authored ties AND all 1,414 direct `hp.master` ties in exact v1 order
/// (`master` -> `pinned` -> `soft` desc by `s`) through canonical `sim_world::ties` writers.
pub(crate) fn hydrate_history_ties(
    gd: &GameData,
    db: &mut WorldDb,
    cast_key_to_id: &OrdMap<String, PersonId>,
) -> usize {
    let mut inserted = 0usize;
    let (start_year, spy) = start_year_and_spy(gd);
    let abs_s = start_year * spy;
    if db.world.w_clock.is_none() {
        init_world_clock(gd, db);
    }
    let cfg = TiesConfig::default();

    // Pass 1: direct `people[].master` ties (`world_builder.gd:445-449`).
    for (_, _, hp) in gd.world_history.people.iter() {
        let mk = hp.master.trim();
        if mk.is_empty() {
            continue;
        }
        if let (Some(&disciple), Some(&master)) = (
            cast_key_to_id.get(&hp.key),
            cast_key_to_id.get(&mk.to_owned()),
        ) && wire_master_disciple_tie(db, disciple, master, abs_s)
        {
            inserted += 1;
        }
    }

    let mut master_ties = Vec::new();
    let mut pinned = Vec::new();
    let mut soft = Vec::new();
    for ht in &gd.world_history.ties {
        match ht.kind.as_str() {
            "master" => master_ties.push(ht),
            "kin" | "ket_nghia" | "dao_lu" | "feud" => pinned.push(ht),
            "friend" | "rival" | "enmity" | "debt" => soft.push(ht),
            _ => {}
        }
    }
    soft.sort_by(|x, y| {
        y.s.cmp(&x.s)
            .then_with(|| x.a.cmp(&y.a))
            .then_with(|| x.b.cmp(&y.b))
    });

    // Pass 2: explicit `master` ties (`a = disciple`, `b = master`).
    for ht in master_ties {
        let (Some(&a), Some(&b)) = (cast_key_to_id.get(&ht.a), cast_key_to_id.get(&ht.b)) else {
            continue;
        };
        if wire_master_disciple_tie(db, a, b, abs_s) {
            inserted += 1;
        }
    }

    // Pass 3: pinned ties (`kin`, `ket_nghia`, `dao_lu`, `feud`).
    for ht in pinned {
        let (Some(&a), Some(&b)) = (cast_key_to_id.get(&ht.a), cast_key_to_id.get(&ht.b)) else {
            continue;
        };
        if a == b {
            continue;
        }
        let was_new = db.tie_by_pair(a, b).is_none();
        if ht.kind == "feud" {
            set_feud_at(db, a, b, false, 0, json!({"kind": "history"}), abs_s);
            if was_new && db.tie_by_pair(a, b).is_some() {
                inserted += 1;
            }
        } else if add_pinned_opts(db, a, b, &ht.kind, abs_s, true) {
            if ht.kind == "dao_lu" {
                if let Some(pa) = db.people.get_mut(a) {
                    pa.spouse_id = Some(b.to_string());
                    pa.marital_status = Some("married".to_owned());
                }
                if let Some(pb) = db.people.get_mut(b) {
                    pb.spouse_id = Some(a.to_string());
                    pb.marital_status = Some("married".to_owned());
                }
            }
            if was_new {
                inserted += 1;
            }
        }
    }

    // Pass 4: soft & debt ties sorted descending by `s`.
    for ht in soft {
        let (Some(&a), Some(&b)) = (cast_key_to_id.get(&ht.a), cast_key_to_id.get(&ht.b)) else {
            continue;
        };
        if a == b || ht.s <= 0 {
            continue;
        }
        let was_new = db.tie_by_pair(a, b).is_none();
        if ht.kind == "debt" {
            write_debt(
                &cfg,
                db,
                a,
                b,
                i64::from(ht.s),
                abs_s,
                json!({"kind": "history"}),
            );
        } else {
            write_soft(
                &cfg,
                db,
                &SoftWrite {
                    holder: a,
                    other: b,
                    kind: ht.kind.clone(),
                    delta_units: i64::from(ht.s),
                    season: abs_s,
                    outside_cap: false,
                    deed: true,
                    floor: false,
                    cause: json!({"kind": "history"}),
                },
            );
        }
        if was_new && db.tie_by_pair(a, b).is_some() {
            inserted += 1;
        }
    }
    inserted
}

pub(super) fn map_authored_rank(gd: &GameData, raw_rank: &str) -> Option<String> {
    let rk = raw_rank.trim();
    if rk.is_empty() {
        return None;
    }
    let m = gd
        .world_generation
        .sections
        .get("continent")
        .and_then(|c| c.get("authored_rank")?.get(rk)?.as_str());
    let s = m.unwrap_or(match rk {
        "founder" | "last_head" | "tong_chu" => "tong_chu",
        "elder" | "war_marshal" | "former_officer" | "khach_khanh" | "thai_thuong"
        | "retired_head" | "truong_lao" => "truong_lao",
        "chap_su" | "chan_truyen" | "noi_mon" => "noi_mon",
        _ => "ngoai_mon",
    });
    Some(s.to_owned())
}

pub(super) fn flatten_person_traits(hp: &HistoryPersonDef) -> Vec<Value> {
    let mut out = Vec::new();
    for (cat, val) in hp.traits.iter() {
        match val {
            DataVal::List(items) => {
                for item in items {
                    if let Some(s) = item.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                        out.push(Value::String(s.to_owned()));
                    } else if let Some(id) = item.get("id").and_then(DataVal::as_str) {
                        let tier = item.get("tier").and_then(DataVal::as_i64).unwrap_or(1);
                        out.push(json!({"id": id, "tier": tier, "category": cat}));
                    }
                }
            }
            DataVal::Str(s) if !s.trim().is_empty() => out.push(Value::String(s.trim().to_owned())),
            _ => {}
        }
    }
    out
}
