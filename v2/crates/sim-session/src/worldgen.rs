//! Deterministic full procedural Y1200 world generation (`>= 5,000` living cultivators).
//!
//! Builds the fixed continent directly from live [`GameData`] (`20` regions, `705` provinces,
//! `1,494` places, `50` sects, regional markets, authored cast + ordinary cultivators,
//! initial ties/families/relics, `NpcArcEngine` active arcs, dynamic era ledger, and a
//! zero-gap [`sim_state::MoneyLedger`]). Zero `rebuild_indices()` calls required: static
//! topology is inserted before people, items, and ties are attached via `WorldDb` setters.

use serde_json::{Map, Value, json};
use sim_core::{
    GodotPcg32, IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId, SimError,
    SimResult, TieId,
};
use sim_data::{
    GameData, ItemRecord, MarketRecord, PersonRecord, PlaceRecord, ProvinceRecord, RegionRecord,
    SectRecord, TieRecord,
};
use sim_state::{FrontendState, Holder, MarketKey, SessionState, WorldDb};

/// Starting calendar year matching `world_history.json:start_year`.
pub const WORLD_START_YEAR: i32 = 1200;
/// Target total living cultivators (including player when `!observer_start`).
pub const TARGET_LIVING_COUNT: usize = 5_050;
/// Initial active emergent NPC arcs seeded at Y1200.
pub const INITIAL_ACTIVE_ARCS: usize = 60;

const ELEMENTS: [&str; 5] = ["kim", "moc", "thuy", "hoa", "tho"];
const SURNAMES: [&str; 16] = [
    "Lâm", "Trần", "Lý", "Nguyễn", "Vương", "Trương", "Liễu", "Tô", "Diệp", "Tần", "Hàn", "Mạc",
    "Cố", "Lục", "Tống", "Bạch",
];
const GIVEN_A: [&str; 16] = [
    "Thanh", "Huyền", "Ngọc", "Vân", "Minh", "Lăng", "Tuyết", "Hỏa", "Phong", "Tinh", "Nguyệt",
    "Thiên", "Đạo", "Hạc", "Kiếm", "Linh",
];
const GIVEN_B: [&str; 16] = [
    "Tâm", "Trần", "Vũ", "Sơn", "Hải", "Uyên", "Dao", "Hành", "Dật", "Nhi", "Linh", "Phong",
    "Nhân", "Tùng", "Kỳ", "Minh",
];
const TRAITS_POOL: [&str; 10] = [
    "ambitious",
    "cautious",
    "reclusive",
    "wanderer",
    "greedy",
    "fierce",
    "scholarly",
    "loyal",
    "patient",
    "curious",
];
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
    /// Protagonist display name.
    pub player_name: String,
    /// Selected origin ID.
    pub origin_id: String,
    /// Selected spiritual root preset ID.
    pub root_id: String,
    /// True when starting directly in observer mode.
    pub observer_start: bool,
    /// Storyteller preset slug.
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
///
/// Falls back to [`sim_world::builder::bootstrap_world`] only when `gd` lacks topology data
/// (e.g., synthetic unit tests with [`GameData::empty`]).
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

    let mut db = WorldDb::new();
    let mut rng = GodotPcg32::from_seed(seed);

    // 1. Sects (50 authored templates from `world_history.json`).
    let sect_key_to_id = seed_sects(gd, &mut db);

    // 2. Regions (20 regions from `world_continent.json`).
    let (region_ids, region_holder_sect) = seed_regions(gd, &mut db, &sect_key_to_id);

    // 3. Places (1,494 places) & Provinces (705 provinces) with full cross-links.
    let (all_place_ids, market_places_by_reg, places_by_reg) =
        seed_places_and_provinces(gd, &mut db, &sect_key_to_id);

    // Assign HQ places and held regions onto sects, plus regional markets.
    let market_sect_ids = wire_sect_hqs_and_markets(
        &mut db,
        &region_ids,
        &region_holder_sect,
        &market_places_by_reg,
        &places_by_reg,
    );

    // 4. Cast + ordinary cultivators (`>= 5,000` living, realistic realm pyramid).
    let (sect_members, all_living_npcs, ht_ids, na_ids) =
        seed_population(&mut db, &mut rng, &sect_key_to_id, &all_place_ids, opts);

    // Sync sect `members` & `leader_id`.
    for (sid, members) in sect_members.iter() {
        if let Some(sect) = db.sects.get_mut(*sid) {
            sect.members = members.iter().map(|p| p.to_string()).collect();
            if sect.leader_id.is_none() {
                sect.leader_id = members.first().map(|p| p.to_string());
            }
        }
    }

    // 5. Named relics & starter gear.
    seed_named_relics(&mut db, &ht_ids, &na_ids, &all_living_npcs);

    // 6. Initial ties (dao_lu, su_do, kin, ket_nghia, friend, rival) — zero exclusion conflicts.
    seed_initial_ties(&mut db, &mut rng, &sect_members, &all_living_npcs);

    // 7. Protagonist (unless observer start).
    let player_id = if opts.observer_start {
        None
    } else {
        spawn_player(&mut db, opts, &all_place_ids)
    };

    // 8. Dynamic ages ledger, initial emergent arcs, and initial war tension.
    seed_world_ledgers_and_arcs(&mut db, &mut rng, &all_living_npcs, &market_sect_ids, seed);

    // 9. Begin season snapshot and assert zero-gap MoneyLedger + clean WorldDb indices.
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

    let session = SessionState {
        version: 3,
        seed: seed.to_string(),
        rng_seed: seed.to_string(),
        rng_state: rng.state().to_string(),
        year: i64::from(WORLD_START_YEAR),
        season: 0,
        player_id: player_id.map(|p| p.to_string()).unwrap_or_default(),
        playthrough_mode: if opts.observer_start {
            "observer".to_owned()
        } else {
            "mortal".to_owned()
        },
        playthrough_id: format!("pt_{seed}"),
        playthrough_status: "active".to_owned(),
        tribulation_enabled: true,
        frontend: FrontendState::default(),
        ..SessionState::default()
    };

    Ok((session, db))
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
    let player_id = db
        .ledger
        .player_id()
        .map(|p| p.to_string())
        .unwrap_or_default();
    let session = SessionState {
        version: 3,
        seed: seed.to_string(),
        rng_seed: seed.to_string(),
        rng_state: rng.state().to_string(),
        year: i64::from(WORLD_START_YEAR),
        season: 0,
        player_id,
        playthrough_mode: if opts.observer_start {
            "observer".to_owned()
        } else {
            "mortal".to_owned()
        },
        playthrough_status: "active".to_owned(),
        tribulation_enabled: true,
        frontend: FrontendState::default(),
        ..SessionState::default()
    };
    Ok((session, db))
}

fn seed_sects(gd: &GameData, db: &mut WorldDb) -> OrdMap<String, SectId> {
    let mut key_to_id = OrdMap::new();
    for (_, _, st) in gd.sects.iter() {
        let raw_id = db.alloc_id("sects");
        let Some(sid) = SectId::from_u32(raw_id) else {
            continue;
        };
        let is_great = st.kind == "great";
        let treasury = st
            .initial_treasury
            .max(if is_great { 60_000.0 } else { 25_000.0 });
        let lv_base = if is_great { 6 } else { 3 };
        let capacity = if is_great { 340.0 } else { 110.0 };
        let rec = SectRecord {
            id: sid.to_string(),
            key: st.key.clone(),
            name: st.name.clone(),
            kind: Some(st.kind.clone()),
            status: Some("active".to_owned()),
            state: Some("active".to_owned()),
            alignment: Some(if st.alignment.is_empty() {
                "trung".to_owned()
            } else {
                st.alignment.clone()
            }),
            specialty: (!st.specialty.is_empty()).then(|| st.specialty.clone()),
            leans: st.leans.clone(),
            lineage_elements: st.leans.clone(),
            founded_year: Some(i64::from(st.founded_year)),
            loyalty: Some(75.0),
            capacity: Some(capacity),
            levels: Some(json!({
                "holdings": lv_base,
                "institutions": lv_base,
                "military": lv_base,
                "trade": lv_base,
            })),
            dials: Some(json!({
                "tax": 2,
                "expansion": 2,
                "openness": 2,
                "war_readiness": 2,
                "recruitment": 2,
            })),
            attitude: Some(Value::Object(Map::new())),
            relation: Some(Value::Object(Map::new())),
            ..SectRecord::default()
        };
        db.upsert_sect(sid, rec);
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
    let default_pi = json!({
        "herb": 1.0,
        "ore": 1.0,
        "beast": 1.0,
        "special": 1.0,
        "pill": 1.0,
        "talisman": 1.0,
        "artifact": 1.0,
    });
    for (_, _, rdef) in gd.regions.iter() {
        let Some(rid) = RegionId::from_u32(rdef.id.max(1)) else {
            continue;
        };
        let holder_sid = sect_key_to_id.get(&rdef.holder).copied();
        let rec = RegionRecord {
            id: format!("r{}", rid.get()),
            name: rdef.name.clone(),
            continent_id: Some(0),
            holder: holder_sid.map(|s| json!(s.to_string())),
            price_index: Some(default_pi.clone()),
            ..RegionRecord::default()
        };
        db.regions.insert_with_id(rid, rec);
        db.regions.set_next_id_floor(rid.get().saturating_add(1));
        reg_ids.push(rid);
        if let Some(sid) = holder_sid {
            holder_map.insert(rid, sid);
        }
    }
    (reg_ids, holder_map)
}

type SeededTopo = (
    Vec<PlaceId>,
    OrdMap<RegionId, Vec<PlaceId>>,
    OrdMap<RegionId, Vec<PlaceId>>,
);

fn seed_places_and_provinces(
    gd: &GameData,
    db: &mut WorldDb,
    sect_key_to_id: &OrdMap<String, SectId>,
) -> SeededTopo {
    // Map seat_place -> province_id first, and group provinces by region.
    let mut seat_to_prov: OrdMap<u32, ProvinceId> = OrdMap::new();
    let mut provs_by_reg: OrdMap<u32, Vec<ProvinceId>> = OrdMap::new();
    let mut prov_records: Vec<(ProvinceId, ProvinceRecord, u32)> =
        Vec::with_capacity(gd.provinces.len());

    for (_, _, pdef) in gd.provinces.iter() {
        let Some(prid) = ProvinceId::from_u32(pdef.id.max(1)) else {
            continue;
        };
        if let Some(sp) = pdef.seat_place {
            seat_to_prov.insert(sp, prid);
        }
        if let Some(list) = provs_by_reg.get_mut(&pdef.region_id) {
            list.push(prid);
        } else {
            provs_by_reg.insert(pdef.region_id, vec![prid]);
        }
        let reg_str = format!("r{}", pdef.region_id);
        let is_set = pdef.kind == "settlement";
        let prec = ProvinceRecord {
            id: format!("v{}", prid.get()),
            key: pdef.key.clone(),
            name: pdef.name.clone(),
            region_id: reg_str,
            kind: Some(pdef.kind.clone()),
            seat_kind: Some(pdef.seat_kind.clone()),
            seat_place: pdef.seat_place.map(|sp| format!("l{sp}")),
            population: Some(if is_set { 12.0 } else { 0.0 }),
            capacity: Some(if is_set { 24.0 } else { 0.0 }),
            infra: Some(140.0),
            access: Some(0.95),
            road_tiles: Some(if is_set { 4 } else { 1 }),
            river_tiles: Some(if is_set { 2 } else { 0 }),
            own_value: Some(json!({
                "linh_thao": if is_set { 4.0 } else { 8.0 },
                "huyen_thiet": if is_set { 2.0 } else { 5.0 },
            })),
            ..ProvinceRecord::default()
        };
        prov_records.push((prid, prec, pdef.region_id));
    }

    for (prid, prec, _) in prov_records {
        db.provinces.insert_with_id(prid, prec);
        db.provinces.set_next_id_floor(prid.get().saturating_add(1));
    }

    // Wire intra-region province neighbours as a connected chain so BFS propagates cleanly.
    for (_, plist) in provs_by_reg.iter() {
        for i in 0..plist.len() {
            let pid = plist[i];
            let mut neigh = Vec::with_capacity(2);
            if i > 0 {
                neigh.push(sim_data::records_world::ProvinceNeighbourEntry {
                    province: format!("v{}", plist[i - 1].get()),
                    border: 0,
                });
            }
            if i + 1 < plist.len() {
                neigh.push(sim_data::records_world::ProvinceNeighbourEntry {
                    province: format!("v{}", plist[i + 1].get()),
                    border: 0,
                });
            }
            if let Some(p) = db.provinces.get_mut(pid) {
                p.neighbours = neigh;
            }
        }
    }

    let mut all_place_ids = Vec::with_capacity(gd.places.len());
    let mut market_places_by_reg: OrdMap<RegionId, Vec<PlaceId>> = OrdMap::new();
    let mut places_by_reg: OrdMap<RegionId, Vec<PlaceId>> = OrdMap::new();
    let mut rr_cursor: OrdMap<u32, usize> = OrdMap::new();

    for (_, _, pldef) in gd.places.iter() {
        let Some(pl_id) = PlaceId::from_u32(pldef.id.max(1)) else {
            continue;
        };
        let prov_id_opt = seat_to_prov.get(&pldef.id).copied().or_else(|| {
            let plist = provs_by_reg.get(&pldef.region_id)?;
            if plist.is_empty() {
                return None;
            }
            let idx = rr_cursor.get(&pldef.region_id).copied().unwrap_or(0);
            rr_cursor.insert(pldef.region_id, idx.wrapping_add(1));
            Some(plist[idx % plist.len()])
        });
        let holder_s = sect_key_to_id
            .get(&pldef.holder)
            .map(|s| json!(s.to_string()));
        let territory_s = sect_key_to_id
            .get(&pldef.territory)
            .map(|s| json!(s.to_string()));
        let is_market = matches!(pldef.kind.as_str(), "great_seat" | "city" | "market");
        let site = if pldef.id.is_multiple_of(11) {
            Some(json!({
                "kind": "linh_thach",
                "resource": "linh_thach",
                "base_output": 240.0,
                "last_output": 240.0,
                "reserve": 5000.0,
                "reserve_max": 5000.0,
                "worked": true,
                "scar": 1.0,
            }))
        } else if pldef.id.is_multiple_of(7) {
            Some(json!({
                "kind": "ore",
                "resource": "huyen_thiet",
                "base_output": 18.0,
                "last_output": 18.0,
                "reserve": 1200.0,
                "reserve_max": 1200.0,
                "worked": true,
                "scar": 1.0,
            }))
        } else {
            None
        };
        let herb_site =
            pldef
                .id
                .is_multiple_of(9)
                .then(|| sim_data::records_world::HerbSiteRecord {
                    main_herb: Some("linh_thao".to_owned()),
                    base_output: 16.0,
                    last_output: 16.0,
                    reserve: 900.0,
                    reserve_max: 900.0,
                    ..sim_data::records_world::HerbSiteRecord::default()
                });
        let pl_str = format!("l{}", pl_id.get());
        let reg_str = format!("r{}", pldef.region_id);
        let density_v = f64::from(pldef.density).max(0.5);
        let rec = PlaceRecord {
            id: pl_str.clone(),
            name: pldef.name.clone(),
            kind: Some(pldef.kind.clone()),
            region_id: Some(reg_str.clone()),
            province_id: prov_id_opt.map(|pr| format!("v{}", pr.get())),
            tile: Some(json!([pldef.tile[0], pldef.tile[1]])),
            density: Some(density_v),
            danger: Some(f64::from(pldef.danger).max(0.1)),
            holder: holder_s,
            territory: territory_s,
            market: Some(is_market),
            qi: Some(json!({
                "land_density": density_v,
                "shares": {"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 20.0, "tho": 20.0},
            })),
            site,
            herb_site,
            ..PlaceRecord::default()
        };
        db.places.insert_with_id(pl_id, rec);
        db.places.set_next_id_floor(pl_id.get().saturating_add(1));
        all_place_ids.push(pl_id);

        if let Some(prid) = prov_id_opt
            && let Some(pr) = db.provinces.get_mut(prid)
        {
            pr.places.push(pl_str.clone());
        }
        if let Some(rid) = RegionId::from_u32(pldef.region_id.max(1)) {
            if let Some(r) = db.regions.get_mut(rid) {
                r.places.push(pl_str);
            }
            if let Some(list) = places_by_reg.get_mut(&rid) {
                list.push(pl_id);
            } else {
                places_by_reg.insert(rid, vec![pl_id]);
            }
            if is_market {
                if let Some(ml) = market_places_by_reg.get_mut(&rid) {
                    ml.push(pl_id);
                } else {
                    market_places_by_reg.insert(rid, vec![pl_id]);
                }
            }
        }
    }

    (all_place_ids, market_places_by_reg, places_by_reg)
}

fn wire_sect_hqs_and_markets(
    db: &mut WorldDb,
    region_ids: &[RegionId],
    region_holder_sect: &OrdMap<RegionId, SectId>,
    market_places_by_reg: &OrdMap<RegionId, Vec<PlaceId>>,
    places_by_reg: &OrdMap<RegionId, Vec<PlaceId>>,
) -> Vec<SectId> {
    let mut regions_by_sect: OrdMap<SectId, Vec<RegionId>> = OrdMap::new();
    for (&rid, &sid) in region_holder_sect.iter() {
        if let Some(list) = regions_by_sect.get_mut(&sid) {
            list.push(rid);
        } else {
            regions_by_sect.insert(sid, vec![rid]);
        }
    }

    let first_place = places_by_reg
        .iter()
        .find_map(|(_, ps)| ps.first().copied())
        .map(|p| format!("l{}", p.get()));
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    for (idx, sid) in sect_ids.into_iter().enumerate() {
        let fallback_rid = region_ids[idx % region_ids.len()];
        let held_regs = regions_by_sect
            .get(&sid)
            .cloned()
            .unwrap_or_else(|| vec![fallback_rid]);
        let primary_rid = held_regs[0];
        let hq = market_places_by_reg
            .get(&primary_rid)
            .and_then(|v| v.first().copied())
            .or_else(|| {
                places_by_reg
                    .get(&primary_rid)
                    .and_then(|v| v.first().copied())
            })
            .map(|p| format!("l{}", p.get()))
            .or_else(|| first_place.clone());
        if let Some(sect) = db.sects.get_mut(sid) {
            sect.region_id = Some(format!("r{}", primary_rid.get()));
            sect.regions = held_regs.iter().map(|r| format!("r{}", r.get())).collect();
            sect.hq_place_id = hq;
        }
    }

    // Create one market record per great sect holding >= 1 region.
    let mut market_sect_ids = Vec::new();
    for (&sid, held_regs) in regions_by_sect.iter() {
        let msid_s = sid.to_string();
        let mkey = format!("mk:{msid_s}");
        let mut classes = Map::new();
        for cid in MARKET_CLASSES {
            let kind = cid.trim_end_matches(|c: char| c.is_ascii_digit());
            classes.insert(
                cid.to_owned(),
                json!({
                    "kind": kind,
                    "p": 1.0,
                    "s": 240.0,
                    "bs": 120.0,
                    "d_scale": 1.0,
                    "d_last": 80.0,
                    "supply_last": 85.0,
                }),
            );
        }
        let mut fields = OrdMap::new();
        fields.insert("sect_id".to_owned(), Value::String(msid_s.clone()));
        fields.insert(
            "regions".to_owned(),
            Value::Array(
                held_regs
                    .iter()
                    .map(|r| json!(format!("r{}", r.get())))
                    .collect(),
            ),
        );
        fields.insert("classes".to_owned(), Value::Object(classes));
        fields.insert("fill".to_owned(), json!([1.0, 1.0, 1.0, 1.0, 1.0]));
        fields.insert("season".to_owned(), json!(0));
        fields.insert("turnover".to_owned(), json!(0.0));
        fields.insert("turnover_player".to_owned(), json!(0.0));
        fields.insert("pool_start_of_season".to_owned(), json!(45_000.0));
        db.markets
            .insert(mkey.clone(), MarketRecord { id: mkey, fields });
        db.ledger
            .seed_balance(&Holder::Pool(MarketKey(msid_s.clone())), 45_000.0);
        db.ledger
            .seed_balance(&Holder::Stash(MarketKey(msid_s)), 15_000.0);
        market_sect_ids.push(sid);
    }
    market_sect_ids
}

type PopTuple = (
    OrdMap<SectId, Vec<PersonId>>,
    Vec<PersonId>,
    Vec<PersonId>,
    Vec<PersonId>,
);

fn seed_population(
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    sect_key_to_id: &OrdMap<String, SectId>,
    all_place_ids: &[PlaceId],
    opts: &WorldGenOptions,
) -> PopTuple {
    let sect_ids: Vec<SectId> = sect_key_to_id.values().copied().collect();
    let total_npcs = if opts.observer_start {
        TARGET_LIVING_COUNT
    } else {
        TARGET_LIVING_COUNT - 1
    };

    // Exact realistic realm distribution (~3 HT, ~27 NA, ~215 KD, ~855 TC, rest LK).
    let n_ht = 3_usize;
    let n_na = 27_usize;
    let n_kd = 215_usize;
    let n_tc = 855_usize;

    let mut sect_members: OrdMap<SectId, Vec<PersonId>> = OrdMap::new();
    let mut all_npcs = Vec::with_capacity(total_npcs);
    let mut ht_ids = Vec::with_capacity(n_ht);
    let mut na_ids = Vec::with_capacity(n_na);

    for i in 0..total_npcs {
        let realm_idx: i64 = if i < n_ht {
            4
        } else if i < n_ht + n_na {
            3
        } else if i < n_ht + n_na + n_kd {
            2
        } else if i < n_ht + n_na + n_kd + n_tc {
            1
        } else {
            0
        };
        let is_sect_member = i < (n_ht + n_na + n_kd + n_tc) || (i % 100) < 74;
        let sid_opt = if is_sect_member && !sect_ids.is_empty() {
            Some(sect_ids[i % sect_ids.len()])
        } else {
            None
        };
        let rank = sid_opt.map(|sid| {
            let member_n = sect_members.get(&sid).map_or(0, Vec::len);
            if member_n == 0 {
                "tong_chu"
            } else if realm_idx >= 3 || member_n <= 4 {
                "truong_lao"
            } else if realm_idx >= 2 || member_n <= 12 {
                "chan_truyen"
            } else if member_n <= 30 {
                "noi_mon"
            } else {
                "ngoai_mon"
            }
        });

        let loc_str = sid_opt
            .and_then(|sid| db.sects.get(sid))
            .and_then(|s| {
                if rng.rand_bounded(10) < 7 {
                    s.hq_place_id.clone()
                } else {
                    None
                }
            })
            .or_else(|| {
                let pl = all_place_ids[rng.rand_bounded(all_place_ids.len() as u32) as usize];
                Some(format!("l{}", pl.get()))
            });

        let elem = ELEMENTS[(i + rng.rand_bounded(5) as usize) % 5];
        let elem2 = ELEMENTS[(i + 2) % 5];
        let surname = SURNAMES[(i * 7 + rng.rand_bounded(16) as usize) % SURNAMES.len()];
        let ga = GIVEN_A[(i * 3 + rng.rand_bounded(16) as usize) % GIVEN_A.len()];
        let gb = GIVEN_B[(i * 5 + rng.rand_bounded(16) as usize) % GIVEN_B.len()];
        let name = format!("{surname} {ga} {gb}");
        let is_cast = i < 400;
        let age = match realm_idx {
            4 => 350.0 + f64::from(rng.rand_bounded(700)),
            3 => 160.0 + f64::from(rng.rand_bounded(380)),
            2 => 60.0 + f64::from(rng.rand_bounded(220)),
            1 => 28.0 + f64::from(rng.rand_bounded(95)),
            _ => 16.0 + f64::from(rng.rand_bounded(48)),
        };
        let stage = i64::from(rng.rand_bounded(4));
        let purse = match realm_idx {
            4 => 80_000.0 + f64::from(rng.rand_bounded(40_000)),
            3 => 18_000.0 + f64::from(rng.rand_bounded(12_000)),
            2 => 3_500.0 + f64::from(rng.rand_bounded(2_500)),
            1 => 650.0 + f64::from(rng.rand_bounded(600)),
            _ => 120.0 + f64::from(rng.rand_bounded(180)),
        };

        let Some(pid) = PersonId::from_u32(db.alloc_id("people")) else {
            continue;
        };
        let mut els = Map::new();
        els.insert(elem.to_owned(), json!(60.0));
        if i % 3 == 0 {
            els.insert(elem2.to_owned(), json!(35.0));
        }
        let trait_a = TRAITS_POOL[rng.rand_bounded(TRAITS_POOL.len() as u32) as usize];
        let memories = if is_cast {
            vec![
                json!({"yr": WORLD_START_YEAR - 12, "s": 0, "kind": "entered_dao"}),
                json!({"yr": WORLD_START_YEAR - 5, "s": 2, "kind": "prestige_gain"}),
            ]
        } else {
            Vec::new()
        };
        let rec = PersonRecord {
            id: pid.to_string(),
            name,
            alive: true,
            is_player: false,
            gender: Some(if i % 2 == 0 { "M" } else { "F" }.to_owned()),
            age,
            born_year: Some(i64::from(WORLD_START_YEAR) - (age as i64)),
            realm_index: realm_idx,
            stage,
            level: realm_idx * 4 + stage + 1,
            level_peak: realm_idx * 4 + stage + 1,
            sect_id: sid_opt.map(|s| s.to_string()),
            sect_rank: rank.map(str::to_owned),
            location_id: loc_str.clone(),
            home_id: loc_str,
            cast_key: is_cast.then(|| format!("cast_{i:04}")),
            created_by: Some(if is_cast { "cast" } else { "worldgen" }.to_owned()),
            power: Some(15.0 * (1.0 + 4.0 * (realm_idx as f64) + 0.3 * (stage as f64))),
            vitality: 1.0,
            linh_can: Some(json!({"elements": els, "variants": {}, "road": {}})),
            thien_phu: Some(sim_data::records_entities::ThienPhuRecord {
                khi_van: 35.0 + f64::from(rng.rand_bounded(50)),
                nghi_luc: 35.0 + f64::from(rng.rand_bounded(50)),
                ..sim_data::records_entities::ThienPhuRecord::default()
            }),
            traits: vec![Value::String(trait_a.to_owned())],
            memories,
            abode_grade: Some((realm_idx + 1).min(5)),
            ..PersonRecord::default()
        };
        db.upsert_person(pid, rec);
        db.ledger.seed_balance(&Holder::Npc(pid), purse);

        if let Some(sid) = sid_opt {
            if let Some(list) = sect_members.get_mut(&sid) {
                list.push(pid);
            } else {
                sect_members.insert(sid, vec![pid]);
            }
        }
        if realm_idx == 4 {
            ht_ids.push(pid);
        } else if realm_idx == 3 {
            na_ids.push(pid);
        }
        all_npcs.push(pid);
    }

    (sect_members, all_npcs, ht_ids, na_ids)
}

fn seed_named_relics(
    db: &mut WorldDb,
    ht_ids: &[PersonId],
    na_ids: &[PersonId],
    all_npcs: &[PersonId],
) {
    let mut holders: Vec<PersonId> = Vec::with_capacity(34);
    holders.extend_from_slice(ht_ids);
    holders.extend_from_slice(na_ids);
    for &pid in all_npcs {
        if holders.len() >= 34 {
            break;
        }
        if !holders.contains(&pid) {
            holders.push(pid);
        }
    }
    for (idx, owner_pid) in holders.into_iter().take(34).enumerate() {
        let Some(iid) = ItemId::from_u32(db.alloc_id("items")) else {
            continue;
        };
        let rec = ItemRecord {
            id: iid.to_string(),
            owner_id: Some(owner_pid.to_string()),
            kind: Some("artifact".to_owned()),
            name: Some(format!("Ancient Relic #{}", idx + 1)),
            named: Some(format!("relic_{:02}", idx + 1)),
            unique: Some(true),
            tier: Some(3),
            grade: Some(4),
            value: Some(5_000.0 + (idx as f64) * 250.0),
            v_q0: Some(5_000.0 + (idx as f64) * 250.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        };
        db.upsert_item(iid, rec);
    }
}

fn seed_initial_ties(
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    sect_members: &OrdMap<SectId, Vec<PersonId>>,
    all_npcs: &[PersonId],
) {
    let mut add_pin = |a: PersonId, b: PersonId, kind: &str| {
        if a == b || db.tie_by_pair(a, b).is_some() {
            return;
        }
        let Some(tid) = TieId::from_u32(db.alloc_id("ties")) else {
            return;
        };
        let (lo, hi) = if a.get() <= b.get() { (a, b) } else { (b, a) };
        let val = if kind == "su_do" {
            Value::String(a.to_string())
        } else {
            Value::Bool(true)
        };
        let mut pin = Map::new();
        pin.insert(kind.to_owned(), val);
        db.upsert_tie(
            tid,
            TieRecord {
                id: tid.to_string(),
                a: lo.to_string(),
                b: hi.to_string(),
                pin: Some(Value::Object(pin)),
                ..TieRecord::default()
            },
        );
        if kind == "su_do"
            && let Some(disc) = db.people.get_mut(b)
        {
            disc.master_id = Some(a.to_string());
        } else if kind == "dao_lu" {
            let (as_, bs) = (a.to_string(), b.to_string());
            if let Some(pa) = db.people.get_mut(a) {
                pa.spouse_id = Some(bs);
                pa.marital_status = Some("married".to_owned());
            }
            if let Some(pb) = db.people.get_mut(b) {
                pb.spouse_id = Some(as_);
                pb.marital_status = Some("married".to_owned());
            }
        }
    };

    // Master-disciple chains inside each sect (disjoint pairs -> zero pin conflicts).
    for (_, members) in sect_members.iter() {
        if members.len() >= 4 {
            add_pin(members[0], members[1], "su_do");
            add_pin(members[0], members[2], "su_do");
            add_pin(members[1], members[3], "su_do");
        }
        if members.len() >= 7 {
            add_pin(members[4], members[5], "dao_lu");
            add_pin(members[5], members[6], "ket_nghia");
        }
    }

    // Extra soft friend/rival ties across high-tier cast.
    let cap = all_npcs.len().min(300);
    for i in 0..80 {
        let a = all_npcs[i % cap];
        let b = all_npcs[(i * 7 + 13) % cap];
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
        db.upsert_tie(
            tid,
            TieRecord {
                id: tid.to_string(),
                a: lo.to_string(),
                b: hi.to_string(),
                soft: Some(json!({
                    "kind": kind,
                    "s": 3500,
                    "set": i64::from(WORLD_START_YEAR) * 4,
                    "cause": {"kind": "worldgen"},
                })),
                ..TieRecord::default()
            },
        );
    }
}

fn spawn_player(
    db: &mut WorldDb,
    opts: &WorldGenOptions,
    all_place_ids: &[PlaceId],
) -> Option<PersonId> {
    let pid = PersonId::from_u32(db.alloc_id("people"))?;
    let start_place = all_place_ids.first().map(|p| format!("l{}", p.get()));
    let mut els = Map::new();
    match opts.root_id.as_str() {
        "kim" | "moc" | "thuy" | "hoa" | "tho" => {
            els.insert(opts.root_id.clone(), json!(70.0));
        }
        _ => {
            els.insert("moc".to_owned(), json!(55.0));
            els.insert("thuy".to_owned(), json!(50.0));
        }
    }
    let rec = PersonRecord {
        id: pid.to_string(),
        name: if opts.player_name.trim().is_empty() {
            "Wanderer".to_owned()
        } else {
            opts.player_name.trim().to_owned()
        },
        alive: true,
        is_player: true,
        age: 18.0,
        born_year: Some(i64::from(WORLD_START_YEAR) - 18),
        realm_index: 0,
        stage: 0,
        level: 1,
        level_peak: 1,
        location_id: start_place.clone(),
        home_id: start_place,
        created_by: Some("player".to_owned()),
        power: Some(15.0),
        vitality: 1.0,
        linh_can: Some(json!({"elements": els, "variants": {}, "road": {}})),
        thien_phu: Some(sim_data::records_entities::ThienPhuRecord {
            khi_van: 55.0,
            nghi_luc: 55.0,
            ..sim_data::records_entities::ThienPhuRecord::default()
        }),
        abode_grade: Some(1),
        ..PersonRecord::default()
    };
    db.upsert_person(pid, rec);
    db.ledger.set_player_id_raw(Some(pid));
    db.ledger.seed_balance(&Holder::Player, 200.0);
    db.ledger.seed_balance(&Holder::Npc(pid), 0.0);
    Some(pid)
}

fn seed_world_ledgers_and_arcs(
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    all_npcs: &[PersonId],
    market_sect_ids: &[SectId],
    seed: u64,
) {
    let mut ledgers = OrdMap::new();
    ledgers.insert(
        "active_era_id".to_owned(),
        Value::String("great_compact".to_owned()),
    );
    ledgers.insert(
        "active_era_start_year".to_owned(),
        Value::Number(i64::from(WORLD_START_YEAR).into()),
    );
    ledgers.insert("annual_accum".to_owned(), json!({"year": WORLD_START_YEAR}));
    ledgers.insert(
        "annual_series".to_owned(),
        json!({
            "years": [WORLD_START_YEAR],
            "resolution_years": [1],
            "deaths_viol": [0],
            "commons_min_cover": [2.1],
        }),
    );
    ledgers.insert("ruins".to_owned(), json!([]));
    ledgers.insert(
        "great_powers".to_owned(),
        json!({"streaks": {}, "hegemony_ratio": 1.0, "hegemon_id": ""}),
    );
    db.world.w_world_ledgers = Some(ledgers);

    // Seed INITIAL_ACTIVE_ARCS active emergent arcs matching oracle baseline (`bootstrap_active: 60`).
    let families = sim_story::agency::arcs::ARC_FAMILIES;
    let abs_s = i64::from(WORLD_START_YEAR) * 4;
    let mut arcs = Vec::with_capacity(INITIAL_ACTIVE_ARCS);
    let max_idx = all_npcs.len().min(600);
    if max_idx >= 4 {
        for i in 0..INITIAL_ACTIVE_ARCS {
            let a = all_npcs[(i * 2) % max_idx];
            let b = all_npcs[(i * 2 + 1) % max_idx];
            let fam = families[i % families.len()];
            arcs.push(json!({
                "id": format!("arc_init_{seed}_{i}"),
                "family": fam,
                "state": "SEEDED",
                "lead_a": a.to_string(),
                "lead_b": b.to_string(),
                "stage": 1,
                "stage_started_season": abs_s,
            }));
        }
    }
    let mut arc_map = OrdMap::new();
    arc_map.insert("arcs".to_owned(), Value::Array(arcs));
    db.world.w_npc_arcs = Some(arc_map);

    // Seed 2 initial active territorial wars between major sects for dynamic eras & power shifts.
    if market_sect_ids.len() >= 4 {
        let mut war_map = OrdMap::new();
        let a = market_sect_ids[0];
        let b = market_sect_ids[1];
        let c = market_sect_ids[2];
        let d = market_sect_ids[3];
        war_map.insert(
            "wars".to_owned(),
            json!([
                {
                    "a": a.to_string(),
                    "d": b.to_string(),
                    "goal": "conquest",
                    "warscore": rng.randi_range(-10, 10),
                    "goal_threshold": 60,
                    "started_year": WORLD_START_YEAR,
                    "started_season": 0,
                },
                {
                    "a": c.to_string(),
                    "d": d.to_string(),
                    "goal": "conquest",
                    "warscore": rng.randi_range(-10, 10),
                    "goal_threshold": 60,
                    "started_year": WORLD_START_YEAR,
                    "started_season": 0,
                },
            ]),
        );
        db.world.w_wars = Some(war_map);
    }
}
