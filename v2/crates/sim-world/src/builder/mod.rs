//! Deterministic world topology, sect, people, and cast bootstrap helpers.
//!
//! Usable by Lane `3C` for seeded worldgen and `step_replay` seeds `[11, 23]`.
//! Every currency balance is seeded strictly via [`sim_state::MoneyLedger`].

use serde_json::json;
use sim_core::{GodotPcg32, IdKey, PersonId, PlaceId, ProvinceId, RegionId, SectId, SimResult};
use sim_data::{PersonRecord, PlaceRecord, ProvinceRecord, RegionRecord, SectRecord};
use sim_state::{Holder, MarketKey, WorldDb};

/// Seeded bootstrap configuration for constructing a valid deterministic [`WorldDb`].
#[derive(Debug, Clone)]
pub struct WorldBootstrapSpec {
    pub seed: u64,
    pub start_year: i32,
    pub region_count: usize,
    pub provinces_per_region: usize,
    pub sects_per_region: usize,
    pub npcs_per_sect: usize,
    pub loose_npcs: usize,
    pub initial_sect_treasury: f64,
    pub initial_npc_purse: f64,
    pub spawn_player: bool,
}

impl Default for WorldBootstrapSpec {
    fn default() -> Self {
        Self {
            seed: 11,
            start_year: 1200,
            region_count: 2,
            provinces_per_region: 2,
            sects_per_region: 1,
            npcs_per_sect: 6,
            loose_npcs: 4,
            initial_sect_treasury: 10_000.0,
            initial_npc_purse: 200.0,
            spawn_player: true,
        }
    }
}

/// Bootstraps a self-consistent deterministic [`WorldDb`] + [`GodotPcg32`] stream.
pub fn bootstrap_world(spec: &WorldBootstrapSpec) -> SimResult<(WorldDb, GodotPcg32)> {
    let mut db = WorldDb::new();
    let mut rng = GodotPcg32::from_seed(spec.seed);

    let mut region_ids = Vec::new();
    for ri in 0..spec.region_count.max(1) {
        let Some(rid) = RegionId::from_u32(db.alloc_id("regions")) else {
            continue;
        };
        let rrec = RegionRecord {
            id: format!("r{}", rid.get()),
            name: format!("Region {}", rid.get()),
            continent_id: Some(0),
            ..RegionRecord::default()
        };
        db.regions.insert_with_id(rid, rrec);
        region_ids.push(rid);

        for pi in 0..spec.provinces_per_region.max(1) {
            let Some(prov_id) = ProvinceId::from_u32(db.alloc_id("provinces")) else {
                continue;
            };
            let Some(pl_id) = PlaceId::from_u32(db.alloc_id("places")) else {
                continue;
            };
            let pl_str = format!("l{}", pl_id.get());
            let prov_str = format!("v{}", prov_id.get());
            let reg_str = format!("r{}", rid.get());
            db.places.insert_with_id(
                pl_id,
                PlaceRecord {
                    id: pl_str.clone(),
                    name: format!("Place {ri}-{pi}"),
                    region_id: Some(reg_str.clone()),
                    province_id: Some(prov_str.clone()),
                    market: Some(pi == 0),
                    ..PlaceRecord::default()
                },
            );
            db.provinces.insert_with_id(
                prov_id,
                ProvinceRecord {
                    id: prov_str,
                    key: format!("prov_{ri}_{pi}"),
                    name: format!("Province {ri}-{pi}"),
                    region_id: reg_str.clone(),
                    seat_place: Some(pl_str.clone()),
                    places: vec![pl_str],
                    population: Some(1_000.0),
                    capacity: Some(2_000.0),
                    ..ProvinceRecord::default()
                },
            );
            if let Some(reg) = db.regions.get_mut(rid) {
                reg.places.push(format!("l{}", pl_id.get()));
            }
        }
    }

    let first_place = PlaceId::from_u32(1).map(|p| format!("l{}", p.get()));
    let elements = ["kim", "moc", "thuy", "hoa", "tho"];
    let mut sect_ids = Vec::new();
    for (ri, &rid) in region_ids.iter().enumerate() {
        let reg_str = format!("r{}", rid.get());
        for si in 0..spec.sects_per_region.max(1) {
            let Some(sid) = SectId::from_u32(db.alloc_id("sects")) else {
                continue;
            };
            let el = elements[(ri + si) % elements.len()];
            let hq = db
                .regions
                .get(rid)
                .and_then(|r| r.places.first().cloned())
                .or_else(|| first_place.clone());
            let srec = SectRecord {
                id: sid.to_string(),
                key: format!("sect_{}_{}", ri + 1, si + 1),
                name: format!("Sect {}-{}", ri + 1, si + 1),
                kind: Some("great".to_owned()),
                status: Some("active".to_owned()),
                state: Some("active".to_owned()),
                alignment: Some(if (ri + si) % 2 == 0 {
                    "chinh".to_owned()
                } else {
                    "trung".to_owned()
                }),
                region_id: Some(reg_str.clone()),
                regions: vec![reg_str.clone()],
                hq_place_id: hq,
                leans: vec![el.to_owned()],
                lineage_elements: vec![el.to_owned()],
                loyalty: Some(75.0),
                levels: Some(json!({
                    "holdings": 2,
                    "institutions": 2,
                    "military": 2,
                    "trade": 2,
                })),
                dials: Some(json!({
                    "tax": 2,
                    "expansion": 2,
                    "openness": 2,
                    "war_readiness": 2,
                    "recruitment": 2,
                })),
                ..SectRecord::default()
            };
            db.upsert_sect(sid, srec);
            if let Some(reg) = db.regions.get_mut(rid)
                && reg.holder.is_none()
            {
                reg.holder = Some(json!(sid.to_string()));
            }
            db.ledger
                .seed_balance(&Holder::Sect(sid), spec.initial_sect_treasury);
            db.ledger.seed_balance(
                &Holder::Pool(MarketKey(sid.to_string())),
                spec.initial_sect_treasury * 0.25,
            );
            sect_ids.push((sid, el));

            for mi in 0..spec.npcs_per_sect {
                let rank = match mi {
                    0 => "tong_chu",
                    1 => "truong_lao",
                    _ => "ngoai_mon",
                };
                let realm = match mi {
                    0 => 3,
                    1 => 2,
                    _ => i64::from(rng.rand_bounded(2)),
                };
                let age = 24.0 + f64::from(rng.rand_bounded(40));
                let hq_loc = db.sects.get(sid).and_then(|s| s.hq_place_id.clone());
                let pid = seed_person(
                    &mut db,
                    &SeedPerson {
                        name: format!("Disciple {}-{}", sid.get(), mi + 1),
                        age,
                        born_year: i64::from(spec.start_year) - age as i64,
                        realm_index: realm,
                        sect_id: Some(sid),
                        rank: Some(rank),
                        location: hq_loc,
                        element: el,
                        purse: spec.initial_npc_purse,
                        is_player: false,
                        cast_key: None,
                    },
                );
                if let Some(pid) = pid
                    && let Some(s) = db.sects.get_mut(sid)
                {
                    s.members.push(pid.to_string());
                    if mi == 0 {
                        s.leader_id = Some(pid.to_string());
                    }
                }
            }
        }
    }

    for li in 0..spec.loose_npcs {
        let el = elements[li % elements.len()];
        let _ = seed_person(
            &mut db,
            &SeedPerson {
                name: format!("Wanderer {}", li + 1),
                age: 20.0 + f64::from(rng.rand_bounded(30)),
                born_year: i64::from(spec.start_year) - 25,
                realm_index: 0,
                sect_id: None,
                rank: None,
                location: first_place.clone(),
                element: el,
                purse: spec.initial_npc_purse * 0.5,
                is_player: false,
                cast_key: None,
            },
        );
    }

    if spec.spawn_player {
        let player_el = sect_ids.first().map_or("moc", |&(_, e)| e);
        if let Some(player_id) = seed_person(
            &mut db,
            &SeedPerson {
                name: "Protagonist".to_owned(),
                age: 18.0,
                born_year: i64::from(spec.start_year) - 18,
                realm_index: 0,
                sect_id: None,
                rank: None,
                location: first_place,
                element: player_el,
                purse: spec.initial_npc_purse,
                is_player: true,
                cast_key: None,
            },
        ) {
            db.ledger.set_player_id_raw(Some(player_id));
            db.ledger
                .seed_balance(&Holder::Player, spec.initial_npc_purse);
            db.ledger.seed_balance(&Holder::Npc(player_id), 0.0);
        }
    }

    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);
    db.audit()?;
    Ok((db, rng))
}

/// Convenience bootstrap creating a 2-sect minimal world ready for sect/conquest/tie tests.
pub fn bootstrap_minimal_sect_world(seed: u64) -> SimResult<(WorldDb, GodotPcg32)> {
    bootstrap_world(&WorldBootstrapSpec {
        seed,
        region_count: 2,
        provinces_per_region: 1,
        sects_per_region: 1,
        npcs_per_sect: 4,
        loose_npcs: 2,
        spawn_player: true,
        ..WorldBootstrapSpec::default()
    })
}

/// Parameters for seeding one deterministic person with ledger purse.
#[derive(Debug, Clone)]
pub struct SeedPerson<'a> {
    pub name: String,
    pub age: f64,
    pub born_year: i64,
    pub realm_index: i64,
    pub sect_id: Option<SectId>,
    pub rank: Option<&'a str>,
    pub location: Option<String>,
    pub element: &'a str,
    pub purse: f64,
    pub is_player: bool,
    pub cast_key: Option<&'a str>,
}

/// Inserts a seeded person and records their starting purse in [`sim_state::MoneyLedger`].
pub fn seed_person(db: &mut WorldDb, spec: &SeedPerson<'_>) -> Option<PersonId> {
    let pid = PersonId::from_u32(db.alloc_id("people"))?;
    let mut els = serde_json::Map::new();
    els.insert(spec.element.to_owned(), json!(55.0));
    let rec = PersonRecord {
        id: pid.to_string(),
        name: spec.name.clone(),
        alive: true,
        is_player: spec.is_player,
        age: spec.age,
        born_year: Some(spec.born_year),
        realm_index: spec.realm_index,
        stage: 0,
        level: spec.realm_index * 4 + 1,
        level_peak: spec.realm_index * 4 + 1,
        sect_id: spec.sect_id.map(|s| s.to_string()),
        sect_rank: spec.rank.map(str::to_owned),
        location_id: spec.location.clone(),
        home_id: spec.location.clone(),
        cast_key: spec.cast_key.map(str::to_owned),
        power: Some(10.0 * (1.0 + 3.0 * (spec.realm_index as f64))),
        vitality: 1.0,
        linh_can: Some(json!({
            "elements": els,
            "variants": {},
            "road": {},
        })),
        thien_phu: Some(sim_data::records_entities::ThienPhuRecord {
            khi_van: 50.0,
            nghi_luc: 50.0,
            ..sim_data::records_entities::ThienPhuRecord::default()
        }),
        ..PersonRecord::default()
    };
    db.upsert_person(pid, rec);
    if !spec.is_player && spec.purse > 0.0 {
        db.ledger.seed_balance(&Holder::Npc(pid), spec.purse);
    }
    Some(pid)
}

/// Seeds a named cast member with an explicit `cast_key` and purse via [`seed_person`].
pub fn seed_cast_member(
    db: &mut WorldDb,
    name: &str,
    cast_key: &str,
    realm_index: i64,
    element: &str,
    purse: f64,
) -> Option<PersonId> {
    seed_person(
        db,
        &SeedPerson {
            name: name.to_owned(),
            age: 35.0,
            born_year: 1165,
            realm_index,
            sect_id: None,
            rank: None,
            location: None,
            element,
            purse,
            is_player: false,
            cast_key: Some(cast_key),
        },
    )
}
