//! Wave 15 S3-Recon cross-lane reconciliation regression tests:
//! 1. Observer purity in `death_events.rs` (watched flag must never mutate `news`).
//! 2. `5A <-> 5C` real `SucceedLife` heir achievement baseline keys (turn-0 heir unlocks zero
//!    inherited badges, while new achievements earned after succession DO unlock).
//! 3. `Command::AttemptAscension` records `ascended_upper_realm` so `phi_thang_thuong_gioi` unlocks.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{OrdMap, PersonId};
use sim_data::{FsAssetSource, GameData, PersonRecord, RatingRecord, SkillEntryRecord};
use sim_session::SimHost;
use sim_session::views::lifecycle::build_codex_state_with_locale;
use sim_state::import_godot_json_save;
use sim_world::builder::{SeedPerson, WorldBootstrapSpec, bootstrap_world, seed_person};

type TestRes<T = ()> = Result<T, Box<dyn std::error::Error>>;

const START_YEAR: i32 = 1200;
const Y200: &[u8] = include_bytes!("../../../tests/sim-oracle-tests/fixtures/y200_prestate.json");

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    let res = GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| e.to_string())
    });
    res.as_ref().map(Arc::clone).map_err(|e| e.clone().into())
}

fn post_ok(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let bytes = host.post(&serde_json::to_vec(&req)?);
    let reply: Reply = serde_json::from_slice(&bytes)?;
    match reply {
        Reply::Error { error } => Err(format!("{}: {}", error.code, error.message).into()),
        other => Ok(other),
    }
}

fn unlocked_ids(gd: &GameData, host: &SimHost) -> Vec<String> {
    let names =
        build_codex_state_with_locale(host.session(), host.db(), Some(gd), "en").achievements;
    gd.meta_achievements
        .achievements
        .iter()
        .filter(|(_, _, a)| names.contains(&a.name))
        .map(|(_, _, a)| a.id.clone())
        .collect()
}

fn bootstrap_continue_host(seed: u64) -> TestRes<(SimHost, PersonId)> {
    let spec = WorldBootstrapSpec {
        seed,
        start_year: START_YEAR,
        npcs_per_sect: 8,
        loose_npcs: 8,
        spawn_player: true,
        ..WorldBootstrapSpec::default()
    };
    let (db, rng) = bootstrap_world(&spec)?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(shared_gd()?);
    host.install_world_state(START_YEAR, 0, seed, rng.state(), db, false);
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    host.session_mut().playthrough_id = "recon_run".to_owned();
    host.session_mut().cheated = false;
    let pid = host.db().ledger.player_id().ok_or("missing player")?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.birth_mode = Some("thien_dinh".to_owned());
    }
    Ok((host, pid))
}

#[test]
fn s3_recon_succeed_life_captures_canonical_heir_baselines_and_blocks_turn0_badges() -> TestRes {
    let gd = shared_gd()?;
    let (mut host, dead) = bootstrap_continue_host(9501)?;
    let loc = host
        .db()
        .people
        .get(dead)
        .and_then(|p| p.location_id.clone());

    let heir_spec = SeedPerson {
        name: "Loaded Heir".to_owned(),
        age: 350.0,
        born_year: i64::from(START_YEAR) - 350,
        realm_index: 4,
        sect_id: None,
        rank: None,
        location: loc.clone(),
        element: "kim",
        purse: 50.0,
        is_player: false,
        cast_key: None,
    };
    let heir = seed_person(host.db_mut(), &heir_spec).ok_or("seed heir")?;

    let (keystones, plains): (Vec<u32>, Vec<u32>) = gd
        .dao_do_map
        .nodes
        .iter()
        .partition::<Vec<_>, _>(|n| n.kind == "keystone")
        .0
        .into_iter()
        .map(|n| n.id)
        .collect::<Vec<_>>()
        .into_iter()
        .partition(|_| true);
    let _ = plains;
    let non_ks: Vec<u32> = gd
        .dao_do_map
        .nodes
        .iter()
        .filter(|n| n.kind != "keystone")
        .take(99)
        .map(|n| n.id)
        .collect();
    let first_ks = *keystones.first().ok_or("at least one keystone")?;

    let mut skills: OrdMap<String, SkillEntryRecord> = OrdMap::new();
    for (sk, lv) in [
        ("dan_dao", 6),
        ("luyen_khi", 5),
        ("phu_luc", 4),
        ("linh_thuc", 5),
    ] {
        skills.insert(sk.to_owned(), SkillEntryRecord { level: lv, xp: 0.0 });
    }
    {
        let h = host.db_mut().people.get_mut(heir).ok_or("heir")?;
        h.master_id = Some(dead.to_string());
        h.skills = Some(skills);
        h.known_diagrams = vec![json!({"id": "starter", "level": 5})];
        h.abode_grade = Some(5);
        h.insect_colonies = Some(json!([{"id": "c1", "species": "han_tam", "count": 10}]));
        h.linh_can = Some(json!({
            "elements": {"kim": 40, "moc": 40, "thuy": 40, "hoa": 40, "tho": 40},
            "variants": {"bang": 30, "loi": 30, "phong": 30}
        }));
        h.tree_nodes = non_ks;
        h.tree_nodes.push(first_ks);
    }
    // Give the heir 3 living beasts and Vấn Đỉnh rank #1.
    for i in 0..3 {
        let b_spec = SeedPerson {
            name: format!("Heir Beast {i}"),
            age: 10.0,
            born_year: i64::from(START_YEAR) - 10,
            realm_index: 1,
            sect_id: None,
            rank: None,
            location: loc.clone(),
            element: "moc",
            purse: 0.0,
            is_player: false,
            cast_key: None,
        };
        let bid = seed_person(host.db_mut(), &b_spec).ok_or("seed beast")?;
        let b = host.db_mut().people.get_mut(bid).ok_or("beast")?;
        b.is_beast = true;
        b.owner_id = Some(heir.to_string());
    }
    host.db_mut().ratings.insert(
        heir.to_string(),
        RatingRecord {
            id: heir.to_string(),
            base: Some(9_999.0),
            state: Some("rated".to_owned()),
            ..RatingRecord::default()
        },
    );

    // End predecessor life via natural old-age death (below `truong_tho` age-300 threshold so
    // the predecessor earns zero Codex badges carried by `T-022` succession) and succeed to `heir`.
    if let Some(p) = host.db_mut().people.get_mut(dead) {
        p.age = 250.0;
    }
    host.step_with_observer(false, "cultivate", None);
    assert!(host.session().life_over, "predecessor must die of old age");
    assert_eq!(host.session().playthrough_status, "succession");
    host.session_mut().karma = 20;
    post_ok(
        &mut host,
        Command::SucceedLife {
            heir_id: Some(heir.to_string()),
            inherit_abode: None,
            reattune_abode: None,
            priority_item_ids: None,
            extra_perks: None,
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
},
    )?;

    let expected_heir_age = host.db().people.get(heir).ok_or("heir")?.age;
    assert!(
        expected_heir_age >= 350.0,
        "heir must be >= 350 years old, got {expected_heir_age}"
    );
    let hb = &host.session().heir_baselines;
    assert_eq!(hb.get("age"), Some(&json!(expected_heir_age)));
    assert_eq!(hb.get("skill:dan_dao"), Some(&json!(6)));
    assert_eq!(hb.get("skill:luyen_khi"), Some(&json!(5)));
    assert_eq!(hb.get("skill:phu_luc"), Some(&json!(4)));
    assert_eq!(hb.get("skill:linh_thuc"), Some(&json!(5)));
    assert_eq!(hb.get("max_formation_level"), Some(&json!(5)));
    assert_eq!(hb.get("abode_grade"), Some(&json!(5)));
    assert_eq!(hb.get("dao_do_nodes"), Some(&json!(100)));
    assert_eq!(hb.get("dao_do_keystones"), Some(&json!(1)));
    assert_eq!(hb.get("beasts"), Some(&json!(3)));
    assert_eq!(hb.get("insect_colonies"), Some(&json!(1)));
    assert_eq!(hb.get("variants"), Some(&json!(3)));
    assert_eq!(hb.get("van_dinh_rank"), Some(&json!(1)));

    // Turn-0 heir MUST unlock ZERO badges for inherited age/skills/dao_do/abode/beasts/variants/rank.
    let turn0 = unlocked_ids(&gd, &host);
    assert!(
        turn0.is_empty(),
        "turn-0 heir must not unlock inherited badges, got: {turn0:?}"
    );

    // Genuine new achievement after succession (phu_luc 4 -> 5) MUST unlock `phu_su`.
    if let Some(h) = host.db_mut().people.get_mut(heir)
        && let Some(sks) = h.skills.as_mut()
    {
        sks.insert("phu_luc".to_owned(), SkillEntryRecord { level: 5, xp: 0.0 });
    }
    let after = unlocked_ids(&gd, &host);
    assert!(
        after.iter().any(|id| id == "phu_su"),
        "new post-succession skill threshold must unlock phu_su, got: {after:?}"
    );
    assert!(
        !after
            .iter()
            .any(|id| id == "truong_tho" || id == "dan_su" || id == "bach_van_dao_do"),
        "inherited badges must remain locked, got: {after:?}"
    );
    Ok(())
}

#[test]
fn s3_recon_attempt_ascension_unlocks_phi_thang_thuong_gioi() -> TestRes {
    let gd = shared_gd()?;
    let save = import_godot_json_save(Y200)?;
    let mut host = SimHost::new(4242);
    host.attach_game_data(Arc::clone(&gd));
    host.install_world_state(1202, 0, 4242, 4242, save.db, false);
    {
        let s = host.session_mut();
        s.playthrough_mode = "continue".to_owned();
        s.playthrough_id = "asc_run".to_owned();
        s.playthrough_status = "active".to_owned();
        s.tribulation_enabled = false;
        s.cheated = false;
        s.pending_event = Value::Null;
    }
    let pid: PersonId = host.session().player_id.parse()?;
    {
        let p = host.db_mut().people.get_mut(pid).ok_or("player")?;
        p.birth_mode = Some("thien_dinh".to_owned());
        p.realm_index = 4;
        p.level = 110;
        p.level_peak = 110;
    }
    assert!(
        !unlocked_ids(&gd, &host)
            .iter()
            .any(|id| id == "phi_thang_thuong_gioi"),
        "phi_thang_thuong_gioi must be locked before AttemptAscension"
    );

    post_ok(&mut host, Command::AttemptAscension)?;

    let p = host.db().people.get(pid).ok_or("player after ascension")?;
    assert_eq!(
        p.player_milestones
            .as_ref()
            .and_then(|m| m.get("ascended_upper_realm")),
        Some(&Value::Bool(true)),
        "AttemptAscension must persist ascended_upper_realm milestone"
    );
    let ids = unlocked_ids(&gd, &host);
    assert!(
        ids.iter().any(|id| id == "phi_thang_thuong_gioi"),
        "AttemptAscension must unlock phi_thang_thuong_gioi, got: {ids:?}"
    );
    Ok(())
}

#[test]
fn s3_recon_observer_watch_does_not_mutate_death_event_news_flag() -> TestRes {
    let make_world = |watch_target: bool| -> TestRes<Vec<(String, Option<bool>)>> {
        let spec = WorldBootstrapSpec {
            seed: 9502,
            start_year: START_YEAR,
            npcs_per_sect: 6,
            loose_npcs: 6,
            spawn_player: false,
            ..WorldBootstrapSpec::default()
        };
        let (db, rng) = bootstrap_world(&spec)?;
        let mut host = SimHost::new(9502);
        host.attach_game_data(shared_gd()?);
        host.install_world_state(START_YEAR, 0, 9502, rng.state(), db, true);

        // Pick a non-notable Qi Refining mortal NPC and age them past lifespan.
        let target: PersonId = host
            .db()
            .living()
            .iter()
            .copied()
            .find(|&pid| {
                host.db().people.get(pid).is_some_and(|p: &PersonRecord| {
                    !p.is_player
                        && !p.is_beast
                        && p.realm_index == 0
                        && p.cast_key.as_deref().is_none_or(str::is_empty)
                        && p.met_player != Some(true)
                        && p.sect_rank.as_deref() != Some("tong_chu")
                })
            })
            .ok_or("ordinary mortal NPC")?;
        if let Some(p) = host.db_mut().people.get_mut(target) {
            p.age = 5_000.0;
        }
        if watch_target {
            post_ok(
                &mut host,
                Command::ObserverWatch {
                    watch_kind: "person".to_owned(),
                    target_id: target.to_string(),
                    watched: true,
                },
            )?;
        }
        host.step_with_observer(true, "cultivate", None);
        let t_str = target.to_string();
        let evs = host
            .db()
            .events
            .iter()
            .filter(|(_, e)| {
                e.event_type.as_deref() == Some("tick_death")
                    && e.people.iter().any(|v| v.as_str() == Some(t_str.as_str()))
            })
            .map(|(_, e)| (e.event_type.clone().unwrap_or_default(), e.news))
            .collect();
        Ok(evs)
    };

    let plain = make_world(false)?;
    let watched = make_world(true)?;
    assert!(
        !plain.is_empty(),
        "target mortal must emit a tick_death event"
    );
    assert_eq!(
        plain, watched,
        "observer_watched must not alter tick_death news flag"
    );
    Ok(())
}
