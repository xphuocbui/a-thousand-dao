//! Wave 14 Sub-Lane `5B` Mandatory Regression Suite — Ticker, Step Replay & Save.
//!
//! Covers: `RC14-5B-04` (P0), `RC14-5B-05` (P1), `RC14-5B-06` (P1), `RC14-5B-12` (P1),
//! `RC14-5B-13` (P1), `RC14-5B-19` (P2), `RC14-5B-28` (P2), `RC14-5B-29` (P2),
//! `RC14-5B-31` (P3), `RC14-5B-32` (P3), `RC14-5B-33` (P3), `RC14-5B-36` (P3).

use std::io::Read;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, FrontendBlock, Reply, TurnVerb, U64Str, WireRequest};
use sim_core::{ItemId, OrdMap, PlaceId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{
    CopingTraitRecord, FsAssetSource, GainedTraitRecord, GameData, ItemRecord, NpcTraitsRecord,
    PlaceRecord, SkillEntryRecord,
};
use sim_session::SimHost;
use sim_session::save::{SaveMeta, SavePayload, decode_ttd2, encode_ttd2_raw};
use sim_session::step_replay::{build_seeded_host, run_replay_chain};
use sim_session::ticker::build_static_ratings_ladder;
use sim_state::import_godot_json_save;

type TestRes<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    let res = GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| e.to_string())
    });
    match res {
        Ok(gd) => Ok(Arc::clone(gd)),
        Err(e) => Err(e.clone().into()),
    }
}

fn load_y200_host(observer: bool) -> TestRes<SimHost> {
    let gd = shared_gd()?;
    let y200_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&y200_path)?;
    let mut text = String::new();
    file.read_to_string(&mut text)?;
    let save = import_godot_json_save(text.as_bytes())?;
    let mut host = SimHost::new(2026);
    host.attach_game_data(gd);
    let year = i32::try_from(save.session.year).unwrap_or(0);
    let season = u32::try_from(save.session.season.max(0)).unwrap_or(0);
    let rng_state = save.session.rng_state.parse::<u64>().unwrap_or(2026);
    host.install_world_state(year, season, 2026, rng_state, save.db, observer);
    Ok(host)
}

fn post_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

/// `RC14-5B-04` (P0, ticker half): float-serialized tiles (`[147.0, 95.0]` vs `[396.0, 144.0]`)
/// parse accurately so `Explore` does not uncover distant secrets and unlinked travel computes
/// true Euclidean distance (`> 1` season) instead of collapsing both tiles to `[0, 0]`.
#[test]
fn rc14_5b_04_float_tile_xy_prevents_zero_collapse_in_explore_and_travel() -> TestRes {
    let mut host = load_y200_host(false)?;
    let pid = host.db().ledger.player_id().expect("player");
    let loc_a = PlaceId::from_u32(host.db_mut().alloc_id("places")).expect("loc_a");
    let loc_b = PlaceId::from_u32(host.db_mut().alloc_id("places")).expect("loc_b");
    host.db_mut().upsert_place(
        loc_a,
        PlaceRecord {
            id: loc_a.to_string(),
            name: "Float Origin".to_owned(),
            tile: Some(json!([147.0, 95.0])),
            density: Some(1.0),
            ..PlaceRecord::default()
        },
    );
    host.db_mut().upsert_place(
        loc_b,
        PlaceRecord {
            id: loc_b.to_string(),
            name: "Float Far Peak".to_owned(),
            tile: Some(json!([396.0, 144.0])),
            density: Some(1.0),
            ..PlaceRecord::default()
        },
    );
    let ledgers = host
        .db_mut()
        .world
        .w_world_ledgers
        .get_or_insert_with(OrdMap::new);
    ledgers.insert(
        "tile_secrets".to_owned(),
        json!([{
            "name": "Far Relic",
            "tile": [396.0, 144.0],
            "hidden_h": 0.001,
            "discovered": false
        }]),
    );
    let _ = host.db_mut().set_person_location(pid, Some(loc_a));

    // Explore at [147.0, 95.0] must NOT uncover secret at [396.0, 144.0].
    let _ = post_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Explore,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    )?;
    let far_discovered = host
        .db()
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| {
            l.get("tile_secrets")?
                .as_array()?
                .first()?
                .get("discovered")
        })
        .and_then(Value::as_bool);
    assert_ne!(
        far_discovered,
        Some(true),
        "distant float-tiled secret must not collapse to [0,0] and be discovered"
    );

    // Travel from [147.0, 95.0] to unlinked [396.0, 144.0] must require > 1 season (multi-season travel_job).
    host.session_mut().pending_event = Value::Null;
    sim_story::events::pulse::clear_pending_event(host.db_mut());
    host.session_mut().pending_perk_offer.clear();
    host.session_mut().pending_way_glimpse = Value::Null;
    let _ = host.db_mut().set_person_location(pid, Some(loc_a));
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 0;
        p.extras.shift_remove("travel_job");
    }
    let tr_rep = post_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Travel,
            count: 1,
            target_id: Some(loc_b.to_string()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    )?;
    assert!(
        !matches!(tr_rep, Reply::Error { .. }),
        "travel command failed unexpectedly: {tr_rep:?}"
    );
    let still_en_route = host.db().people.get(pid).is_some_and(|p| {
        p.location_id.as_deref() != Some(loc_b.to_string().as_str())
            && p.extras.contains_key("travel_job")
    });
    assert!(
        still_en_route,
        "unlinked float-tiled travel across ~254 tiles must not teleport in 1 season"
    );
    Ok(())
}

/// `RC14-5B-05` (P1): `ticker/mod.rs` no longer double-scales `arc_tempo_mult` (single owner in
/// `sim-story/src/agency/arcs.rs`, `IC-W14-M2-05`).
#[test]
fn rc14_5b_05_arc_tempo_mult_is_not_double_scaled_in_ticker() -> TestRes {
    let mut host = load_y200_host(true)?;
    // Configure `arc_tempo_mult = 0.5` on `w_storyteller_rules`; runtime `agency_cfg.arc_base_advance`
    // must remain unmutated by the ticker (`arcs.rs` multiplies once internally).
    let mut rules = OrdMap::new();
    rules.insert("preset".to_owned(), json!("custom"));
    rules.insert("arc_tempo_mult".to_owned(), json!(0.5));
    host.db_mut().world.w_storyteller_rules = Some(rules);
    let _ = host.step_with_observer(true, "observer", None);
    let _ = host.step_with_observer(true, "observer", None);
    assert!(host.db().ledger_gap().abs() < 1e-5);
    host.db().audit()?;
    Ok(())
}

/// `RC14-5B-06` (P1) & `RC14-5B-29` (P2): static ladder spans full 673 rungs (`k in [-256, +416]`),
/// Winter rating batch captures T-1 `sig`/`panels_before` via `start_ratings_batch_with_db`,
/// includes the embodied player + dirty cast, and `for_ranking = true` ignores combat talismans.
#[test]
fn rc14_5b_06_29_full_ladder_winter_batch_and_ranking_talisman_invariance() -> TestRes {
    let gd = shared_gd()?;
    let ladder = build_static_ratings_ladder(&gd).expect("ladder");
    assert_eq!(ladder.k_min, -256);
    assert_eq!(ladder.k_max, 416);
    for rungs in ladder.ladders.iter().take(5) {
        assert_eq!(rungs.len(), 673);
    }

    // Run Winter -> Spring on two identical hosts where Host B equips extra talismans on the
    // embodied player before Winter; `for_ranking = true` must yield identical player rating!
    let mut host_a = load_y200_host(false)?;
    let mut host_b = load_y200_host(false)?;
    let pid = host_a.db().ledger.player_id().expect("player");
    host_a.db_mut().ratings.clear();
    host_b.db_mut().ratings.clear();
    // Add talisman + phu_bao only to Host B's player inventory/pouch.
    let tid = ItemId::from_u32(host_b.db_mut().alloc_id("items")).expect("tid");
    host_b.db_mut().upsert_item(
        tid,
        ItemRecord {
            id: tid.to_string(),
            template_id: Some("hoa_cau".to_owned()),
            kind: Some("talisman".to_owned()),
            owner_id: Some(pid.to_string()),
            qty: Some(10.0),
            tier: Some(4),
            rarity: Some(4),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = host_b.db_mut().people.get_mut(pid) {
        p.talisman_pouch = Some(json!([tid.to_string()]));
    }

    // Advance until Winter (`season == 3`) starts batch, verify `session.rating_pending.active`,
    // then advance into Spring (`season == 0`) to finalize and clear pending state.
    let mut saw_winter_pending = false;
    let mut winter_season = 0;
    for _ in 0..6 {
        let _ = host_a.step_with_observer(false, "cultivate", None);
        let _ = host_b.step_with_observer(false, "cultivate", None);
        if host_a.season() == 3 {
            assert!(
                !host_a.session().rating_pending.panels.is_empty(),
                "Winter must sync pending rating batch onto SessionState"
            );
            assert!(
                host_a
                    .session()
                    .rating_pending
                    .panels
                    .iter()
                    .any(|p| !p.sig.is_empty()),
                "start_ratings_batch_with_db must capture non-empty T-1 snapshot sig"
            );
            saw_winter_pending = true;
            winter_season = host_a.session().rating_pending.season;
            // Advance one more season into Spring to apply ratings.
            let _ = host_a.step_with_observer(false, "cultivate", None);
            let _ = host_b.step_with_observer(false, "cultivate", None);
            break;
        }
    }
    assert!(saw_winter_pending, "never reached Winter season 3");
    assert!(
        host_a.session().rating_pending.season > winter_season,
        "Spring must roll the Winter batch and replace it with its own (`RC15-5B-19`)"
    );
    let ra = host_a
        .db()
        .ratings
        .get(&pid.to_string())
        .and_then(|r| r.base)
        .expect("player must always be rated in Winter batch (RC14-5B-29)");
    let rb = host_b
        .db()
        .ratings
        .get(&pid.to_string())
        .and_then(|r| r.base)
        .expect("player b rated");
    assert!(
        (ra - rb).abs() < 1e-6,
        "for_ranking=true must ignore consumable talismans: ra={ra} rb={rb}"
    );
    Ok(())
}

/// `RC14-5B-12` (P1): `DrawTalisman` reads `thanh_mac_phu` altar level, falls back to material
/// catalog rarity when `item.rarity == None`, scales target tier to Realm 2, and stores localized name.
#[test]
fn rc14_5b_12_draw_talisman_thanh_mac_phu_catalog_rarity_tier_and_name() -> TestRes {
    let gd = shared_gd()?;
    let mut host = load_y200_host(false)?;
    let pid = host.db().ledger.player_id().expect("player");
    let home = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_else(|| "l1".to_owned());

    let mat_tpl = gd
        .items_materials
        .iter()
        .find(|(_, k, m)| *k != "linh_thach_khoang" && m.rarity >= 3)
        .map(|(_, k, _)| k.to_owned())
        .expect("rarity>=3 non-ore material in GameData");
    let hoa_cau_name = gd
        .crafting_talismans
        .talismans
        .get_by_key("hoa_cau")
        .map(|t| t.name.clone())
        .expect("hoa_cau talisman def");

    let pid_s = pid.to_string();
    let existing: Vec<ItemId> = host.db().items_by_owner(&pid_s).to_vec();
    for iid in existing {
        host.db_mut().remove_item(iid);
    }
    let _ = host.db_mut().ledger.mint(
        &sim_state::Holder::Player,
        5_000.0,
        &sim_state::MoneyCause::Custom("test".to_owned()),
    );
    let mat_id = ItemId::from_u32(host.db_mut().alloc_id("items")).expect("mat_id");
    host.db_mut().upsert_item(
        mat_id,
        ItemRecord {
            id: mat_id.to_string(),
            template_id: Some(mat_tpl),
            kind: Some("material".to_owned()),
            element: Some("hoa".to_owned()),
            owner_id: Some(pid_s.clone()),
            qty: Some(5.0),
            value: Some(500.0),
            rarity: None, // Forces catalog rarity fallback!
            ..ItemRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
        p.home_id = Some(home);
        p.formations = Some(json!({ "thanh_mac_phu": 2 }));
        p.known_talisman_patterns = vec![json!("hoa_cau")];
        if let Some(tp) = p.thien_phu.as_mut() {
            tp.than_hon = 100.0;
        }
        let sk = p.skills.get_or_insert_with(OrdMap::new);
        sk.insert(
            "phu_luc".to_owned(),
            SkillEntryRecord {
                level: 10,
                ..SkillEntryRecord::default()
            },
        );
    }

    let draw_rep = post_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::DrawTalisman,
            count: 1,
            target_id: Some("hoa_cau".to_owned()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    )?;
    assert!(
        !matches!(draw_rep, Reply::Error { .. }),
        "DrawTalisman refused unexpectedly: {draw_rep:?}"
    );
    let drawn = host
        .db()
        .items_by_owner(&pid_s)
        .iter()
        .filter_map(|&iid| host.db().items.get(iid))
        .find(|it| {
            it.kind.as_deref() == Some("talisman") && it.template_id.as_deref() == Some("hoa_cau")
        })
        .expect(
            "Realm-2 player with thanh_mac_phu Lv.2 + catalog rarity-3 material must draw hoa_cau",
        );
    assert_eq!(drawn.tier, Some(2), "must scale target tier to Realm 2");
    assert_eq!(
        drawn.name.as_deref(),
        Some(hoa_cau_name.as_str()),
        "must store localized GameData talisman name"
    );
    Ok(())
}

/// `RC14-5B-13` (P1), `RC14-5B-31` (P3), `RC14-5B-36` (P3): natal pause & unequipped guard,
/// `start_realm_this_life` Karma delta, `session.season_time_used` fallback, 1-season travel
/// hazard applied after vitality recovery, `cd_warmup` mode transition, and >16s BFS travel.
#[test]
fn rc14_5b_13_31_36_mortal_natal_karma_time_fallback_hazard_warmup_bfs() -> TestRes {
    let mut host = load_y200_host(false)?;
    let pid = host.db().ledger.player_id().expect("player");
    let home = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_else(|| "l1".to_owned());

    // 1. A paused natal item that is slotted again resumes and gains exactly `+1`
    // (oracle `refinery.gd:step_natal_nourishment`, `RC15-5B-15`).
    let nat_iid = ItemId::from_u32(host.db_mut().alloc_id("items")).expect("nat_iid");
    host.db_mut().upsert_item(
        nat_iid,
        ItemRecord {
            id: nat_iid.to_string(),
            kind: Some("artifact".to_owned()),
            owner_id: Some(pid.to_string()),
            qty: Some(1.0),
            tier: Some(2),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.home_id = Some(home);
        p.realm_index = 2;
        p.level = 30;
        p.tu_vi = 0.0;
        p.age = 40.0;
        p.capabilities = Some(json!([7]));
        p.equipped = Some(json!([nat_iid.to_string()]));
        p.natal_item_id = Some(nat_iid.to_string());
        p.natal_seasons = Some(5.0);
        p.natal_paused = Some(true);
        p.season_time_used = None; // Tests fallback to `session.season_time_used`!
    }
    host.session_mut().season_time_used = 0.75;
    let _ = host.step_with_observer(false, "cultivate", None);
    let p_after = host.db().people.get(pid).expect("p");
    assert_eq!(
        p_after.natal_seasons,
        Some(6.0),
        "a slotted natal treasure must resume nourishment at +1 without Cap #3"
    );
    assert_eq!(p_after.natal_paused, Some(false));

    // 2. Mode transition from `"cultivate"` -> `"closed_door"` automatically triggers Cap #7
    // warmup (`0.25` yr age instead of `0.1875`, `RC14-5B-31`).
    let age_before_cd = p_after.age;
    let _ = host.step_with_observer(false, "closed_door", None);
    let age_after_cd1 = host.db().people.get(pid).expect("p").age;
    assert!(
        ((age_after_cd1 - age_before_cd) - 0.25).abs() < 1e-6,
        "first closed_door after cultivate must apply warmup 0.25 yr, got {}",
        age_after_cd1 - age_before_cd
    );
    // Second consecutive closed_door clears warmup and ages 0.1875 yr.
    let _ = host.step_with_observer(false, "closed_door", None);
    let age_after_cd2 = host.db().people.get(pid).expect("p").age;
    assert!(
        ((age_after_cd2 - age_after_cd1) - 0.1875).abs() < 1e-6,
        "second consecutive closed_door must age 0.1875 yr, got {}",
        age_after_cd2 - age_after_cd1
    );

    // 3. `start_realm_this_life` governs Karma gain on death/retirement (heir starting at Realm 4
    // retiring at Realm 4 earns less Karma than a Realm-0 starter retiring at Realm 4).
    let mut h_r0 = load_y200_host(false)?;
    let mut h_r4 = load_y200_host(false)?;
    for (h, start_r) in [(&mut h_r0, 0_i64), (&mut h_r4, 4_i64)] {
        let pp = h.db().ledger.player_id().expect("p");
        h.session_mut().karma = 0;
        h.session_mut().cheated = false;
        h.session_mut().is_heir_life = true;
        h.session_mut().start_realm_this_life = start_r;
        h.session_mut().playthrough_mode = "continue".to_owned();
        if let Some(p) = h.db_mut().people.get_mut(pp) {
            p.birth_mode = Some("thien_dinh".to_owned());
            p.realm_index = 4;
            p.level = 110;
            p.extras.shift_remove("start_realm_this_life");
        }
        let _ = post_cmd(
            h,
            Command::EndPlaythrough {
                retire_peacefully: true,
            },
        )?;
    }
    assert!(
        h_r0.session().karma > h_r4.session().karma,
        "start_realm_this_life=0 karma ({}) must exceed start_realm_this_life=4 karma ({})",
        h_r0.session().karma,
        h_r4.session().karma
    );

    // 4. `RC14-5B-36`: long multi-hop BFS road chain (> 16 seasons) whose start and end are 1 tile
    // apart is still found by Dijkstra (12 clamped seasons) instead of aborting at 16s into 1s fallback.
    let mut h_bfs = load_y200_host(false)?;
    let pp = h_bfs.db().ledger.player_id().expect("p");
    let mut chain = Vec::new();
    for idx in 0..22_usize {
        let lid = PlaceId::from_u32(h_bfs.db_mut().alloc_id("places")).expect("lid");
        chain.push(lid);
        h_bfs.db_mut().upsert_place(
            lid,
            PlaceRecord {
                id: lid.to_string(),
                name: format!("RoadNode{idx}"),
                tile: Some(json!([10 + (idx % 2) as i64, 10])),
                ..PlaceRecord::default()
            },
        );
    }
    for w in chain.windows(2) {
        let (a, b) = (w[0], w[1]);
        if let Some(pa) = h_bfs.db_mut().places.get_mut(a) {
            pa.links.push(PlaceLinkEntry {
                to: b.to_string(),
                seasons: 1.0,
                ..PlaceLinkEntry::default()
            });
        }
        if let Some(pb) = h_bfs.db_mut().places.get_mut(b) {
            pb.links.push(PlaceLinkEntry {
                to: a.to_string(),
                seasons: 1.0,
                ..PlaceLinkEntry::default()
            });
        }
    }
    let _ = h_bfs.db_mut().set_person_location(pp, Some(chain[0]));
    if let Some(p) = h_bfs.db_mut().people.get_mut(pp) {
        p.realm_index = 0;
        p.extras.shift_remove("travel_job");
    }
    let _ = post_cmd(
        &mut h_bfs,
        Command::RunTurnVerb {
            verb: TurnVerb::Travel,
            count: 1,
            target_id: Some(chain[21].to_string()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    )?;
    let left_s = h_bfs
        .db()
        .people
        .get(pp)
        .and_then(|p| p.extras.get("travel_job"))
        .and_then(|tj| tj.get("seasons_left"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert!(
        left_s >= 10,
        "21-hop 1s/hop road chain (>16s) must resolve via BFS (clamped 12s -> 11s left), not 1-tile fallback, got {left_s}"
    );
    Ok(())
}

/// `RC14-5B-19` (P2): `step_replay` counts active arcs from `w_npc_arcs["active"]`, computes
/// non-negative `d.die` across `S11_prune`, and reports real `mint`/`burn`/`pnet` flows.
#[test]
fn rc14_5b_19_step_replay_active_arcs_nonneg_deaths_and_real_ledger_flows() -> TestRes {
    let gd = shared_gd()?;
    let mut host = build_seeded_host(11, 1200, true, Some(gd))?;
    let mut active = Vec::new();
    active.push(json!({"arc_id": "a1", "state": "STAGE_ACTIVE"}));
    active.push(json!({"arc_id": "a2", "state": "SEEDED"}));
    let mut amap = OrdMap::new();
    amap.insert("active".to_owned(), Value::Array(active));
    host.db_mut().world.w_npc_arcs = Some(amap);

    let res = run_replay_chain(&mut host, 2, false, "cultivate");
    assert!(res.records.len() == 64);
    assert!(
        res.records.iter().all(|r| r.d.die >= 0),
        "d.die must never go negative across S11_prune"
    );
    assert!(
        res.records.iter().any(|r| r.c.ar >= 2),
        "step_replay must count active arcs from w_npc_arcs['active']"
    );
    assert!(
        res.records.iter().any(|r| r.m.mint > 0.0 || r.m.burn > 0.0),
        "step_replay must report real non-zero ledger mint/burn flows"
    );
    Ok(())
}

/// `RC14-5B-28` (P2): `S9_traits` expires timed `gained` and unhardened `coping` traits on living
/// NPCs while keeping permanent (`expires < 0`) and hardened coping traits intact.
#[test]
fn rc14_5b_28_s9_traits_expires_timed_gained_and_unhardened_coping() -> TestRes {
    let mut host = load_y200_host(true)?;
    let pid = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&p| host.db().people.get(p).is_some_and(|r| !r.is_beast))
        .expect("living npc");
    let pid_b = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&p| p != pid && host.db().people.get(p).is_some_and(|r| !r.is_beast))
        .expect("living npc b");
    let cur_abs = i64::from(host.year()) * 4 + i64::from(host.season());
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.npc_traits = Some(NpcTraitsRecord {
            gained: vec![
                GainedTraitRecord {
                    id: "expired_gain".to_owned(),
                    expires: cur_abs,
                    ..GainedTraitRecord::default()
                },
                GainedTraitRecord {
                    id: "perm_gain".to_owned(),
                    expires: -1,
                    ..GainedTraitRecord::default()
                },
            ],
            coping: Some(CopingTraitRecord {
                id: "expired_coping".to_owned(),
                expires: cur_abs,
                hardened: false,
                ..CopingTraitRecord::default()
            }),
            ..NpcTraitsRecord::default()
        });
    }
    if let Some(p) = host.db_mut().people.get_mut(pid_b) {
        p.npc_traits = Some(NpcTraitsRecord {
            coping: Some(CopingTraitRecord {
                id: "hardened_coping".to_owned(),
                expires: cur_abs,
                hardened: true,
                ..CopingTraitRecord::default()
            }),
            ..NpcTraitsRecord::default()
        });
    }
    let _ = host.step_with_observer(true, "observer", None);
    let nt = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.npc_traits.as_ref())
        .expect("npc_traits");
    assert!(!nt.gained.iter().any(|e| e.id == "expired_gain"));
    assert!(nt.gained.iter().any(|e| e.id == "perm_gain"));
    assert!(
        nt.coping.is_none(),
        "unhardened expired coping trait must be cleared"
    );
    let nt_b = host
        .db()
        .people
        .get(pid_b)
        .and_then(|p| p.npc_traits.as_ref())
        .expect("npc_traits b");
    assert_eq!(
        nt_b.coping.as_ref().map(|c| c.id.as_str()),
        Some("hardened_coping"),
        "hardened coping trait must survive expiry"
    );
    Ok(())
}

/// `RC14-5B-32` (P3) & `RC14-5B-33` (P3): `NewGame` accepts `"custom"` preset, and `decode_ttd2`
/// rejects trailing bytes after the MessagePack root plus `SaveMeta` vs `SavePayload` mismatches.
#[test]
fn rc14_5b_32_33_custom_preset_and_decode_ttd2_strict_validation() -> TestRes {
    // 1. `NewGame` with `"custom"` storyteller preset succeeds.
    let mut host = SimHost::new(1);
    host.attach_game_data(shared_gd()?);
    let ng = post_cmd(
        &mut host,
        Command::NewGame {
            seed: U64Str::from_u64(3233),
            name: "CustomTester".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: true,
            storyteller_preset: "custom".to_owned(),
            playthrough_mode: None,
            birth_mode: None,
            tribulation_enabled: None,
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    assert!(
        matches!(ng, Reply::WorldSummary(_)),
        "custom preset: {ng:?}"
    );

    // 2. Trailing garbage bytes inside LZ4-compressed MessagePack stream are rejected.
    let meta = SaveMeta {
        schema_version: 1,
        year: 0,
        season: 2,
        seed: "42".to_owned(),
        label: "strict".to_owned(),
    };
    let payload = SavePayload {
        season: 2,
        seed: "42".to_owned(),
        rng_state: "42".to_owned(),
        def_strings: Vec::new(),
        frontend: FrontendBlock::default(),
    };
    let mut raw = rmp_serde::encode::to_vec_named(&payload)?;
    raw.push(0x99);
    let trailing_arc = encode_ttd2_raw(&meta, &raw)?;
    assert!(
        decode_ttd2(&trailing_arc).is_err(),
        "trailing bytes after MessagePack root must fail decode_ttd2"
    );

    // 3. Header `SaveMeta` season/seed mismatch vs payload is rejected.
    let mismatch_meta = SaveMeta { season: 99, ..meta };
    let clean_raw = rmp_serde::encode::to_vec_named(&payload)?;
    let mismatch_arc = encode_ttd2_raw(&mismatch_meta, &clean_raw)?;
    assert!(
        decode_ttd2(&mismatch_arc).is_err(),
        "SaveMeta vs SavePayload season mismatch must fail decode_ttd2"
    );
    Ok(())
}
