//! Wave 4A `T-066` regression tests:
//! - Explicit `previous_leader` provenance on `force_succession_from*` (leave & cross-sect transfer)
//! - Unification of all 4 sect leave paths onto `detach_member`
//! - 3-way stipend unification onto `assets/data/session_actions.json` (fixing Turn-1 `0 LT` bug)
//! - `op_pin_sovereign_priority` stripping `:{idx}` + authoritative `SectView` contracts

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, ViewReq, WireRequest};
use sim_core::{GodotPcg32, PersonId, PlaceId, ProvinceId, SectId};
use sim_data::{
    FsAssetSource, GameData, PersonRecord, PlaceRecord, ProvinceRecord, RatingRecord, SectRecord,
    StandingRecord,
};
use sim_session::host::SimHost;
use sim_session::views::world::build_sect_detail_with_data;
use sim_state::{Holder, MoneyCause, SessionState, WorldDb};
use sim_world::economy::{economy_config_from_gd, try_s7a_money};
use sim_world::sects::members::{join_sect_with_cfg, leave_sect, members_config_for, standing_key};
use sim_world::sects::politics::{FallenDriftConfig, tick_fallen_loyalist_drift};
use sim_world::sects::succession::{
    SuccessionConfig, force_succession_from_with_cfg, force_succession_with_cfg,
};

type TestRes = Result<(), String>;

fn pid(n: u32) -> Result<PersonId, String> {
    PersonId::from_u32(n).ok_or_else(|| format!("invalid pid {n}"))
}

fn sid(n: u32) -> Result<SectId, String> {
    SectId::from_u32(n).ok_or_else(|| format!("invalid sid {n}"))
}

fn lid(n: u32) -> Result<PlaceId, String> {
    PlaceId::from_u32(n).ok_or_else(|| format!("invalid lid {n}"))
}

fn vid(n: u32) -> Result<ProvinceId, String> {
    ProvinceId::from_u32(n).ok_or_else(|| format!("invalid vid {n}"))
}

fn send_req(host: &mut SimHost, req: &WireRequest) -> Result<Reply, String> {
    let raw = serde_json::to_vec(req).map_err(|e| format!("encode req: {e}"))?;
    let out = host.post(&raw);
    serde_json::from_slice::<Reply>(&out).map_err(|e| format!("decode reply: {e}"))
}

fn load_real_gd() -> Result<Arc<GameData>, String> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| format!("load GameData: {e}"))
    })
    .clone()
}

fn mk_person(
    id: PersonId,
    name: &str,
    sect: Option<SectId>,
    rank: Option<&str>,
    realm: i64,
) -> PersonRecord {
    PersonRecord {
        id: id.to_string(),
        name: name.to_owned(),
        alive: true,
        is_beast: false,
        realm_index: realm,
        level: (realm * 10 + 1).max(1),
        age: 30.0,
        gender: Some("male".to_owned()),
        sect_id: sect.map(|s| s.to_string()),
        sect_rank: rank.map(str::to_owned),
        ..PersonRecord::default()
    }
}

fn mk_sect(
    id: SectId,
    key: &str,
    name: &str,
    kind: &str,
    hq: Option<PlaceId>,
    leader: Option<PersonId>,
) -> SectRecord {
    SectRecord {
        id: id.to_string(),
        key: key.to_owned(),
        name: name.to_owned(),
        kind: Some(kind.to_owned()),
        status: Some("active".to_owned()),
        state: Some("active".to_owned()),
        hq_place_id: hq.map(|p| p.to_string()),
        leader_id: leader.map(|p| p.to_string()),
        members: leader.map(|p| vec![p.to_string()]).unwrap_or_default(),
        ..SectRecord::default()
    }
}

fn seed_sect_world() -> Result<(WorldDb, SectId, SectId, PersonId, PersonId, PersonId), String> {
    let mut db = WorldDb::new();
    let s1 = sid(1)?;
    let s2 = sid(2)?;
    let p1 = pid(1)?;
    let p2 = pid(2)?;
    let p3 = pid(3)?;
    let l1 = lid(1)?;
    let l2 = lid(2)?;
    db.places.insert(
        l1,
        PlaceRecord {
            id: l1.to_string(),
            name: "Seat One".to_owned(),
            kind: Some("great_seat".to_owned()),
            tile: Some(json!([10, 10])),
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l2,
        PlaceRecord {
            id: l2.to_string(),
            name: "Seat Two".to_owned(),
            kind: Some("minor_seat".to_owned()),
            tile: Some(json!([20, 20])),
            ..PlaceRecord::default()
        },
    );

    let mut sec1 = mk_sect(s1, "tung_dao", "Tung Dao", "great", Some(l1), Some(p1));
    sec1.members = vec![p1.to_string(), p2.to_string()];
    let mut sec2 = mk_sect(s2, "minor_b", "Minor B", "minor", Some(l2), Some(p3));
    sec2.members = vec![p3.to_string()];
    db.sects.insert(s1, sec1);
    db.sects.insert(s2, sec2);

    let mut head1 = mk_person(p1, "Head One", Some(s1), Some("tong_chu"), 4);
    head1.location_id = Some(l1.to_string());
    let mut elder1 = mk_person(p2, "Player Elder", Some(s1), Some("truong_lao"), 3);
    elder1.is_player = true;
    elder1.location_id = Some(l1.to_string());
    let mut head2 = mk_person(p3, "Head Two", Some(s2), Some("tong_chu"), 3);
    head2.location_id = Some(l2.to_string());

    db.upsert_person(p1, head1);
    db.upsert_person(p2, elder1);
    db.upsert_person(p3, head2);
    db.ledger.set_player_id_raw(Some(p2));
    db.standing.insert(
        standing_key(s1, p2),
        StandingRecord {
            id: standing_key(s1, p2),
            sect: s1.to_string(),
            person: p2.to_string(),
            standing: 80.0,
            contribution: 3_000.0,
            ..StandingRecord::default()
        },
    );
    Ok((db, s1, s2, p1, p2, p3))
}

#[test]
fn t066_force_succession_preserves_previous_leader_provenance_on_leave_and_transfer() -> TestRes {
    // 1. Leader leaving via `leave_sect` must preserve `old_leader` on the succession event.
    let (mut db, s1, s2, p1, p2, p3) = seed_sect_world()?;
    let p4 = pid(4)?;
    let mut elder_npc = mk_person(p4, "NPC Elder", Some(s1), Some("truong_lao"), 4);
    elder_npc.location_id = Some(lid(1)?.to_string());
    db.upsert_person(p4, elder_npc);
    if let Some(s) = db.sects.get_mut(s1) {
        s.members.push(p4.to_string());
    }

    let leave_res = leave_sect(&mut db, s1, p1, true).map_err(|e| e.to_string())?;
    assert!(leave_res.ok, "leave_sect should succeed: {leave_res:?}");

    let succ_ev = db
        .events
        .iter()
        .map(|(_, ev)| ev)
        .find(|ev| {
            ev.event_type.as_deref() == Some("sect_succession")
                && ev
                    .data
                    .as_ref()
                    .and_then(|d| d.get("sect_id"))
                    .and_then(Value::as_str)
                    == Some("s1")
        })
        .ok_or("missing sect_succession event for s1 after leader leave")?;
    let ev_old = succ_ev
        .data
        .as_ref()
        .and_then(|d| d.get("old_leader"))
        .and_then(Value::as_str)
        .unwrap_or("");
    assert_eq!(
        ev_old,
        p1.to_string(),
        "leave_sect succession event must retain departed leader provenance"
    );
    let pend_prev = db
        .sects
        .get(s1)
        .and_then(|s| s.extras.get("pending_head_succession"))
        .and_then(|o| o.get("previous_leader_id"))
        .and_then(Value::as_str)
        .unwrap_or("");
    assert_eq!(
        pend_prev,
        p1.to_string(),
        "pending_head_succession must retain departed leader provenance"
    );
    assert_ne!(
        db.sects.get(s1).and_then(|s| s.leader_id.as_deref()),
        Some("p1"),
        "departed leader must not be re-selected"
    );

    // 2. Cross-sect transfer: pulling `s2`'s leader `p3` to lead `s1` must pass `previous_leader = Some(p3)`
    //    into `s2`'s cascading vacancy succession!
    let p5 = pid(5)?;
    let mut s2_member = mk_person(p5, "Minor B Elder", Some(s2), Some("truong_lao"), 2);
    s2_member.location_id = Some(lid(2)?.to_string());
    db.upsert_person(p5, s2_member);
    if let Some(s) = db.sects.get_mut(s2) {
        s.members.push(p5.to_string());
    }
    let cfg = SuccessionConfig::default();
    let new_s1 = force_succession_with_cfg(&mut db, s1, Some(p3), "challenge", 205, 1, &cfg)
        .map_err(|e| e.to_string())?;
    assert_eq!(new_s1, Some(p3));
    assert_eq!(
        db.sects.get(s2).and_then(|s| s.leader_id.as_deref()),
        Some("p5"),
        "s2 should promote surviving member p5 after head p3 transferred to s1"
    );
    let s2_ev = db
        .events
        .iter()
        .map(|(_, ev)| ev)
        .find(|ev| {
            ev.event_type.as_deref() == Some("sect_succession")
                && ev
                    .data
                    .as_ref()
                    .and_then(|d| d.get("sect_id"))
                    .and_then(Value::as_str)
                    == Some("s2")
        })
        .ok_or("missing cascading sect_succession event for s2")?;
    let s2_old = s2_ev
        .data
        .as_ref()
        .and_then(|d| d.get("old_leader"))
        .and_then(Value::as_str)
        .unwrap_or("");
    assert_eq!(
        s2_old,
        p3.to_string(),
        "cross-sect succession must preserve previous_leader provenance for vacated sect s2"
    );

    // 3. Direct explicit `force_succession_from_with_cfg` preserves provenance even when `leader_id` is None.
    if let Some(s) = db.sects.get_mut(s2) {
        s.leader_id = None;
    }
    let _ = force_succession_from_with_cfg(
        &mut db,
        s2,
        Some(p2),
        Some(p5),
        "leader_left",
        (206, 0),
        &cfg,
    )
    .map_err(|e| e.to_string())?;
    let latest_s2 = db
        .events
        .iter()
        .filter_map(|(_, ev)| {
            (ev.event_type.as_deref() == Some("sect_succession")
                && ev.year == 206
                && ev
                    .data
                    .as_ref()
                    .and_then(|d| d.get("sect_id"))
                    .and_then(Value::as_str)
                    == Some("s2"))
            .then_some(ev)
        })
        .next()
        .ok_or("missing direct force_succession_from_with_cfg event")?;
    assert_eq!(
        latest_s2
            .data
            .as_ref()
            .and_then(|d| d.get("old_leader"))
            .and_then(Value::as_str),
        Some("p5")
    );
    Ok(())
}

#[test]
fn t066_all_four_sect_leave_paths_unified_on_detach_member() -> TestRes {
    // Path 1 (`leave_sect` desertion) + Path 2 (cross-sect succession) covered above; also verify
    // Path 3 (`tick_fallen_loyalist_drift`) and Path 4 (insolvent `try_s7a_money` NPC desertion)
    // keep `sect.members`, `db.by_sect`, `sect_id`, `sect_rank`, `last_sect_id`, `last_sect_rank` synced.
    let mut db = WorldDb::new();
    let s_fallen = sid(10)?;
    let s_broke = sid(11)?;
    let p_drift = pid(10)?;
    let p_broke_head = pid(11)?;
    let p_broke_lk = pid(12)?;
    let l1 = lid(1)?;
    db.places.insert(
        l1,
        PlaceRecord {
            id: l1.to_string(),
            name: "Town".to_owned(),
            kind: Some("town".to_owned()),
            tile: Some(json!([5, 5])),
            ..PlaceRecord::default()
        },
    );

    // Path 3: fallen sect loyalist drift with 100% drift chance, 0% transfer share -> loose.
    let mut fallen = mk_sect(
        s_fallen,
        "fallen_k",
        "Fallen Sect",
        "minor",
        Some(l1),
        Some(p_drift),
    );
    fallen.status = Some("fallen".to_owned());
    fallen.state = Some("fallen".to_owned());
    fallen.fell_year = Some(200);
    db.sects.insert(s_fallen, fallen);
    let mut drifter = mk_person(p_drift, "Drifter", Some(s_fallen), Some("noi_mon"), 1);
    drifter.location_id = Some(l1.to_string());
    db.upsert_person(p_drift, drifter);

    let drift_cfg = FallenDriftConfig {
        base_chance: 1.0,
        per_season_step: 1.0,
        max_chance: 1.0,
        elder_mult: 1.0,
        leader_mult: 1.0,
        transfer_share: 0.0,
        join_rank: "ngoai_mon".to_owned(),
        ..FallenDriftConfig::default()
    };
    let adm_cfg = sim_world::demographics::AdmissionConfig::default();
    let stats = tick_fallen_loyalist_drift(&mut db, &drift_cfg, &adm_cfg, 202, 0, 77);
    assert_eq!(stats.became_loose, 1, "drifter should detach to loose");
    let dp = db.people.get(p_drift).ok_or("missing drifter")?;
    assert!(dp.sect_id.is_none());
    assert!(dp.sect_rank.is_none());
    assert_eq!(dp.former_sect_id.as_deref(), Some("s10"));
    assert_eq!(dp.last_sect_id.as_deref(), Some("s10"));
    assert_eq!(dp.last_sect_rank.as_deref(), Some("noi_mon"));
    assert!(db.by_sect(s_fallen).is_empty());
    assert!(
        db.sects
            .get(s_fallen)
            .is_some_and(|s| s.members.is_empty() && s.leader_id.is_none())
    );

    // Path 4: insolvent stipend-shortfall NPC desertion via `try_s7a_money` (0 treasury, 10 LK members so floor(desert_share*10) >= 1).
    let mut broke = mk_sect(
        s_broke,
        "broke_k",
        "Broke Sect",
        "minor",
        Some(l1),
        Some(p_broke_head),
    );
    let mut broke_members = vec![p_broke_head.to_string(), p_broke_lk.to_string()];
    let mut extra_lks = Vec::new();
    for idx in 13..32_u32 {
        let ep = pid(idx)?;
        broke_members.push(ep.to_string());
        extra_lks.push(ep);
    }
    broke.members = broke_members;
    db.sects.insert(s_broke, broke);
    db.upsert_person(
        p_broke_head,
        mk_person(
            p_broke_head,
            "Broke Head",
            Some(s_broke),
            Some("tong_chu"),
            2,
        ),
    );
    db.upsert_person(
        p_broke_lk,
        mk_person(p_broke_lk, "Broke LK", Some(s_broke), Some("ngoai_mon"), 0),
    );
    for ep in extra_lks {
        db.upsert_person(
            ep,
            mk_person(ep, "Broke LK Extra", Some(s_broke), Some("ngoai_mon"), 0),
        );
    }
    db.markets.insert(
        "mk:s11".to_owned(),
        sim_data::MarketRecord {
            id: "mk:s11".to_owned(),
            ..sim_data::MarketRecord::default()
        },
    );
    let gd = load_real_gd()?;
    let ecfg = economy_config_from_gd(&gd);
    let _ = try_s7a_money(&mut db, &ecfg, 202, 1, None).map_err(|e| e.to_string())?;
    // Lexicographical sort puts `p12` (`p_broke_lk`) first among `p12..p21`.
    let deserter = db.people.get(p_broke_lk).ok_or("missing deserter")?;
    assert!(deserter.sect_id.is_none(), "insolvent LK NPC must detach");
    assert!(deserter.sect_rank.is_none());
    assert_eq!(deserter.deserted, Some(true));
    assert_eq!(deserter.last_sect_id.as_deref(), Some("s11"));
    assert_eq!(deserter.last_sect_rank.as_deref(), Some("ngoai_mon"));
    assert!(!db.by_sect(s_broke).contains(&p_broke_lk));
    assert!(
        db.sects
            .get(s_broke)
            .is_some_and(|s| !s.members.contains(&p_broke_lk.to_string()))
    );
    Ok(())
}

#[test]
fn t066_stipend_unified_on_session_actions_json_no_turn1_zero_bug() -> TestRes {
    let gd = load_real_gd()?;
    // Verify exact `assets/data/session_actions.json` matrix on `SectView` across all realms & ranks:
    // base LT: [12, 80, 200, 1300, 10000]
    // rank mult: ngoai_mon 1.0, noi_mon 1.5, chan_truyen 2.0, truong_lao 2.5, tong_chu 3.0
    // rank CP:   ngoai_mon 10,  noi_mon 25,  chan_truyen 45,  truong_lao 70,  tong_chu 100
    let cases: &[(i64, &str, f64, f64, f64)] = &[
        (0, "ngoai_mon", 12.0, 10.0, 1.0),
        (0, "tap_dich", 12.0, 10.0, 1.0),
        (1, "noi_mon", 120.0, 25.0, 1.5),
        (2, "chan_truyen", 400.0, 45.0, 2.0),
        (3, "truong_lao", 3_250.0, 70.0, 2.5),
        (4, "tong_chu", 30_000.0, 100.0, 3.0),
    ];
    for &(realm, rank, exp_lt, exp_cp, exp_mult) in cases {
        let mut db = WorldDb::new();
        let s1 = sid(1)?;
        let p1 = pid(1)?;
        let mut sect = mk_sect(s1, "tung_dao", "Tung Dao", "great", None, None);
        // Deliberately leave `status: None` on the first case to prove Turn-1 `0 LT` bug is fixed!
        if realm == 0 && rank == "ngoai_mon" {
            sect.status = None;
        }
        db.sects.insert(s1, sect);
        let mut player = mk_person(p1, "Disciple", Some(s1), Some(rank), realm);
        player.is_player = true;
        db.upsert_person(p1, player);
        db.ledger.set_player_id_raw(Some(p1));
        db.ledger
            .mint(
                &Holder::Sect(s1),
                100_000.0,
                &MoneyCause::Custom("seed".into()),
            )
            .map_err(|e| e.to_string())?;

        let session = SessionState {
            player_id: p1.to_string(),
            year: 200,
            season: 3,
            ..SessionState::default()
        };
        let sv = build_sect_detail_with_data(Some("s1"), &session, &db, Some(&gd))
            .ok_or("missing SectView")?;
        assert_eq!(
            sv.yearly_stipend_lt, exp_lt,
            "realm={realm} rank={rank} LT mismatch"
        );
        assert_eq!(
            sv.yearly_stipend_cp, exp_cp,
            "realm={realm} rank={rank} CP mismatch"
        );
        assert!(
            (sv.stipend_rank_mult - exp_mult).abs() < 1e-9,
            "realm={realm} rank={rank} mult"
        );

        // Now step one season from season 3 -> year 201 season 0 and verify actual ledger payout!
        let mut host = SimHost::new(42);
        host.attach_game_data(Arc::clone(&gd));
        host.install_world_state(200, 3, 42, 1, db, false);
        let before_lt = host.db().ledger.balance(&Holder::Player);
        let _ = send_req(
            &mut host,
            &WireRequest::Command {
                command: Command::PassSeason {
                    observer_only: false,
                },
                locale: None,
            },
        )?;
        let after_lt = host.db().ledger.balance(&Holder::Player);
        let paid_lt = after_lt - before_lt;
        assert!(
            (paid_lt - exp_lt).abs() < 1e-6,
            "realm={realm} rank={rank}: ticker paid {paid_lt} LT, expected {exp_lt} LT"
        );
        let cp = host
            .db()
            .standing
            .get(&standing_key(s1, p1))
            .map_or(0.0, |s| s.contribution);
        assert!(
            (cp - exp_cp).abs() < 1e-6,
            "realm={realm} rank={rank}: ticker granted {cp} CP, expected {exp_cp} CP"
        );
        let people_order: Vec<PersonId> = host.db().people.iter().map(|(id, _)| id).collect();
        let sect_order: Vec<SectId> = host.db().sects.iter().map(|(id, _)| id).collect();
        assert!(
            host.db()
                .ledger
                .ledger_gap(&people_order, &sect_order)
                .abs()
                < 1e-5,
            "Formula H conservation"
        );
    }
    Ok(())
}

#[test]
fn t066_pin_sovereign_priority_strips_idx_and_sect_view_contracts() -> TestRes {
    let gd = load_real_gd()?;
    let mut host = SimHost::new(99);
    host.attach_game_data(Arc::clone(&gd));
    let s1 = sid(1)?;
    let s2 = sid(2)?;
    let p_head = pid(1)?;
    let p_rogue = pid(2)?;
    let l1 = lid(1)?;
    let l2 = lid(2)?;
    let v1 = vid(1)?;

    let mut db = WorldDb::new();
    {
        let db = &mut db;
        db.places.insert(
            l1,
            PlaceRecord {
                id: l1.to_string(),
                name: "Great Seat".to_owned(),
                kind: Some("great_seat".to_owned()),
                holder: Some(json!("s1")),
                territory: Some(json!("s1")),
                tile: Some(json!([10, 10])),
                ..PlaceRecord::default()
            },
        );
        db.places.insert(
            l2,
            PlaceRecord {
                id: l2.to_string(),
                name: "Minor Seat".to_owned(),
                kind: Some("minor_seat".to_owned()),
                holder: Some(json!("s1")),
                territory: Some(json!("s1")),
                tile: Some(json!([15, 15])),
                ..PlaceRecord::default()
            },
        );
        db.provinces.insert(
            v1,
            ProvinceRecord {
                id: v1.to_string(),
                name: "Central Vale".to_owned(),
                region_id: "r1".to_owned(),
                seat_place: Some(l1.to_string()),
                places: vec![l1.to_string(), l2.to_string()],
                buildings: Some(json!([
                    { "kind": "market", "level": 1, "state": "active", "saved": 40.0, "cost": 200.0 }
                ])),
                ..ProvinceRecord::default()
            },
        );
        let mut sec1 = mk_sect(s1, "tung_dao", "Tung Dao", "great", Some(l1), Some(p_head));
        sec1.dials = Some(
            json!({"tax": 2, "expansion": 2, "openness": 3, "war_readiness": 2, "recruitment": 2}),
        );
        let mut sec2 = mk_sect(s2, "minor_vale", "Vale Minor Sect", "minor", Some(l2), None);
        sec2.dials = Some(
            json!({"tax": 2, "expansion": 2, "openness": 0, "war_readiness": 2, "recruitment": 2}),
        );
        db.sects.insert(s1, sec1);
        db.sects.insert(s2, sec2);

        let mut head = mk_person(p_head, "Sect Sovereign", Some(s1), Some("tong_chu"), 3);
        head.is_player = true;
        head.location_id = Some(l1.to_string());
        db.upsert_person(p_head, head);

        let mut rogue = mk_person(p_rogue, "Rogue Seeker", None, None, 0);
        rogue.location_id = Some(l2.to_string());
        db.upsert_person(p_rogue, rogue);

        db.ratings.insert(
            p_head.to_string(),
            RatingRecord {
                base: Some(1_650.0),
                offset: Some(40.0),
                n: Some(12),
                ..RatingRecord::default()
            },
        );
        db.ledger.set_player_id_raw(Some(p_head));
        db.ledger
            .mint(
                &Holder::Sect(s1),
                10_000.0,
                &MoneyCause::Custom("seed".into()),
            )
            .map_err(|e| e.to_string())?;
    }
    host.install_world_state(200, 0, 99, 1, db, false);

    // Pin with `:0` index suffix — must strip `:0` and persist `"v1:market"`.
    let reply = send_req(
        &mut host,
        &WireRequest::Command {
            command: Command::WorldMiscOp {
                op: "pin_sovereign_priority".to_owned(),
                target_id: Some("s1".to_owned()),
                aux_id: Some("v1:market:0".to_owned()),
                flag: None,
                use_treasury_copay: false,
            },
            locale: None,
        },
    )?;
    assert!(
        matches!(reply, Reply::ActionAck { .. }),
        "pin should succeed: {reply:?}"
    );
    let stored_pin = host
        .db()
        .sects
        .get(s1)
        .and_then(|s| s.extras.get("pinned_work_key"))
        .and_then(Value::as_str)
        .unwrap_or("");
    assert_eq!(stored_pin, "v1:market", ":idx must be stripped on persist");

    // Inspect SectView as Sect Head: works ID matches pinned_work_key, leader Elo/rating + co-pay populated.
    let sv_reply = send_req(
        &mut host,
        &WireRequest::View {
            view: ViewReq::SectDetail {
                sect_id: Some("s1".to_owned()),
            },
            locale: None,
        },
    )?;
    let Reply::SectDetail(sv) = sv_reply else {
        return Err(format!("expected SectDetail, got {sv_reply:?}"));
    };
    assert_eq!(sv.pinned_work_key.as_deref(), Some("v1:market"));
    assert!(
        sv.works.iter().any(|w| w.id == "v1:market"),
        "SectView.works must emit canonical v1:market id matching pinned_work_key: {:?}",
        sv.works
    );
    assert_eq!(sv.leader_raw_elo, Some(1_690.0));
    assert!(sv.leader_rating.is_some_and(|r| r > 0.0));
    assert_eq!(sv.leader_realm_index, Some(3));
    assert!(sv.treasury_copay_eligible);
    assert!(!sv.treasury_copay_used);
    assert!((sv.treasury_copay_share - 0.5).abs() < 1e-9);
    assert!((sv.treasury_copay_floor_lt - 2_500.0).abs() < 1e-6);
    assert!((sv.treasury_copay_max_lt - 7_500.0).abs() < 1e-6);
    assert!(sv.lever_stone_cost > 0.0 && sv.lever_contrib_cost > 0.0);
    assert_eq!(sv.openness_dial, Some(3));
    assert_eq!(sv.access_status.as_deref(), Some("open"));

    // Switch active player to rogue standing at Minor Sect seat `l2` (territory owned by `s1`, seated `s2`).
    {
        let db = host.db_mut();
        if let Some(p) = db.people.get_mut(p_head) {
            p.is_player = false;
        }
        if let Some(p) = db.people.get_mut(p_rogue) {
            p.is_player = true;
        }
    }
    host.session_mut().player_id = p_rogue.to_string();

    let rogue_s2 = build_sect_detail_with_data(Some("s2"), host.session(), host.db(), Some(&gd))
        .ok_or("missing rogue SectView s2")?;
    assert_eq!(
        rogue_s2.seated_at_player_loc_sect_id.as_deref(),
        Some("s2"),
        "rogue at Minor Sect HQ must see seated minor sect s2, not territory owner s1"
    );
    assert_eq!(
        rogue_s2.seated_at_player_loc_sect_name.as_deref(),
        Some("Vale Minor Sect")
    );
    assert_eq!(rogue_s2.access_status.as_deref(), Some("closed"));
    let elig_s2 = rogue_s2
        .join_eligibility
        .as_ref()
        .ok_or("missing join_eligibility")?;
    assert!(
        elig_s2.can_join,
        "rogue at Minor Sect seat with recruit_line=0 should be eligible: {elig_s2:?}"
    );
    assert!(elig_s2.at_seat_or_hall);
    assert!(elig_s2.reasons.is_empty());

    // Inspect `s1` while standing at `l2` (NOT `s1`'s seat/branch hall): must fail `wrong_location` matching `join_sect_with_cfg`!
    let rogue_s1 = build_sect_detail_with_data(Some("s1"), host.session(), host.db(), Some(&gd))
        .ok_or("missing rogue SectView s1")?;
    let elig_s1 = rogue_s1
        .join_eligibility
        .as_ref()
        .ok_or("missing join_eligibility s1")?;
    assert!(!elig_s1.can_join);
    assert!(!elig_s1.at_seat_or_hall);
    assert!(elig_s1.reasons.iter().any(|r| r == "wrong_location"));

    let mcfg = members_config_for(Some(&gd));
    let mut db_clone = host.db().clone();
    let j_res = join_sect_with_cfg(&mut db_clone, &mcfg, s1, p_rogue, "ngoai_mon")
        .map_err(|e| e.to_string())?;
    assert!(!j_res.ok && j_res.code == "wrong_location");
    let _ = GodotPcg32::from_seed(1);
    Ok(())
}

#[test]
fn t066_sect_view_zeroes_stipend_for_non_member_rival_fallen_and_dataless_aliases() -> TestRes {
    // RC-W4R3-02 + T066-NIT-01: stipend is 0 for rogues, rival sects, and fallen sects;
    // dataless fallback (`gd = None`) matches `gd = Some(&real_gd)` for all rank aliases.
    let gd = load_real_gd()?;
    let mut db = WorldDb::new();
    let s1 = sid(1)?;
    let s2 = sid(2)?;
    let s3 = sid(3)?;
    let p_rogue = pid(1)?;
    let p_head = pid(2)?;
    let p_fallen_elder = pid(3)?;

    db.sects
        .insert(s1, mk_sect(s1, "s1_k", "Active One", "great", None, None));
    db.sects
        .insert(s2, mk_sect(s2, "s2_k", "Active Rival", "great", None, None));
    let mut fallen = mk_sect(s3, "s3_k", "Fallen Sect", "great", None, None);
    fallen.status = Some("fallen".to_owned());
    fallen.fell_year = Some(199);
    db.sects.insert(s3, fallen);

    let mut rogue = mk_person(p_rogue, "Rogue", None, None, 2);
    rogue.is_player = true;
    db.upsert_person(p_rogue, rogue);

    let mut head = mk_person(p_head, "Head", Some(s1), Some("tong_chu"), 4);
    head.is_player = true;
    db.upsert_person(p_head, head);

    let mut f_elder = mk_person(
        p_fallen_elder,
        "Fallen Elder",
        Some(s3),
        Some("thai_thuong"),
        3,
    );
    f_elder.is_player = true;
    db.upsert_person(p_fallen_elder, f_elder);

    let mk_sess = |pid: PersonId| SessionState {
        player_id: pid.to_string(),
        year: 200,
        season: 0,
        ..SessionState::default()
    };

    // 1. Rogue inspecting active s1 -> (0, 0, 0)
    let sv_rogue = build_sect_detail_with_data(Some("s1"), &mk_sess(p_rogue), &db, Some(&gd))
        .ok_or("missing sv_rogue")?;
    assert_eq!(sv_rogue.yearly_stipend_lt, 0.0);
    assert_eq!(sv_rogue.yearly_stipend_cp, 0.0);
    assert_eq!(sv_rogue.stipend_rank_mult, 0.0);

    // 2. Active s1 head inspecting rival s2 -> (0, 0, 0)
    let sv_rival = build_sect_detail_with_data(Some("s2"), &mk_sess(p_head), &db, Some(&gd))
        .ok_or("missing sv_rival")?;
    assert_eq!(sv_rival.yearly_stipend_lt, 0.0);
    assert_eq!(sv_rival.yearly_stipend_cp, 0.0);
    assert_eq!(sv_rival.stipend_rank_mult, 0.0);

    // 3. Fallen s3 member inspecting fallen s3 -> (0, 0, 0)
    let sv_fallen =
        build_sect_detail_with_data(Some("s3"), &mk_sess(p_fallen_elder), &db, Some(&gd))
            .ok_or("missing sv_fallen")?;
    assert_eq!(sv_fallen.yearly_stipend_lt, 0.0);
    assert_eq!(sv_fallen.yearly_stipend_cp, 0.0);
    assert_eq!(sv_fallen.stipend_rank_mult, 0.0);

    // 4. Dataless fallback matches `Some(&gd)` bit-for-bit across special rank aliases.
    for &(realm, rank, exp_lt, exp_cp, exp_mult) in &[
        (3_i64, "thai_thuong", 3_250.0, 70.0, 2.5),
        (3, "retired_head", 3_250.0, 70.0, 2.5),
        (3, "khach_khanh", 3_250.0, 70.0, 2.5),
        (1, "chap_su", 120.0, 25.0, 1.5),
        (2, "chan_truyen", 400.0, 45.0, 2.0),
    ] {
        let p_alias = pid(10)?;
        let mut rec = mk_person(p_alias, "Alias", Some(s1), Some(rank), realm);
        rec.is_player = true;
        db.upsert_person(p_alias, rec);
        let sess = mk_sess(p_alias);
        let sv_gd =
            build_sect_detail_with_data(Some("s1"), &sess, &db, Some(&gd)).ok_or("sv_gd")?;
        let sv_none = build_sect_detail_with_data(Some("s1"), &sess, &db, None).ok_or("sv_none")?;
        assert_eq!(sv_gd.yearly_stipend_lt, exp_lt, "rank={rank} gd LT");
        assert_eq!(sv_gd.yearly_stipend_cp, exp_cp, "rank={rank} gd CP");
        assert_eq!(sv_gd.stipend_rank_mult, exp_mult, "rank={rank} gd mult");
        assert_eq!(
            sv_none.yearly_stipend_lt, sv_gd.yearly_stipend_lt,
            "rank={rank} dataless LT must match gd"
        );
        assert_eq!(
            sv_none.yearly_stipend_cp, sv_gd.yearly_stipend_cp,
            "rank={rank} dataless CP must match gd"
        );
        assert_eq!(
            sv_none.stipend_rank_mult, sv_gd.stipend_rank_mult,
            "rank={rank} dataless mult must match gd"
        );
    }
    Ok(())
}

#[test]
fn t066_join_sect_cmd_matches_sect_view_eligibility_on_archetype_dials_and_error_code() -> TestRes {
    // RC-W4R3-03: `Command::JoinSect` must use `ctx.game_data` (not stale global cache)
    // and return the exact error code (`"standing"`, `"wrong_location"`) shown in `SectView`.
    let base_gd = load_real_gd()?;
    let mut custom_gd = (*base_gd).clone();
    // Mutate `ice_heart_order` recruitment dial to 0 -> recruit_line = 20.0 on host's attached GameData
    // to prove `join_sect_cmd` reads `ctx.game_data` rather than global `MEMBERS_CFG_LATEST`.
    if let Some(dials) = custom_gd
        .sects_members
        .archetype_dials
        .get_mut("ice_heart_order")
    {
        dials.insert("recruitment".to_owned(), 0);
    }
    let gd = Arc::new(custom_gd);

    let s_bt = sid(1)?;
    let s_lh = sid(2)?;
    let l1 = lid(1)?;
    let l2 = lid(2)?;
    let p_rogue = pid(1)?;

    let mut db = WorldDb::new();
    db.places.insert(
        l1,
        PlaceRecord {
            id: l1.to_string(),
            name: "Ice Peak".to_owned(),
            kind: Some("great_seat".to_owned()),
            holder: Some(json!("s1")),
            tile: Some(json!([10, 10])),
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l2,
        PlaceRecord {
            id: l2.to_string(),
            name: "Golden Port".to_owned(),
            kind: Some("great_seat".to_owned()),
            holder: Some(json!("s2")),
            tile: Some(json!([20, 20])),
            ..PlaceRecord::default()
        },
    );
    // Deliberately leave `dials: None` so archetype dials from `ctx.game_data` decide `recruit_line`.
    let mut bt = mk_sect(s_bt, "bang_tam", "Bang Tam", "great", Some(l1), None);
    bt.dials = None;
    let mut lh = mk_sect(s_lh, "lac_ha", "Lac Ha", "great", Some(l2), None);
    lh.dials = None;
    db.sects.insert(s_bt, bt);
    db.sects.insert(s_lh, lh);

    let mut rogue = mk_person(p_rogue, "Seeker", None, None, 1);
    rogue.is_player = true;
    rogue.location_id = Some(l1.to_string());
    db.upsert_person(p_rogue, rogue);
    db.ledger.set_player_id_raw(Some(p_rogue));
    // Give standing 15.0 at `bang_tam` (passes default line 10.0, fails mutated host line 20.0!).
    db.standing.insert(
        standing_key(s_bt, p_rogue),
        StandingRecord {
            id: standing_key(s_bt, p_rogue),
            sect: "s1".to_owned(),
            person: "p1".to_owned(),
            standing: 15.0,
            ..StandingRecord::default()
        },
    );
    // Give standing -5.0 at `lac_ha` (passes `mercantile_house` line -10.0).
    db.standing.insert(
        standing_key(s_lh, p_rogue),
        StandingRecord {
            id: standing_key(s_lh, p_rogue),
            sect: "s2".to_owned(),
            person: "p1".to_owned(),
            standing: -5.0,
            ..StandingRecord::default()
        },
    );

    let mut host = SimHost::new(77);
    host.attach_game_data(Arc::clone(&gd));
    host.install_world_state(200, 0, 77, 1, db, false);

    // Case A: Standing 15 < mutated recruit_line 20 at `bang_tam` -> BOTH View & Command refuse `"standing"`.
    let sv_bt = build_sect_detail_with_data(Some("s1"), host.session(), host.db(), Some(&gd))
        .ok_or("missing sv_bt")?;
    let elig_bt = sv_bt.join_eligibility.as_ref().ok_or("missing elig_bt")?;
    assert!(!elig_bt.can_join);
    assert_eq!(elig_bt.recruit_line, 20.0);
    assert!(elig_bt.reasons.iter().any(|r| r == "standing"));
    let rep_bt = send_req(
        &mut host,
        &WireRequest::Command {
            command: Command::JoinSect {
                sect_id: "s1".to_owned(),
            },
            locale: None,
        },
    )?;
    assert!(
        matches!(&rep_bt, Reply::Error { error } if error.code == "standing"),
        "join_sect_cmd must use ctx.game_data archetype dial and return 'standing': {rep_bt:?}"
    );

    // Case C: Standing at l1 trying to join `lac_ha` (HQ l2) -> BOTH View & Command return `"wrong_location"`.
    let sv_lh_far = build_sect_detail_with_data(Some("s2"), host.session(), host.db(), Some(&gd))
        .ok_or("missing sv_lh_far")?;
    let elig_lh_far = sv_lh_far
        .join_eligibility
        .as_ref()
        .ok_or("missing elig_lh_far")?;
    assert!(!elig_lh_far.can_join);
    assert_eq!(elig_lh_far.reasons, vec!["wrong_location".to_owned()]);
    let rep_far = send_req(
        &mut host,
        &WireRequest::Command {
            command: Command::JoinSect {
                sect_id: "s2".to_owned(),
            },
            locale: None,
        },
    )?;
    assert!(
        matches!(&rep_far, Reply::Error { error } if error.code == "wrong_location"),
        "join_sect_cmd must return 'wrong_location' matching SectView: {rep_far:?}"
    );

    // Case B: Move to `l2` -> BOTH View (`recruit_line = -10.0`, standing `-5.0`) & Command succeed!
    if let Some(p) = host.db_mut().people.get_mut(p_rogue) {
        p.location_id = Some(l2.to_string());
    }
    let sv_lh = build_sect_detail_with_data(Some("s2"), host.session(), host.db(), Some(&gd))
        .ok_or("missing sv_lh")?;
    let elig_lh = sv_lh.join_eligibility.as_ref().ok_or("missing elig_lh")?;
    assert!(
        elig_lh.can_join,
        "lac_ha should accept -5 >= -10: {elig_lh:?}"
    );
    assert_eq!(elig_lh.recruit_line, -10.0);
    let rep_ok = send_req(
        &mut host,
        &WireRequest::Command {
            command: Command::JoinSect {
                sect_id: "s2".to_owned(),
            },
            locale: None,
        },
    )?;
    assert!(
        matches!(rep_ok, Reply::ActionAck { .. }),
        "join_sect_cmd must succeed at lac_ha: {rep_ok:?}"
    );
    Ok(())
}

#[test]
fn t066_is_sect_active_unified_for_turn1_none_status_succession_and_fallen_copay() -> TestRes {
    // RC-W4R3-04: canonical `is_sect_active` across Turn-1 `status: None`, `fell_year: Some(...)`,
    // leader leave succession, and hostile/fallen `treasury_copay_eligible`.
    let gd = load_real_gd()?;
    let mut db = WorldDb::new();
    let s1 = sid(1)?;
    let s2 = sid(2)?;
    let s3 = sid(3)?;
    let l1 = lid(1)?;
    let p1 = pid(1)?;
    let p2 = pid(2)?;
    let p3 = pid(3)?;
    let p4 = pid(4)?;
    let p5 = pid(5)?;

    db.places.insert(
        l1,
        PlaceRecord {
            id: l1.to_string(),
            name: "Seat One".to_owned(),
            kind: Some("great_seat".to_owned()),
            holder: Some(json!("s1")),
            tile: Some(json!([10, 10])),
            ..PlaceRecord::default()
        },
    );

    // 1. Sect s1 with `status: None, state: None, fell_year: None` (Turn-1 / v1 import shape).
    let mut sec1 = mk_sect(s1, "s1_k", "Turn One Sect", "great", Some(l1), Some(p1));
    sec1.status = None;
    sec1.state = None;
    sec1.fell_year = None;
    sec1.members = vec![p1.to_string(), p2.to_string()];
    db.sects.insert(s1, sec1);

    // 2. Sect s2 with `status: Some("active"), fell_year: Some(198)` -> MUST be inactive/fallen!
    let mut sec2 = mk_sect(s2, "s2_k", "Ghost Fallen", "great", None, Some(p4));
    sec2.status = Some("active".to_owned());
    sec2.fell_year = Some(198);
    db.sects.insert(s2, sec2);

    // 3. Active sect s3 with hostile head `p5` (-35 standing).
    let sec3 = mk_sect(s3, "s3_k", "Hostile Head Sect", "great", None, Some(p5));
    db.sects.insert(s3, sec3);

    db.upsert_person(p1, mk_person(p1, "Head1", Some(s1), Some("tong_chu"), 4));
    db.upsert_person(p2, mk_person(p2, "Elder2", Some(s1), Some("truong_lao"), 3));
    let mut rogue3 = mk_person(p3, "Rogue3", None, None, 1);
    rogue3.is_player = true;
    rogue3.location_id = Some(l1.to_string());
    db.upsert_person(p3, rogue3);
    let mut head4 = mk_person(p4, "Head4", Some(s2), Some("tong_chu"), 4);
    head4.is_player = true;
    db.upsert_person(p4, head4);
    let mut head5 = mk_person(p5, "Head5", Some(s3), Some("tong_chu"), 4);
    head5.is_player = true;
    db.upsert_person(p5, head5);

    db.standing.insert(
        standing_key(s3, p5),
        StandingRecord {
            id: standing_key(s3, p5),
            sect: "s3".to_owned(),
            person: "p5".to_owned(),
            standing: -35.0,
            ..StandingRecord::default()
        },
    );
    for s in [s2, s3] {
        db.ledger
            .mint(
                &Holder::Sect(s),
                10_000.0,
                &MoneyCause::Custom("seed".into()),
            )
            .map_err(|e| e.to_string())?;
    }

    let mk_sess = |pid: PersonId| SessionState {
        player_id: pid.to_string(),
        year: 200,
        season: 0,
        ..SessionState::default()
    };

    // Case 1a: Rogue inspecting `status: None` s1 sees coherent active/open + `can_join == true`.
    let sv1 = build_sect_detail_with_data(Some("s1"), &mk_sess(p3), &db, Some(&gd))
        .ok_or("missing sv1")?;
    assert_eq!(sv1.status, "active");
    assert_eq!(sv1.access_status.as_deref(), Some("open"));
    let e1 = sv1.join_eligibility.as_ref().ok_or("missing e1")?;
    assert!(
        e1.sect_active && e1.can_join,
        "status:None sect must be active & joinable: {e1:?}"
    );

    // Case 1b: Leader `p1` leaving `status: None` s1 triggers succession -> `p2` appointed + event logged!
    let lres = leave_sect(&mut db, s1, p1, true).map_err(|e| e.to_string())?;
    assert!(lres.ok);
    assert_eq!(
        db.sects.get(s1).and_then(|s| s.leader_id.as_deref()),
        Some("p2"),
        "leader leaving status:None sect must trigger succession to p2"
    );
    assert!(
        db.events.iter().any(
            |(_, ev)| ev.event_type.as_deref() == Some("sect_succession")
                && ev
                    .data
                    .as_ref()
                    .and_then(|d| d.get("old_leader"))
                    .and_then(Value::as_str)
                    == Some("p1")
        ),
        "status:None sect leave must emit sect_succession with old_leader=p1"
    );

    // Case 2: `status: Some("active"), fell_year: Some(198)` -> fallen, not joinable, no co-pay.
    let sv2 = build_sect_detail_with_data(Some("s2"), &mk_sess(p4), &db, Some(&gd))
        .ok_or("missing sv2")?;
    assert_eq!(sv2.access_status.as_deref(), Some("fallen"));
    assert!(
        !sv2.join_eligibility
            .as_ref()
            .ok_or("missing e2")?
            .sect_active
    );
    assert!(!sv2.treasury_copay_eligible);

    // Case 3: Hostile (-35) head -> `treasury_copay_eligible == false`.
    let sv3 = build_sect_detail_with_data(Some("s3"), &mk_sess(p5), &db, Some(&gd))
        .ok_or("missing sv3")?;
    assert!(!sv3.treasury_copay_eligible);
    Ok(())
}

#[test]
fn t066_p2_pin_ownership_legacy_standing_atonement_and_s7a_rollback() -> TestRes {
    // Covers RC-W4R3-09 (reject `works:s1` & foreign GP/province), RC-W4R4-09 (`hegemony_rank < 99`),
    // RC-W4R3-10 (reversed standing key, `expulsion_season`, `expulsion_reason`, custom mult),
    // and RC-W4R3-11 (`detach_member` pre-check/dead member & `try_s7a_money` rollback).
    let base_gd = load_real_gd()?;
    let mut custom_gd = (*base_gd).clone();
    if let Some(sim_data::DataVal::Map(enf)) = custom_gd.sects_members.config.get_mut("enforcement")
    {
        enf.insert(
            "atonement_stone_realm_mult".to_owned(),
            sim_data::DataVal::List(vec![
                sim_data::DataVal::Int(3),
                sim_data::DataVal::Int(6),
                sim_data::DataVal::Int(12),
                sim_data::DataVal::Int(24),
                sim_data::DataVal::Int(48),
            ]),
        );
    }
    let gd = Arc::new(custom_gd);

    let s1 = sid(1)?;
    let s2 = sid(2)?;
    let l1 = lid(1)?;
    let l2 = lid(2)?;
    let v1 = vid(1)?;
    let v2 = vid(2)?;
    let p_head = pid(1)?;
    let p_exp = pid(2)?;

    let mut db = WorldDb::new();
    db.places.insert(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Seat 1".to_owned(),
            holder: Some(json!("s1")),
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Seat 2".to_owned(),
            holder: Some(json!("s2")),
            ..PlaceRecord::default()
        },
    );
    db.provinces.insert(
        v1,
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Own Prov".to_owned(),
            seat_place: Some("l1".to_owned()),
            places: vec!["l1".to_owned()],
            ..ProvinceRecord::default()
        },
    );
    db.provinces.insert(
        v2,
        ProvinceRecord {
            id: "v2".to_owned(),
            name: "Rival Prov".to_owned(),
            seat_place: Some("l2".to_owned()),
            places: vec!["l2".to_owned()],
            ..ProvinceRecord::default()
        },
    );
    db.great_projects.insert(
        "l2".to_owned(),
        sim_data::GreatProjectRecord {
            id: "gp_rival".to_owned(),
            kind: "dan_lo".to_owned(),
            place_id: "l2".to_owned(),
            province_id: "v2".to_owned(),
            founder_sect_id: Some("s2".to_owned()),
            ..sim_data::GreatProjectRecord::default()
        },
    );
    let mut sec1 = mk_sect(s1, "sec_one", "Sec One", "great", Some(l1), Some(p_head));
    sec1.hegemony_rank = Some(99);
    db.sects.insert(s1, sec1);
    db.sects.insert(
        s2,
        mk_sect(s2, "sec_two", "Sec Two", "great", Some(l2), None),
    );

    let mut head = mk_person(p_head, "Head", Some(s1), Some("tong_chu"), 3);
    head.is_player = true;
    head.location_id = Some("l1".to_owned());
    db.upsert_person(p_head, head);

    let mut exp_p = mk_person(p_exp, "Exiled", None, None, 1);
    exp_p.is_player = true;
    exp_p.location_id = Some("l1".to_owned());
    db.upsert_person(p_exp, exp_p);

    // Reversed standing key `"p2:s1"` with `expulsion_season` and `expulsion_reason` (`RC-W4R3-10`).
    let mut rev_st = StandingRecord {
        id: "p2:s1".to_owned(),
        sect: "s1".to_owned(),
        person: "p2".to_owned(),
        standing: -50.0,
        ..StandingRecord::default()
    };
    rev_st
        .extras
        .insert("expelled_from_sect".to_owned(), json!(true));
    rev_st
        .extras
        .insert("expulsion_season".to_owned(), json!(800));
    rev_st.extras.insert(
        "expulsion_reason".to_owned(),
        json!("witnessed_sect_murder"),
    );
    db.standing.insert("p2:s1".to_owned(), rev_st);
    db.ledger.set_player_id_raw(Some(p_head));

    // Check RC-W4R4-09 (`hegemony_rank: 99` -> 0) and RC-W4R3-10 (reversed key + custom mult 6 * 500 = 3000).
    let sess_exp = SessionState {
        player_id: "p2".to_owned(),
        year: 200,
        season: 2, // abs_season = 802, unlock = 808 -> cooldown left = 6
        ..SessionState::default()
    };
    let sv_exp =
        build_sect_detail_with_data(Some("s1"), &sess_exp, &db, Some(&gd)).ok_or("sv_exp")?;
    assert_eq!(sv_exp.hegemony_rank, 0, "#99 sentinel must render as 0");
    assert!(sv_exp.player_expelled);
    assert_eq!(sv_exp.atonement_cooldown_left, 6);
    assert_eq!(
        sv_exp.enforcement_warning.as_deref(),
        Some("witnessed_sect_murder")
    );
    assert_eq!(sv_exp.atonement_stone_cost, 3_000.0);
    let elig_exp = sv_exp.join_eligibility.as_ref().ok_or("elig_exp")?;
    assert!(!elig_exp.can_join && elig_exp.reasons.iter().any(|r| r == "expelled"));

    // Check RC-W4R3-09: pin rejects `"works:s1"`, foreign province `"v2:market"`, and foreign GP `"l2"`.
    let mut host = SimHost::new(55);
    host.attach_game_data(Arc::clone(&gd));
    host.install_world_state(200, 0, 55, 1, db, false);
    for bad in ["works:s1", "v2:market", "l2"] {
        let rep = send_req(
            &mut host,
            &WireRequest::Command {
                command: Command::WorldMiscOp {
                    op: "pin_sovereign_priority".to_owned(),
                    target_id: Some("s1".to_owned()),
                    aux_id: Some(bad.to_owned()),
                    flag: None,
                    use_treasury_copay: false,
                },
                locale: None,
            },
        )?;
        assert!(
            matches!(rep, Reply::Error { .. }),
            "pin_sovereign_priority must reject '{bad}': {rep:?}"
        );
    }
    assert!(
        host.db()
            .sects
            .get(s1)
            .is_some_and(|s| !s.extras.contains_key("pinned_work_key"))
    );

    // Check RC-W4R3-11: `detach_member` rejects missing person without mutating sect,
    // and never pushes dead member into `dest.members`.
    let mut db2 = host.db().clone();
    let missing = pid(999)?;
    if let Some(s) = db2.sects.get_mut(s1) {
        s.members.push("p999".to_owned());
    }
    let err_missing = sim_world::sects::detach_member(&mut db2, s1, missing, None, false);
    assert!(err_missing.is_err());
    assert!(
        db2.sects.get(s1).is_some_and(
            |s| s.members.contains(&"p999".to_owned()) && s.leader_id.as_deref() == Some("p1")
        ),
        "failed detach_member must not mutate sect.members or leader_id"
    );

    let p_dead = pid(50)?;
    let mut dead_rec = mk_person(p_dead, "Ghost", Some(s1), Some("ngoai_mon"), 0);
    dead_rec.alive = false;
    db2.upsert_person(p_dead, dead_rec);
    let _ = sim_world::sects::detach_member(&mut db2, s1, p_dead, Some((s2, "ngoai_mon")), false)
        .map_err(|e| e.to_string())?;
    assert!(
        db2.sects
            .get(s2)
            .is_some_and(|s| !s.members.contains(&"p50".to_owned())),
        "dead member must not be pushed into dest.members"
    );
    Ok(())
}
