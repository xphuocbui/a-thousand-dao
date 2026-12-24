//! Deterministic full procedural Y1200 world generation (`>= 5,000` living cultivators).
//!
//! Splits geography/sects/markets into [`worldgen_topo`] and authored history/relics into
//! [`worldgen_history`] so every `worldgen*.rs` module stays `<= 780` LOC.

#[path = "worldgen_history.rs"]
mod worldgen_history;
#[path = "worldgen_player.rs"]
mod worldgen_player;
#[path = "worldgen_relics.rs"]
mod worldgen_relics;
#[path = "worldgen_topo.rs"]
mod worldgen_topo;

use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, IdKey, OrdMap, PersonId, PlaceId, SectId, SimError, SimResult, TieId};
use sim_data::records_entities::ThienPhuRecord;
use sim_data::{DataVal, GameData, PersonRecord, TieRecord};
use sim_state::{FrontendState, Holder, SessionState, WorldDb};
use sim_world::economy::init_economy_from_gd;
use sim_world::provinces::{great_projects::init_starting_projects, init_province_configs_from_gd};
use worldgen_history::{
    hydrate_authored_people_and_beasts, hydrate_history_events_and_secrets, hydrate_history_ties,
    pick_trait_id, pick_world_name,
};
use worldgen_player::{PlayerSpawnArgs, spawn_player};
use worldgen_relics::seed_real_named_relics;
use worldgen_topo::{
    push_map_vec, seed_places_and_provinces, seed_regions, seed_sects, wire_sect_hqs_and_markets,
};

/// Starting calendar year matching `world_history.json:start_year`.
pub const WORLD_START_YEAR: i32 = 1200;
/// Target total living cultivators (including player when `!observer_start`).
pub const TARGET_LIVING_COUNT: usize = 5_050;

pub(super) const ELEMENTS: [&str; 5] = ["kim", "moc", "thuy", "hoa", "tho"];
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
            player_name: "Vô Danh".to_owned(),
            origin_id: "tan_tu".to_owned(),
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
    let root_els = resolve_root_elements(&opts.root_id)?;

    init_economy_from_gd(gd);
    init_province_configs_from_gd(gd);
    let mut db = WorldDb::new();
    let mut rng = GodotPcg32::from_seed(seed);

    let sect_key_to_id = seed_sects(gd, &mut db);
    let (region_ids, region_holder_sect) = seed_regions(gd, &mut db, &sect_key_to_id);
    let topo = seed_places_and_provinces(gd, &mut db, &sect_key_to_id);
    let _market_sect_ids =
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
            if sect.status.as_deref() == Some("fallen") {
                continue;
            }
            sect.members = members.iter().map(ToString::to_string).collect();
            if sect.leader_id.is_none() {
                sect.leader_id = members
                    .iter()
                    .copied()
                    .max_by_key(|&pid| {
                        db.people
                            .get(pid)
                            .map_or(0, |p| p.realm_index * 10 + p.stage)
                    })
                    .map(|p| p.to_string());
            }
        }
    }

    // Hydrate famous sites, hidden slots, tile secrets, and authored events BEFORE placing lost relics.
    hydrate_history_events_and_secrets(
        gd,
        &mut db,
        &hist.cast_key_to_id,
        &sect_key_to_id,
        &topo.place_cid_to_id,
    );
    let _ = seed_real_named_relics(
        gd,
        &mut db,
        &hist.cast_key_to_id,
        &sect_key_to_id,
        &topo.place_cid_to_id,
        &topo.all_place_ids,
        &mut rng,
    );
    let _ = hydrate_history_ties(gd, &mut db, &hist.cast_key_to_id);
    seed_extra_soft_ties(&mut db, &mut rng, &all_living_npcs);

    let player_id = (!opts.observer_start)
        .then(|| {
            spawn_player(
                gd,
                &mut db,
                &mut rng,
                &PlayerSpawnArgs {
                    opts,
                    root_els: &root_els,
                    all_place_ids: &topo.all_place_ids,
                    place_cid_to_id: &topo.place_cid_to_id,
                    sect_key_to_id: &sect_key_to_id,
                },
            )
        })
        .flatten();
    seed_world_ledgers(
        gd,
        &mut db,
        &opts.storyteller_preset,
        &topo.black_market_places,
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

fn resolve_root_elements(root_id: &str) -> SimResult<Map<String, Value>> {
    let key = root_id.trim();
    let mut m = Map::new();
    match key {
        "" | "balanced" => {
            for el in ELEMENTS {
                m.insert(el.to_owned(), json!(38.0));
            }
        }
        "dual_earth_wood" => {
            m.insert("tho".to_owned(), json!(65.0));
            m.insert("moc".to_owned(), json!(65.0));
        }
        "single_metal" => {
            m.insert("kim".to_owned(), json!(90.0));
        }
        el if ELEMENTS.contains(&el) => {
            m.insert(el.to_owned(), json!(85.0));
        }
        other => {
            return Err(SimError::Invariant {
                reason: format!("unknown spirit root id '{other}'"),
            });
        }
    }
    Ok(m)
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
    let sect_ids: Vec<SectId> = sect_key_to_id
        .values()
        .copied()
        .filter(|&sid| {
            db.sects
                .get(sid)
                .is_some_and(|s| s.status.as_deref() == Some("active"))
        })
        .collect();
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
        db.upsert_tie(
            tid,
            TieRecord {
                id: tid.to_string(),
                a: lo.to_string(),
                b: hi.to_string(),
                soft: Some(json!({"kind": kind, "s": 3500, "set": i64::from(WORLD_START_YEAR) * 4, "cause": {"kind": "worldgen"}})),
                ..TieRecord::default()
            },
        );
    }
}

fn seed_world_ledgers(
    gd: &GameData,
    db: &mut WorldDb,
    storyteller_preset: &str,
    bm_places: &[PlaceId],
) {
    let ledgers = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    ledgers.insert(
        "active_era_id".to_owned(),
        Value::String("great_compact".to_owned()),
    );
    ledgers.insert("active_era_start_year".to_owned(), json!(WORLD_START_YEAR));
    ledgers.insert(
        "storyteller_preset".to_owned(),
        Value::String(storyteller_preset.to_owned()),
    );
    ledgers.insert("annual_accum".to_owned(), json!({"year": WORLD_START_YEAR}));
    ledgers.insert(
        "annual_series".to_owned(),
        json!({"years": [WORLD_START_YEAR], "resolution_years": [1], "deaths_viol": [0], "commons_min_cover": []}),
    );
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
            "map_version": gd.w_meta.map_version,
            "provinces_version": gd.w_meta.provinces_version,
            "world_data_version": gd.w_meta.world_data_version,
            "world_history_data_version": gd.w_meta.world_history_data_version,
            "storyteller_preset": storyteller_preset,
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
    // Start with zero fabricated arcs and zero fabricated conquest wars (authored world only).
    let mut arc_map = OrdMap::new();
    arc_map.insert("arcs".to_owned(), Value::Array(Vec::new()));
    db.world.w_npc_arcs = Some(arc_map);
    let mut war_map = OrdMap::new();
    war_map.insert("wars".to_owned(), Value::Array(Vec::new()));
    db.world.w_wars = Some(war_map);
}
