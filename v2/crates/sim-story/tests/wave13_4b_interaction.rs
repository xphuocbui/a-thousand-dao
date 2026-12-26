//! Wave 13 Lane 4B mandatory regression tests — Interaction (`CS-4B-01`, `RC6-04-P0-06`,
//! `P0-09`, `P1-23..P1-28`, `P1-37`, `P1-42`, `P2-22`, `P2-24..P2-25`, `P3-09`, `P3-15`).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, MarketRecord, NpcDialogueLinesDef, PersonRecord,
    PlaceRecord, RegionRecord, SectRecord, TieRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::events::stories::TemplateLibrary;
use sim_story::interaction::dialogue_voice::{
    BilingualLineInput, select_dialogue_line_bilingual, select_greeting_line_ex,
};
use sim_story::interaction::{
    InteractMeta, co_reside_dao_lu, interact_npc_with_gd, separate_dao_lu, tick_s8_interaction,
};
use sim_world::tick_ctx::TickCtx;

type Res<T = ()> = Result<T, Box<dyn std::error::Error>>;

trait MustExt<T> {
    fn must(self, msg: &str) -> Res<T>;
}

impl<T> MustExt<T> for Option<T> {
    fn must(self, msg: &str) -> Res<T> {
        self.ok_or_else(|| msg.into())
    }
}

impl<T, E: std::error::Error + 'static> MustExt<T> for Result<T, E> {
    fn must(self, _msg: &str) -> Res<T> {
        self.map_err(Into::into)
    }
}

fn load_gd() -> Res<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = GameData::load(&FsAssetSource::new(dir, None)).must("load GameData")?;
    let _ = TemplateLibrary::from_game_data(&gd);
    Ok(gd)
}

fn make_interaction_world() -> Res<(
    WorldDb,
    PersonId,
    PersonId,
    PersonId,
    PersonId,
    PlaceId,
    PlaceId,
)> {
    let mut db = WorldDb::new();
    let r1 = RegionId::from_u32(1).must("r1")?;
    let s1 = SectId::from_u32(1).must("s1")?;
    let l1 = PlaceId::from_u32(1).must("l1")?;
    let l2 = PlaceId::from_u32(2).must("l2")?;
    let p1 = PersonId::from_u32(1).must("p1")?;
    let p2 = PersonId::from_u32(2).must("p2")?;
    let p3 = PersonId::from_u32(3).must("p3")?;
    let p4 = PersonId::from_u32(4).must("p4")?;

    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Đông Hải".to_owned(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Thanh Vân Kiếm Phái".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            alignment: Some("righteous".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Thanh Vân Thành".to_owned(),
            kind: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            holder: Some(json!("s1")),
            open: Some(json!(true)),
            hidden: Some(false),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Động Phủ Thanh Tĩnh".to_owned(),
            kind: Some("cave".to_owned()),
            region_id: Some("r1".to_owned()),
            holder: Some(json!("s1")),
            open: Some(json!(true)),
            hidden: Some(false),
            ..PlaceRecord::default()
        },
    );
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: OrdMap::new(),
        },
    );
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Lâm Phàm".to_owned(),
            gender: Some("male".to_owned()),
            alive: true,
            is_player: true,
            age: 26.0,
            realm_index: 2,
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("noi_mon".to_owned()),
            location_id: Some("l1".to_owned()),
            home_id: Some("l2".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Tô Uyển".to_owned(),
            gender: Some("female".to_owned()),
            alive: true,
            age: 25.0,
            realm_index: 2,
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("noi_mon".to_owned()),
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(50)),
            met_player: Some(true),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p3,
        PersonRecord {
            id: "p3".to_owned(),
            name: "Châu Trưởng Lão".to_owned(),
            gender: Some("male".to_owned()),
            alive: true,
            age: 60.0,
            realm_index: 2,
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("truong_lao".to_owned()),
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(45)),
            met_player: Some(true),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p4,
        PersonRecord {
            id: "p4".to_owned(),
            name: "Hàn Tán Tu".to_owned(),
            gender: Some("male".to_owned()),
            alive: true,
            age: 35.0,
            realm_index: 1,
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(20)),
            met_player: Some(true),
            ..PersonRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 10_000.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 5_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 5_000.0);
    db.ledger.seed_balance(&Holder::Npc(p4), 5_000.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 20_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 50_000.0);
    let people: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
    let sects: Vec<_> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people, &sects);
    db.world.w_clock = Some({
        let mut m = OrdMap::new();
        m.insert("year".to_owned(), json!(1200));
        m.insert("season_i".to_owned(), json!(0));
        m.insert("season".to_owned(), json!(4800));
        m
    });
    Ok((db, p1, p2, p3, p4, l1, l2))
}

#[test]
fn w13_4b_dialogue_extras_populates_speaker_sect_name() -> Res {
    let (db, p1, p2, _p3, _p4, _l1, _l2) = make_interaction_world()?;
    let speaker = db.people.get(p2).must("p2")?;

    // 1. Direct `select_dialogue_line_bilingual` with `{sect}` template.
    let mut dl = NpcDialogueLinesDef::default();
    let mut tones = OrdMap::new();
    for band in [
        "hostile", "cold", "neutral", "warm", "friendly", "close", "default",
    ] {
        tones.insert(
            band.to_owned(),
            vec!["Chào {other}, bổn tọa thuộc {sect}.".to_owned()],
        );
    }
    let mut results = OrdMap::new();
    results.insert("ok".to_owned(), tones);
    dl.lines.insert("greet".to_owned(), results);

    let line = select_dialogue_line_bilingual(&BilingualLineInput {
        db: &db,
        dl: &dl,
        speaker,
        listener_id: Some(p1),
        listener_name: "Lâm Phàm",
        listener_realm: 2,
        verb: "greet",
        result: "ok",
        attitude: 50,
        bond_ties: &[],
        target_cast_key: "",
        param_text: "",
        seed_key: "cs4b01",
        locale: "vi",
    });
    assert!(
        line.text_vi.contains("Thanh Vân Kiếm Phái"),
        "bilingual dialogue must populate speaker_sect_name, got: {}",
        line.text_vi
    );

    // 2. `select_greeting_line_ex` with real GameData loaded.
    let _gd = load_gd()?;
    let mut sp_late = speaker.clone();
    sp_late.late_dao_lu = Some(json!("p999"));
    let greet = select_greeting_line_ex(&db, "p2", &sp_late, "Lâm Phàm", 2, 50, "vi");
    assert!(!greet.text_vi.is_empty());
    assert!(
        !greet.text_vi.contains("p999"),
        "unresolved PersonId in late_dao_lu must never leak raw p999 (`RC6-04-P3-09`)"
    );
    Ok(())
}

#[test]
fn w13_4b_npc_to_npc_overdue_loan_preserves_player_attitude() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, p3, p4, _l1, _l2) = make_interaction_world()?;
    db.people.get_mut(p3).must("p3")?.attitude = Some(json!(85));
    let meta = InteractMeta {
        param: Some("50"),
        year: 1200,
        season: 0,
        abs_season: 4800,
        locale: "en",
    };

    // Player `p1` borrows from `p3`; NPC `p4` ALSO borrows from `p3`.
    let l_p1 = interact_npc_with_gd(&mut db, &gd, p1, p3, "help", &meta);
    assert!(l_p1.ok, "p1 borrow failed: {}", l_p1.reason);
    let l_p4 = interact_npc_with_gd(&mut db, &gd, p4, p3, "help", &meta);
    assert!(l_p4.ok, "p4 borrow failed: {}", l_p4.reason);

    // Make ONLY `p4`'s loan overdue (keep `p1`'s loan NOT yet due!).
    if let Some(arr) = db
        .world
        .extras
        .get_mut("w_loans")
        .and_then(|m| m.get_mut("items"))
        .and_then(Value::as_array_mut)
    {
        for loan in arr {
            if loan.get("debtor_id").and_then(Value::as_str) == Some("p4") {
                loan.as_object_mut()
                    .must("obj")?
                    .insert("due_season".to_owned(), json!(4800));
            } else if loan.get("debtor_id").and_then(Value::as_str) == Some("p1") {
                loan.as_object_mut()
                    .must("obj")?
                    .insert("due_season".to_owned(), json!(4820));
            }
        }
    }
    let att_before = db
        .people
        .get(p3)
        .and_then(|p| p.attitude.as_ref())
        .and_then(Value::as_i64)
        .unwrap_or(0);

    let mut ctx = TickCtx {
        year: 1200,
        season: 1,
        abs_season: 4801,
        seed: 7,
        player_id: Some(p1),
        observer_only: false,
        news: Vec::new(),
    };
    let _s8 = tick_s8_interaction(&mut db, &mut ctx);
    let p4_loan_status = db
        .world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
        .and_then(|arr| {
            arr.iter()
                .find(|l| l.get("debtor_id").and_then(Value::as_str) == Some("p4"))
        })
        .and_then(|l| l.get("status"))
        .and_then(Value::as_str);
    assert_eq!(p4_loan_status, Some("overdue"));

    let att_after = db
        .people
        .get(p3)
        .and_then(|p| p.attitude.as_ref())
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert_eq!(
        att_after, att_before,
        "NPC-to-NPC overdue loan must NOT reduce lender's player-facing attitude"
    );
    let p3_flags = db
        .people
        .get(p3)
        .and_then(|p| p.interaction_flags.as_ref())
        .and_then(Value::as_object);
    assert!(
        p3_flags.is_none_or(|f| !f.contains_key("owes_loan_overdue")),
        "NPC-to-NPC overdue must NOT stamp player-facing owes_loan_overdue flag on lender"
    );

    // Repaying NPC `p4`'s loan must NOT clear player `p1`'s `owes_loan` flag on `p3`!
    let rep_p4 = interact_npc_with_gd(
        &mut db,
        &gd,
        p4,
        p3,
        "repay",
        &InteractMeta {
            param: None,
            year: 1200,
            season: 1,
            abs_season: 4801,
            locale: "en",
        },
    );
    assert!(rep_p4.ok, "p4 repay failed: {}", rep_p4.reason);
    assert!(
        db.people
            .get(p3)
            .and_then(|p| p.interaction_flags.as_ref())
            .and_then(|f| f.get("owes_loan"))
            .is_some(),
        "repaying p4 loan must preserve player p1's owes_loan flag"
    );

    // Also verify `RC6-04-P3-15`: deceased loan write-off does NOT enqueue misleading `"repay"` op.
    let _ = interact_npc_with_gd(&mut db, &gd, p2, p3, "help", &meta);
    db.world.w_tie_queue = None;
    let mut dead_p2 = db.people.get(p2).must("p2")?.clone();
    dead_p2.alive = false;
    db.upsert_person(p2, dead_p2);
    ctx.abs_season = 4802;
    let _ = tick_s8_interaction(&mut db, &mut ctx);
    let has_repay_op = db
        .world
        .w_tie_queue
        .as_ref()
        .and_then(|m| m.get("ops"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter()
                .any(|o| o.get("op").and_then(Value::as_str) == Some("repay"))
        });
    assert!(
        !has_repay_op,
        "deceased loan write-off must not enqueue misleading repay op"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_co_reside_syncs_home_id_and_co_residing_with() -> Res {
    let (mut db, p1, p2, _p3, _p4, l1, l2) = make_interaction_world()?;
    db.people.get_mut(p1).must("p1")?.spouse_id = Some("p2".to_owned());
    db.people.get_mut(p2).must("p2")?.spouse_id = Some("p1".to_owned());

    // Actor is currently at `l1` with `home_id = l2`; `co_reside_dao_lu` targets `actor.home_id` (`l2`).
    let co = co_reside_dao_lu(&mut db, p1, p2, 1200, 4800);
    assert!(co.ok, "co_reside_dao_lu failed: {}", co.reason);
    let sp = db.people.get(p2).must("p2")?;
    assert_eq!(sp.location_id.as_deref(), Some("l2"));
    assert_eq!(sp.home_id.as_deref(), Some("l2"));
    assert_eq!(
        sp.extras.get("co_residing_with").and_then(Value::as_str),
        Some("p1")
    );
    assert_eq!(
        sp.extras.get("co_residing").and_then(Value::as_bool),
        Some(true)
    );
    assert!(db.by_place(l2).contains(&p2));
    assert!(!db.by_place(l1).contains(&p2));

    let sep = separate_dao_lu(&mut db, p1, p2);
    assert!(sep.ok, "separate_dao_lu failed: {}", sep.reason);
    let sp2 = db.people.get(p2).must("p2")?;
    assert!(sp2.home_id.is_none());
    assert!(!sp2.extras.contains_key("co_residing_with"));
    assert!(!sp2.extras.contains_key("co_residing"));
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_timed_verbs_enforce_season_time_used() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, p3, p4, _l1, _l2) = make_interaction_world()?;
    // `teach` is actor asking a higher-realm NPC for instruction (`0.25` season time each).
    db.people.get_mut(p1).must("p1")?.realm_index = 1;
    let mid = ItemId::from_raw(db.alloc_id("items")).must("mid")?;
    db.upsert_item(
        mid,
        ItemRecord {
            id: mid.to_string(),
            owner_id: Some("p1".to_owned()),
            kind: Some("cong_phap".to_owned()),
            name: Some("Thanh Vân Quyết".to_owned()),
            tier: Some(1),
            ..ItemRecord::default()
        },
    );
    for pid in [p2, p3, p4] {
        if let Some(n) = db.people.get_mut(pid) {
            n.realm_index = 3;
            n.attitude = Some(json!(85));
        }
    }
    let p5 = PersonId::from_u32(5).must("p5")?;
    db.upsert_person(
        p5,
        PersonRecord {
            id: "p5".to_owned(),
            name: "Đệ Tử Năm".to_owned(),
            alive: true,
            age: 40.0,
            realm_index: 3,
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(85)),
            met_player: Some(true),
            ..PersonRecord::default()
        },
    );
    let meta = InteractMeta {
        param: None,
        year: 1200,
        season: 0,
        abs_season: 4800,
        locale: "en",
    };

    // 4x `teach` (0.25 season time each) consumes 1.0 full season time.
    for target in [p2, p3, p4, p5] {
        let out = interact_npc_with_gd(&mut db, &gd, p1, target, "teach", &meta);
        assert!(out.ok, "teach to {target} failed: {}", out.reason);
    }
    let used = db
        .people
        .get(p1)
        .and_then(|p| p.season_time_used)
        .unwrap_or(0.0);
    assert!(
        (used - 1.0).abs() < 1e-5,
        "4x teach(0.25) must sum to 1.0 season_time_used, got {used}"
    );
    // 5th timed verb (`spar`) must refuse with `"insufficient_focus_time"`.
    let fifth = interact_npc_with_gd(&mut db, &gd, p1, p2, "spar", &meta);
    assert!(
        !fifth.ok && fifth.reason == "insufficient_focus_time",
        "5th timed verb must refuse insufficient_focus_time, got: {fifth:?}"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_romance_open_sect_leader_and_dual_cult_spouse_gate() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, p3, _p4, _l1, _l2) = make_interaction_world()?;
    // 1. Elderly player `tong_chu` in an open sect (`s1`) CAN romance eligible `p2`.
    if let Some(p) = db.people.get_mut(p1) {
        p.sect_rank = Some("tong_chu".to_owned());
        p.aged_old = true;
        p.age = 220.0;
        p.traits.push(json!("comely"));
        p.traits.push(json!("dual_cultivator"));
    }
    db.people.get_mut(p2).must("p2")?.attitude = Some(json!(85));
    let meta = InteractMeta {
        param: None,
        year: 1200,
        season: 0,
        abs_season: 4800,
        locale: "en",
    };
    let charm_open = interact_npc_with_gd(&mut db, &gd, p1, p2, "charm", &meta);
    assert!(
        charm_open.ok,
        "elderly tong_chu player in open sect must be able to romance: {}",
        charm_open.reason
    );

    // 2. Once married to `p3`, non-spouse `p2` is rejected with `"already_has_dao_lu"` on both `charm` and `propose_dual_cultivation`.
    db.people.get_mut(p1).must("p1")?.spouse_id = Some("p3".to_owned());
    db.people.get_mut(p3).must("p3")?.spouse_id = Some("p1".to_owned());
    let next_meta = InteractMeta {
        param: None,
        year: 1201,
        season: 1,
        abs_season: 4805,
        locale: "en",
    };
    let charm_married = interact_npc_with_gd(&mut db, &gd, p1, p2, "charm", &next_meta);
    assert!(
        !charm_married.ok && charm_married.reason == "already_has_dao_lu",
        "married player charming non-spouse must refuse already_has_dao_lu, got: {charm_married:?}"
    );
    let dual_married =
        interact_npc_with_gd(&mut db, &gd, p1, p2, "propose_dual_cultivation", &next_meta);
    assert!(
        !dual_married.ok && dual_married.reason == "already_has_dao_lu",
        "married player dual-cultivating non-spouse must refuse already_has_dao_lu, got: {dual_married:?}"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_favour_repay_and_cancel_loan_followups() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, p3, _p4, _l1, _l2) = make_interaction_world()?;
    db.people.get_mut(p3).must("p3")?.attitude = Some(json!(85));
    // 1. Sworn sibling tie with `pin["favour"] == "p1"` is repayable via `repay`.
    let tid = TieId::from_u32(1).must("tid")?;
    db.upsert_tie(
        tid,
        TieRecord {
            id: tid.to_string(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            pin: Some(json!({ "ket_nghia": true, "favour": "p1" })),
            ..TieRecord::default()
        },
    );
    let rep_fav = interact_npc_with_gd(
        &mut db,
        &gd,
        p1,
        p2,
        "repay",
        &InteractMeta {
            param: None,
            year: 1200,
            season: 0,
            abs_season: 4800,
            locale: "en",
        },
    );
    assert!(
        rep_fav.ok,
        "repaying pin[favour]==p1 must succeed: {}",
        rep_fav.reason
    );
    assert!(
        db.ties
            .get(tid)
            .and_then(|t| t.pin.as_ref())
            .and_then(|p| p.get("favour"))
            .is_none(),
        "favour pin must be cleared upon repayment"
    );

    // 2. Loan repayment cancels queued `loan_collection` followups for that loan.
    let borrow = interact_npc_with_gd(
        &mut db,
        &gd,
        p1,
        p3,
        "help",
        &InteractMeta {
            param: Some("60"),
            year: 1200,
            season: 0,
            abs_season: 4800,
            locale: "en",
        },
    );
    assert!(borrow.ok, "borrow failed: {}", borrow.reason);
    let loan_id = db
        .world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
        .and_then(|a| a.first())
        .and_then(|l| l.get("id"))
        .and_then(Value::as_str)
        .must("loan_id")?
        .to_owned();
    db.event_store.followups.insert(
        "fu_loan_1".to_owned(),
        sim_data::EventFollowupRecord {
            id: "fu_loan_1".to_owned(),
            event_id: "loan_collection".to_owned(),
            root_id: "p1".to_owned(),
            due_season: 4810,
            scopes: json!({ "loan_id": loan_id, "other": "p3" }),
            ..sim_data::EventFollowupRecord::default()
        },
    );
    let rep_loan = interact_npc_with_gd(
        &mut db,
        &gd,
        p1,
        p3,
        "repay",
        &InteractMeta {
            param: None,
            year: 1200,
            season: 1,
            abs_season: 4801,
            locale: "en",
        },
    );
    assert!(rep_loan.ok, "loan repay failed: {}", rep_loan.reason);
    assert!(
        !db.event_store.followups.contains_key("fu_loan_1"),
        "loan_collection followup must be cancelled/removed on repayment"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}
