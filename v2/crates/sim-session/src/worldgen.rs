//! Deterministic full procedural Y1200 world generation (`>= 5,000` living cultivators).
//!
//! Splits geography/sects/markets into [`worldgen_topo`] and authored history/relics into
//! [`worldgen_history`] so every `worldgen*.rs` module stays `<= 780` LOC.

#[path = "worldgen_cast_builds.rs"]
pub(crate) mod worldgen_cast_builds;
#[path = "worldgen_history.rs"]
mod worldgen_history;
#[path = "worldgen_land.rs"]
mod worldgen_land;
#[path = "worldgen_npc_builds.rs"]
mod worldgen_npc_builds;
#[path = "worldgen_options.rs"]
mod worldgen_options;
#[path = "worldgen_player.rs"]
pub(crate) mod worldgen_player;

pub use worldgen_options::WorldGenOptions;
#[path = "worldgen_relics.rs"]
mod worldgen_relics;
#[path = "worldgen_topo.rs"]
mod worldgen_topo;

use crate::ticker::lineage_boot::{
    resolve_root_elements, seed_extra_soft_ties, seed_historical_grudges,
};
use serde_json::{Value, json};
use sim_core::{GodotPcg32, IdKey, OrdMap, PersonId, PlaceId, SectId, SimError, SimResult};
use sim_data::records_entities::{BtFateRecord, SkillEntryRecord};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::cultivation::ladder::stage_first_level;
use sim_rules::dao::allocator::AllocatorConfig;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_state::{FrontendState, Holder, SessionState, WorldDb};
use sim_world::build_gen::BuildGenCache;
use sim_world::economy::init_economy_from_gd;
use sim_world::provinces::{great_projects::init_starting_projects, init_province_configs_from_gd};
use sim_world::sects::economy::init_sect_economy_from_gd;
use worldgen_cast_builds::{
    npc_point_split_map_points, realm_climb_years, roll_thien_phu_6, starter_purse_for_realm,
    way_matches_element,
};
use worldgen_history::{
    hydrate_authored_people_and_beasts, hydrate_history_events_and_secrets, hydrate_history_ties,
    pick_world_name,
};
use worldgen_npc_builds::{OrdinaryBuildPools, root_state_of, strongest_element};
use worldgen_player::{
    PlayerSpawnArgs, finalize_ordinary_npc_build, seed_initial_map_knowledge, spawn_player,
};
use worldgen_relics::{OrdinaryArtifactPools, seed_real_named_relics};
use worldgen_topo::worldgen_links::{init_observer_state, init_world_clock, seed_world_ledgers};
pub(crate) use worldgen_topo::worldgen_sites::roll_npc_linh_can_with_variants;
use worldgen_topo::{
    push_map_vec, seed_places_and_provinces, seed_regions, seed_sects, wire_sect_hqs_and_markets,
};

/// Starting calendar year matching `world_history.json:start_year`.
pub const WORLD_START_YEAR: i32 = 1200;
/// Target total living cultivators (including player when `!observer_start`).
pub const TARGET_LIVING_COUNT: usize = 5_050;

pub(super) const ELEMENTS: [&str; 5] = ["kim", "moc", "thuy", "hoa", "tho"];

/// Normalizes UI birth-mode aliases (`"fated"` -> `"thien_dinh"`, `"custom"` -> `"tu_dinh"`).
#[must_use]
pub(crate) fn normalize_birth_mode(raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    match trimmed.to_ascii_lowercase().as_str() {
        "fated" | "thien_dinh" => Some("thien_dinh".to_owned()),
        "custom" | "tu_dinh" => Some("tu_dinh".to_owned()),
        _ => Some(trimmed.to_owned()),
    }
}

/// Generates a deterministic starting `(SessionState, WorldDb)` pair from `gd`, `seed`, and `opts`.
pub fn generate_world(
    gd: &GameData,
    seed: u64,
    opts: &WorldGenOptions,
) -> SimResult<(SessionState, WorldDb)> {
    generate_world_with_custom_birth(gd, seed, opts, None)
}

/// Generates a deterministic starting `(SessionState, WorldDb)` pair with optional pre-spawn
/// custom-birth overrides (`tu_dinh`, `T-027` / `RC24-016`).
pub(crate) fn generate_world_with_custom_birth(
    gd: &GameData,
    seed: u64,
    opts: &WorldGenOptions,
    custom_birth: Option<&crate::lifecycle_new_game::CustomBirthSpec<'_>>,
) -> SimResult<(SessionState, WorldDb)> {
    if gd.regions.is_empty()
        || gd.places.is_empty()
        || gd.provinces.is_empty()
        || gd.sects.is_empty()
    {
        return generate_minimal_fallback(gd, seed, opts, custom_birth);
    }
    let root_els = resolve_root_elements(&opts.root_id)?;

    init_economy_from_gd(gd);
    init_province_configs_from_gd(gd);
    init_sect_economy_from_gd(gd);
    let mut db = WorldDb::new();
    init_world_clock(gd, &mut db);
    let mut rng = GodotPcg32::from_seed(seed);

    let sect_key_to_id = seed_sects(gd, &mut db);
    seed_historical_grudges(gd, &mut db, &sect_key_to_id);
    let (region_ids, region_holder_sect) = seed_regions(gd, &mut db, &sect_key_to_id);
    let topo = seed_places_and_provinces(gd, &mut db, &sect_key_to_id);
    let _market_sect_ids =
        wire_sect_hqs_and_markets(gd, &mut db, &region_ids, &region_holder_sect, &topo);
    let mut place_cid_to_str: OrdMap<u32, String> = OrdMap::new();
    for (&cid, &pid) in topo.place_cid_to_id.iter() {
        place_cid_to_str.insert(cid, format!("l{}", pid.get()));
    }
    let _ = init_starting_projects(gd, &mut db, &place_cid_to_str, &sect_key_to_id);

    let dao_graph = (!gd.dao_do_map.nodes.is_empty())
        .then(|| DaoDoGraph::from_map(&gd.dao_do_map).ok())
        .flatten();
    let mastery_idx = dao_graph
        .as_ref()
        .map(|g| MasteryIndex::build(g, &gd.dao_do_masteries));
    let build_cache = dao_graph.as_ref().map(|g| BuildGenCache::build(gd, g));
    let alloc_cfg = dao_graph
        .as_ref()
        .map(|_| AllocatorConfig::from_game_data(gd));
    let ord_pools = OrdinaryBuildPools::from_gd(gd);
    let art_pools = OrdinaryArtifactPools::from_gd(gd);
    let mut sect_members: OrdMap<SectId, Vec<PersonId>> = OrdMap::new();
    let hist = hydrate_authored_people_and_beasts(
        gd,
        &mut db,
        &mut rng,
        &worldgen_history::HistoryHydrateCtx {
            dao_graph: dao_graph.as_ref(),
            mastery_idx: mastery_idx.as_ref(),
            build_cache: build_cache.as_ref(),
            alloc_cfg: alloc_cfg.as_ref(),
            ord_pools: &ord_pools,
            art_pools: &art_pools,
            seed,
            sect_key_to_id: &sect_key_to_id,
            place_cid_to_id: &topo.place_cid_to_id,
        },
        &mut sect_members,
    );
    let mut all_living_npcs = hist.living_npcs;
    all_living_npcs.extend(fill_ordinary_population(
        gd,
        &mut db,
        &mut rng,
        &PopFillCtx {
            sect_key_to_id: &sect_key_to_id,
            all_place_ids: &topo.all_place_ids,
            existing_by_realm: &hist.living_by_realm,
            dao_graph: dao_graph.as_ref(),
            build_cache: build_cache.as_ref(),
            ord_pools: &ord_pools,
            art_pools: &art_pools,
            seed,
            opts,
        },
        &mut sect_members,
    ));
    let mut fallback_leaders: Vec<PersonId> = Vec::new();
    for (sid, members) in sect_members.iter() {
        if let Some(sect) = db.sects.get_mut(*sid) {
            if sect.status.as_deref() == Some("fallen") {
                continue;
            }
            sect.members = members.iter().map(ToString::to_string).collect();
            if sect.leader_id.is_none()
                && let Some(lpid) = members.iter().copied().max_by_key(|&pid| {
                    db.people
                        .get(pid)
                        .map_or(0, |p| p.realm_index * 10 + p.stage)
                })
            {
                sect.leader_id = Some(lpid.to_string());
                fallback_leaders.push(lpid);
            }
        }
    }
    // Synchronize fallback sect leader's `sect_rank = "tong_chu"` (`RC14-5B-20`).
    for lpid in fallback_leaders {
        if let Some(p) = db.people.get_mut(lpid) {
            p.sect_rank = Some("tong_chu".to_owned());
        }
    }

    // Hydrate famous sites, hidden slots, tile secrets, and authored events BEFORE placing lost relics.
    let mut world_ledger = hydrate_history_events_and_secrets(
        gd,
        &mut db,
        seed,
        &hist.cast_key_to_id,
        &sect_key_to_id,
        &topo.place_cid_to_id,
    );
    // Sites & herbs need `qi.layer3` and the famous / hidden places (`RC15-5B-09`, `RC15-5B-22`).
    worldgen_land::derive_land_products(gd, &mut db, seed, &mut world_ledger);
    // Run initial spring map production pass (`world_builder.gd:71`) once all places & sites exist.
    let _ = sim_world::provinces::map_production::s6_map_prod(&mut db, true, false);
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
                    custom_birth,
                    all_place_ids: &topo.all_place_ids,
                    place_cid_to_id: &topo.place_cid_to_id,
                    sect_key_to_id: &sect_key_to_id,
                },
            )
        })
        .flatten();
    if let Some(pid) = player_id
        && let Some(p) = db.people.get_mut(pid)
    {
        if let Some(bm) = opts.birth_mode.as_deref().and_then(normalize_birth_mode) {
            p.birth_mode = Some(bm);
        }
        if let Some(g) = opts
            .gender
            .as_deref()
            .map(|s| s.trim().to_ascii_lowercase())
            .filter(|s| matches!(s.as_str(), "male" | "female"))
        {
            p.gender = Some(g);
        }
        crate::lifecycle_new_game::apply_player_preset_to_person(p, opts);
    }
    worldgen_land::refresh_region_populations(&mut db);
    seed_world_ledgers(
        gd,
        &mut db,
        seed,
        &opts.storyteller_preset,
        &topo.black_market_places,
        &world_ledger,
        opts.observer_start,
    );

    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    // R2-05 P0-1: seed sect track investment before first economy tick so levels never collapse.
    let sect_cfg = sim_world::sects::economy::SectEconomyConfig::from_game_data(gd);
    sim_world::sects::economy::seed_investment(&sect_cfg, &mut db);
    // R2-05 P1-9: populate Treasure Pavilion showcases at worldgen.
    let _ =
        sim_world::economy::curate_showcase_yearly(&mut db, WORLD_START_YEAR, &seed.to_string());
    db.ledger.begin_season(&people_order, &sect_order);
    let gap = db.ledger_gap();
    if gap.abs() >= 1e-5 {
        return Err(SimError::Invariant {
            reason: format!("worldgen MoneyLedger gap out of bounds: {gap:.12e}"),
        });
    }
    let mut session = build_session(seed, rng.state(), player_id, opts);
    if let Some(pid) = player_id {
        seed_initial_map_knowledge(&mut db, &mut session, Some(gd), pid);
    }
    sim_state::normalize_world_empty_sentinels(&mut db);
    db.audit()?;
    Ok((session, db))
}

fn build_session(
    seed: u64,
    rng_state: u64,
    player_id: Option<PersonId>,
    opts: &WorldGenOptions,
) -> SessionState {
    let is_sandbox =
        crate::ticker::helpers_cycles::normalize_storyteller_preset(&opts.storyteller_preset)
            == Some("sandbox")
            || opts
                .playthrough_mode
                .as_deref()
                .is_some_and(|m| m.trim().eq_ignore_ascii_case("sandbox"));
    let (mode, status) = if opts.observer_start {
        (if is_sandbox { "sandbox" } else { "observer" }, "observer")
    } else {
        let mortal_mode = if is_sandbox {
            "sandbox"
        } else {
            match opts
                .playthrough_mode
                .as_deref()
                .map(|s| s.trim().to_ascii_lowercase())
                .as_deref()
            {
                Some("one_life" | "ironman") => "one_life",
                _ => "continue",
            }
        };
        (mortal_mode, "active")
    };
    SessionState {
        version: 3,
        seed: seed.to_string(),
        rng_seed: seed.to_string(),
        rng_state: rng_state.to_string(),
        year: i64::from(WORLD_START_YEAR),
        season: 0,
        player_id: player_id.map_or_else(String::new, |p| p.to_string()),
        playthrough_mode: mode.to_owned(),
        cheated: is_sandbox,
        playthrough_id: format!("pt_{seed}"),
        playthrough_status: status.to_owned(),
        tribulation_enabled: opts.tribulation_enabled.unwrap_or(true),
        frontend: FrontendState::default(),
        ..SessionState::default()
    }
}

fn generate_minimal_fallback(
    gd: &GameData,
    seed: u64,
    opts: &WorldGenOptions,
    custom_birth: Option<&crate::lifecycle_new_game::CustomBirthSpec<'_>>,
) -> SimResult<(SessionState, WorldDb)> {
    let spec = sim_world::builder::WorldBootstrapSpec {
        seed,
        start_year: WORLD_START_YEAR,
        spawn_player: !opts.observer_start,
        ..sim_world::builder::WorldBootstrapSpec::default()
    };
    let (mut db, rng) = sim_world::builder::bootstrap_world(&spec)?;
    init_world_clock(&GameData::default(), &mut db);
    let rules = crate::ticker::helpers_cycles::storyteller_rules_for_preset_with_gd(
        None,
        &opts.storyteller_preset,
    );
    let canon_preset = rules
        .get("preset")
        .and_then(Value::as_str)
        .unwrap_or("standard")
        .to_owned();
    db.world
        .w_world_ledgers
        .get_or_insert_with(OrdMap::new)
        .insert(
            "storyteller_preset".to_owned(),
            Value::String(canon_preset.clone()),
        );
    db.world.w_storyteller_rules = Some(rules);
    if opts.observer_start {
        init_observer_state(&mut db, canon_preset == "sandbox");
    }
    if db.world.w_meta.is_none() {
        let mut meta = OrdMap::new();
        meta.insert("id".to_owned(), Value::String("w_meta".to_owned()));
        meta.insert("builder".to_owned(), Value::String("minimal".to_owned()));
        meta.insert("seed".to_owned(), Value::String(seed.to_string()));
        meta.insert("start_year".to_owned(), json!(i64::from(WORLD_START_YEAR)));
        meta.insert("world_schema_migration".to_owned(), json!(2));
        meta.insert("ledger".to_owned(), json!({}));
        db.world.w_meta = Some(meta);
    }
    sim_state::normalize_world_empty_sentinels(&mut db);
    let pid = db.ledger.player_id();
    if let Some(p) = pid.and_then(|id| db.people.get_mut(id)) {
        if let Some(bm) = opts.birth_mode.as_deref().and_then(normalize_birth_mode) {
            p.birth_mode = Some(bm);
        }
        if let Some(cb) = custom_birth {
            crate::lifecycle_new_game::apply_custom_birth_to_person(p, Some(gd), cb.talents, cb.purities, cb.variants);
        }
        crate::lifecycle_new_game::apply_player_preset_to_person(p, opts);
    }
    Ok((build_session(seed, rng.state(), pid, opts), db))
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

struct PopFillCtx<'a> {
    sect_key_to_id: &'a OrdMap<String, SectId>,
    all_place_ids: &'a [PlaceId],
    existing_by_realm: &'a [usize; 5],
    dao_graph: Option<&'a DaoDoGraph>,
    build_cache: Option<&'a BuildGenCache>,
    ord_pools: &'a OrdinaryBuildPools<'a>,
    art_pools: &'a OrdinaryArtifactPools,
    seed: u64,
    opts: &'a WorldGenOptions,
}

fn fill_ordinary_population(
    gd: &GameData,
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    fill: &PopFillCtx<'_>,
    sect_members: &mut OrdMap<SectId, Vec<PersonId>>,
) -> Vec<PersonId> {
    let PopFillCtx {
        sect_key_to_id,
        all_place_ids,
        existing_by_realm,
        dao_graph,
        build_cache,
        ord_pools,
        art_pools,
        seed,
        opts,
    } = *fill;
    let target = TARGET_LIVING_COUNT.saturating_sub(usize::from(!opts.observer_start));
    // RC16-5B-20: count living human cultivators only (exclude authored Spirit Beasts).
    let already = db
        .living()
        .iter()
        .filter(|&&id| db.people.get(id).is_some_and(|p| !p.is_beast))
        .count();
    if already >= target {
        return Vec::new();
    }
    let people_cfg = gd.world_generation.sections.get("people");
    let female_chance = people_cfg
        .and_then(|p| p.get("female_chance"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.4)
        .clamp(0.0, 1.0);
    let loose_share = people_cfg
        .and_then(|p| p.get("loose_tan_tu_share"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.4)
        .clamp(0.0, 1.0);
    let fill_frac = gd
        .world_generation
        .sections
        .get("continent")
        .and_then(|c| c.get("sect_capacity")?.get("fill")?.as_f64())
        .unwrap_or(0.9)
        .clamp(0.0, 1.0);
    let rank_by_realm: Vec<String> = gd
        .world_generation
        .sections
        .get("continent")
        .and_then(|c| c.get("rank_by_realm")?.as_list())
        .map(|l| {
            l.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    // Build capacity-bounded sect openings (`floor(fill_frac * capacity) - existing`, `world_builder.gd:1043-1065`).
    let mut sect_slots: Vec<(SectId, bool, usize)> = sect_key_to_id
        .iter()
        .filter_map(|(_, &sid)| {
            let s = db.sects.get(sid)?;
            if s.status.as_deref() != Some("active") {
                return None;
            }
            let cap = s.capacity.unwrap_or(25.0).max(0.0);
            let target_s = (fill_frac * cap).floor().max(0.0) as usize;
            let existing = sect_members.get(&sid).map_or(0, Vec::len);
            let open = target_s.saturating_sub(existing);
            let is_great = s.kind.as_deref() == Some("great");
            (open > 0).then_some((sid, is_great, open))
        })
        .collect();
    let slugs = ["luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than"];
    let defaults = [3_882.0, 844.0, 220.0, 50.0, 4.0];
    let mut deficits = [0usize; 5];
    for r in 0..5 {
        let want = realm_weight(gd, slugs[r], defaults[r]).round().max(0.0) as usize;
        deficits[r] = want.saturating_sub(existing_by_realm[r]);
    }
    let w_lk = realm_weight(gd, "luyen_khi", 3_882.0);
    let w_tc = realm_weight(gd, "truc_co", 844.0);
    let lk_share = w_lk / (w_lk + w_tc).max(1.0);
    // RC16-5B-20: split any buffer above the 5,000 realm_distribution weights deterministically
    // between LK and TC so realm headcounts stay identical across every world seed.
    let deficit_sum: usize = deficits.iter().sum();
    let extra = (target - already).saturating_sub(deficit_sum);
    let extra_tc = ((extra as f64) * (1.0 - lk_share)).round() as usize;
    deficits[1] += extra_tc.min(extra);
    deficits[0] += extra.saturating_sub(extra_tc.min(extra));
    let mut created = Vec::with_capacity(target - already);
    for i in 0..(target - already) {
        let Some(pid) = PersonId::from_u32(db.alloc_id("people")) else {
            continue;
        };
        let realm_idx = if deficits[4] > 0 {
            deficits[4] -= 1;
            4
        } else if deficits[3] > 0 {
            deficits[3] -= 1;
            3
        } else if deficits[2] > 0 {
            deficits[2] -= 1;
            2
        } else if deficits[1] > 0 {
            deficits[1] -= 1;
            1
        } else if deficits[0] > 0 {
            deficits[0] -= 1;
            0
        } else {
            i64::from(f64::from(rng.randf()) >= lk_share)
        };
        let wants_sect = f64::from(rng.randf()) >= loose_share;
        let require_great = realm_idx >= 3;
        let sid_opt = if wants_sect {
            let total_open: usize = sect_slots
                .iter()
                .filter(|&&(_, is_g, open)| open > 0 && (!require_great || is_g))
                .map(|&(_, _, open)| open)
                .sum();
            if total_open > 0 {
                let mut pick = rng.rand_bounded(total_open as u32) as usize;
                let mut chosen = None;
                for slot in &mut sect_slots {
                    if slot.2 == 0 || (require_great && !slot.1) {
                        continue;
                    }
                    if pick < slot.2 {
                        slot.2 -= 1;
                        chosen = Some(slot.0);
                        break;
                    }
                    pick -= slot.2;
                }
                chosen
            } else {
                None
            }
        } else {
            None
        };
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
        let is_f = f64::from(rng.randf()) < female_chance;
        let (stage, age) = roll_ordinary_stage_age(gd, realm_idx, rng);
        let lv = stage_first_level(gd, realm_idx, stage);
        let purse = starter_purse_for_realm(gd, realm_idx, rng);
        let linh_can = roll_npc_linh_can_with_variants(gd, db, loc.as_deref(), rng);
        let strongest_el = strongest_element(&root_state_of(Some(&linh_can)));
        let start_node = gd
            .dao_do_map
            .starts
            .get(&strongest_el.to_owned())
            .or_else(|| gd.dao_do_map.starts.values().next())
            .copied();
        let rank_str = rank_by_realm
            .get(realm_idx.clamp(0, 4) as usize)
            .map(String::as_str)
            .unwrap_or(match realm_idx {
                2..=4 => "truong_lao",
                1 => "noi_mon",
                _ => "ngoai_mon",
            });
        let arch = ord_pools.roll_archetype(rng);
        let npc_traits = ord_pools.roll_npc_traits(rng);
        let mut rec = PersonRecord {
            id: pid.to_string(),
            name: pick_world_name(gd, rng, is_f, i),
            alive: true,
            gender: Some(if is_f { "female" } else { "male" }.to_owned()),
            age,
            born_year: Some(i64::from(WORLD_START_YEAR) - age as i64),
            realm_index: realm_idx,
            stage,
            level: lv,
            level_peak: lv,
            archetype: Some(arch),
            sect_id: sid_opt.map(|s| s.to_string()),
            sect_rank: sid_opt.map(|_| rank_str.to_owned()),
            location_id: loc.clone(),
            home_id: loc,
            created_by: Some("worldgen".to_owned()),
            build_source: Some("generated".to_owned()),
            vitality: 1.0,
            linh_can: Some(linh_can),
            thien_phu: Some(roll_thien_phu_6(gd, rng)),
            npc_traits: Some(npc_traits),
            tree_nodes: start_node.into_iter().collect(),
            abode_grade: Some((realm_idx + 1).min(5)),
            ..PersonRecord::default()
        };
        ord_pools.hydrate_ordinary_npc_record(art_pools, gd, db, &mut rec, seed, rng);
        db.upsert_person(pid, rec);
        finalize_ordinary_npc_build(db, pid, gd, art_pools, dao_graph, build_cache, seed);
        db.ledger.seed_balance(&Holder::Npc(pid), purse);
        if let Some(sid) = sid_opt {
            push_map_vec(sect_members, sid, pid);
        }
        created.push(pid);
    }
    created
}

/// Oracle equilibrium `(stage, age)` roll (`build_generator.gd:1214-1285`, `RC14-5B-08`).
pub(super) fn roll_ordinary_stage_age(
    gd: &GameData,
    realm_idx: i64,
    rng: &mut GodotPcg32,
) -> (i64, f64) {
    let r = realm_idx.clamp(0, 4) as usize;
    let min_age = gd
        .world_generation
        .sections
        .get("people")
        .and_then(|p| p.get("age_min_by_realm")?.as_list()?.get(r)?.as_f64())
        .unwrap_or([16.0, 30.0, 80.0, 200.0, 500.0][r]);
    let life_frac = gd
        .world_generation
        .sections
        .get("people")
        .and_then(|p| p.get("age_max_lifespan_frac")?.as_f64())
        .unwrap_or(1.0);
    let r_life = gd
        .realms
        .iter()
        .nth(r)
        .map_or([120.0, 220.0, 480.0, 900.0, 1800.0][r], |(_, _, rd)| {
            f64::from(rd.lifespan.max(1))
        });
    let max_age = (r_life * life_frac * 0.90).max(min_age + 10.0);
    let age_span = (max_age - min_age).max(1.0);
    let t_stage = realm_climb_years(gd, realm_idx);
    let stage = if f64::from(rng.randf()) < (t_stage / age_span).clamp(0.0, 0.9) {
        i64::from(rng.rand_bounded(3))
    } else {
        3
    };
    let age = (min_age + f64::from(rng.randf()) * age_span).floor();
    (stage, age)
}

/// Trains ordinary NPC crafting/calling skills (`archetype_skills` + `calling_skills`, `RC14-5B-08`).
pub(super) fn train_ordinary_skills(gd: &GameData, rec: &mut PersonRecord, rng: &mut GodotPcg32) {
    let nb = gd.world_generation.sections.get("npc_builds");
    let nb_i = |k: &str, fb: i64| nb.and_then(|c| c.get(k)?.as_i64()).unwrap_or(fb);
    let base = nb_i("skill_level_base", 1);
    let per_r = nb_i("skill_level_per_realm", 2);
    let jitter = nb_i("skill_level_jitter_max", 1).max(0) as u32;
    let lv_min = nb_i("skill_level_min", 1);
    let lv_max = nb_i("skill_level_max", 9).max(lv_min);
    let arch_sk = rec
        .archetype
        .as_deref()
        .and_then(|a| nb?.get("archetype_skills")?.get(a)?.as_str())
        .filter(|s| !s.is_empty());
    let call_sk = rec
        .npc_traits
        .as_ref()
        .and_then(|nt| nt.calling.as_deref())
        .and_then(|c| nb?.get("calling_skills")?.get(c)?.as_str())
        .filter(|s| !s.is_empty());
    let both_same = arch_sk.is_some() && arch_sk == call_sk;
    let mut grant = |sk_id: &str, bonus: i64| {
        let jit = if jitter > 0 {
            i64::from(rng.rand_bounded(jitter + 1))
        } else {
            0
        };
        let lv = (base + rec.realm_index.max(0) * per_r + jit + bonus).clamp(lv_min, lv_max);
        let sk = rec.skills.get_or_insert_with(OrdMap::new);
        if sk.get(sk_id).map_or(0, |e| e.level) < lv {
            sk.insert(sk_id.to_owned(), SkillEntryRecord { level: lv, xp: 0.0 });
        }
    };
    if let Some(a) = arch_sk {
        grant(a, i64::from(both_same));
    }
    if let Some(c) = call_sk
        && !both_same
    {
        grant(c, 0);
    }
}

/// Rolls ordinary NPC `bt_fate` and R2+ Dao Way + `npc_point_split` (`RC14-5B-08`, `RC14-5B-26`).
pub(super) fn roll_ordinary_fate_and_way(
    gd: &GameData,
    rec: &mut PersonRecord,
    strongest_el: &str,
    total_pts: i64,
    rng: &mut GodotPcg32,
) {
    let max_realm = gd.realms.len().saturating_sub(1) as i64;
    let min_age = gd
        .world_generation
        .sections
        .get("people")
        .and_then(|p| {
            p.get("age_min_by_realm")?
                .as_list()?
                .get(rec.realm_index.max(0) as usize)?
                .as_f64()
        })
        .unwrap_or(0.0);
    let mature = rec.stage >= 3 || rec.age > min_age + realm_climb_years(gd, rec.realm_index);
    if rec.bt_fate.is_none()
        && mature
        && rec.realm_index < max_realm
        && let Some(q) = gd.character_edges.sections.get("npc").and_then(|n| {
            n.get("fate_start_share")?
                .as_list()?
                .get(rec.realm_index.max(0) as usize)?
                .as_f64()
        })
    {
        rec.bt_fate = Some(BtFateRecord {
            realm: Some(rec.realm_index),
            ok: Some(f64::from(rng.randf()) < q.clamp(0.0, 1.0)),
            authored: None,
        });
    }
    if rec.realm_index >= 2 && rec.ways_unlocked.is_none() && !gd.dao_ways.is_empty() {
        let chance = if gd.dao_constants.npc_dao_chance > 0.0 {
            gd.dao_constants.npc_dao_chance.clamp(0.0, 1.0)
        } else {
            0.5
        };
        if f64::from(rng.randf()) < chance {
            let pool: Vec<&str> = gd
                .dao_ways
                .iter()
                .filter_map(|(_, k, w)| way_matches_element(&w.req, strongest_el).then_some(k))
                .collect();
            if !pool.is_empty() {
                let pick = pool[rng.rand_bounded(pool.len() as u32) as usize];
                rec.ways_unlocked = Some(json!([pick]));
            }
        }
    }
    rec.tree_points = Some(npc_point_split_map_points(gd, rec, total_pts).max(0));
}
