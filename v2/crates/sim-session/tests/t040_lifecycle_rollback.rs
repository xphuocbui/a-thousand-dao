//! `T-040` Round 2 (`RC3A-01`, `RC3A-02`, `RC3A-03`, `RC3A-07`) session-layer transactional
//! rollback, Continue-mode Rebirth settlement, and `S7a_money` rollback/recovery tests.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, ItemRecord, MarketRecord, PersonRecord,
    PlaceRecord, RegionRecord, SectRecord, TieRecord,
};
use sim_session::SimHost;
use sim_session::save::SaveMeta;
use sim_session::save_world::{WorldSaveInput, decode_world_ttd2, encode_world_ttd2};
use sim_state::{Holder, MarketKey, WorldDb};

const TWO_53: f64 = (1_i64 << 53) as f64;

fn encode_host_ttd2(host: &SimHost) -> Vec<u8> {
    let meta = SaveMeta {
        schema_version: 1,
        year: host.year(),
        season: host.season(),
        seed: host.seed().to_string(),
        label: "t040_test".to_owned(),
    };
    let input = WorldSaveInput {
        year: host.year(),
        season: host.season(),
        seed: host.seed(),
        rng_state: host.rng_state(),
        frontend: host.frontend(),
        session: host.session(),
        db: host.db(),
    };
    encode_world_ttd2(&meta, &input).unwrap_or_else(|e| unreachable!("encode ttd2: {e}"))
}

fn shared_gd() -> Arc<GameData> {
    static GD: OnceLock<Arc<GameData>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).unwrap_or_default())
    })
    .clone()
}

fn post_cmd(host: &mut SimHost, command: Command) -> Reply {
    let raw = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: None,
    })
    .unwrap_or_else(|e| unreachable!("encode cmd: {e}"));
    serde_json::from_slice(&host.post(&raw)).unwrap_or_else(|e| unreachable!("decode reply: {e}"))
}

fn pid(n: u32) -> PersonId {
    PersonId::from_raw(n).unwrap_or_else(|| unreachable!("pid"))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::from_raw(n).unwrap_or_else(|| unreachable!("lid"))
}

fn iid(n: u32) -> ItemId {
    ItemId::from_raw(n).unwrap_or_else(|| unreachable!("iid"))
}

fn sid(n: u32) -> SectId {
    SectId::from_raw(n).unwrap_or_else(|| unreachable!("sid"))
}

fn rid(n: u32) -> RegionId {
    RegionId::from_raw(n).unwrap_or_else(|| unreachable!("rid"))
}

fn build_continue_succession_host(
    old_purse: f64,
    heir_purse: f64,
    pool_bal: f64,
) -> (SimHost, PersonId, PersonId, PersonId, PlaceId, ItemId) {
    let gd = shared_gd();
    let mut db = WorldDb::new();
    let r1 = rid(1);
    let l1 = lid(1);
    let l2 = lid(2);
    let s1 = sid(1);
    let old_pid = pid(1);
    let heir_pid = pid(2);
    let beast_pid = pid(3);
    let seal_mat = iid(20);

    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            ..RegionRecord::default()
        },
    );
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Market Town".to_owned(),
            kind: Some("city".to_owned()),
            region_id: Some("r1".to_owned()),
            sect_id: Some("s1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Azure Peak Abode".to_owned(),
            kind: Some("abode".to_owned()),
            region_id: Some("r1".to_owned()),
            owner_key: Some(json!("p1")),
            qi: Some(json!({
                "abode": {
                    "state": "claimed",
                    "owner": "p1",
                    "grade": 3,
                    "unpaid": 0,
                    "pending": 0,
                    "dormant": []
                },
                "layer1": {
                    "p1": {
                        "spirit_array": {"level": 2, "left": false}
                    }
                }
            })),
            ..PlaceRecord::default()
        },
    );
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Azure Sect".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    let mut m_fields = OrdMap::new();
    m_fields.insert("id".to_owned(), json!("mk:s1"));
    m_fields.insert("sect_id".to_owned(), json!("s1"));
    m_fields.insert("regions".to_owned(), json!({"r1": {"acc": 1.0}}));
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: m_fields,
        },
    );
    db.great_projects.insert(
        "l2".to_owned(),
        GreatProjectRecord {
            id: "l2".to_owned(),
            place_id: "l2".to_owned(),
            owner_player_id: Some("p1".to_owned()),
            kind: "dan_lo".to_owned(),
            stage: 1,
            standing_state: "intact".to_owned(),
            ..GreatProjectRecord::default()
        },
    );

    let mut old_rec = PersonRecord {
        id: "p1".to_owned(),
        name: "Old Patriarch".to_owned(),
        alive: false,
        is_player: true,
        age: 180.0,
        realm_index: 2,
        location_id: Some("l1".to_owned()),
        home_id: Some("l2".to_owned()),
        abode_grade: Some(3),
        death_cause: Some("old_age".to_owned()),
        origin: Some("tong_mon".to_owned()),
        beasts: vec![json!("p3")],
        insect_colonies: Some(json!([{"species": "kim_tam", "tier": 2, "count": 30}])),
        equipped: Some(json!({"weapon": "i20"})),
        ..PersonRecord::default()
    };
    old_rec.extras.insert(
        "sealing_job".to_owned(),
        json!({"material_ids": ["i20"], "ink_escrow": 40.0}),
    );
    db.upsert_person(old_pid, old_rec);

    db.upsert_person(
        heir_pid,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Worthy Heir".to_owned(),
            alive: true,
            is_player: false,
            age: 22.0,
            realm_index: 0,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        beast_pid,
        PersonRecord {
            id: "p3".to_owned(),
            name: "Jade Crane".to_owned(),
            alive: true,
            is_beast: true,
            realm_index: 1,
            owner_id: Some("p1".to_owned()),
            location_id: Some("l1".to_owned()),
            active_in_combat: Some(true),
            ..PersonRecord::default()
        },
    );

    let t1 = TieId::from_raw(1).unwrap_or_else(|| unreachable!("t1"));
    db.upsert_tie(
        t1,
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            pin: Some(json!({"su_do": "p1"})),
            ..TieRecord::default()
        },
    );

    db.upsert_item(
        seal_mat,
        ItemRecord {
            id: "i20".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("material".to_owned()),
            reserved: Some(true),
            qty: Some(1.0),
            value: Some(100.0),
            ..ItemRecord::default()
        },
    );
    let mut esc = OrdMap::new();
    esc.insert("id".to_owned(), json!("w_succession_escrow"));
    esc.insert("ascension_heirlooms".to_owned(), json!(["i20"]));
    db.world
        .extras
        .insert("w_succession_escrow".to_owned(), esc);

    db.ledger.set_player_id_raw(Some(old_pid));
    db.ledger.seed_balance(&Holder::Player, old_purse);
    db.ledger.seed_balance(&Holder::Npc(heir_pid), heir_purse);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), pool_bal);
    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);

    let mut host = SimHost::new(77);
    host.attach_game_data(gd);
    host.install_world_state(1200, 0, 77, 1, db, false);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().life_over = true;
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "succession".to_owned();
    host.session_mut().karma = 15;
    (host, old_pid, heir_pid, beast_pid, l2, seal_mat)
}

#[test]
fn rc3a_01_succeed_life_heir_rolls_back_all_session_and_db_mutations_on_error() {
    // Path 4b induced error: heir has fractional purse (50.60) and pool is at 2^53 so
    // `try_switch_player` would succeed and post-switch `settle_player_fractional_remainder` fails.
    let (mut host, old_pid, heir_pid, _beast_pid, l2, _mat) =
        build_continue_succession_host(0.0, 50.60, TWO_53);
    let db_before = serde_json::to_value(host.db()).expect("db before");
    let sess_before = serde_json::to_value(host.session()).expect("sess before");

    let rep = post_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: Some("p2".to_owned()),
            inherit_abode: Some(true),
            reattune_abode: Some(false),
            priority_item_ids: None,
            extra_perks: Some(2),
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    );
    match rep {
        Reply::Error { error } => assert_eq!(error.code, "succession_error"),
        other => panic!("expected succession_error, got {other:?}"),
    }

    assert_eq!(host.session().karma, 15, "karma must be restored");
    assert_eq!(host.session().player_id, "p1");
    assert_eq!(host.db().ledger.player_id(), Some(old_pid));
    assert!(!host.db().people.get(heir_pid).expect("heir").is_player);
    assert_eq!(
        host.db()
            .places
            .get(l2)
            .expect("abode")
            .owner_key
            .as_ref()
            .and_then(Value::as_str),
        Some("p1"),
        "abode ownership must roll back cleanly"
    );
    assert!(
        host.db()
            .people
            .get(old_pid)
            .expect("old")
            .extras
            .contains_key("sealing_job"),
        "sealing_job must roll back cleanly"
    );
    assert_eq!(
        serde_json::to_value(host.db()).expect("db after"),
        db_before
    );
    assert_eq!(
        serde_json::to_value(host.session()).expect("sess after"),
        sess_before
    );
    let encoded = encode_host_ttd2(&host);
    assert!(!encoded.is_empty());
}

#[test]
fn rc3a_02_continue_death_to_rebirth_settles_dead_estate_zero_dead_lt_and_cleans_world() {
    let (mut host, old_pid, _heir_pid, beast_pid, l2, _mat) =
        build_continue_succession_host(500.75, 20.0, 1_000.0);

    let rep = post_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: None,
            inherit_abode: None,
            reattune_abode: None,
            priority_item_ids: None,
            extra_perks: Some(1),
            rebirth_name: Some("Reborn Cultivator".to_owned()),
            rebirth_gender: Some("f".to_owned()),
            rebirth_birth_mode: Some("thien_dinh".to_owned()),
            rebirth_origin_id: Some("gia_toc".to_owned()),
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    );
    assert!(
        matches!(rep, Reply::ActionAck { .. }),
        "rebirth must succeed, got {rep:?}"
    );

    let new_pid: PersonId = host
        .session()
        .player_id
        .parse()
        .expect("valid reborn player id");
    assert_ne!(new_pid, old_pid);
    assert_eq!(host.db().ledger.player_id(), Some(new_pid));
    assert!(
        (host.db().ledger.balance(&Holder::Player) - 120.0).abs() < 1e-9,
        "gia_toc rebirth start_lt must be 120.0"
    );
    assert_eq!(
        host.db().ledger.balance(&Holder::Npc(old_pid)),
        0.0,
        "dead_non_player_lt_nz must be 0 after Rebirth"
    );
    assert!(
        host.db().ledger_gap().abs() < 1e-5,
        "Formula H gap={}",
        host.db().ledger_gap()
    );
    host.db().audit().expect("db audit clean after Rebirth");

    let old = host.db().people.get(old_pid).expect("old");
    assert!(!old.is_player);
    assert!(old.beasts.is_empty());
    assert!(old.insect_colonies.is_none());
    assert!(old.equipped.is_none());
    assert_eq!(old.home_id, None);
    assert_eq!(old.abode_grade, Some(0));

    let beast = host.db().people.get(beast_pid).expect("beast");
    assert_eq!(beast.owner_id, None);
    assert_eq!(beast.active_in_combat, Some(false));

    let abode = host.db().places.get(l2).expect("abode");
    assert_eq!(abode.owner_key, None);
    let qi = abode.qi.as_ref().expect("qi");
    assert_eq!(qi["abode"]["state"], json!("ruin"));
    assert_eq!(qi["abode"]["owner"], json!(""));
    assert_eq!(qi["abode"]["grade"], json!(0));
    assert_eq!(qi["layer1"]["p1"]["spirit_array"]["left"], json!(true));
    assert_eq!(
        host.db()
            .great_projects
            .get("l2")
            .expect("gp")
            .pending_upkeep,
        Some(json!(-1))
    );
    assert!(!host.db().world.extras.contains_key("w_succession_escrow"));
    assert_eq!(host.session().past_ties.len(), 1);
    assert_eq!(host.session().past_ties[0]["name"], json!("Old Patriarch"));
    assert_eq!(host.session().past_ties[0]["death_cause"], json!("old_age"));

    let ttd2 = encode_host_ttd2(&host);
    let (_, decoded) = decode_world_ttd2(&ttd2).expect("decode rebirth ttd2");
    assert_eq!(decoded.session.player_id, new_pid.to_string());
    assert_eq!(decoded.db.ledger.player_id(), Some(new_pid));
}

#[test]
fn rc3a_02_rebirth_rolls_back_atomically_on_mint_or_switch_error() {
    let (mut host, old_pid, _, _, _, _) = build_continue_succession_host(0.0, 20.0, 1_000.0);
    // Pin `player_net` at `2^53` with 0 old purse so `settle_player_death_world_effects` and
    // `try_switch_player` run and then `mint(&Holder::Player, start_lt)` overflows `2^53`.
    let start_m = host.db().ledger.season_start_m();
    host.db_mut()
        .ledger
        .seed_books(start_m, TWO_53, OrdMap::new(), OrdMap::new(), OrdMap::new());
    let db_before = serde_json::to_value(host.db()).expect("db before");
    let sess_before = serde_json::to_value(host.session()).expect("sess before");

    let rep = post_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: None,
            inherit_abode: None,
            reattune_abode: None,
            priority_item_ids: None,
            extra_perks: Some(1),
            rebirth_name: Some("Blocked Reborn".to_owned()),
            rebirth_gender: Some("m".to_owned()),
            rebirth_birth_mode: Some("thien_dinh".to_owned()),
            rebirth_origin_id: Some("tan_tu".to_owned()),
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    );
    match rep {
        Reply::Error { error } => assert_eq!(error.code, "ledger_invariant"),
        other => panic!("expected ledger_invariant, got {other:?}"),
    }
    assert_eq!(host.db().ledger.player_id(), Some(old_pid));
    assert_eq!(
        serde_json::to_value(host.db()).expect("db after"),
        db_before
    );
    assert_eq!(
        serde_json::to_value(host.session()).expect("sess after"),
        sess_before
    );
}

#[test]
fn rc3a_03_and_07_ticker_s7a_money_error_rolls_back_and_clears_on_recovery() {
    let (mut host, old_pid, _, _, _, _) = build_continue_succession_host(100.0, 1_000.0, TWO_53);
    // Make player alive & active so mortal season step runs S7a_money with pool at 2^53.
    if let Some(p) = host.db_mut().people.get_mut(old_pid) {
        p.alive = true;
    }
    host.session_mut().life_over = false;
    host.session_mut().playthrough_status = "active".to_owned();
    host.db_mut().world.w_clock = Some(OrdMap::from_iter([
        ("id".to_owned(), json!("w_clock")),
        ("year".to_owned(), json!(1200)),
        ("season".to_owned(), json!(4800)),
        ("season_i".to_owned(), json!(0)),
    ]));

    let out_err = host.step_with_observer(false, "cultivate", None);
    assert!(
        out_err.s7a_money_error.is_some(),
        "SeasonOutcome must surface s7a_money_error on S7a failure"
    );
    let err_rec = host
        .db()
        .world
        .extras
        .get("w_s7a_money_error")
        .expect("w_s7a_money_error must be recorded");
    assert_eq!(err_rec.get("rolled_back"), Some(&Value::Bool(true)));

    // Verify .ttd2 save/load preserves synchronized events.next_id() and next_ids["events"].
    let ev_next = host.db().events.next_id();
    let ttd2 = encode_host_ttd2(&host);
    let (_, decoded) = decode_world_ttd2(&ttd2).expect("decode ttd2 after rollback");
    assert_eq!(decoded.db.events.next_id(), ev_next);

    // Repair pool balance and advance next season -> error clears cleanly.
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 5_000.0);
    let out_ok = host.step_with_observer(false, "cultivate", None);
    assert!(
        out_ok.s7a_money_error.is_none(),
        "s7a_money_error must clear on healthy season, got {:?}",
        out_ok.s7a_money_error
    );
    assert!(!host.db().world.extras.contains_key("w_s7a_money_error"));
}

#[test]
fn rc3a_07_lifecycle_handlers_roll_back_atomically_on_switch_player_error() {
    // 1. SetObserverMode { detach: true } with overflowed player_balance rolls back cleanly.
    let (mut host, old_pid, _, _, _, _) = build_continue_succession_host(100.0, 50.0, 1_000.0);
    if let Some(p) = host.db_mut().people.get_mut(old_pid) {
        p.alive = true;
    }
    host.session_mut().life_over = false;
    host.session_mut().playthrough_status = "active".to_owned();
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Player, TWO_53 + 2.0);
    let db_before = serde_json::to_value(host.db()).expect("db");
    let sess_before = serde_json::to_value(host.session()).expect("sess");

    let r_obs = post_cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    );
    assert!(matches!(r_obs, Reply::Error { ref error } if error.code == "ledger_invariant"));
    assert_eq!(
        serde_json::to_value(host.db()).expect("db after"),
        db_before
    );
    assert_eq!(
        serde_json::to_value(host.session()).expect("sess after"),
        sess_before
    );

    // 2. EndPlaythrough with overflowed player_balance rolls back cleanly.
    host.session_mut().life_over = true;
    host.session_mut().playthrough_mode = "one_life".to_owned();
    let db_before_end = serde_json::to_value(host.db()).expect("db end");
    let r_end = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: false,
        },
    );
    assert!(matches!(r_end, Reply::Error { ref error } if error.code == "ledger_invariant"));
    assert_eq!(
        serde_json::to_value(host.db()).expect("db end after"),
        db_before_end
    );

    // 3. FinalizeSandboxDeath with overflowed player_balance rolls back cleanly.
    if let Some(p) = host.db_mut().people.get_mut(old_pid) {
        p.alive = false;
    }
    host.session_mut().playthrough_mode = "sandbox".to_owned();
    let db_before_fin = serde_json::to_value(host.db()).expect("db fin");
    let r_fin = post_cmd(&mut host, Command::FinalizeSandboxDeath);
    assert!(matches!(r_fin, Reply::Error { ref error } if error.code == "ledger_invariant"));
    assert_eq!(
        serde_json::to_value(host.db()).expect("db fin after"),
        db_before_fin
    );

    // 4. PossessNpc onto NPC with overflowed balance rolls back cleanly.
    let (mut host_p, _, heir_pid, _, _, _) = build_continue_succession_host(0.0, 50.0, 1_000.0);
    host_p.db_mut().try_switch_player(None).expect("detach");
    host_p.session_mut().player_id.clear();
    host_p.session_mut().playthrough_mode = "sandbox".to_owned();
    host_p.session_mut().playthrough_status = "observer".to_owned();
    host_p
        .db_mut()
        .ledger
        .seed_balance(&Holder::Npc(heir_pid), TWO_53 + 2.0);
    let db_before_pos = serde_json::to_value(host_p.db()).expect("db pos");
    let r_pos = post_cmd(
        &mut host_p,
        Command::PossessNpc {
            person_id: "p2".to_owned(),
        },
    );
    assert!(matches!(r_pos, Reply::Error { ref error } if error.code == "ledger_invariant"));
    assert_eq!(
        serde_json::to_value(host_p.db()).expect("db pos after"),
        db_before_pos
    );
}
