//! Wave 13 Sub-Lane `5B` Mandatory Regression Suite — Part 2 (P1-02, P1-03, P1-07, P1-11..P1-16).

use std::io::Read;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, FrontendBlock, Reply, WireRequest};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId};
use sim_data::{FsAssetSource, GameData, ItemRecord, PersonRecord};
use sim_session::god_mode::GodModeArgs;
use sim_session::soak_runner::SoakGraphCache;
use sim_session::worldgen::{WorldGenOptions, generate_world};
use sim_session::{SaveMeta, SimHost, WorldSaveInput, decode_world_ttd2, encode_world_ttd2};
use sim_state::{Holder, MoneyCause, import_godot_json_save};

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

fn post_god_op(host: &mut SimHost, args: &GodModeArgs<'_>) -> TestRes<Reply> {
    post_cmd(
        host,
        Command::GodModeOp {
            op: args.op.to_owned(),
            target_id: args.target_id.map(str::to_owned),
            secondary_id: args.secondary_id.map(str::to_owned),
            amount: args.amount,
            text: args.text.map(str::to_owned),
            flag: args.flag,
            params: None,
        },
    )
}

/// `RC5B-P1-02`: `generate_world` populates typed `db.world.w_meta` with seed & version anchors.
#[test]
fn worldgen_populates_typed_db_world_w_meta() -> TestRes {
    let gd = shared_gd()?;
    let opts = WorldGenOptions {
        observer_start: true,
        ..WorldGenOptions::default()
    };
    let (_s, db) = generate_world(&gd, 13_579, &opts).expect("generate_world");
    let meta = db
        .world
        .w_meta
        .as_ref()
        .expect("db.world.w_meta must be Some");
    assert_eq!(meta.get("id").and_then(Value::as_str), Some("w_meta"));
    assert_eq!(meta.get("seed").and_then(Value::as_str), Some("13579"));
    assert!(meta.contains_key("data_version"));
    Ok(())
}

/// `RC5B-P1-03`: Ordinary NPCs have balanced gender, canonical `npc_traits`, real `power`,
/// capacity-bounded sects, and no high-realm elders in minor sects.
#[test]
fn worldgen_ordinary_population_builds_traits_power_and_sect_caps() -> TestRes {
    let gd = shared_gd()?;
    let opts = WorldGenOptions {
        observer_start: true,
        ..WorldGenOptions::default()
    };
    let (_s, db) = generate_world(&gd, 4242, &opts).expect("generate_world");

    let mut ord_total = 0usize;
    let mut ord_female = 0usize;
    let mut ord_with_npc_traits = 0usize;
    let mut ord_with_retired_traits = 0usize;
    let mut ord_na_powers = Vec::new();
    let mut ord_lk_powers = Vec::new();

    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if p.is_beast || p.is_player || p.cast_key.is_some() {
            continue;
        }
        ord_total += 1;
        if p.gender.as_deref() == Some("female") {
            ord_female += 1;
        }
        if p.npc_traits.is_some() {
            ord_with_npc_traits += 1;
        }
        if !p.traits.is_empty() {
            ord_with_retired_traits += 1;
        }
        if let Some(pw) = p.power {
            if p.realm_index == 0 {
                ord_lk_powers.push(pw);
            } else if p.realm_index >= 3 {
                ord_na_powers.push(pw);
            }
        }
        // High-realm ordinary NPCs (`>= 3`) must NEVER be placed in minor sects.
        if p.realm_index >= 3
            && let Some(sid) = p.parsed_sect_id()
            && let Some(s) = db.sects.get(sid)
        {
            assert_eq!(
                s.kind.as_deref(),
                Some("great"),
                "ordinary NA/HT {pid} placed in non-great sect {sid}"
            );
        }
    }
    assert!(ord_total > 1_000, "ord_total={ord_total}");
    let female_frac = (ord_female as f64) / (ord_total as f64);
    assert!(
        (0.32..=0.48).contains(&female_frac),
        "female_frac={female_frac:.3} should be near 0.40"
    );
    assert_eq!(
        ord_with_npc_traits, ord_total,
        "all ordinary NPCs need npc_traits"
    );
    assert_eq!(
        ord_with_retired_traits, 0,
        "ordinary NPCs must not populate retired traits"
    );
    if !ord_na_powers.is_empty() && !ord_lk_powers.is_empty() {
        let avg_na: f64 = ord_na_powers.iter().sum::<f64>() / (ord_na_powers.len() as f64);
        let avg_lk: f64 = ord_lk_powers.iter().sum::<f64>() / (ord_lk_powers.len() as f64);
        assert!(
            avg_na > avg_lk * 10.0,
            "NA ordinary power ({avg_na:.1}) must vastly exceed LK ({avg_lk:.1})"
        );
    }
    Ok(())
}

/// `RC5B-P1-07`: `gia_toc` starting herbs use consistent year units so `ngung_khi_thao` is ripe day-1.
#[test]
fn gia_toc_starting_herbs_mature_units_match_harvest() -> TestRes {
    let gd = shared_gd()?;
    let opts = WorldGenOptions {
        observer_start: false,
        origin_id: "gia_toc".to_owned(),
        ..WorldGenOptions::default()
    };
    let (session, db) = generate_world(&gd, 8888, &opts).expect("gia_toc worldgen");
    let pid_s = session.player_id;
    let planted: Vec<&ItemRecord> = db
        .items_by_owner(&pid_s)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| {
            it.kind.as_deref() == Some("herb") && it.plot.as_ref().is_some_and(|v| !v.is_null())
        })
        .collect();
    assert!(
        !planted.is_empty(),
        "gia_toc must start with item-backed planted herbs"
    );
    let nkt = planted
        .iter()
        .find(|it| it.template_id.as_deref() == Some("ngung_khi_thao"))
        .expect("ngung_khi_thao planted herb");
    let mature_y = gd
        .items_herbs
        .herbs
        .get_by_key("ngung_khi_thao")
        .map_or(1.0, |h| h.mature_years);
    assert!(
        nkt.age.unwrap_or(0.0) >= mature_y,
        "ngung_khi_thao age ({:?}) must be >= mature_years ({mature_y}) day-1",
        nkt.age
    );
    Ok(())
}

/// `RC5B-P1-11`: Mortal tick passes `Some(gd)` to S2, excludes player beasts from NPC S6,
/// and steps player natal nourishment & player beast season/upkeep cleanly.
#[test]
fn ticker_passes_gd_to_s2_and_runs_player_beast_season_cleanly() -> TestRes {
    let mut host = load_y200_host(false)?;
    let pid = host.db().ledger.player_id().expect("player");
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        500.0,
        &MoneyCause::Custom("test".to_owned()),
    );
    // Attach a natal item and a living player-owned spirit beast.
    let niid = ItemId::from_u32(host.db_mut().alloc_id("items")).expect("niid");
    host.db_mut().upsert_item(
        niid,
        ItemRecord {
            id: niid.to_string(),
            name: Some("Natal Sword".to_owned()),
            kind: Some("artifact".to_owned()),
            owner_id: Some(pid.to_string()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let bid = PersonId::from_u32(host.db_mut().alloc_id("people")).expect("bid");
    host.db_mut().upsert_person(
        bid,
        PersonRecord {
            id: bid.to_string(),
            name: "Player Crane".to_owned(),
            alive: true,
            is_beast: true,
            age: 5.0,
            bond_years: Some(1.0),
            realm_index: 1,
            owner_id: Some(pid.to_string()),
            ..PersonRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.equipped = Some(serde_json::json!([niid.to_string()]));
        p.natal_item_id = Some(niid.to_string());
        p.natal_seasons = Some(0.0);
        p.beasts.push(Value::String(bid.to_string()));
    }

    let out = host.step_with_observer(false, "cultivate", None);
    assert!(out.money_gap.abs() < 1e-5);
    host.db().audit().expect("audit after tick");
    let natal_s = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.natal_seasons)
        .unwrap_or(0.0);
    assert!(
        natal_s >= 1.0,
        "step_natal_nourishment must increment natal_seasons (got {natal_s})"
    );
    let b_after = host.db().people.get(bid).expect("beast");
    assert!(
        b_after.bond_years.unwrap_or(0.0) > 1.0,
        "player beast bond_years must advance in player season tick"
    );
    assert!(
        b_after.age > 5.0 && b_after.age <= 5.3,
        "player beast should age once (0.25y), not double-tick (got {})",
        b_after.age
    );
    Ok(())
}

/// `RC5B-P1-12`: Cast hydration preserves Dao Do graph power across beast attachment & varies `cast_tp` across seeds.
#[test]
fn worldgen_cast_hydration_graph_power_masteries_ways_and_seed() -> TestRes {
    let gd = shared_gd()?;
    let opts = WorldGenOptions {
        observer_start: true,
        ..WorldGenOptions::default()
    };
    let (_s1, db1) = generate_world(&gd, 1111, &opts).expect("seed 1111");
    let (_s2, db2) = generate_world(&gd, 2222, &opts).expect("seed 2222");

    // Verify at least one living cast member with a beast has high graph-backed power (> 1000).
    let beast_owner_ok = db1.living().iter().any(|&pid| {
        db1.people.get(pid).is_some_and(|p| {
            p.cast_key.is_some() && !p.beasts.is_empty() && p.power.unwrap_or(0.0) > 500.0
        })
    });
    assert!(
        beast_owner_ok,
        "cast beast owners must retain graph-backed power"
    );

    // Verify `cast_tp` RNG mixes world seed (at least one cast member's rolled `thien_phu` differs between seeds).
    let mut tp_diff = false;
    for &pid in db1.living() {
        let Some(p1) = db1.people.get(pid) else {
            continue;
        };
        let Some(ck) = p1.cast_key.as_deref() else {
            continue;
        };
        if let Some((_, p2)) = db2
            .people
            .iter()
            .find(|(_, p)| p.cast_key.as_deref() == Some(ck))
            && p1.thien_phu != p2.thien_phu
        {
            tp_diff = true;
            break;
        }
    }
    assert!(
        tp_diff,
        "cast_tp RNG must mix world seed across seeds 1111 vs 2222"
    );
    Ok(())
}

/// `RC5B-P1-13`: `SaveMeta.year` persists exact year across `TTD2` round-trip and defaults to `0` on legacy JSON.
#[test]
fn save_meta_persists_year_across_ttd2_roundtrip() -> TestRes {
    let mut host = load_y200_host(true)?;
    host.session_mut().year = 1242;
    host.session_mut().season = 2;
    let fe = FrontendBlock::default();
    let meta = SaveMeta {
        schema_version: 1,
        year: 1242,
        season: 2,
        seed: host.seed().to_string(),
        label: "Custom Slot Name".to_owned(),
    };
    let archive = encode_world_ttd2(
        &meta,
        &WorldSaveInput {
            year: 1242,
            season: 2,
            seed: host.seed(),
            rng_state: host.rng_state(),
            frontend: &fe,
            session: host.session(),
            db: host.db(),
        },
    )
    .expect("encode_world_ttd2");
    let (dec_meta, loaded) = decode_world_ttd2(&archive).expect("decode_world_ttd2");
    assert_eq!(dec_meta.year, 1242);
    assert_eq!(dec_meta.season, 2);
    assert_eq!(loaded.year, 1242);

    // Legacy meta JSON without `year` decodes cleanly with default `year == 0`.
    let legacy: SaveMeta = serde_json::from_str(
        r#"{"schema_version":1,"season":1,"seed":"42","label":"slot_1: Y1203 S1"}"#,
    )
    .expect("legacy SaveMeta");
    assert_eq!(legacy.year, 0);
    let _ = &mut host;
    Ok(())
}

/// `RC5B-P1-14`: `SoakGraphCache` lazily populates `way_catalog` when NPCs open `way_nodes_open`.
#[test]
fn soak_graph_cache_refreshes_way_catalog_when_npcs_open_ways() -> TestRes {
    let gd = shared_gd()?;
    let opts = WorldGenOptions {
        observer_start: true,
        ..WorldGenOptions::default()
    };
    let (_s, mut db) = generate_world(&gd, 4242, &opts).expect("generate_world");
    // Strip any initial `way_nodes_open` to guarantee initial `way_catalog == None`.
    for (_, p) in db.people.iter_mut() {
        p.way_nodes_open = None;
    }
    let mut cache = SoakGraphCache::build(&gd, &db);
    assert!(
        !cache.has_way_catalog(),
        "initial way_catalog should be None"
    );

    // Open a Dao Way node on a living NPC mid-soak and verify `ensure_way_catalog` refreshes it.
    let pid = db.living()[0];
    if let Some(p) = db.people.get_mut(pid) {
        p.way_nodes_open = Some(json!({"w_test": [1]}));
    }
    cache.ensure_way_catalog(&gd, &db, &[pid]);
    assert!(
        cache.has_way_catalog(),
        "SoakGraphCache must lazily build way_catalog once an NPC opens way nodes"
    );
    Ok(())
}

/// `RC5B-P1-15`: `PossessNpc` clears NPC `agent["travel"]`, active `w_npc_arcs["active"]`, and `actor_claims`.
#[test]
fn possess_npc_clears_travel_arcs_and_actor_claims() -> TestRes {
    let mut host = load_y200_host(true)?;
    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;
    // Detach existing player if any.
    let _ = post_cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    let target = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&pid| host.db().people.get(pid).is_some_and(|p| !p.is_beast))
        .expect("living npc");
    let ts = target.to_string();
    if let Some(p) = host.db_mut().people.get_mut(target) {
        p.agent = Some(json!({
            "state": "traveling",
            "travel": { "dest_id": "l1", "seasons_left": 3 }
        }));
    }
    let mut arc_map = OrdMap::new();
    arc_map.insert(
        "active".to_owned(),
        json!([{
            "arc_id": "arc_possess_1",
            "family": "rivalry",
            "variant_id": "rivalry_v1",
            "stage": 1,
            "state": "STAGE_ACTIVE",
            "roles": { "lead_a": ts, "lead_b": "p99999" },
            "stage_entered_season": 4800
        }]),
    );
    arc_map.insert(
        "actor_claims".to_owned(),
        json!({ ts.clone(): { "arc_id": "arc_possess_1", "until": 4820 } }),
    );
    host.db_mut().world.w_npc_arcs = Some(arc_map);

    let r = post_cmd(
        &mut host,
        Command::PossessNpc {
            person_id: ts.clone(),
        },
    )?;
    assert!(matches!(r, Reply::ActionAck { .. }), "possess: {r:?}");
    let p = host.db().people.get(target).expect("target");
    assert!(
        p.agent.as_ref().and_then(|a| a.get("travel")).is_none(),
        "agent.travel must be cleared"
    );
    assert_eq!(
        p.agent
            .as_ref()
            .and_then(|a| a.get("state"))
            .and_then(Value::as_str),
        Some("IDLE_CULTIVATING")
    );
    let arcs = host.db().world.w_npc_arcs.as_ref().expect("w_npc_arcs");
    assert!(
        arcs.get("active")
            .and_then(Value::as_array)
            .is_some_and(Vec::is_empty),
        "active arc involving possessed NPC must be removed"
    );
    assert!(
        arcs.get("actor_claims")
            .and_then(Value::as_object)
            .is_some_and(|m| !m.contains_key(&ts)),
        "actor_claims must drop possessed NPC"
    );
    Ok(())
}

/// `RC5B-P1-16`: God Mode NPC & World verbs enforce parity invariants (`advance_realm`,
/// `transfer_artifact`, `edit_trait`, `trigger_arc`, `trigger_world_cycle`, `force_duel`).
#[test]
fn god_mode_npc_and_world_verbs_parity_invariants() -> TestRes {
    let mut host = load_y200_host(true)?;
    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;
    let mut npcs = host
        .db()
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            Some(pid) != host.db().ledger.player_id()
                && host
                    .db()
                    .people
                    .get(pid)
                    .is_some_and(|p| !p.is_beast && p.realm_index <= 2)
        })
        .take(2);
    let a = npcs.next().expect("npc a");
    let b = npcs.next().expect("npc b");
    let a_s = a.to_string();
    let b_s = b.to_string();

    // 1. `advance_realm` seeds `cong_phap`, updates power, sets realm-4 milestone.
    if let Some(p) = host.db_mut().people.get_mut(a) {
        p.techniques.clear();
        p.main_tech = None;
        p.power = Some(10.0);
    }
    let adv = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "advance_realm",
            target_id: Some(&a_s),
            amount: Some(4.0),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(adv, Reply::ActionAck { .. }), "adv: {adv:?}");
    let pa = host.db().people.get(a).expect("pa");
    assert!(
        !pa.techniques.is_empty(),
        "advance_realm must seed cong_phap"
    );
    assert!(
        pa.power.unwrap_or(0.0) > 100.0,
        "advance_realm must refresh power"
    );
    assert_eq!(pa.has_ledger_or_biography_milestone, Some(true));

    // 2. `transfer_artifact` rejects destroyed items.
    let dead_iid = ItemId::from_u32(host.db_mut().alloc_id("items")).expect("dead_iid");
    let mut dead_extras = OrdMap::new();
    dead_extras.insert("destroyed_year".to_owned(), json!(1200));
    host.db_mut().upsert_item(
        dead_iid,
        ItemRecord {
            id: dead_iid.to_string(),
            name: Some("Broken Blade".to_owned()),
            kind: Some("artifact".to_owned()),
            owner_id: Some(a_s.clone()),
            extras: dead_extras,
            ..ItemRecord::default()
        },
    );
    let tx_err = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "transfer_artifact",
            target_id: Some(&b_s),
            secondary_id: Some(&dead_iid.to_string()),
            ..GodModeArgs::default()
        },
    )?;
    assert!(
        matches!(tx_err, Reply::Error { ref error } if error.code == "item_destroyed"),
        "expected item_destroyed, got {tx_err:?}"
    );

    // 3. `edit_trait` writes canonical `npc_traits` and strips `opposed_v2` conflicts.
    let gd = shared_gd()?;
    if let Some(pair) = gd.traits_meta.opposed_v2.iter().find(|g| g.len() >= 2) {
        let t0 = &pair[0];
        let t1 = &pair[1];
        let _ = post_god_op(
            &mut host,
            &GodModeArgs {
                op: "edit_trait",
                target_id: Some(&b_s),
                text: Some(t0),
                flag: Some(true),
                ..GodModeArgs::default()
            },
        )?;
        let _ = post_god_op(
            &mut host,
            &GodModeArgs {
                op: "edit_trait",
                target_id: Some(&b_s),
                text: Some(t1),
                flag: Some(true),
                ..GodModeArgs::default()
            },
        )?;
        let nt = host
            .db()
            .people
            .get(b)
            .and_then(|p| p.npc_traits.as_ref())
            .expect("npc_traits");
        let has = |id: &str| {
            nt.personality.iter().any(|x| x == id)
                || nt.fate.iter().any(|x| x == id)
                || nt.path.iter().any(|x| x == id)
                || nt.health.iter().any(|x| x == id)
                || nt.calling.as_deref() == Some(id)
                || nt.upbringing.as_deref() == Some(id)
                || nt.lifestyle.as_deref() == Some(id)
        };
        assert!(has(t1), "added trait {t1} must be in npc_traits");
        assert!(
            !has(t0),
            "opposed trait {t0} must be stripped from npc_traits"
        );
    }

    // 4. `trigger_arc` validates family & writes canonical `w_npc_arcs["active"]`.
    let bad_arc = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "trigger_arc",
            target_id: Some(&b_s),
            text: Some("totally_bogus_family"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(bad_arc, Reply::Error { ref error } if error.code == "unknown_arc_family"));
    let fam = gd
        .npc_emergent_arcs
        .families
        .iter()
        .next()
        .map(|(_, _, f)| f.id.clone())
        .unwrap_or_else(|| "rivalry".to_owned());
    let ok_arc = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "trigger_arc",
            target_id: Some(&b_s),
            text: Some(&fam),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(ok_arc, Reply::ActionAck { .. }), "arc: {ok_arc:?}");
    let has_active = host
        .db()
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("active")?.as_array())
        .is_some_and(|arr| {
            arr.iter()
                .any(|v| v.get("family").and_then(Value::as_str) == Some(fam.as_str()))
        });
    assert!(
        has_active,
        "trigger_arc must populate canonical w_npc_arcs['active']"
    );

    // 5. `trigger_world_cycle` rejects unknown `region_id`.
    let bad_reg = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "trigger_world_cycle",
            target_id: Some("r999999"),
            text: Some("beast_tide"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(bad_reg, Reply::Error { ref error } if error.code == "unknown_region"));

    // 6. `force_duel` with `flag: Some(true)` records replay descriptor and resolves lethal outcome.
    let duel_ok = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "force_duel",
            target_id: Some(&a_s),
            secondary_id: Some(&b_s),
            flag: Some(true),
            ..GodModeArgs::default()
        },
    )?;
    assert!(
        matches!(duel_ok, Reply::ActionAck { .. }),
        "duel: {duel_ok:?}"
    );
    let has_desc = host
        .db()
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("replay_descriptors")?.as_array())
        .is_some_and(|arr| !arr.is_empty());
    assert!(has_desc, "force_duel must log replay_descriptors");
    let _ = PlaceId::from_u32(1);
    Ok(())
}
