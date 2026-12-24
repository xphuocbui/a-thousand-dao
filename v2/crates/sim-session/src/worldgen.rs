//! Deterministic full procedural Y1200 world generation (`>= 5,000` living cultivators).
//!
//! Hydrates the fixed continent directly from [`GameData`] (`world_history.json`,
//! `items_named.json`, `world_names.json`, `world_generation.json`, `world_place_lore.json`,
//! real `world_provinces.json` borders/terrain/qi/sites, and `great_projects.json`).

#[path = "worldgen_history.rs"]
mod worldgen_history;

use serde_json::{Map, Value, json};
use sim_core::{
    GodotPcg32, IdKey, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId, SimError,
    SimResult, TieId,
};
use sim_data::records_entities::ThienPhuRecord;
use sim_data::records_world::{
    HerbSiteRecord, PlaceLinkEntry, ProvinceNeighbourEntry, ProvincePassEntry,
};
use sim_data::{
    DataVal, GameData, MarketRecord, PersonRecord, PlaceRecord, ProvinceRecord, RegionRecord,
    SectRecord, TieRecord,
};
use sim_state::{FrontendState, Holder, MarketKey, SessionState, WorldDb};
use sim_world::economy::{data_val_to_json, init_economy_from_gd};
use sim_world::provinces::{great_projects::init_starting_projects, init_province_configs_from_gd};
use worldgen_history::{
    hydrate_authored_people_and_beasts, hydrate_history_events_and_secrets, hydrate_history_ties,
    pick_trait_id, pick_world_name, seed_real_named_relics,
};

/// Starting calendar year matching `world_history.json:start_year`.
pub const WORLD_START_YEAR: i32 = 1200;
/// Target total living cultivators (including player when `!observer_start`).
pub const TARGET_LIVING_COUNT: usize = 5_050;
/// Initial active emergent NPC arcs seeded at Y1200.
pub const INITIAL_ACTIVE_ARCS: usize = 60;

const ELEMENTS: [&str; 5] = ["kim", "moc", "thuy", "hoa", "tho"];
const MARKET_CLASSES: [&str; 7] = [
    "herb1",
    "ore1",
    "beast1",
    "special1",
    "pill1",
    "talisman1",
    "artifact1",
];

/// Configuration passed into [`generate_world`] for deterministic Y1200 world creation.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WorldGenOptions {
    pub player_name: String,
    pub origin_id: String,
    pub root_id: String,
    pub observer_start: bool,
    pub storyteller_preset: String,
}

impl Default for WorldGenOptions {
    fn default() -> Self {
        Self {
            player_name: "Wanderer".to_owned(),
            origin_id: "default".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "story".to_owned(),
        }
    }
}

/// Generates a deterministic starting `(SessionState, WorldDb)` pair from `gd`, `seed`, and `opts`.
pub fn generate_world(
    gd: &GameData,
    seed: u64,
    opts: &WorldGenOptions,
) -> SimResult<(SessionState, WorldDb)> {
    if gd.regions.is_empty()
        || gd.places.is_empty()
        || gd.provinces.is_empty()
        || gd.sects.is_empty()
    {
        return generate_minimal_fallback(seed, opts);
    }

    init_economy_from_gd(gd);
    init_province_configs_from_gd(gd);
    let mut db = WorldDb::new();
    let mut rng = GodotPcg32::from_seed(seed);

    let sect_key_to_id = seed_sects(gd, &mut db);
    let (region_ids, region_holder_sect) = seed_regions(gd, &mut db, &sect_key_to_id);
    let topo = seed_places_and_provinces(gd, &mut db, &sect_key_to_id);
    let market_sect_ids =
        wire_sect_hqs_and_markets(gd, &mut db, &region_ids, &region_holder_sect, &topo);
    let mut place_cid_to_str: OrdMap<u32, String> = OrdMap::new();
    for (&cid, &pid) in topo.place_cid_to_id.iter() {
        place_cid_to_str.insert(cid, format!("l{}", pid.get()));
    }
    let _ = init_starting_projects(gd, &mut db, &place_cid_to_str, &sect_key_to_id);

    let mut sect_members: OrdMap<SectId, Vec<PersonId>> = OrdMap::new();
    let hist = hydrate_authored_people_and_beasts(
        gd,
        &mut db,
        &mut rng,
        &sect_key_to_id,
        &topo.place_cid_to_id,
        &mut sect_members,
    );
    let mut all_living_npcs = hist.living_npcs;
    all_living_npcs.extend(fill_ordinary_population(
        gd,
        &mut db,
        &mut rng,
        &sect_key_to_id,
        &topo.all_place_ids,
        &mut sect_members,
        opts,
    ));
    for (sid, members) in sect_members.iter() {
        if let Some(sect) = db.sects.get_mut(*sid) {
            sect.members = members.iter().map(ToString::to_string).collect();
            if sect.leader_id.is_none() {
                sect.leader_id = members.first().map(ToString::to_string);
            }
        }
    }

    let mut fallback: Vec<PersonId> = [hist.ht_ids.as_slice(), hist.na_ids.as_slice()].concat();
    for &pid in &all_living_npcs {
        if fallback.len() >= 34 {
            break;
        }
        if !fallback.contains(&pid) {
            fallback.push(pid);
        }
    }
    let _ = seed_real_named_relics(
        gd,
        &mut db,
        &hist.cast_key_to_id,
        &sect_key_to_id,
        &topo.place_cid_to_id,
        &fallback,
    );
    let _ = hydrate_history_ties(gd, &mut db, &hist.cast_key_to_id);
    seed_extra_soft_ties(&mut db, &mut rng, &all_living_npcs);

    let player_id = (!opts.observer_start)
        .then(|| {
            spawn_player(
                gd,
                &mut db,
                &mut rng,
                opts,
                &topo.all_place_ids,
                &sect_key_to_id,
            )
        })
        .flatten();
    seed_world_ledgers_and_arcs(
        gd,
        &mut db,
        &mut rng,
        &all_living_npcs,
        &market_sect_ids,
        seed,
        &opts.storyteller_preset,
    );
    hydrate_history_events_and_secrets(
        gd,
        &mut db,
        &hist.cast_key_to_id,
        &sect_key_to_id,
        &topo.place_cid_to_id,
    );

    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);
    let gap = db.ledger_gap();
    if gap.abs() >= 1e-5 {
        return Err(SimError::Invariant {
            reason: format!("worldgen MoneyLedger gap out of bounds: {gap:.12e}"),
        });
    }
    db.audit()?;
    Ok((
        build_session(seed, rng.state(), player_id, opts.observer_start),
        db,
    ))
}

fn build_session(
    seed: u64,
    rng_state: u64,
    player_id: Option<PersonId>,
    observer: bool,
) -> SessionState {
    SessionState {
        version: 3,
        seed: seed.to_string(),
        rng_seed: seed.to_string(),
        rng_state: rng_state.to_string(),
        year: i64::from(WORLD_START_YEAR),
        season: 0,
        player_id: player_id.map_or_else(String::new, |p| p.to_string()),
        playthrough_mode: if observer { "observer" } else { "mortal" }.to_owned(),
        playthrough_id: format!("pt_{seed}"),
        playthrough_status: "active".to_owned(),
        tribulation_enabled: true,
        frontend: FrontendState::default(),
        ..SessionState::default()
    }
}

fn generate_minimal_fallback(
    seed: u64,
    opts: &WorldGenOptions,
) -> SimResult<(SessionState, WorldDb)> {
    let spec = sim_world::builder::WorldBootstrapSpec {
        seed,
        start_year: WORLD_START_YEAR,
        spawn_player: !opts.observer_start,
        ..sim_world::builder::WorldBootstrapSpec::default()
    };
    let (db, rng) = sim_world::builder::bootstrap_world(&spec)?;
    let pid = db.ledger.player_id();
    Ok((
        build_session(seed, rng.state(), pid, opts.observer_start),
        db,
    ))
}

fn f64_map_to_json(m: &OrdMap<String, f64>, skip_non_pos: bool) -> Option<Value> {
    let obj: Map<String, Value> = m
        .iter()
        .filter(|(_, v)| !skip_non_pos || **v > 0.0)
        .map(|(k, &v)| (k.clone(), json!(v)))
        .collect();
    (!obj.is_empty()).then_some(Value::Object(obj))
}

fn push_map_vec<K: Eq + std::hash::Hash, V>(map: &mut OrdMap<K, Vec<V>>, k: K, v: V) {
    if let Some(list) = map.get_mut(&k) {
        list.push(v);
    } else {
        map.insert(k, vec![v]);
    }
}

fn seed_sects(gd: &GameData, db: &mut WorldDb) -> OrdMap<String, SectId> {
    let mut key_to_id = OrdMap::new();
    for (_, _, st) in gd.sects.iter() {
        let Some(sid) = SectId::from_u32(db.alloc_id("sects")) else {
            continue;
        };
        let is_great = st.kind == "great";
        let treasury = st
            .initial_treasury
            .max(if is_great { 60_000.0 } else { 25_000.0 });
        let lv = if is_great { 6 } else { 3 };
        let levels = st
            .extra
            .get(&"levels".to_owned())
            .map(data_val_to_json)
            .unwrap_or_else(
                || json!({"holdings": lv, "institutions": lv, "military": lv, "trade": lv}),
            );
        let cap_mult = st
            .extra
            .get(&"capacity_mult".to_owned())
            .and_then(DataVal::as_f64)
            .unwrap_or(1.0)
            .max(0.1);
        let mut extras = OrdMap::new();
        for k in ["gloss", "archetype", "marriage_policy", "tier"] {
            if let Some(v) = st.extra.get(&k.to_owned()) {
                extras.insert(k.to_owned(), data_val_to_json(v));
            }
        }
        let align = if st.alignment.is_empty() {
            "trung"
        } else {
            &st.alignment
        };
        db.upsert_sect(
            sid,
            SectRecord {
                id: sid.to_string(),
                key: st.key.clone(),
                name: st.name.clone(),
                name_han: (!st.name_han.is_empty()).then(|| st.name_han.clone()),
                kind: Some(st.kind.clone()),
                status: Some("active".to_owned()),
                state: Some("active".to_owned()),
                alignment: Some(align.to_owned()),
                specialty: (!st.specialty.is_empty()).then(|| st.specialty.clone()),
                doctrine: st.extra.get(&"doctrine".to_owned()).map(data_val_to_json),
                leans: st.leans.clone(),
                lineage_elements: st.leans.clone(),
                founded_year: Some(i64::from(st.founded_year)),
                loyalty: st.extra.get(&"loyalty".to_owned()).and_then(DataVal::as_f64).or(Some(75.0)),
                capacity: Some((if is_great { 340.0 } else { 110.0 }) * cap_mult),
                levels: Some(levels),
                dials: Some(json!({"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2})),
                attitude: Some(Value::Object(Map::new())),
                relation: Some(Value::Object(Map::new())),
                extras,
                ..SectRecord::default()
            },
        );
        db.ledger.seed_balance(&Holder::Sect(sid), treasury);
        key_to_id.insert(st.key.clone(), sid);
    }
    key_to_id
}

fn seed_regions(
    gd: &GameData,
    db: &mut WorldDb,
    sect_key_to_id: &OrdMap<String, SectId>,
) -> (Vec<RegionId>, OrdMap<RegionId, SectId>) {
    let mut reg_ids = Vec::with_capacity(gd.regions.len());
    let mut holder_map = OrdMap::new();
    let pi = json!({"herb": 1.0, "ore": 1.0, "beast": 1.0, "special": 1.0, "pill": 1.0, "talisman": 1.0, "artifact": 1.0});
    for (_, _, rdef) in gd.regions.iter() {
        let Some(rid) = RegionId::from_u32(rdef.id.max(1)) else {
            continue;
        };
        let holder_sid = sect_key_to_id.get(&rdef.holder).copied();
        db.regions.insert_with_id(
            rid,
            RegionRecord {
                id: format!("r{}", rid.get()),
                name: rdef.name.clone(),
                name_han: (!rdef.name_han.is_empty()).then(|| rdef.name_han.clone()),
                gloss: (!rdef.gloss.is_empty()).then(|| rdef.gloss.clone()),
                continent_id: Some(i64::from(rdef.id)),
                holder: holder_sid.map(|s| json!(s.to_string())),
                price_index: Some(pi.clone()),
                ..RegionRecord::default()
            },
        );
        db.regions.set_next_id_floor(rid.get().saturating_add(1));
        reg_ids.push(rid);
        if let Some(sid) = holder_sid {
            holder_map.insert(rid, sid);
        }
    }
    (reg_ids, holder_map)
}

struct SeededTopo {
    all_place_ids: Vec<PlaceId>,
    place_cid_to_id: OrdMap<u32, PlaceId>,
    market_places_by_reg: OrdMap<RegionId, Vec<PlaceId>>,
    places_by_reg: OrdMap<RegionId, Vec<PlaceId>>,
}

fn dominant_element(qi_map: &OrdMap<String, f64>) -> &'static str {
    ELEMENTS
        .iter()
        .copied()
        .max_by(|a, b| {
            qi_map
                .get(&(*a).to_owned())
                .copied()
                .unwrap_or(0.0)
                .total_cmp(&qi_map.get(&(*b).to_owned()).copied().unwrap_or(0.0))
        })
        .unwrap_or("tho")
}

fn ore_for_element(gd: &GameData, elem: &str) -> String {
    gd.map_resources
        .config
        .get(&"ore_by_element".to_owned())
        .and_then(|m| m.get(elem))
        .and_then(|v| {
            v.as_str()
                .or_else(|| v.as_list().and_then(|l| l.first()?.as_str()))
        })
        .map_or_else(
            || {
                match elem {
                    "kim" => "tinh_thiet",
                    "moc" => "linh_moc_tam",
                    "thuy" => "han_ngoc",
                    "hoa" => "xich_dong",
                    _ => "huyen_hoang_thach",
                }
                .to_owned()
            },
            str::to_owned,
        )
}

fn seed_places_and_provinces(
    gd: &GameData,
    db: &mut WorldDb,
    sect_key_to_id: &OrdMap<String, SectId>,
) -> SeededTopo {
    let mut prov_key_to_id: OrdMap<String, ProvinceId> = OrdMap::new();
    let mut seat_to_prov: OrdMap<u32, ProvinceId> = OrdMap::new();
    let mut provs_by_reg: OrdMap<u32, Vec<ProvinceId>> = OrdMap::new();
    let mut prov_qi_by_id: OrdMap<ProvinceId, OrdMap<String, f64>> = OrdMap::new();

    for (_, _, pdef) in gd.provinces.iter() {
        let Some(prid) = ProvinceId::from_u32(pdef.id.max(1)) else {
            continue;
        };
        prov_key_to_id.insert(pdef.key.clone(), prid);
        if let Some(sp) = pdef.seat_place {
            seat_to_prov.insert(sp, prid);
        }
        push_map_vec(&mut provs_by_reg, pdef.region_id, prid);
        prov_qi_by_id.insert(prid, pdef.land_qi.clone());
    }

    for (_, _, pdef) in gd.provinces.iter() {
        let Some(prid) = ProvinceId::from_u32(pdef.id.max(1)) else {
            continue;
        };
        let neighbours: Vec<ProvinceNeighbourEntry> = pdef
            .neighbours
            .iter()
            .filter_map(|nb| {
                prov_key_to_id
                    .get(&nb.province)
                    .map(|nid| ProvinceNeighbourEntry {
                        province: format!("v{}", nid.get()),
                        border: i64::from(nb.border_tiles),
                    })
            })
            .collect();
        let pass_to: Vec<ProvincePassEntry> = pdef
            .passes_to
            .iter()
            .filter_map(|ps| {
                prov_key_to_id
                    .get(&ps.province)
                    .map(|nid| ProvincePassEntry {
                        province: format!("v{}", nid.get()),
                        share: ps.share,
                    })
            })
            .collect();
        let mut blds = Map::new();
        for b in &pdef.stats.buildings {
            blds.insert(
                b.kind.clone(),
                json!({"kind": b.kind, "name": b.name, "level": b.level, "ruined": false, "unpaid": 0}),
            );
        }
        let pop = if pdef.stats.population > 0.0 {
            pdef.stats.population
        } else if pdef.kind == "settlement" {
            10.0
        } else {
            0.0
        };
        let cap = if pdef.stats.capacity > 0.0 {
            pdef.stats.capacity
        } else {
            pop * 1.2
        };
        let mut extras = OrdMap::new();
        if !pdef.lore.is_empty() {
            extras.insert("lore".to_owned(), Value::String(pdef.lore.clone()));
        }
        if let Some(lm) = f64_map_to_json(&pdef.land, false) {
            extras.insert("land".to_owned(), lm);
        }
        if let Some(qm) = f64_map_to_json(&pdef.land_qi, false) {
            extras.insert("land_qi".to_owned(), qm);
        }
        db.provinces.insert_with_id(
            prid,
            ProvinceRecord {
                id: format!("v{}", prid.get()),
                key: pdef.key.clone(),
                name: pdef.name.clone(),
                region_id: format!("r{}", pdef.region_id),
                kind: Some(pdef.kind.clone()),
                seat_kind: Some(pdef.seat_kind.clone()),
                seat_place: pdef.seat_place.map(|sp| format!("l{sp}")),
                neighbours,
                pass_to,
                population: Some(pop),
                capacity: Some(cap),
                infra: Some(pdef.stats.infrastructure.max(100.0)),
                infra_old: Some(pdef.stats.infra_old.max(0.0)),
                access: Some(pdef.stats.access.clamp(0.1, 1.0)),
                coast: Some(Value::Bool(pdef.coast)),
                river_tiles: Some(i64::from(pdef.river_tiles)),
                road_tiles: Some(i64::from(pdef.road_tiles)),
                slots: Some(json!(pdef.stats.slots)),
                buildings: (!blds.is_empty()).then_some(Value::Object(blds)),
                main_good: (!pdef.stats.main_good.is_empty())
                    .then(|| Value::String(pdef.stats.main_good.clone())),
                secondary_goods: (!pdef.stats.secondary_goods.is_empty())
                    .then(|| pdef.stats.secondary_goods.clone()),
                own_value: f64_map_to_json(&pdef.stats.own_output, true),
                production_value: f64_map_to_json(&pdef.stats.production, true),
                p0: Some(json!({"population": pop})),
                extras,
                ..ProvinceRecord::default()
            },
        );
        db.provinces.set_next_id_floor(prid.get().saturating_add(1));
    }

    let mut topo = SeededTopo {
        all_place_ids: Vec::with_capacity(gd.places.len()),
        place_cid_to_id: OrdMap::new(),
        market_places_by_reg: OrdMap::new(),
        places_by_reg: OrdMap::new(),
    };
    let mut rr_cursor: OrdMap<u32, usize> = OrdMap::new();
    for (_, _, pldef) in gd.places.iter() {
        let Some(pl_id) = PlaceId::from_u32(pldef.id.max(1)) else {
            continue;
        };
        let prov_id_opt = seat_to_prov.get(&pldef.id).copied().or_else(|| {
            let plist = provs_by_reg.get(&pldef.region_id)?;
            let idx = rr_cursor.get(&pldef.region_id).copied().unwrap_or(0);
            rr_cursor.insert(pldef.region_id, idx.wrapping_add(1));
            plist.get(idx % plist.len()).copied()
        });
        let qi_src = prov_id_opt.and_then(|prid| prov_qi_by_id.get(&prid));
        let mut shares = Map::new();
        for el in ELEMENTS {
            shares.insert(
                el.to_owned(),
                json!(
                    qi_src
                        .and_then(|m| m.get(&el.to_owned()).copied())
                        .unwrap_or(20.0)
                ),
            );
        }
        let dom_el = qi_src.map_or("tho", dominant_element);
        let density_v = f64::from(pldef.density).max(0.5);
        let is_market = matches!(pldef.kind.as_str(), "great_seat" | "city" | "market");
        let (site, herb_site) = derive_real_sites(gd, pldef.kind.as_str(), dom_el, density_v);
        let mut extras = OrdMap::new();
        let lore_val = gd.place_lore.get(&pldef.id.to_string()).and_then(|l| {
            if !l.look.is_empty() {
                extras.insert("look".to_owned(), Value::String(l.look.clone()));
            }
            if !l.history.is_empty() {
                extras.insert("history".to_owned(), Value::String(l.history.clone()));
            }
            if l.special {
                extras.insert("special".to_owned(), Value::Bool(true));
            }
            (!l.lore.is_empty()).then(|| Value::String(l.lore.clone()))
        });
        let pl_str = format!("l{}", pl_id.get());
        db.places.insert_with_id(
            pl_id,
            PlaceRecord {
                id: pl_str.clone(),
                name: pldef.name.clone(),
                gloss: (!pldef.gloss.is_empty()).then(|| pldef.gloss.clone()),
                former_name: (!pldef.former_name.is_empty()).then(|| pldef.former_name.clone()),
                kind: Some(pldef.kind.clone()),
                region_id: Some(format!("r{}", pldef.region_id)),
                province_id: prov_id_opt.map(|pr| format!("v{}", pr.get())),
                continent_id: Some(i64::from(pldef.id)),
                tile: Some(json!([pldef.tile[0], pldef.tile[1]])),
                density: Some(density_v),
                danger: Some(f64::from(pldef.danger).max(0.1)),
                livability: Some(f64::from(pldef.livability)),
                river: Some(Value::Bool(pldef.river)),
                coast: Some(Value::Bool(pldef.coast)),
                port: Some(Value::Bool(pldef.port)),
                holder: sect_key_to_id
                    .get(&pldef.holder)
                    .map(|s| json!(s.to_string())),
                territory: sect_key_to_id
                    .get(&pldef.territory)
                    .map(|s| json!(s.to_string())),
                hall_of: (!pldef.hall_of.is_empty()).then(|| json!(pldef.hall_of)),
                market: Some(is_market),
                bounties: Some(is_market || pldef.kind == "town"),
                array: pldef
                    .array
                    .then(|| json!({"teleport": true, "density_bonus": 0.25})),
                qi: Some(json!({"land_density": density_v, "shares": Value::Object(shares)})),
                site,
                herb_site,
                lore: lore_val,
                extras,
                ..PlaceRecord::default()
            },
        );
        db.places.set_next_id_floor(pl_id.get().saturating_add(1));
        topo.all_place_ids.push(pl_id);
        topo.place_cid_to_id.insert(pldef.id, pl_id);
        if let Some(prid) = prov_id_opt
            && let Some(pr) = db.provinces.get_mut(prid)
        {
            pr.places.push(pl_str.clone());
        }
        if let Some(rid) = RegionId::from_u32(pldef.region_id.max(1)) {
            if let Some(r) = db.regions.get_mut(rid) {
                r.places.push(pl_str);
            }
            push_map_vec(&mut topo.places_by_reg, rid, pl_id);
            if is_market {
                push_map_vec(&mut topo.market_places_by_reg, rid, pl_id);
            }
        }
    }

    wire_place_links_from_provinces(gd, db);
    topo
}

fn site_json(kind: &str, resource: &str, base: f64, res_max: f64) -> Value {
    json!({
        "kind": kind, "resource": resource, "base_output": base.round(),
        "last_output": base.round(), "reserve": res_max.round(), "reserve_max": res_max.round(),
        "worked": true, "scar": 1.0,
    })
}

fn derive_real_sites(
    gd: &GameData,
    kind: &str,
    dom_el: &str,
    density: f64,
) -> (Option<Value>, Option<HerbSiteRecord>) {
    let gs = density.clamp(0.6, 3.0);
    let site = match kind {
        "mine" => Some(("ore", ore_for_element(gd, dom_el), 14.0, 1_000.0)),
        "spirit_vein" => Some(("linh_thach", "linh_thach".to_owned(), 200.0, 4_500.0)),
        "beast_lair" => Some(("beast", "yeu_cot".to_owned(), 12.0, 800.0)),
        "hot_spring" | "lava_vent" | "lightning_wood" | "volcano" => {
            let res = if kind == "lightning_wood" {
                "loi_kich_moc"
            } else {
                "dia_hoa_tinh"
            };
            Some(("special", res.to_owned(), 8.0, 600.0))
        }
        _ => None,
    }
    .map(|(sk, res, b, rm)| site_json(sk, &res, b * gs, rm * gs));
    let herb_site =
        matches!(kind, "forest" | "peak" | "gorge" | "hot_spring" | "lake").then(|| {
            let h = gd
                .items_herbs
                .herbs
                .iter()
                .find(|(_, _, x)| x.element == dom_el)
                .map_or_else(|| "ngung_khi_thao".to_owned(), |(_, _, x)| x.id.clone());
            let base = (12.0 * gs).round();
            HerbSiteRecord {
                resource: "herb".to_owned(),
                kind: "herb".to_owned(),
                main_herb: Some(h),
                base_output: base,
                last_output: base,
                reserve: (800.0 * gs).round(),
                reserve_max: (800.0 * gs).round(),
                worked: true,
                ..HerbSiteRecord::default()
            }
        });
    (site, herb_site)
}

fn wire_place_links_from_provinces(gd: &GameData, db: &mut WorldDb) {
    let km_per_tile = gd.world_map_meta.km_per_tile.max(1.0);
    let road_speed = gd
        .travel_rules
        .speed
        .get(&"road".to_owned())
        .and_then(DataVal::as_f64)
        .unwrap_or(54.0)
        .max(1.0);
    let mut seat_of: OrdMap<String, (PlaceId, [i32; 2])> = OrdMap::new();
    for (_, pr) in db.provinces.iter() {
        if let Some(sp) = pr.seat_place.as_deref()
            && let Some(pid) = sim_state::parse_prefixed_id::<PlaceId>("l", sp)
            && let Some(arr) = db
                .places
                .get(pid)
                .and_then(|pl| pl.tile.as_ref()?.as_array())
        {
            let x = arr.first().and_then(Value::as_i64).unwrap_or(0) as i32;
            let y = arr.get(1).and_then(Value::as_i64).unwrap_or(0) as i32;
            seat_of.insert(pr.id.clone(), (pid, [x, y]));
        }
    }
    let mut edges = Vec::new();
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

fn wire_sect_hqs_and_markets(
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
        let held = regions_by_sect
            .get(&sid)
            .cloned()
            .unwrap_or_else(|| vec![region_ids[idx % region_ids.len()]]);
        let primary = held[0];
        let seat = db
            .sects
            .get(sid)
            .and_then(|s| gd.sects.get_by_key(&s.key))
            .and_then(|st| st.extra.get(&"seat".to_owned())?.as_i64())
            .and_then(|cid| u32::try_from(cid).ok())
            .and_then(|cid| topo.place_cid_to_id.get(&cid).copied())
            .or_else(|| topo.market_places_by_reg.get(&primary)?.first().copied())
            .or_else(|| topo.places_by_reg.get(&primary)?.first().copied())
            .map(|p| format!("l{}", p.get()))
            .or_else(|| first_pl.clone());
        if let Some(sect) = db.sects.get_mut(sid) {
            sect.region_id = Some(format!("r{}", primary.get()));
            sect.regions = held.iter().map(|r| format!("r{}", r.get())).collect();
            sect.hq_place_id = seat;
        }
    }
    let m_cfg = gd.economy.sections.get(&"money".to_owned());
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

fn realm_weight(gd: &GameData, slug: &str, fallback: f64) -> f64 {
    gd.world_generation
        .realm_distribution
        .iter()
        .find(|d| d.get("realm").and_then(DataVal::as_str) == Some(slug))
        .and_then(|d| d.get("weight"))
        .and_then(DataVal::as_f64)
        .unwrap_or(fallback)
}

fn fill_ordinary_population(
    gd: &GameData,
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    sect_key_to_id: &OrdMap<String, SectId>,
    all_place_ids: &[PlaceId],
    sect_members: &mut OrdMap<SectId, Vec<PersonId>>,
    opts: &WorldGenOptions,
) -> Vec<PersonId> {
    let target = TARGET_LIVING_COUNT.saturating_sub(usize::from(!opts.observer_start));
    let already = db.living().len();
    if already >= target {
        return Vec::new();
    }
    let sect_ids: Vec<SectId> = sect_key_to_id.values().copied().collect();
    let w_lk = realm_weight(gd, "luyen_khi", 3_882.0);
    let w_tc = realm_weight(gd, "truc_co", 844.0);
    let lk_share = w_lk / (w_lk + w_tc).max(1.0);
    let mut created = Vec::with_capacity(target - already);
    for i in 0..(target - already) {
        let Some(pid) = PersonId::from_u32(db.alloc_id("people")) else {
            continue;
        };
        let realm_idx = i64::from(f64::from(rng.randf()) >= lk_share);
        let sid_opt = (i % 100 < 74 && !sect_ids.is_empty()).then(|| sect_ids[i % sect_ids.len()]);
        let loc = sid_opt
            .and_then(|s| db.sects.get(s))
            .and_then(|s| {
                (rng.rand_bounded(10) < 7)
                    .then(|| s.hq_place_id.clone())
                    .flatten()
            })
            .or_else(|| {
                Some(format!(
                    "l{}",
                    all_place_ids[rng.rand_bounded(all_place_ids.len() as u32) as usize].get()
                ))
            });
        let is_f = i % 2 == 1;
        let age = if realm_idx == 1 {
            28.0 + f64::from(rng.rand_bounded(90))
        } else {
            16.0 + f64::from(rng.rand_bounded(46))
        };
        let stage = i64::from(rng.rand_bounded(4));
        let purse = if realm_idx == 1 {
            650.0 + f64::from(rng.rand_bounded(600))
        } else {
            100.0 + f64::from(rng.rand_bounded(180))
        };
        let el = ELEMENTS[(i + rng.rand_bounded(5) as usize) % 5];
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: pick_world_name(gd, rng, is_f, i),
                alive: true,
                gender: Some(if is_f { "female" } else { "male" }.to_owned()),
                age,
                born_year: Some(i64::from(WORLD_START_YEAR) - age as i64),
                realm_index: realm_idx,
                stage,
                level: realm_idx * 4 + stage + 1,
                level_peak: realm_idx * 4 + stage + 1,
                sect_id: sid_opt.map(|s| s.to_string()),
                sect_rank: sid_opt.map(|_| {
                    if realm_idx >= 1 {
                        "noi_mon"
                    } else {
                        "ngoai_mon"
                    }
                    .to_owned()
                }),
                location_id: loc.clone(),
                home_id: loc,
                created_by: Some("worldgen".to_owned()),
                power: Some(15.0 * (1.0 + 4.0 * realm_idx as f64 + 0.3 * stage as f64)),
                vitality: 1.0,
                linh_can: Some(json!({"elements": {el: 60.0}, "variants": {}, "road": {}})),
                thien_phu: Some(ThienPhuRecord {
                    khi_van: 35.0 + f64::from(rng.rand_bounded(50)),
                    nghi_luc: 35.0 + f64::from(rng.rand_bounded(50)),
                    ..ThienPhuRecord::default()
                }),
                traits: pick_trait_id(gd, rng)
                    .into_iter()
                    .map(Value::String)
                    .collect(),
                abode_grade: Some(1),
                ..PersonRecord::default()
            },
        );
        db.ledger.seed_balance(&Holder::Npc(pid), purse);
        if let Some(sid) = sid_opt {
            push_map_vec(sect_members, sid, pid);
        }
        created.push(pid);
    }
    created
}

fn seed_extra_soft_ties(db: &mut WorldDb, rng: &mut GodotPcg32, all_npcs: &[PersonId]) {
    let cap = all_npcs.len().min(300);
    if cap < 20 {
        return;
    }
    for i in 0..40 {
        let (a, b) = (all_npcs[i % cap], all_npcs[(i * 7 + 13) % cap]);
        if a == b || db.tie_by_pair(a, b).is_some() {
            continue;
        }
        let Some(tid) = TieId::from_u32(db.alloc_id("ties")) else {
            continue;
        };
        let (lo, hi) = if a.get() <= b.get() { (a, b) } else { (b, a) };
        let kind = if rng.rand_bounded(2) == 0 {
            "friend"
        } else {
            "rival"
        };
        db.upsert_tie(tid, TieRecord {
            id: tid.to_string(), a: lo.to_string(), b: hi.to_string(),
            soft: Some(json!({"kind": kind, "s": 3500, "set": i64::from(WORLD_START_YEAR) * 4, "cause": {"kind": "worldgen"}})),
            ..TieRecord::default()
        });
    }
}

fn parse_origin_cfg(
    gd: &GameData,
    origin_id: &str,
) -> (bool, f64, f64, Option<String>, Option<Value>) {
    let origin = gd
        .character_attributes
        .sections
        .get(&"origins".to_owned())
        .and_then(DataVal::as_list)
        .and_then(|l| {
            l.iter()
                .find(|o| o.get("id").and_then(DataVal::as_str) == Some(origin_id))
                .or_else(|| l.first())
        });
    let join = origin
        .and_then(|o| o.get("sect")?.as_bool())
        .unwrap_or(false)
        || origin_id == "tong_mon";
    let lt = origin
        .and_then(|o| o.get("linh_thach")?.as_f64())
        .unwrap_or(match origin_id {
            "gia_toc" => 120.0,
            "tong_mon" => 65.0,
            _ => 200.0,
        });
    let kv = origin
        .and_then(|o| o.get("khi_van_bonus")?.as_f64())
        .unwrap_or(0.0);
    let cp = origin
        .and_then(|o| o.get("cong_phap_tier")?.as_str())
        .map(str::to_owned);
    let plots = origin
        .and_then(|o| o.get("starting_herbs")?.as_list())
        .and_then(|herbs| {
            let mut out = Vec::new();
            for h in herbs {
                let hid = h
                    .get("herb")
                    .and_then(DataVal::as_str)
                    .unwrap_or("ngung_khi_thao");
                let age = h.get("age").and_then(DataVal::as_f64).unwrap_or(0.0);
                let qty = h
                    .get("qty")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(1)
                    .clamp(1, 6);
                let mat = gd
                    .items_herbs
                    .herbs
                    .get_by_key(hid)
                    .map_or(4.0, |hd| hd.mature_years * 4.0);
                for _ in 0..qty {
                    out.push(json!({"herb_id": hid, "age": age, "mature_age": mat}));
                }
            }
            (!out.is_empty()).then_some(Value::Array(out))
        });
    (join, lt, kv, cp, plots)
}

fn spawn_player(
    gd: &GameData,
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    opts: &WorldGenOptions,
    all_place_ids: &[PlaceId],
    sect_key_to_id: &OrdMap<String, SectId>,
) -> Option<PersonId> {
    let pid = PersonId::from_u32(db.alloc_id("people"))?;
    let (join_sect, start_lt, kv_bonus, cp_tier, herb_plots) =
        parse_origin_cfg(gd, &opts.origin_id);
    let fallback_pl = all_place_ids.first().map(|p| format!("l{}", p.get()));
    let (sect_id_opt, start_place) = if join_sect && !sect_key_to_id.is_empty() {
        let sid = sect_key_to_id
            .values()
            .nth(rng.rand_bounded(sect_key_to_id.len() as u32) as usize)
            .copied();
        (
            sid,
            sid.and_then(|s| db.sects.get(s)?.hq_place_id.clone())
                .or(fallback_pl),
        )
    } else {
        let town = db
            .places
            .iter()
            .find(|(_, pl)| matches!(pl.kind.as_deref(), Some("city" | "town" | "market")))
            .map(|(id, _)| format!("l{}", id.get()))
            .or(fallback_pl);
        (None, town)
    };
    let els = if ELEMENTS.contains(&opts.root_id.as_str()) {
        json!({opts.root_id.clone(): 70.0})
    } else {
        json!({"moc": 55.0, "thuy": 50.0})
    };
    let mut extras = OrdMap::new();
    extras.insert(
        "origin_id".to_owned(),
        Value::String(opts.origin_id.clone()),
    );
    extras.insert(
        "storyteller_preset".to_owned(),
        Value::String(opts.storyteller_preset.clone()),
    );
    if let Some(cp) = cp_tier {
        extras.insert("origin_cong_phap_tier".to_owned(), Value::String(cp));
    }
    if let Some(pl) = herb_plots {
        extras.insert("herb_plots".to_owned(), pl);
    }
    let name = if opts.player_name.trim().is_empty() {
        "Wanderer"
    } else {
        opts.player_name.trim()
    };
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: name.to_owned(),
            alive: true,
            is_player: true,
            age: 18.0,
            born_year: Some(i64::from(WORLD_START_YEAR) - 18),
            level: 1,
            level_peak: 1,
            sect_id: sect_id_opt.map(|s| s.to_string()),
            sect_rank: sect_id_opt.map(|_| "ngoai_mon".to_owned()),
            location_id: start_place.clone(),
            home_id: start_place,
            created_by: Some("player".to_owned()),
            power: Some(15.0),
            vitality: 1.0,
            linh_can: Some(json!({"elements": els, "variants": {}, "road": {}})),
            thien_phu: Some(ThienPhuRecord {
                khi_van: (55.0 + kv_bonus).clamp(10.0, 100.0),
                nghi_luc: 55.0,
                ..ThienPhuRecord::default()
            }),
            abode_grade: Some(1),
            extras,
            ..PersonRecord::default()
        },
    );
    if let Some(sid) = sect_id_opt
        && let Some(sect) = db.sects.get_mut(sid)
    {
        sect.members.push(pid.to_string());
    }
    db.ledger.set_player_id_raw(Some(pid));
    db.ledger.seed_balance(&Holder::Player, start_lt);
    db.ledger.seed_balance(&Holder::Npc(pid), 0.0);
    Some(pid)
}

fn seed_world_ledgers_and_arcs(
    gd: &GameData,
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    all_npcs: &[PersonId],
    market_sect_ids: &[SectId],
    seed: u64,
    storyteller_preset: &str,
) {
    let entries = [
        ("active_era_id", Value::String("great_compact".to_owned())),
        ("active_era_start_year", json!(WORLD_START_YEAR)),
        (
            "storyteller_preset",
            Value::String(storyteller_preset.to_owned()),
        ),
        ("annual_accum", json!({"year": WORLD_START_YEAR})),
        (
            "annual_series",
            json!({"years": [WORLD_START_YEAR], "resolution_years": [1], "deaths_viol": [0], "commons_min_cover": [2.1]}),
        ),
        ("ruins", json!([])),
        (
            "great_powers",
            json!({"streaks": {}, "hegemony_ratio": 1.0, "hegemon_id": ""}),
        ),
        (
            "w_meta",
            json!({
                "map_version": gd.w_meta.map_version,
                "provinces_version": gd.w_meta.provinces_version,
                "world_data_version": gd.w_meta.world_data_version,
                "world_history_data_version": gd.w_meta.world_history_data_version,
            }),
        ),
    ];
    let mut ledgers = OrdMap::new();
    for (k, v) in entries {
        ledgers.insert(k.to_owned(), v);
    }
    db.world.w_world_ledgers = Some(ledgers);

    let families = sim_story::agency::arcs::ARC_FAMILIES;
    let abs_s = i64::from(WORLD_START_YEAR) * 4;
    let max_idx = all_npcs.len().min(600);
    let arcs: Vec<Value> = if max_idx >= 4 {
        (0..INITIAL_ACTIVE_ARCS)
            .map(|i| json!({"id": format!("arc_init_{seed}_{i}"), "family": families[i % families.len()], "state": "SEEDED", "lead_a": all_npcs[(i * 2) % max_idx].to_string(), "lead_b": all_npcs[(i * 2 + 1) % max_idx].to_string(), "stage": 1, "stage_started_season": abs_s}))
            .collect()
    } else {
        Vec::new()
    };
    let mut arc_map = OrdMap::new();
    arc_map.insert("arcs".to_owned(), Value::Array(arcs));
    db.world.w_npc_arcs = Some(arc_map);

    if market_sect_ids.len() >= 4 {
        let mut war_map = OrdMap::new();
        let (a, b, c, d) = (
            market_sect_ids[0],
            market_sect_ids[1],
            market_sect_ids[2],
            market_sect_ids[3],
        );
        war_map.insert(
            "wars".to_owned(),
            json!([
                {"a": a.to_string(), "d": b.to_string(), "goal": "conquest", "warscore": rng.randi_range(-10, 10), "goal_threshold": 60, "started_year": WORLD_START_YEAR, "started_season": 0},
                {"a": c.to_string(), "d": d.to_string(), "goal": "conquest", "warscore": rng.randi_range(-10, 10), "goal_threshold": 60, "started_year": WORLD_START_YEAR, "started_season": 0},
            ]),
        );
        db.world.w_wars = Some(war_map);
    }
}
