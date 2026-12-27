//! Wave 14 Lane 4B mandatory regression tests — Interaction & Succession P2/P3 suite
//! (`RC4B-P2-06`, `RC4B-P2-07`, `RC4B-P2-10`, `RC4B-P2-14`, `RC4B-P2-15`, `RC4B-P2-16`,
//! `RC4B-P2-17`, `RC4B-P3-06`, `RC4B-P3-07`, `RC4B-P3-09`).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{EventId, IdKey, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::{
    DataVal, EventRecord, FsAssetSource, GameData, InteractionVerbDef, ItemRecord, MarketRecord,
    NpcDialogueLinesDef, NpcInteractionsDef, PersonRecord, PlaceRecord, RegionRecord, SectRecord,
    TieRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::events::stories::TemplateLibrary;
use sim_story::interaction::{
    InteractMeta, VerbExecReq, call_sworn_sibling_help, exec_verb_from_data, interact_npc_with_gd,
    tick_s8_interaction,
};
use sim_story::succession::{is_eligible_heir, settle_heir_estate};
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

fn meta<'a>(abs_season: i64, locale: &'a str, param: Option<&'a str>) -> InteractMeta<'a> {
    InteractMeta {
        param,
        year: (abs_season / 4) as i32,
        season: (abs_season % 4) as u32,
        abs_season,
        locale,
    }
}

fn mk_person(
    id: &str,
    name: &str,
    is_player: bool,
    realm: i64,
    sect: Option<&str>,
    att: Option<i64>,
) -> PersonRecord {
    PersonRecord {
        id: id.to_owned(),
        name: name.to_owned(),
        alive: true,
        is_player,
        age: 26.0,
        realm_index: realm,
        sect_id: sect.map(str::to_owned),
        location_id: Some("l1".to_owned()),
        home_id: is_player.then(|| "l2".to_owned()),
        attitude: att.map(|a| json!(a)),
        met_player: (!is_player).then_some(true),
        ..PersonRecord::default()
    }
}

fn make_world() -> Res<(
    WorldDb,
    PersonId,
    PersonId,
    PersonId,
    PersonId,
    PlaceId,
    PlaceId,
)> {
    let mut db = WorldDb::new();
    let r99 = RegionId::from_u32(99).must("r99")?;
    let s1 = SectId::from_u32(1).must("s1")?;
    let (l1, l2) = (
        PlaceId::from_u32(1).must("l1")?,
        PlaceId::from_u32(2).must("l2")?,
    );
    let (p1, p2, p3, p4) = (
        PersonId::from_u32(1).must("p1")?,
        PersonId::from_u32(2).must("p2")?,
        PersonId::from_u32(3).must("p3")?,
        PersonId::from_u32(4).must("p4")?,
    );
    db.regions.insert_with_id(
        r99,
        RegionRecord {
            id: "r99".to_owned(),
            name: "Vân Hải".to_owned(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            key: "thanh_van".to_owned(),
            name: "Thanh Vân Phái".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            alignment: Some("chinh".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    for (pid, name, kind) in [
        (l1, "Thanh Vân Thành", "town"),
        (l2, "Thanh Tĩnh Động", "cave"),
    ] {
        db.upsert_place(
            pid,
            PlaceRecord {
                id: pid.to_string(),
                name: name.to_owned(),
                kind: Some(kind.to_owned()),
                region_id: Some("r99".to_owned()),
                holder: Some(json!("s1")),
                open: Some(json!(true)),
                hidden: Some(false),
                ..PlaceRecord::default()
            },
        );
    }
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: OrdMap::new(),
        },
    );
    db.upsert_person(p1, mk_person("p1", "Lâm Phàm", true, 3, Some("s1"), None));
    db.upsert_person(
        p2,
        mk_person("p2", "Tô Uyển", false, 2, Some("s1"), Some(60)),
    );
    db.upsert_person(
        p3,
        mk_person("p3", "Châu Trưởng Lão", false, 3, Some("s1"), Some(60)),
    );
    db.upsert_person(p4, mk_person("p4", "Hàn Đệ Tử", false, 1, None, Some(90)));
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 10_000.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 5_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 5_000.0);
    db.ledger.seed_balance(&Holder::Npc(p4), 2_000.0);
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
fn rc4b_p2_06_help_numeric_param_uses_loan_sub_bv() -> Res {
    let (mut db, p1, p2, _p3, _p4, _l1, _l2) = make_world()?;
    {
        let n = db.people.get_mut(p2).must("p2")?;
        n.attitude = Some(json!(10));
        n.realm_index = 3;
        n.sect_id = None;
    }
    let mut sub_map = OrdMap::new();
    sub_map.insert("loan".to_owned(), -20.0);
    let mut eff = OrdMap::new();
    eff.insert("type".to_owned(), DataVal::Str("loan_issue".to_owned()));
    let mut interactions = NpcInteractionsDef::default();
    let _ = interactions.verbs.try_intern_unique(
        "help".to_owned(),
        InteractionVerbDef {
            id: "help".to_owned(),
            name: "Help".to_owned(),
            group: "favour".to_owned(),
            sub_b_v_map: sub_map,
            accept_effects: vec![DataVal::Map(Box::new(eff))],
            ..InteractionVerbDef::default()
        },
        "test",
    );
    let dl = NpcDialogueLinesDef::default();
    let out = exec_verb_from_data(&mut VerbExecReq {
        db: &mut db,
        interactions: &interactions,
        dialogue: &dl,
        actor_id: p1,
        npc_id: p2,
        verb_id: "help",
        param: Some("50"),
        year: 1200,
        season: 0,
        abs_season: 4800,
        locale: "en",
    });
    assert!(out.ok && out.reason == "refused");
    Ok(())
}

#[test]
fn rc4b_p2_07_form_bond_su_do_sets_master_id_synchronously() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, _p2, p3, p4, _l1, _l2) = make_world()?;
    let m = meta(4800, "en", None);
    let bond = interact_npc_with_gd(&mut db, &gd, p1, p4, "disciple", &m);
    assert!(bond.ok && bond.reason.is_empty());
    assert_eq!(
        db.people.get(p4).must("p4")?.master_id.as_deref(),
        Some("p1")
    );
    let dup = interact_npc_with_gd(&mut db, &gd, p3, p4, "disciple", &m);
    assert!(!dup.ok && dup.reason == "has_living_master");
    assert!(is_eligible_heir(&db, p1, p4, None));
    Ok(())
}

#[test]
fn rc4b_p2_10_sworn_sibling_help_rejects_false_or_null_ket_nghia_pin() -> Res {
    let (mut db, p1, p2, _p3, _p4, _l1, _l2) = make_world()?;
    let tid = TieId::from_u32(1).must("tid")?;
    for bad_pin in [json!({ "ket_nghia": false }), json!({ "ket_nghia": null })] {
        db.upsert_tie(
            tid,
            TieRecord {
                id: tid.to_string(),
                a: "p1".to_owned(),
                b: "p2".to_owned(),
                pin: Some(bad_pin),
                ..TieRecord::default()
            },
        );
        let out = call_sworn_sibling_help(&mut db, p1, p2, 4800, 100.0);
        assert!(!out.ok && out.reason == "not_sworn_sibling");
    }
    db.upsert_tie(
        tid,
        TieRecord {
            id: tid.to_string(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            pin: Some(json!({ "ket_nghia": true })),
            ..TieRecord::default()
        },
    );
    assert!(call_sworn_sibling_help(&mut db, p1, p2, 4800, 100.0).ok);
    Ok(())
}

#[test]
fn rc4b_p2_14_lore_and_rumour_verbs_retrieve_unseen_and_refund_nothing_new() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, _p3, _p4, _l1, _l2) = make_world()?;
    db.people
        .get_mut(p1)
        .must("p1")?
        .traits
        .push(json!("drinker"));
    db.people
        .get_mut(p2)
        .must("p2")?
        .traits
        .push(json!("chronicler"));

    let e1 = EventId::from_u32(1).must("e1")?;
    db.upsert_event(
        e1,
        EventRecord {
            id: "e1".to_owned(),
            year: 1200,
            season: 0,
            event_type: Some("world_news".to_owned()),
            text: "Bí cảnh Vân Hải sắp khai mở".to_owned(),
            news: Some(true),
            places: vec![json!("l1")],
            people: vec![json!("p3")],
            ..EventRecord::default()
        },
    );
    let t_tie = TieId::from_u32(5).must("t5")?;
    db.upsert_tie(
        t_tie,
        TieRecord {
            id: t_tie.to_string(),
            a: "p1".to_owned(),
            b: "p3".to_owned(),
            pin: Some(json!({ "companion": true })),
            ..TieRecord::default()
        },
    );

    // 1. `news`: returns unseen event, then `"nothing_new"` refunding talk_cnt & cooldown.
    let n1 = interact_npc_with_gd(&mut db, &gd, p1, p2, "news", &meta(4800, "vi", None));
    assert!(n1.ok && n1.reason.is_empty());
    assert!(
        n1.line
            .as_ref()
            .is_some_and(|l| l.text_vi.contains("Bí cảnh Vân Hải sắp khai mở"))
    );
    let n2 = interact_npc_with_gd(&mut db, &gd, p1, p2, "news", &meta(4801, "vi", None));
    assert!(n2.ok && n2.reason == "nothing_new");
    assert!(
        db.event_store
            .get_flag("flag:p1|talk_cnt_p2_4801")
            .is_none()
    );
    assert!(
        db.event_store
            .get_flag("flag:p1|verb_cd_p2_news")
            .is_none_or(|f| f.expires_season.unwrap_or(0) <= 4801)
    );

    // 2. `ask_history`: returns unseen lore (+2), then `"nothing_new"` (0 att, no talk_cnt).
    let h1 = interact_npc_with_gd(&mut db, &gd, p1, p2, "ask_history", &meta(4801, "vi", None));
    assert!(h1.ok && h1.reason.is_empty() && h1.attitude_delta == 2);
    assert!(
        h1.line
            .as_ref()
            .is_some_and(|l| l.text_vi.contains("Bí cảnh Vân Hải sắp khai mở"))
    );
    let h2 = interact_npc_with_gd(&mut db, &gd, p1, p2, "ask_history", &meta(4804, "vi", None));
    assert!(h2.ok && h2.reason == "nothing_new" && h2.attitude_delta == 0);
    assert!(
        db.event_store
            .get_flag("flag:p1|talk_cnt_p2_4804")
            .is_none()
    );

    // 3. `about` (`describe_person`): returns target profile + unseen deed.
    let ab = interact_npc_with_gd(&mut db, &gd, p1, p2, "about", &meta(4804, "vi", Some("p3")));
    assert!(ab.ok && ab.reason.is_empty());
    assert!(ab.line.as_ref().is_some_and(|l| {
        l.text_vi.contains("Châu Trưởng Lão") && l.text_vi.contains("Bí cảnh Vân Hải sắp khai mở")
    }));

    // 4. `drink_with` (`drink_rumour`): leaks fresh unseen event into outcome.line.
    let e2 = EventId::from_u32(2).must("e2")?;
    db.upsert_event(
        e2,
        EventRecord {
            id: "e2".to_owned(),
            year: 1201,
            season: 2,
            event_type: Some("world_news".to_owned()),
            text: "Linh mạch Đông Nam dị động".to_owned(),
            news: Some(true),
            places: vec![json!("l1")],
            ..EventRecord::default()
        },
    );
    let mut leaked = false;
    for off in 0..8 {
        let dr = interact_npc_with_gd(
            &mut db,
            &gd,
            p1,
            p2,
            "drink_with",
            &meta(4806 + off * 3, "vi", None),
        );
        if dr
            .line
            .as_ref()
            .is_some_and(|l| l.text_vi.contains("Linh mạch Đông Nam dị động"))
        {
            leaked = true;
            break;
        }
    }
    assert!(leaked);
    Ok(())
}

#[test]
fn rc4b_p2_15_guide_place_skips_closed_and_keeps_global_hidden_intact() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, _p3, _p4, _l1, _l2) = make_world()?;
    let (l3, l4, l5) = (
        PlaceId::from_u32(3).must("l3")?,
        PlaceId::from_u32(4).must("l4")?,
        PlaceId::from_u32(5).must("l5")?,
    );
    db.upsert_place(
        l3,
        PlaceRecord {
            id: "l3".to_owned(),
            name: "Cấm Địa Đóng Cửa".to_owned(),
            region_id: Some("r99".to_owned()),
            open: Some(json!(false)),
            hidden: Some(false),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l4,
        PlaceRecord {
            id: "l4".to_owned(),
            name: "Ẩn Cốc Bí Mật".to_owned(),
            region_id: Some("r99".to_owned()),
            open: Some(json!(true)),
            hidden: Some(true),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l5,
        PlaceRecord {
            id: "l5".to_owned(),
            name: "Thanh Khê Cốc".to_owned(),
            region_id: Some("r99".to_owned()),
            open: Some(json!(true)),
            hidden: Some(false),
            ..PlaceRecord::default()
        },
    );
    db.people
        .get_mut(p1)
        .must("p1")?
        .extras
        .insert("revealed_places".to_owned(), json!(["l2"]));
    db.people.get_mut(p2).must("p2")?.attitude = Some(json!(90));

    let out = interact_npc_with_gd(
        &mut db,
        &gd,
        p1,
        p2,
        "help",
        &meta(4800, "en", Some("guide")),
    );
    assert!(out.ok && out.reason.is_empty());
    let rev = db
        .people
        .get(p1)
        .and_then(|p| p.extras.get("revealed_places"))
        .and_then(Value::as_array)
        .must("revealed_places")?;
    assert!(!rev.iter().any(|v| v.as_str() == Some("l3")));
    assert!(!rev.iter().any(|v| v.as_str() == Some("l4")));
    assert!(rev.iter().any(|v| v.as_str() == Some("l5")));
    assert!(
        db.event_store
            .get_flag("flag:p1|discovered_place_l5")
            .is_some()
    );
    assert!(
        db.event_store
            .get_flag("flag:p1|discovered_place_l4")
            .is_none()
    );
    assert_eq!(db.places.get(l4).must("l4")?.hidden, Some(true));
    Ok(())
}

#[test]
fn rc4b_p2_16_f7_trait_conflict_applies_before_calming_verb_effects() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, _p3, _p4, _l1, _l2) = make_world()?;
    {
        let a = db.people.get_mut(p1).must("p1")?;
        a.traits = vec![json!("buddhist_path"), json!("cruel"), json!("callous")];
        a.tam_ma = 0.0;
        a.heart_demon_used = Some(json!(0.0));
    }
    db.people.get_mut(p2).must("p2")?.attitude = Some(json!(80));
    let out = interact_npc_with_gd(&mut db, &gd, p1, p2, "exhort", &meta(4800, "en", None));
    assert!(out.ok && out.reason.is_empty());
    let p1_after = db.people.get(p1).must("p1")?;
    let hd_used = p1_after
        .heart_demon_used
        .as_ref()
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    assert!(hd_used >= 2.0);
    let expected = (hd_used - 3.0).max(0.0);
    assert!((p1_after.tam_ma - expected).abs() < 1e-6);
    Ok(())
}

#[test]
fn rc4b_p2_17_yearly_attitude_drift_runs_on_spring_toward_opinion() -> Res {
    let _gd = load_gd()?;
    let (mut db, p1, p2, p3, p4, _l1, _l2) = make_world()?;
    db.people.get_mut(p1).must("p1")?.traits = vec![json!("brave")];
    db.people.get_mut(p2).must("p2")?.traits = vec![json!("brave")];
    db.people.get_mut(p2).must("p2")?.attitude = Some(json!(50));
    db.people.get_mut(p3).must("p3")?.sect_id = None;
    db.people.get_mut(p3).must("p3")?.traits = vec![json!("cautious")];
    db.people.get_mut(p3).must("p3")?.attitude = Some(json!(-30));
    db.people.get_mut(p4).must("p4")?.met_player = Some(false);
    db.people.get_mut(p4).must("p4")?.attitude = Some(json!(50));

    let mut summer = TickCtx {
        year: 1200,
        season: 1,
        abs_season: 4801,
        seed: 1,
        player_id: Some(p1),
        observer_only: false,
        news: Vec::new(),
    };
    let _ = tick_s8_interaction(&mut db, &mut summer);
    assert_eq!(db.people.get(p2).must("p2")?.attitude, Some(json!(50)));
    assert_eq!(db.people.get(p3).must("p3")?.attitude, Some(json!(-30)));

    let mut spring = TickCtx {
        year: 1201,
        season: 0,
        abs_season: 4804,
        seed: 1,
        player_id: Some(p1),
        observer_only: false,
        news: Vec::new(),
    };
    let _ = tick_s8_interaction(&mut db, &mut spring);
    assert_eq!(db.people.get(p2).must("p2")?.attitude, Some(json!(49)));
    assert_eq!(db.people.get(p3).must("p3")?.attitude, Some(json!(-29)));
    assert_eq!(db.people.get(p4).must("p4")?.attitude, Some(json!(50)));
    Ok(())
}

#[test]
fn rc4b_p3_06_run_threat_bold_trait_default_fail_att_and_ambush_followup() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, _p2, p3, _p4, _l1, _l2) = make_world()?;
    {
        let a = db.people.get_mut(p1).must("p1")?;
        a.realm_index = 0;
        a.power = Some(1.0);
    }
    {
        let n = db.people.get_mut(p3).must("p3")?;
        n.realm_index = 4;
        n.power = Some(50_000.0);
        // `impatient` has `"bold": 1.5` and NO `"aggressive"` tag (`RC4B-P3-06`).
        n.traits = vec![json!("impatient")];
    }
    let mut eff = OrdMap::new();
    eff.insert("type".to_owned(), DataVal::Str("run_threat".to_owned()));
    let mut interactions = NpcInteractionsDef::default();
    let _ = interactions.verbs.try_intern_unique(
        "threaten".to_owned(),
        InteractionVerbDef {
            id: "threaten".to_owned(),
            name: "Threaten".to_owned(),
            group: "conflict".to_owned(),
            accept_effects: vec![DataVal::Map(Box::new(eff))],
            ..InteractionVerbDef::default()
        },
        "test",
    );
    let mut triggered = false;
    for s in 0..8 {
        let abs_s = 4800 + s * 3;
        db.people.get_mut(p3).must("p3")?.attitude = Some(json!(20));
        db.event_store.followups.clear();
        let out = exec_verb_from_data(&mut VerbExecReq {
            db: &mut db,
            interactions: &interactions,
            dialogue: &gd.npc_dialogue_lines,
            actor_id: p1,
            npc_id: p3,
            verb_id: "threaten",
            param: None,
            year: (abs_s / 4) as i32,
            season: (abs_s % 4) as u32,
            abs_season: abs_s,
            locale: "en",
        });
        if out.ok
            && out.reason == "refused"
            && out.attitude_delta == -15
            && db
                .event_store
                .followups
                .values()
                .any(|fu| fu.event_id == "threat_ambush")
        {
            triggered = true;
            break;
        }
    }
    assert!(triggered);
    Ok(())
}

#[test]
fn rc4b_p3_07_collect_pair_ties_reads_pin_prefix_and_kind_key() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, _p3, _p4, _l1, _l2) = make_world()?;
    db.people.get_mut(p2).must("p2")?.attitude = Some(json!(90));
    db.world.w_tie_queue = Some({
        let mut qm = OrdMap::new();
        qm.insert(
            "queue".to_owned(),
            json!([{ "kind": "pin_ket_nghia", "a": "p1", "b": "p2" }]),
        );
        qm
    });
    let out = interact_npc_with_gd(&mut db, &gd, p1, p2, "dao_lu", &meta(4800, "en", None));
    assert!(!out.ok && out.reason == "sworn_exclusion");
    Ok(())
}

#[test]
fn rc4b_p3_09_estate_reserves_numeric_string_and_non_numeric_herb_plots() -> Res {
    let (mut db, p1, _p2, _p3, p4, _l1, l2) = make_world()?;
    db.places.get_mut(l2).must("l2")?.qi =
        Some(json!({ "abode": { "grade": 3, "owner": "p1", "state": "active" } }));
    db.people.get_mut(p1).must("p1")?.abode_grade = Some(3);
    db.people.get_mut(p1).must("p1")?.home_id = Some("l2".to_owned());
    db.people.get_mut(p4).must("p4")?.abode_grade = Some(0);
    db.people.get_mut(p4).must("p4")?.parent_id = Some("p1".to_owned());
    for plot_val in [json!("0"), json!("west_bed")] {
        let iid = ItemId::from_raw(db.alloc_id("items")).must("existing")?;
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some("p4".to_owned()),
                kind: Some("herb".to_owned()),
                plot: Some(plot_val),
                ..ItemRecord::default()
            },
        );
    }
    let mut old_herbs = Vec::new();
    for i in 0..3 {
        let iid = ItemId::from_raw(db.alloc_id("items")).must("oh")?;
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some("p1".to_owned()),
                kind: Some("herb".to_owned()),
                plot: Some(json!(i)),
                ..ItemRecord::default()
            },
        );
        old_herbs.push(iid);
    }
    let _ = settle_heir_estate(&mut db, p1, p4);
    let inherited: Vec<i64> = old_herbs
        .iter()
        .filter_map(|&id| {
            let it = db.items.get(id)?;
            (it.owner_id.as_deref() == Some("p4")).then(|| it.plot.as_ref()?.as_i64())?
        })
        .collect();
    let lost_cnt = old_herbs
        .iter()
        .filter(|&&id| db.items.get(id).and_then(|it| it.lost) == Some(true))
        .count();
    assert_eq!(inherited, vec![2]);
    assert_eq!(lost_cnt, 2);
    assert!(db.audit().is_ok());
    Ok(())
}
