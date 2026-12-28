//! Wave 7A-1 proof suite covering real `person_to_sim_build`, `traits.json` modifiers &
//! exclusions, Heavenly Tribulation breakthrough wiring, real `use_item`, `dao_respec_subtree`
//! pill consumption, `side_tree` / `dao_way` validation, `build_codex_state` (10 books / 50
//! achievements), `craft_abode` (28 herbs / 35 recipes), `build_gen`, `rating_bg_compile`,
//! and `demographics/beasts.rs`.

use std::path::PathBuf;
use std::sync::Arc;

use serde_json::json;
use sim_api::{Command, Reply, WireRequest};
use sim_combat::engine::run_fight;
use sim_combat::types::{FightOptions, Setup};
use sim_core::{GodotPcg32, IdKey, ItemId, PersonId, PlaceId, SectId};
use sim_data::records_entities::{
    NpcTraitsRecord, PersonDiagramRecord, TalentTraitRecord, ThienPhuRecord,
};
use sim_data::{FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, SectRecord};
use sim_rules::character::stat_sheet::{SheetContext, build_with_context};
use sim_rules::character::traits::{are_compatible_gd, effects_from_game_data};
use sim_rules::crafting::{alchemy, herbs, refinery, talismans};
use sim_session::SimHost;
use sim_session::views::craft_abode::{
    build_abode_detail_with_data, build_beasts_detail, build_refining_detail, build_talisman_detail,
};
use sim_session::views::fight::{
    CompileGraphs, compile_person_profile_with_env, get_or_compile_combat_env,
    person_to_sim_build_full,
};
use sim_session::views::lifecycle::{build_codex_state, build_tribulation_detail};
use sim_session::views::world::build_sect_detail_with_data;
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::build_gen::generate_npc_build;
use sim_world::demographics::beasts::{run_s4b_beasts_with_data, run_s6_beasts};
use sim_world::rating_bg_compile::{RatingBgService, RatingBudgetConfig};

fn must<T>(opt: Option<T>, msg: &str) -> Result<T, Box<dyn std::error::Error>> {
    opt.ok_or_else(|| msg.into())
}

fn must_ok<T, E: std::fmt::Display>(
    res: Result<T, E>,
    msg: &str,
) -> Result<T, Box<dyn std::error::Error>> {
    res.map_err(|e| format!("{msg}: {e}").into())
}

fn load_gd() -> Result<Arc<GameData>, Box<dyn std::error::Error>> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    Ok(Arc::new(must_ok(
        GameData::load(&FsAssetSource::new(dir, None)),
        "load GameData",
    )?))
}

fn send(host: &mut SimHost, command: Command) -> Result<Reply, Box<dyn std::error::Error>> {
    let bytes = must_ok(
        serde_json::to_vec(&WireRequest::Command {
            command,
            locale: Some("en".to_owned()),
        }),
        "encode request",
    )?;
    must_ok(serde_json::from_slice(&host.post(&bytes)), "decode reply")
}

fn base_person(
    raw_id: u32,
    name: &str,
    realm: i64,
    stage: i64,
    level: i64,
) -> Result<(PersonId, PersonRecord), Box<dyn std::error::Error>> {
    let pid = must(PersonId::from_raw(raw_id), "nonzero person id")?;
    let rec = PersonRecord {
        id: pid.to_string(),
        name: name.to_owned(),
        alive: true,
        is_player: raw_id == 1,
        age: 35.0,
        realm_index: realm,
        stage,
        level,
        level_peak: level,
        tu_vi: 0.0,
        vitality: 1.0,
        thien_phu: Some(ThienPhuRecord {
            ngo_tinh: 60.0,
            can_cot: 60.0,
            than_hon: 60.0,
            khi_van: 55.0,
            dao_tam: 60.0,
            mi_luc: 50.0,
            nghi_luc: 50.0,
        }),
        linh_can: Some(json!({"elements": {"kim": 75.0, "hoa": 40.0}})),
        tree_points: Some(20),
        ..PersonRecord::default()
    };
    Ok((pid, rec))
}

#[test]
fn traits_json_modifiers_and_opposed_v2_alter_stat_sheet() -> Result<(), Box<dyn std::error::Error>>
{
    let gd = load_gd()?;
    let te = effects_from_game_data(&gd);
    assert!(!te.mods.is_empty(), "traits.json modifiers must be parsed");
    assert!(
        !are_compatible_gd(&gd, &["perfect_foundation".to_owned()], "flawed_foundation"),
        "opposed_v2 exclusion must reject incompatible trait"
    );
    assert!(
        !are_compatible_gd(&gd, &["quick_minded".to_owned()], "slow_witted"),
        "opposed_v2 talent exclusion must reject slow_witted"
    );

    let (_, plain) = base_person(1, "Plain", 1, 0, 20)?;
    let mut gifted = plain.clone();
    gifted.npc_traits = Some(NpcTraitsRecord {
        personality: vec!["brave".to_owned()],
        talent: vec![TalentTraitRecord {
            id: "quick_minded".to_owned(),
            tier: 3,
        }],
        ..NpcTraitsRecord::default()
    });
    let s_plain = build_with_context(&gd, &plain, &SheetContext::default(), &[]);
    let s_gift = build_with_context(&gd, &gifted, &SheetContext::default(), &[]);
    assert!(
        (s_gift.total("khi_huyet_pct") - s_plain.total("khi_huyet_pct") - 4.0).abs() < 1e-6,
        "brave must add +4.0 khi_huyet_pct"
    );
    assert!(
        (s_gift.total("evade_pct") - s_plain.total("evade_pct") + 1.6).abs() < 1e-6,
        "brave must subtract -1.6 evade_pct"
    );
    assert!(
        (s_gift.total("cultivation_speed_pct") - s_plain.total("cultivation_speed_pct") - 6.0)
            .abs()
            < 1e-6,
        "quick_minded tier 3 (1-based) must add +6.0 cultivation_speed_pct"
    );
    Ok(())
}

#[test]
fn real_person_to_sim_build_reflects_loadout_dao_and_produces_distinct_fights()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_gd()?;
    let (k, lib) = must_ok(get_or_compile_combat_env(&gd), "compile combat env")?;
    let mut db = WorldDb::new();
    let (p1, mut a) = base_person(1, "Iron Blade", 2, 1, 55)?;
    let (p2, mut b) = base_person(2, "Cloud Monk", 2, 1, 55)?;

    // Distinct custom arts from combat_arts via diagram slots + distinct traits/stats.
    let art_ids: Vec<String> = gd
        .combat_arts
        .iter()
        .take(6)
        .map(|(_, id, _)| id.to_owned())
        .collect();
    assert!(art_ids.len() >= 4);
    a.diagram = Some(PersonDiagramRecord {
        id: "luc_hop".to_owned(),
        lay: true,
        slots: vec![
            sim_data::records_entities::DiagramSlotRecord {
                art_id: Some(art_ids[0].clone()),
                condition: None,
            },
            sim_data::records_entities::DiagramSlotRecord {
                art_id: Some(art_ids[1].clone()),
                condition: None,
            },
        ],
        ..PersonDiagramRecord::default()
    });
    a.npc_traits = Some(NpcTraitsRecord {
        personality: vec!["brave".to_owned()],
        ..NpcTraitsRecord::default()
    });
    a.tree_nodes = vec![69];

    must(b.thien_phu.as_mut(), "tp")?.can_cot = 25.0;
    b.diagram = Some(PersonDiagramRecord {
        id: "luc_hop".to_owned(),
        lay: true,
        slots: vec![sim_data::records_entities::DiagramSlotRecord {
            art_id: Some(art_ids[3].clone()),
            condition: None,
        }],
        ..PersonDiagramRecord::default()
    });

    // Give fighter A a real armor artifact boosting ward/defense and a weapon with real attack.
    let arm_id = must(ItemId::from_raw(10), "item id")?;
    db.upsert_item(
        arm_id,
        ItemRecord {
            id: arm_id.to_string(),
            owner_id: Some(p1.to_string()),
            kind: Some("artifact".to_owned()),
            name: Some("Iron Plate".to_owned()),
            base: Some("giap".to_owned()),
            grade: Some(2),
            tier: Some(2),
            defense: Some(120.0),
            ..ItemRecord::default()
        },
    );
    let wep_id = must(ItemId::from_raw(11), "wep id")?;
    db.upsert_item(
        wep_id,
        ItemRecord {
            id: wep_id.to_string(),
            owner_id: Some(p1.to_string()),
            kind: Some("artifact".to_owned()),
            name: Some("Bronze Sword".to_owned()),
            base: Some("phi_kiem".to_owned()),
            grade: Some(2),
            tier: Some(2),
            attack: Some(150.0),
            ..ItemRecord::default()
        },
    );
    // Use v1 Array format to also verify equipped_slot_map handles Array + Object.
    a.equipped = Some(json!([arm_id.to_string(), wep_id.to_string()]));
    db.upsert_person(p1, a.clone());
    db.upsert_person(p2, b.clone());

    let ba = person_to_sim_build_full(&a, &db, &gd, CompileGraphs::default());
    let bb = person_to_sim_build_full(&b, &db, &gd, CompileGraphs::default());
    assert_ne!(
        ba["arts"], bb["arts"],
        "fighters with different diagram loadouts must compile distinct arts"
    );
    assert!(
        ba["n_body"].as_f64().unwrap_or(0.0) > bb["n_body"].as_f64().unwrap_or(0.0),
        "higher can_cot + brave must yield larger n_body pool"
    );
    assert!(
        ba["layers"][2].as_f64().unwrap_or(0.0) > 0.0,
        "F3: weapon attack must populate offense layer L3"
    );
    assert!(
        ba["wards"].as_array().is_some_and(
            |w| !w.is_empty() && w[0].get("own_slot").and_then(|v| v.as_bool()) == Some(true)
        ),
        "F8: giap must emit common_ward object with own_slot=true"
    );
    assert!(
        ba.get("divine_sense").is_none(),
        "F6: fighter build must not emit raw divine_sense"
    );
    let mods_a = ba["modifiers"].as_array().cloned().unwrap_or_default();
    assert!(
        mods_a
            .iter()
            .any(|m| m.get("key").and_then(|v| v.as_str()) == Some("evade_pct")),
        "F1: CHARACTER_MODS stats like evade_pct must pass into build modifiers"
    );

    let pa = must_ok(
        compile_person_profile_with_env(&a, &db, &gd, &k, &lib, CompileGraphs::default()),
        "compile A",
    )?;
    let pb = must_ok(
        compile_person_profile_with_env(&b, &db, &gd, &k, &lib, CompileGraphs::default()),
        "compile B",
    )?;
    assert_ne!(pa.arts.len(), pb.arts.len());
    let res = run_fight(
        &pa,
        &pb,
        &k,
        77,
        &FightOptions {
            fixed_order: true,
            log_enabled: false,
            track_telemetry: false,
            setup: Setup::default(),
        },
    );
    assert!(res.a_end.hp_max > res.b_end.hp_max);
    Ok(())
}

#[test]
fn breakthrough_runs_real_tribulation_and_materializes_reward()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_gd()?;
    let mut host = SimHost::new(42);
    host.attach_game_data(gd.clone());

    let mut db = WorldDb::new();
    let (pid, mut p) = base_person(1, "Ascendant", 2, 3, 80)?;
    // Max out tu_vi to satisfy bottleneck at ket_dan stage 2 -> nguyen_anh.
    p.tu_vi = 10_000_000.0;
    must(p.thien_phu.as_mut(), "tp")?.can_cot = 95.0;
    must(p.thien_phu.as_mut(), "tp")?.ngo_tinh = 95.0;
    must(p.thien_phu.as_mut(), "tp")?.khi_van = 95.0;
    db.upsert_person(pid, p);
    db.ledger.set_player_id_raw(Some(pid));
    host.install_world_state(1200, 0, 42, 42, db, false);
    host.session_mut().tribulation_enabled = true;

    // Preview must come from real ket_dan_to_nguyen_anh (2 waves) + boss pool rewards.
    let preview = build_tribulation_detail(host.session(), host.db(), Some(&gd));
    assert_eq!(preview.strike_waves, 2, "ket_dan_to_nguyen_anh has 2 waves");
    assert!(
        !preview.rewards.is_empty(),
        "preview must list real boss rewards"
    );

    let reply = send(
        &mut host,
        Command::AttemptBreakthrough {
            pill_item_id: None,
            use_talisman: false,
            burn_life: None,
            confirm_bare: None,
        },
    )?;
    let p_after = must(host.db().people.get(pid), "player present")?;
    assert!(
        p_after
            .extras
            .contains_key(&"last_tribulation_result".to_owned()),
        "major breakthrough roll must run real sim_combat::tribulation and persist result; reply={reply:?}"
    );

    // If survived, reward choice must materialize a real item; if failed, verify lethal death.
    if !host.session().pending_tribulation_reward.is_null() {
        let before_items = host.db().items.len();
        let bad_r = send(
            &mut host,
            Command::ChooseTribulationReward {
                reward_id: "nonexistent_reward_xyz".to_owned(),
            },
        )?;
        assert!(
            matches!(bad_r, Reply::Error { .. }),
            "invalid reward must error"
        );
        let reply = send(
            &mut host,
            Command::ChooseTribulationReward {
                reward_id: "0".to_owned(),
            },
        )?;
        assert!(matches!(reply, Reply::ActionAck { .. }));
        assert_eq!(host.db().items.len(), before_items + 1);
    } else {
        let res = must(
            p_after.extras.get(&"last_tribulation_result".to_owned()),
            "last_tribulation_result",
        )?;
        assert!(res["wave_count"].as_u64().unwrap_or(0) == 2);
        assert!(
            !p_after.alive,
            "A1: failing Heavenly Tribulation must be lethal"
        );
        assert!(
            p_after.death_cause.is_some(),
            "A1: lethal tribulation must record death_cause"
        );
    }
    Ok(())
}

#[test]
fn use_item_and_retreat_wake_prefs_use_real_data() -> Result<(), Box<dyn std::error::Error>> {
    let gd = load_gd()?;
    let mut host = SimHost::new(9);
    host.attach_game_data(gd.clone());
    let mut db = WorldDb::new();
    let (pid, mut p) = base_person(1, "Alchemist", 0, 0, 5)?;
    p.dan_doc = 40.0;
    p.tu_vi = 10.0;
    db.upsert_person(pid, p);
    db.ledger.set_player_id_raw(Some(pid));
    let pill_id = must(ItemId::from_raw(1), "item id")?;
    db.upsert_item(
        pill_id,
        ItemRecord {
            id: pill_id.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("pill".to_owned()),
            template_id: Some("thanh_doc_dan".to_owned()),
            qty: Some(1.0),
            quality: Some(json!(0)),
            ..ItemRecord::default()
        },
    );
    host.install_world_state(1200, 0, 9, 9, db, false);

    let r = send(
        &mut host,
        Command::UseItem {
            item_id: pill_id.to_string(),
            target_id: None,
        },
    )?;
    assert!(matches!(r, Reply::ActionAck { .. }));
    let p_after = must(host.db().people.get(pid), "player")?;
    assert!(
        p_after.dan_doc < 40.0,
        "thanh_doc_dan must cleanse dan_doc, not add +2"
    );
    assert!(
        (p_after.tu_vi - 10.0).abs() < 1e-6,
        "thanh_doc_dan must NOT grant fake +20 tu_vi"
    );

    let _ = send(
        &mut host,
        Command::SetRetreatWakePrefs {
            wake_on_event: true,
            wake_on_season_cap: true,
            max_seasons: 16,
            wake_quest_deadline: None,
            wake_heart_demon: None,
            wake_watched_auction: None,
            wake_upkeep_shortfall: None,
            wake_open_secret_realm: None,
            wake_ripe_herb: None,
        },
    )?;
    assert_eq!(
        host.session()
            .knowledge
            .get(&"retreat_max_seasons".to_owned())
            .and_then(|v| v.as_u64()),
        Some(16)
    );
    assert_eq!(
        host.db()
            .people
            .get(pid)
            .and_then(|p| p.extras.get(&"retreat_max_seasons".to_owned()))
            .and_then(|v| v.as_u64()),
        Some(16)
    );
    Ok(())
}

#[test]
fn dao_respec_consumes_pill_and_validates_side_tree_and_way()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_gd()?;
    let mut host = SimHost::new(23);
    host.attach_game_data(gd.clone());
    let mut db = WorldDb::new();
    let start_id = *must(gd.dao_do_map.starts.get(&"kim".to_owned()), "kim start")?;
    let neighbor_id = must(
        gd.dao_do_map.edges.iter().find_map(|e| {
            if e.from == start_id {
                Some(e.to)
            } else if e.to == start_id {
                Some(e.from)
            } else {
                None
            }
        }),
        "neighbor node",
    )?;
    let (pid, mut p) = base_person(1, "Dao Seeker", 2, 0, 45)?;
    p.tree_nodes = vec![start_id, neighbor_id];
    db.upsert_person(pid, p);
    db.ledger.set_player_id_raw(Some(pid));
    host.install_world_state(1200, 0, 23, 23, db, false);

    // Without tay_mach_dan, pay_with_pill == true must FAIL cleanly.
    let fail_r = send(
        &mut host,
        Command::DaoRespecSubtree {
            root_node_id: neighbor_id,
            pay_with_pill: true,
        },
    )?;
    assert!(
        matches!(fail_r, Reply::Error { .. }),
        "must reject missing pill"
    );

    // Grant 1 tay_mach_dan pill -> succeeds AND consumes the pill.
    let pill = must(ItemId::from_raw(5), "pill id")?;
    host.db_mut().upsert_item(
        pill,
        ItemRecord {
            id: pill.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("pill".to_owned()),
            template_id: Some("tay_mach_dan".to_owned()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let ok_r = send(
        &mut host,
        Command::DaoRespecSubtree {
            root_node_id: neighbor_id,
            pay_with_pill: true,
        },
    )?;
    assert!(matches!(ok_r, Reply::ActionAck { .. }), "got {ok_r:?}");
    assert!(host.db().items.get(pill).is_none(), "pill must be consumed");

    // Unglimpsed Way apply must fail; invalid side tree must fail.
    let bad_way = send(
        &mut host,
        Command::WayApply {
            way_id: "am".to_owned(),
            node_id: 1,
        },
    )?;
    assert!(matches!(bad_way, Reply::Error { .. }));
    let bad_st = send(
        &mut host,
        Command::SideTreeApply {
            tree_id: "tech:nonexistent".to_owned(),
            node_id: "n0".to_owned(),
        },
    )?;
    assert!(matches!(bad_st, Reply::Error { .. }));

    // Valid Way glimpse produces real affinity offers.
    let gl = send(&mut host, Command::WayGlimpse { slot_index: 0 })?;
    assert!(matches!(gl, Reply::ActionAck { .. }));
    assert!(
        host.session()
            .pending_way_glimpse
            .get("offers")
            .and_then(|v| v.as_array())
            .is_some_and(|a| !a.is_empty())
    );
    Ok(())
}

#[test]
fn codex_craft_world_views_and_crafting_helpers_expose_full_data()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_gd()?;
    let mut host = SimHost::new(31);
    host.attach_game_data(gd.clone());
    let mut db = WorldDb::new();
    let (pid, p) = base_person(1, "Scholar", 1, 0, 25)?;
    db.upsert_person(pid, p);
    let sid = must(SectId::from_raw(1), "sect id")?;
    db.sects.insert(
        sid,
        SectRecord {
            id: sid.to_string(),
            key: "bang_tam".to_owned(),
            name: "Băng Tâm".to_owned(),
            dials: Some(json!({"tax": 2})),
            ..SectRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(pid));
    host.install_world_state(1200, 0, 31, 31, db, false);

    let codex = build_codex_state(host.session(), host.db(), Some(&gd));
    assert_eq!(codex.books.len(), 10, "codex must expose all 10 books");
    assert_eq!(
        codex.achievements_total, 50,
        "codex must expose all 50 achievements"
    );

    let abode = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    // RC18-5C-10 (`IC-W18-M3-03`): Realm-1 exposes the Realm-1 seed catalog subset (`< 28`);
    // elevating to Realm-4 exposes all 28 herbs.
    assert!(
        !abode.known_herbs.is_empty() && abode.known_herbs.len() < 28,
        "Realm-1 abode must expose realm-gated seed subset, got {}",
        abode.known_herbs.len()
    );
    let mut r4_db = host.db().clone();
    if let Some(pr) = r4_db.people.get_mut(pid) {
        pr.realm_index = 4;
    }
    let abode_r4 = build_abode_detail_with_data(host.session(), &r4_db, Some(&gd));
    assert_eq!(
        abode_r4.known_herbs.len(),
        28,
        "Realm-4 abode must expose all 28 herbs"
    );
    assert!(
        abode.works.len() >= 11,
        "abode must expose all real map_works ({})",
        abode.works.len()
    );

    let refining = build_refining_detail(host.session(), host.db(), Some(&gd));
    let alchemy_count = refining
        .recipes
        .iter()
        .filter(|r| r.category == "alchemy")
        .count();
    assert_eq!(
        alchemy_count, 35,
        "refining view must expose all 35 alchemy recipes"
    );
    let tals = build_talisman_detail(host.session(), host.db(), Some(&gd));
    // 12 authored patterns + 1 synthesized Phù Bảo entry (`RC505-P1-38`).
    assert_eq!(
        tals.patterns.len(),
        gd.crafting_talismans.talismans.len() + 1
    );
    assert!(
        tals.patterns
            .iter()
            .any(|p| p.pattern_id == "phu_bao" && p.is_phu_bao)
    );

    let sect = must(
        build_sect_detail_with_data(Some(&sid.to_string()), host.session(), host.db(), Some(&gd)),
        "sect view",
    )?;
    assert_eq!(sect.levers[0].max, 4.0);

    // Crafting public &GameData helpers.
    assert_eq!(herbs::herb_defs_from_gd(&gd).len(), 28);
    assert_eq!(alchemy::all_recipes_from_gd(&gd).len(), 35);
    assert!(!refinery::artifact_bases_from_gd(&gd).is_empty());
    assert!(!talismans::all_talisman_ids_gd(&gd).is_empty());
    let mut rng = GodotPcg32::from_seed(5);
    assert!(!refinery::roll_affixes_gd(&gd, 2, &["weapon".to_owned()], 2, &mut rng).is_empty());
    Ok(())
}

#[test]
fn beasts_schema_build_gen_and_rating_bg_work_on_world_db() -> Result<(), Box<dyn std::error::Error>>
{
    let gd = load_gd()?;
    let mut db = WorldDb::new();
    for i in 1..=22_u32 {
        let lid = must(PlaceId::from_raw(i), "place id")?;
        db.places.insert(
            lid,
            PlaceRecord {
                id: lid.to_string(),
                name: format!("Forest {i}"),
                kind: Some("forest".to_owned()),
                ..PlaceRecord::default()
            },
        );
    }
    // Use an NPC tamer (matching `Holder::Npc(pid)`): `RC17-3B-01` / `IC-W17-M2-07` skips player
    // colonies in `run_s6_beasts` because `5B` (`step_player_beasts_and_colonies`) owns them.
    let (pid, mut p) = base_person(2, "Tamer", 2, 1, 50)?;
    // Test both legacy (count/mode) and canonical (population/dormant) colony keys.
    p.insect_colonies = Some(json!([
        {"id": "c1", "species": "fire_ant", "count": 40, "mode": "dormant", "dormant_seasons": 9},
        {"id": "c2", "species": "ice_bee", "population": 30, "dormant": true, "dormant_seasons": 9}
    ]));
    db.upsert_person(pid, p);
    let _ = db.ledger.mint(
        &Holder::Npc(pid),
        100.0,
        &MoneyCause::Custom("init".to_owned()),
    );

    let spawned = run_s4b_beasts_with_data(&mut db, Some(&gd), 123, 4);
    assert!(spawned > 0, "S4b_beasts must replenish wild spirit beasts");
    let tick = run_s6_beasts(&mut db, &gd, &[]);
    assert_eq!(tick.colonies_ticked, 2);
    assert_eq!(tick.colonies_decayed, 2);
    let view = build_beasts_detail(
        &sim_state::SessionState {
            player_id: pid.to_string(),
            ..Default::default()
        },
        &db,
    );
    assert_eq!(view.colonies.len(), 2);
    assert!(view.colonies[0].population < 40);
    assert!(view.colonies[1].population < 30);

    let graph = must_ok(
        sim_rules::dao::tree::DaoDoGraph::from_map(&gd.dao_do_map),
        "dao graph",
    )?;
    let mut rng = GodotPcg32::from_seed(99);
    let built = must(
        generate_npc_build(&db, pid, &graph, &gd, 4, 2_000, &mut rng),
        "npc build",
    )?;
    assert!(built.estimated_power > 1.0);

    let svc = RatingBgService::new(true, RatingBudgetConfig::default());
    let plan = svc.snapshot_people_for_compile(&db, 1, false);
    assert_eq!(plan.entries.len(), 1);
    Ok(())
}

#[test]
fn choose_start_refuses_second_start_and_mastery_enforces_rules()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_gd()?;
    let mut host = SimHost::new(71);
    host.attach_game_data(gd.clone());
    let mut db = WorldDb::new();
    let kim_start = *must(gd.dao_do_map.starts.get(&"kim".to_owned()), "kim start")?;
    let neighbor = must(
        gd.dao_do_map.edges.iter().find_map(|e| {
            if e.from == kim_start {
                Some(e.to)
            } else if e.to == kim_start {
                Some(e.from)
            } else {
                None
            }
        }),
        "neighbor",
    )?;
    let (pid, mut p) = base_person(1, "Disciple", 1, 0, 20)?;
    p.tree_nodes = vec![kim_start, neighbor];
    db.upsert_person(pid, p);
    db.ledger.set_player_id_raw(Some(pid));
    host.install_world_state(1200, 0, 71, 71, db, false);

    // H3: Changing start node with allocated marks must be refused.
    let bad_start = send(&mut host, Command::DaoChooseStart { start_id: 999 })?;
    assert!(matches!(bad_start, Reply::Error { .. }));
    assert_eq!(
        must(host.db().people.get(pid), "player")?.tree_nodes,
        vec![kim_start, neighbor]
    );

    // H1: Invalid/locked cluster mastery must be refused.
    let bad_mast = send(
        &mut host,
        Command::DaoApplyMastery {
            cluster_id: 999_999,
            mastery_id: "fire_offense_0".to_owned(),
        },
    )?;
    assert!(matches!(bad_mast, Reply::Error { .. }));
    Ok(())
}

#[test]
fn unseal_treasure_refused_and_tribulation_id_includes_setup()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_gd()?;
    let mut host = SimHost::new(88);
    host.attach_game_data(gd.clone());
    let mut db = WorldDb::new();
    let (pid, p) = base_person(1, "Seeker", 1, 0, 20)?;
    db.upsert_person(pid, p);
    let seal_id = must(ItemId::from_raw(55), "seal id")?;
    db.upsert_item(
        seal_id,
        ItemRecord {
            id: seal_id.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("treasure".to_owned()),
            template_id: Some("dao_an".to_owned()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(pid));
    host.install_world_state(1200, 0, 88, 88, db, false);

    // D1: unseal_item must refuse WITHOUT consuming the item.
    let res = send(
        &mut host,
        Command::UseItem {
            item_id: seal_id.to_string(),
            target_id: None,
        },
    )?;
    assert!(matches!(res, Reply::Error { .. }));
    assert!(
        host.db().items.get(seal_id).is_some(),
        "dao_an must not be consumed"
    );

    // P0-08: tribulation ID uses tk: prefix and incorporates setup_h.
    let id0 =
        sim_combat::tribulation_rules::compute_tribulation_id_with_setup(42, "p1", "s1", 10, 0);
    let id1 =
        sim_combat::tribulation_rules::compute_tribulation_id_with_setup(42, "p1", "s1", 10, 7);
    assert_ne!(id0, id1, "setup_h must affect computed tribulation ID");
    Ok(())
}
