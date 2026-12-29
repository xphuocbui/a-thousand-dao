//! Wave 2 `T-064` Rust view regression tests (`RC24-027`, `RC24-083`, `RC-039`):
//! 1. `RelationshipsView.pinned_cap` is distinct from total `actor_cap` (`cap - soft_reserve`).
//! 2. `TieRowDto.affinity` and `CharacterTieSummaryDto.score` blend `other.attitude` + pin/feud
//!    weights + signed soft strength (unified `PIN_PRIORITY` across both views).
//! 3. `ket_nghia` sworn siblings are strictly `"sworn"` / `"ket_nghia"` and never `"family"` or
//!    bloodline in Rust views.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{PersonId, PlaceId, TieId};
use sim_data::{FsAssetSource, GameData, PersonRecord, PlaceRecord, TieRecord};
use sim_session::SimHost;
use sim_session::views::character::build_character_detail;
use sim_session::views::story::build_relationships_with_data;
use sim_state::{SessionState, WorldDb};
use sim_world::ties::{Ties, TiesConfig, enqueue_tie_op, has_pin, hook_pass};

fn shared_gd() -> Arc<GameData> {
    static GD: OnceLock<Arc<GameData>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).unwrap_or_default())
    })
    .clone()
}

fn new_host_with_gd(seed: u64) -> SimHost {
    let mut host = SimHost::new(seed);
    host.attach_game_data(shared_gd());
    host
}

fn post_cmd(host: &mut SimHost, command: Command) -> Reply {
    let raw = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: None,
    })
    .unwrap_or_else(|_| unreachable!());
    serde_json::from_slice(&host.post(&raw)).unwrap_or_else(|_| unreachable!())
}

fn mk_person(db: &mut WorldDb, raw: u32, name: &str, realm: i64, att: Option<f64>) -> PersonId {
    let pid = PersonId::from_u32(raw).unwrap_or_else(|| unreachable!());
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: name.to_owned(),
            alive: true,
            age: 30.0,
            realm_index: realm,
            location_id: Some("l1".to_owned()),
            attitude: att.map(|v| json!(v)),
            ..PersonRecord::default()
        },
    );
    pid
}

fn seed_place(db: &mut WorldDb) {
    let l1 = PlaceId::from_u32(1).unwrap_or_else(|| unreachable!());
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Jade Pavilion".to_owned(),
            ..PlaceRecord::default()
        },
    );
}

#[test]
fn rc24_027_relationships_pinned_cap_and_blended_affinity() {
    let mut db = WorldDb::new();
    seed_place(&mut db);

    // Ordinary actor (not player, realm < 3, no cast_key): cap_ordinary=6, soft_reserve=2 -> pinned_cap=4.
    let ord = mk_person(&mut db, 1, "Ordinary", 1, None);
    let session_ord = SessionState {
        player_id: String::new(),
        year: 1200,
        season: 0,
        ..SessionState::default()
    };
    let rels_ord = build_relationships_with_data(Some("p1"), &session_ord, &db, None);
    assert_eq!(rels_ord.pinned_cap, 4, "ordinary pinned_cap = 6 - 2");
    assert_eq!(rels_ord.soft_cap, 6, "ordinary soft_cap with 0 pinned = 6");
    let _ = ord;

    // Notable player: cap_notable=16, soft_reserve=4 -> pinned_cap=12.
    let player = mk_person(&mut db, 10, "Protagonist", 2, None);
    if let Some(p) = db.people.get_mut(player) {
        p.is_player = true;
    }
    let spouse = mk_person(&mut db, 11, "Dao Companion", 2, Some(35.0));
    let master = mk_person(&mut db, 12, "Grand Master", 4, Some(20.0));
    let enemy = mk_person(&mut db, 13, "Blood Enemy", 2, Some(-30.0));
    let rival = mk_person(&mut db, 14, "Spar Rival", 2, None);
    let _ = (spouse, master, enemy, rival);

    db.upsert_tie(
        TieId::from_u32(1).expect("t1"),
        TieRecord {
            id: "t1".to_owned(),
            a: "p10".to_owned(),
            b: "p11".to_owned(),
            pin: Some(json!({"dao_lu": true})),
            ..TieRecord::default()
        },
    );
    db.upsert_tie(
        TieId::from_u32(2).expect("t2"),
        TieRecord {
            id: "t2".to_owned(),
            a: "p10".to_owned(),
            b: "p12".to_owned(),
            pin: Some(json!({"su_do": "p12"})),
            ..TieRecord::default()
        },
    );
    db.upsert_tie(
        TieId::from_u32(3).expect("t3"),
        TieRecord {
            id: "t3".to_owned(),
            a: "p10".to_owned(),
            b: "p13".to_owned(),
            feud: Some(json!({"p10": {"generation": 0}})),
            ..TieRecord::default()
        },
    );
    db.upsert_tie(
        TieId::from_u32(4).expect("t4"),
        TieRecord {
            id: "t4".to_owned(),
            a: "p10".to_owned(),
            b: "p14".to_owned(),
            soft: Some(json!({"kind": "rival", "s": 4000, "set": 4800})),
            ..TieRecord::default()
        },
    );

    let session = SessionState {
        player_id: "p10".to_owned(),
        year: 1200,
        season: 0,
        ..SessionState::default()
    };
    let rels = build_relationships_with_data(None, &session, &db, None);
    assert_eq!(
        rels.pinned_cap, 12,
        "notable pinned_cap = 16 - 4 (not total actor_cap 16)"
    );
    assert_eq!(rels.pinned_count, 3);
    assert_eq!(rels.soft_count, 1);
    assert_eq!(rels.soft_cap, 13, "soft_cap = max(4, 16 - 3)");

    // Blended affinity: dao_lu (+50) + attitude (+35) = +85.
    let r_sp = rels
        .ties
        .iter()
        .find(|t| t.target_id == "p11")
        .expect("spouse");
    assert!((r_sp.affinity - 85.0).abs() < 1e-6, "got {}", r_sp.affinity);

    // Blended affinity: su_do (+30) + attitude (+20) = +50.
    let r_m = rels
        .ties
        .iter()
        .find(|t| t.target_id == "p12")
        .expect("master");
    assert!((r_m.affinity - 50.0).abs() < 1e-6, "got {}", r_m.affinity);

    // Blended affinity: feud (-60) + attitude (-30) = -90.
    let r_e = rels
        .ties
        .iter()
        .find(|t| t.target_id == "p13")
        .expect("enemy");
    assert!(
        (r_e.affinity - (-90.0)).abs() < 1e-6,
        "got {}",
        r_e.affinity
    );

    // Unpinned rival with attitude=0 keeps negated soft strength (-40).
    let r_riv = rels
        .ties
        .iter()
        .find(|t| t.target_id == "p14")
        .expect("rival");
    assert!(
        (r_riv.affinity - (-40.0)).abs() < 1e-6,
        "got {}",
        r_riv.affinity
    );

    // CharacterView.ties matches the exact same blended score.
    let ch = build_character_detail(Some("p10"), &session, &db, None).expect("char view");
    let ch_sp = ch
        .ties
        .iter()
        .find(|t| t.target_id == "p11")
        .expect("char spouse");
    assert!((ch_sp.score - 85.0).abs() < 1e-6, "got {}", ch_sp.score);
}

#[test]
fn rc24_083_ket_nghia_is_sworn_never_bloodline_in_rust_views() {
    let mut db = WorldDb::new();
    seed_place(&mut db);

    let player = mk_person(&mut db, 1, "Hero", 2, None);
    if let Some(p) = db.people.get_mut(player) {
        p.is_player = true;
    }
    let _sworn = mk_person(&mut db, 2, "Sworn Brother", 2, Some(25.0));
    let _kin = mk_person(&mut db, 3, "Blood Sister", 2, Some(15.0));
    let _comp = mk_person(&mut db, 4, "Fellow Traveler", 2, Some(10.0));

    db.upsert_tie(
        TieId::from_u32(1).expect("t1"),
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            pin: Some(json!({"ket_nghia": true})),
            ..TieRecord::default()
        },
    );
    db.upsert_tie(
        TieId::from_u32(2).expect("t2"),
        TieRecord {
            id: "t2".to_owned(),
            a: "p1".to_owned(),
            b: "p3".to_owned(),
            pin: Some(json!({"kin": true})),
            ..TieRecord::default()
        },
    );
    db.upsert_tie(
        TieId::from_u32(3).expect("t3"),
        TieRecord {
            id: "t3".to_owned(),
            a: "p1".to_owned(),
            b: "p4".to_owned(),
            pin: Some(json!({"companion": true})),
            ..TieRecord::default()
        },
    );

    let session = SessionState {
        player_id: "p1".to_owned(),
        year: 1200,
        season: 0,
        ..SessionState::default()
    };
    let rels = build_relationships_with_data(None, &session, &db, None);
    let sworn_row = rels
        .ties
        .iter()
        .find(|t| t.target_id == "p2")
        .expect("sworn");
    assert_eq!(sworn_row.category, "sworn");
    assert_ne!(sworn_row.category, "family");
    assert_eq!(sworn_row.label, "ket_nghia");
    // ket_nghia (+40) + attitude (+25) = +65.
    assert!((sworn_row.affinity - 65.0).abs() < 1e-6);

    let kin_row = rels.ties.iter().find(|t| t.target_id == "p3").expect("kin");
    assert_eq!(kin_row.category, "family");

    let ch = build_character_detail(Some("p1"), &session, &db, None).expect("char view");
    let ch_sworn = ch
        .ties
        .iter()
        .find(|t| t.target_id == "p2")
        .expect("char sworn");
    assert_eq!(ch_sworn.relation, "ket_nghia");
    assert_ne!(ch_sworn.relation, "kin");
    assert_ne!(ch_sworn.relation, "family");
    assert!((ch_sworn.score - 65.0).abs() < 1e-6);

    // Unified PIN_PRIORITY preserves `"companion"` in CharacterView as well.
    let ch_comp = ch
        .ties
        .iter()
        .find(|t| t.target_id == "p4")
        .expect("char comp");
    assert_eq!(ch_comp.relation, "companion");
    assert!((ch_comp.score - 30.0).abs() < 1e-6);
}

#[test]
fn rc_w2c_01_rule7_pinned_overflow_does_not_flag_unpinned_conflicting_pin() {
    let mut db = WorldDb::new();
    seed_place(&mut db);
    let player = mk_person(&mut db, 1, "Hero", 3, None);
    if let Some(p) = db.people.get_mut(player) {
        p.is_player = true;
    }
    for raw in 2..=15 {
        let _ = mk_person(&mut db, raw, &format!("Npc {raw}"), 2, None);
    }
    // 12 pinned ties (`p2..=p13`) filling `pinned_cap = 12`.
    for raw in 2..=13 {
        let tid = TieId::from_u32(raw).unwrap_or_else(|| unreachable!());
        db.upsert_tie(
            tid,
            TieRecord {
                id: tid.to_string(),
                a: "p1".to_owned(),
                b: format!("p{raw}"),
                pin: Some(json!({"kin": true})),
                ..TieRecord::default()
            },
        );
    }
    // 1 unpinned soft friend (`p14`): Rule 7 overflow must NOT mark it conflicting.
    db.upsert_tie(
        TieId::from_u32(14).unwrap_or_else(|| unreachable!()),
        TieRecord {
            id: "t14".to_owned(),
            a: "p1".to_owned(),
            b: "p14".to_owned(),
            soft: Some(json!({"kind": "friend", "s": 3000, "set": 4800})),
            ..TieRecord::default()
        },
    );
    // 1 genuinely conflicting tie (`p15`: both `dao_lu` and `ket_nghia`).
    db.upsert_tie(
        TieId::from_u32(15).unwrap_or_else(|| unreachable!()),
        TieRecord {
            id: "t15".to_owned(),
            a: "p1".to_owned(),
            b: "p15".to_owned(),
            pin: Some(json!({"dao_lu": true, "ket_nghia": true})),
            ..TieRecord::default()
        },
    );

    let session = SessionState {
        player_id: "p1".to_owned(),
        year: 1200,
        season: 0,
        ..SessionState::default()
    };
    let rels = build_relationships_with_data(None, &session, &db, None);
    assert_eq!(rels.pinned_cap, 12);
    assert_eq!(rels.pinned_count, 13);
    assert_eq!(rels.soft_cap, 4);
    let row_p14 = rels
        .ties
        .iter()
        .find(|t| t.target_id == "p14")
        .expect("p14");
    assert!(
        !row_p14.has_conflicting_pin,
        "Rule 7 pin overflow must not flag unpinned tie as conflicting"
    );
    let row_p15 = rels
        .ties
        .iter()
        .find(|t| t.target_id == "p15")
        .expect("p15");
    assert!(
        row_p15.has_conflicting_pin,
        "pair holding both dao_lu and ket_nghia must remain conflicting"
    );
}

#[test]
fn rc_w2c_02_player_same_season_marriage_and_death_widows_spouse() {
    let mut host = new_host_with_gd(77);
    seed_place(host.db_mut());
    let p1 = mk_person(host.db_mut(), 1, "Mortal Player", 4, None);
    let p2 = mk_person(host.db_mut(), 2, "Living Spouse", 1, None);
    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.is_player = true;
        p.level = 110;
        p.spouse_id = Some("p2".to_owned());
        p.marital_status = Some("married".to_owned());
    }
    if let Some(p) = host.db_mut().people.get_mut(p2) {
        p.spouse_id = Some("p1".to_owned());
        p.marital_status = Some("married".to_owned());
    }
    host.db_mut().try_switch_player(Some(p1)).expect("player");
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "one_life".to_owned();
    enqueue_tie_op(
        host.db_mut(),
        "pin_dao_lu",
        p1,
        p2,
        json!({"authored": true}),
    );
    assert!(
        host.db().ties_by_person(p1).is_empty(),
        "precondition: pin_dao_lu is strictly unmaterialized in w_tie_queue before death"
    );

    // Synchronous same-season death BEFORE `S8b_ties` drains `w_tie_queue`.
    let reply = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: true,
        },
    );
    assert!(
        matches!(reply, Reply::ActionAck { .. }),
        "peaceful retirement ack: {reply:?}"
    );

    let sp = host.db().people.get(p2).expect("p2");
    assert!(sp.alive);
    assert_eq!(
        sp.spouse_id, None,
        "living spouse must not stay married to dead player"
    );
    assert_eq!(host.db().people.get(p1).expect("p1").spouse_id, None);
    assert!(matches!(
        sp.marital_status.as_deref(),
        Some("widowed_open" | "vowed_widow")
    ));
    assert!(sp.late_spouse.is_some());
    assert!(sp.late_dao_lu.is_some());
    assert!(
        sp.past_spouses
            .iter()
            .any(|v| v.get("id").and_then(Value::as_str) == Some("p1"))
    );
    assert!(!has_pin(host.db(), p1, p2, "dao_lu"));
}

#[test]
fn rc_w2c_02_player_continue_mode_death_widows_spouse_idempotently_and_preserves_heir() {
    let mut host = new_host_with_gd(88);
    seed_place(host.db_mut());
    let p1 = mk_person(host.db_mut(), 1, "Continue Patriarch", 4, None);
    let p2 = mk_person(host.db_mut(), 2, "Same-Season Spouse", 1, None);
    let p3 = mk_person(host.db_mut(), 3, "Living Child Heir", 1, None);
    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.is_player = true;
        p.level = 110;
        p.spouse_id = Some("p2".to_owned());
        p.marital_status = Some("married".to_owned());
    }
    if let Some(p) = host.db_mut().people.get_mut(p2) {
        p.spouse_id = Some("p1".to_owned());
        p.marital_status = Some("married".to_owned());
    }
    if let Some(p) = host.db_mut().people.get_mut(p3) {
        p.parent_id = Some("p1".to_owned());
    }
    host.db_mut().try_switch_player(Some(p1)).expect("player");
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    enqueue_tie_op(
        host.db_mut(),
        "pin_dao_lu",
        p1,
        p2,
        json!({"authored": true}),
    );
    assert!(
        host.db().ties_by_person(p1).is_empty(),
        "precondition: pin_dao_lu is strictly unmaterialized in w_tie_queue before death"
    );

    // Synchronous Continue-mode death BEFORE `S8b_ties` (`defer_for_continue_heir = true`).
    let r1 = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: true,
        },
    );
    assert!(
        matches!(r1, Reply::ActionAck { .. }),
        "continue-mode retirement ack: {r1:?}"
    );

    let heirs = sim_story::succession::list_eligible_heirs(host.db(), p1, None);
    assert!(
        heirs.contains(&p3),
        "living child p3 must remain eligible heir after widow transition"
    );
    let sp_mid = host.db().people.get(p2).expect("p2");
    assert_eq!(sp_mid.spouse_id, None);
    assert_eq!(host.db().people.get(p1).expect("p1").spouse_id, None);
    assert!(!has_pin(host.db(), p1, p2, "dao_lu"));
    assert_eq!(
        sp_mid
            .past_spouses
            .iter()
            .filter(|v| v.get("id").and_then(Value::as_str) == Some("p1"))
            .count(),
        1
    );

    // Second settlement via `EndPlaythrough` (`defer_for_continue_heir = false`) must be idempotent.
    let r2 = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: false,
        },
    );
    assert!(
        matches!(r2, Reply::ActionAck { .. }),
        "end playthrough ack: {r2:?}"
    );
    let sp_end = host.db().people.get(p2).expect("p2");
    assert_eq!(sp_end.spouse_id, None);
    assert_eq!(
        sp_end
            .past_spouses
            .iter()
            .filter(|v| v.get("id").and_then(Value::as_str) == Some("p1"))
            .count(),
        1,
        "second death settlement call must not duplicate past_spouses"
    );
    let widowed_mem_count = sp_end
        .memories
        .iter()
        .filter(|m| m.get("kind").and_then(Value::as_str) == Some("widowed"))
        .count();
    assert_eq!(
        widowed_mem_count, 1,
        "second death settlement call must not duplicate widowed memory"
    );
}

#[test]
fn rc_w2c_04_npc_to_npc_affinity_omits_player_attitude_and_reads_object_attitude() {
    let mut db = WorldDb::new();
    seed_place(&mut db);
    let p1 = mk_person(&mut db, 1, "Player", 2, None);
    if let Some(p) = db.people.get_mut(p1) {
        p.is_player = true;
    }
    let p2 = mk_person(&mut db, 2, "Npc A", 2, None);
    let p3 = mk_person(&mut db, 3, "Npc B", 2, Some(80.0));
    if let Some(p) = db.people.get_mut(p2) {
        p.attitude = Some(json!({"value": 25}));
    }

    // NPC-to-NPC kin tie (`+30`): must NOT include `p3`'s player-facing attitude (`+80`).
    db.upsert_tie(
        TieId::from_u32(1).unwrap_or_else(|| unreachable!()),
        TieRecord {
            id: "t1".to_owned(),
            a: "p2".to_owned(),
            b: "p3".to_owned(),
            pin: Some(json!({"kin": true})),
            ..TieRecord::default()
        },
    );
    // Player-to-NPC `su_do` tie (`+30`) with object-shaped `{"value": 25}` -> `+55`.
    db.upsert_tie(
        TieId::from_u32(2).unwrap_or_else(|| unreachable!()),
        TieRecord {
            id: "t2".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            pin: Some(json!({"su_do": "p2"})),
            ..TieRecord::default()
        },
    );

    let session = SessionState {
        player_id: "p1".to_owned(),
        year: 1200,
        season: 0,
        ..SessionState::default()
    };

    // Inspecting NPC `p2`:
    // - tie to NPC `p3` omits player attitude (`+30`, not `+100`)
    // - tie to Player `p1` uses `p2`'s object-shaped attitude (`+30 + 25 = +55`)
    let rels_npc = build_relationships_with_data(Some("p2"), &session, &db, None);
    let npc_pair = rels_npc
        .ties
        .iter()
        .find(|t| t.target_id == "p3")
        .expect("p3");
    assert!(
        (npc_pair.affinity - 30.0).abs() < 1e-6,
        "NPC-to-NPC affinity leaked player attitude: {}",
        npc_pair.affinity
    );
    let npc_to_player = rels_npc
        .ties
        .iter()
        .find(|t| t.target_id == "p1")
        .expect("p1");
    assert!(
        (npc_to_player.affinity - 55.0).abs() < 1e-6,
        "expected 55.0 from object attitude + su_do, got {}",
        npc_to_player.affinity
    );

    // CharacterView matches identically for NPC `p2`.
    let ch_npc = build_character_detail(Some("p2"), &session, &db, None).expect("ch p2");
    let ch_pair = ch_npc
        .ties
        .iter()
        .find(|t| t.target_id == "p3")
        .expect("ch p3");
    assert!((ch_pair.score - 30.0).abs() < 1e-6);
    let ch_pl = ch_npc
        .ties
        .iter()
        .find(|t| t.target_id == "p1")
        .expect("ch p1");
    assert!((ch_pl.score - 55.0).abs() < 1e-6);

    // Player inspecting `p2` also reads object-shaped `{"value": 25}` -> `+55`.
    let rels_pl = build_relationships_with_data(Some("p1"), &session, &db, None);
    let pl_to_npc = rels_pl
        .ties
        .iter()
        .find(|t| t.target_id == "p2")
        .expect("p2");
    assert!((pl_to_npc.affinity - 55.0).abs() < 1e-6);
    let _ = (p2, p3);
}

#[test]
fn rc_w2c_05_god_mode_realm_advance_auto_dirties_pinned_disciple() {
    let mut host = new_host_with_gd(99);
    seed_place(host.db_mut());
    let master = mk_person(host.db_mut(), 1, "Master", 1, None);
    let disc = mk_person(host.db_mut(), 2, "Disciple", 1, None);
    assert!(Ties::set_master(host.db_mut(), disc, Some(master), 4804));
    let cfg = TiesConfig::default();
    let _ = hook_pass(host.db_mut(), &cfg, 4804, true);
    assert!(host.db_mut().take_hook_dirty().is_empty());
    assert!(
        !host
            .db()
            .people
            .get(disc)
            .expect("disc")
            .tie_rows
            .iter()
            .any(|r| r.source == "master")
    );

    host.session_mut().playthrough_mode = "sandbox".to_owned();
    let reply = post_cmd(
        &mut host,
        Command::GodModeOp {
            op: "advance_realm".to_owned(),
            target_id: Some("p1".to_owned()),
            secondary_id: None,
            amount: Some(2.0),
            text: None,
            flag: None,
            params: None,
        },
    );
    assert!(
        matches!(reply, Reply::ActionAck { .. }),
        "god mode ack: {reply:?}"
    );
    assert!(
        host.db().hook_dirty_snapshot().contains(&disc),
        "disciple must be marked hook-dirty when master's realm advances"
    );
    let _ = hook_pass(host.db_mut(), &cfg, 4805, false);
    assert!(
        host.db()
            .people
            .get(disc)
            .expect("disc")
            .tie_rows
            .iter()
            .any(|r| r.source == "master"),
        "disciple immediately gains +5% master hook after God Mode realm advance"
    );
}
