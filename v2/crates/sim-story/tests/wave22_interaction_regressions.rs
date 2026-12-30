//! Wave 22 Lane `w22-r6-story-interaction` mandatory P1 regression suite
//! (`P1-ST25`, `P1-ST26`, `P1-ST27`, `P1-ST28`, `P1-ST29`, `P1-ST30`).

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_core::{EventId, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::{
    EventRecord, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, RegionRecord,
    SectRecord, TieRecord,
};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_story::events::stories::TemplateLibrary;
use sim_story::interaction::{InteractMeta, interact_npc_with_gd};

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

#[cfg(test)]
fn shared_gd() -> &'static GameData {
    static GD: OnceLock<GameData> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let src = FsAssetSource::new(dir, None);
        let gd = match GameData::load(&src) {
            Ok(g) => g,
            Err(e) => panic!("load GameData failed: {e}"),
        };
        let _ = TemplateLibrary::from_game_data(&gd);
        if let Err(e) = sim_story::data_cache::load_and_install_dialogue_overlays(&src) {
            panic!("load dialogue overlays failed: {e}");
        }
        gd
    })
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
        home_id: is_player.then(|| "l1".to_owned()),
        attitude: att.map(|a| json!(a)),
        met_player: (!is_player).then_some(true),
        ..PersonRecord::default()
    }
}

fn make_world() -> Res<(WorldDb, PersonId, PersonId, PersonId, SectId)> {
    let mut db = WorldDb::new();
    let r99 = RegionId::from_u32(99).must("r99")?;
    let s1 = SectId::from_u32(1).must("s1")?;
    let (l1, l2) = (
        PlaceId::from_u32(1).must("l1")?,
        PlaceId::from_u32(2).must("l2")?,
    );
    let (p1, p2, p3) = (
        PersonId::from_u32(1).must("p1")?,
        PersonId::from_u32(2).must("p2")?,
        PersonId::from_u32(3).must("p3")?,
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
            key: "test_sect".to_owned(),
            name: "Thanh Vân Tông".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Thanh Vân Trấn".to_owned(),
            region_id: Some("r99".to_owned()),
            open: Some(json!(true)),
            hidden: Some(false),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Bạch Hạc Cốc".to_owned(),
            region_id: Some("r99".to_owned()),
            open: Some(json!(true)),
            hidden: Some(false),
            ..PlaceRecord::default()
        },
    );
    db.upsert_person(p1, mk_person("p1", "Lâm Phàm", true, 1, Some("s1"), None));
    db.upsert_person(
        p2,
        mk_person("p2", "Trần Đạo Hữu", false, 1, Some("s1"), Some(40)),
    );
    db.upsert_person(
        p3,
        mk_person("p3", "Châu Trưởng Lão", false, 2, Some("s1"), Some(20)),
    );
    db.ledger.set_player_id_raw(Some(p1));
    let seed_cause = MoneyCause::Custom("test_seed".to_owned());
    let _ = db.ledger.mint(&Holder::Player, 200.0, &seed_cause);
    let _ = db.ledger.mint(&Holder::Npc(p2), 500.0, &seed_cause);
    let _ = db.ledger.mint(&Holder::Npc(p3), 500.0, &seed_cause);
    Ok((db, p1, p2, p3, s1))
}

#[test]
fn p1_st25_f7_no_standing_pen_and_nothing_new_skips_tam_ma() -> Res {
    let gd = shared_gd();
    let (mut db, p1, p2, _p3, s1) = make_world()?;
    let _ = sim_world::sects::members::change_standing(&mut db, s1, p1, 50.0, 0.0);
    {
        let a = db.people.get_mut(p1).must("p1")?;
        a.traits = vec![json!("reclusive"), json!("lazy")];
        a.tam_ma = 0.0;
        a.heart_demon_used = Some(json!(0.0));
    }
    db.people
        .get_mut(p2)
        .must("p2")?
        .traits
        .push(json!("chronicler"));

    let skey = sim_world::sects::members::standing_key(s1, p1);
    let st_before = db.standing.get(&skey).map_or(0.0, |r| r.standing);
    assert!((st_before - 50.0).abs() < 1e-6);

    // 1. Off-trait social verb (`greet`) incurs F7 `tam_ma` but ZERO sect standing penalty.
    let g_out = interact_npc_with_gd(&mut db, gd, p1, p2, "greet", &meta(4800, "en", None));
    assert!(g_out.ok && g_out.reason.is_empty());
    let st_after_greet = db.standing.get(&skey).map_or(0.0, |r| r.standing);
    assert!(
        (st_after_greet - 50.0).abs() < 1e-6,
        "F7 must not deduct sect standing on social verbs: before={st_before}, after={st_after_greet}"
    );
    let tm_after_greet = db.people.get(p1).must("p1")?.tam_ma;
    let hd_after_greet = db
        .people
        .get(p1)
        .must("p1")?
        .heart_demon_used
        .as_ref()
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    assert!(
        tm_after_greet > 0.0 && hd_after_greet > 0.0,
        "expected genuine F7 tam_ma on accepted off-trait greet"
    );

    // 2. Repeating `news` and `ask_history` when `nothing_new` must NOT farm `tam_ma` or touch standing.
    for _ in 0..4 {
        let n_out = interact_npc_with_gd(&mut db, gd, p1, p2, "news", &meta(4800, "en", None));
        assert!(n_out.ok && n_out.reason == "nothing_new");
        let h_out =
            interact_npc_with_gd(&mut db, gd, p1, p2, "ask_history", &meta(4800, "en", None));
        assert!(h_out.ok && h_out.reason == "nothing_new");
    }
    let p1_after = db.people.get(p1).must("p1")?;
    let hd_after_spam = p1_after
        .heart_demon_used
        .as_ref()
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    assert!(
        (p1_after.tam_ma - tm_after_greet).abs() < 1e-6
            && (hd_after_spam - hd_after_greet).abs() < 1e-6,
        "nothing_new must not add F7 tam_ma: before={tm_after_greet}, after={}",
        p1_after.tam_ma
    );
    let st_final = db.standing.get(&skey).map_or(0.0, |r| r.standing);
    assert!((st_final - 50.0).abs() < 1e-6);
    Ok(())
}

#[test]
fn p1_st26_repay_precond_matches_param_and_loan_prefix() -> Res {
    let gd = shared_gd();
    let (mut db, p1, p2, _p3, _s1) = make_world()?;
    // Give player exactly 20 stones (cannot afford loan_1 = 500, CAN afford loan_2 = 10 and favour = 20).
    let cur = db.ledger.balance(&Holder::Player);
    let _ = db.ledger.burn(
        &Holder::Player,
        cur - 20.0,
        &sim_state::MoneyCause::Custom("test".to_owned()),
    );
    db.people.get_mut(p2).must("p2")?.realm_index = 0; // favour_repay_cost = 3

    let mut loans = OrdMap::new();
    loans.insert("next_id".to_owned(), json!(3));
    loans.insert(
        "items".to_owned(),
        json!([
            {
                "id": "loan_1",
                "debtor_id": "p1",
                "borrower_id": "p1",
                "lender_id": "p2",
                "amount": 500.0,
                "taken_season": 4796,
                "due_season": 4804,
                "status": "open"
            },
            {
                "id": "loan_2",
                "debtor_id": "p1",
                "borrower_id": "p1",
                "lender_id": "p2",
                "amount": 10.0,
                "taken_season": 4796,
                "due_season": 4804,
                "status": "open"
            }
        ]),
    );
    db.world.extras.insert("w_loans".to_owned(), loans);

    let tid = TieId::from_u32(1).must("t1")?;
    db.upsert_tie(
        tid,
        TieRecord {
            id: tid.to_string(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            pin: Some(json!({ "ket_nghia": true, "favour": "p1" })),
            favour: Some(json!("p1")),
            debt: Some(json!({ "debtor": "p1", "creditor": "p2", "s": 3000, "set": 4800 })),
            ..TieRecord::default()
        },
    );

    // 1. Free tie debt succeeds via `"debt"` even while `loan_1` (500 LT) is unaffordable.
    let d1 = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "repay",
        &meta(4800, "en", Some("debt")),
    );
    assert!(
        d1.ok && d1.reason.is_empty(),
        "repay(debt) failed: {}",
        d1.reason
    );
    assert!(d1.stones_moved.abs() < 1e-6);
    assert!(db.ties.get(tid).and_then(|t| t.debt.as_ref()).is_none());

    // 2. Re-seed tie debt and verify `"tie_debt"` alias works too.
    db.ties.get_mut(tid).must("t1")?.debt =
        Some(json!({ "debtor": "p1", "creditor": "p2", "s": 3000, "set": 4800 }));
    let d2 = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "repay",
        &meta(4800, "en", Some("tie_debt")),
    );
    assert!(
        d2.ok && d2.reason.is_empty(),
        "repay(tie_debt) failed: {}",
        d2.reason
    );
    assert!(db.ties.get(tid).and_then(|t| t.debt.as_ref()).is_none());

    // 3. Affordable `"favour"` succeeds despite unaffordable `loan_1`.
    let fav = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "repay",
        &meta(4800, "en", Some("favour")),
    );
    assert!(
        fav.ok && fav.reason.is_empty(),
        "repay(favour) failed: {}",
        fav.reason
    );
    assert!(fav.stones_moved >= 1.0);
    assert!(db.ties.get(tid).and_then(|t| t.favour.as_ref()).is_none());

    // 4. `"loan:loan_2"` strips `"loan:"` prefix in BOTH precond and apply, repaying `loan_2` only.
    let l2_out = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "repay",
        &meta(4800, "en", Some("loan:loan_2")),
    );
    assert!(
        l2_out.ok && l2_out.reason.is_empty(),
        "repay(loan:loan_2) failed: {}",
        l2_out.reason
    );
    assert!((l2_out.stones_moved - 10.0).abs() < 1e-6);
    let items = db
        .world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
        .must("w_loans.items")?;
    assert_eq!(items[0].get("status").and_then(Value::as_str), Some("open"));
    assert_eq!(
        items[1].get("status").and_then(Value::as_str),
        Some("repaid")
    );

    // 5. Unaffordable specific loan `"loan_1"` and missing `"loan:nope"` fail cleanly.
    let l1_fail = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "repay",
        &meta(4800, "en", Some("loan_1")),
    );
    assert!(!l1_fail.ok && l1_fail.reason == "insufficient_stones");
    let nope = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "repay",
        &meta(4800, "en", Some("loan:nope")),
    );
    assert!(!nope.ok && nope.reason == "no_open_obligation");

    // 6. Reverse mismatch: affordable loan_3 (5 LT) exists, but unaffordable high-realm favour (50 LT)
    //    must be rejected at prevalidation with zero mutation.
    db.people.get_mut(p2).must("p2")?.realm_index = 2; // stipend 50
    db.ties.get_mut(tid).must("t1")?.favour = Some(json!("p1"));
    db.world
        .extras
        .get_mut("w_loans")
        .and_then(|m| m.get_mut("items"))
        .and_then(Value::as_array_mut)
        .must("items_mut")?
        .insert(
            0,
            json!({
                "id": "loan_3",
                "debtor_id": "p1",
                "borrower_id": "p1",
                "lender_id": "p2",
                "amount": 5.0,
                "taken_season": 4796,
                "due_season": 4804,
                "status": "open"
            }),
        );
    let bal_before = db.ledger.balance(&Holder::Player);
    let fav_fail = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "repay",
        &meta(4800, "en", Some("favour")),
    );
    assert!(!fav_fail.ok && fav_fail.reason == "insufficient_stones");
    assert!((db.ledger.balance(&Holder::Player) - bal_before).abs() < 1e-6);
    Ok(())
}

#[test]
fn p1_st27_guide_never_leaks_hidden_and_awards_fallback_buff() -> Res {
    let gd = shared_gd();
    let (mut db, p1, p2, _p3, _s1) = make_world()?;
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
            name: "Bí Cảnh Ẩn Cốc".to_owned(),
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
            name: "Linh Khê Thôn".to_owned(),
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

    // 1. First `help("guide")` reveals the visible open place `l5` (not closed `l3`, not hidden `l4`).
    let g1 = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "help",
        &meta(4800, "en", Some("guide")),
    );
    assert!(g1.ok && g1.reason.is_empty());
    let rev1 = db
        .people
        .get(p1)
        .and_then(|p| p.extras.get("revealed_places"))
        .and_then(Value::as_array)
        .must("revealed_places")?;
    assert!(rev1.iter().any(|v| v.as_str() == Some("l5")));
    assert!(!rev1.iter().any(|v| v.as_str() == Some("l3")));
    assert!(!rev1.iter().any(|v| v.as_str() == Some("l4")));

    // 2. Now all non-hidden open places (`l2`, `l5`) are revealed; `call_favour("debt:guide")`
    //    must NOT reveal hidden secret realm `l4` and MUST award the `+10% cultivation_speed_pct` fallback buff.
    let tid = TieId::from_u32(1).must("t1")?;
    db.upsert_tie(
        tid,
        TieRecord {
            id: tid.to_string(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            debt: Some(json!({ "debtor": "p2", "creditor": "p1", "s": 3000, "set": 4800 })),
            ..TieRecord::default()
        },
    );
    let cf = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "call_favour",
        &meta(4801, "en", Some("debt:guide")),
    );
    assert!(
        cf.ok && cf.reason.is_empty(),
        "call_favour failed: {}",
        cf.reason
    );
    let rev2 = db
        .people
        .get(p1)
        .and_then(|p| p.extras.get("revealed_places"))
        .and_then(Value::as_array)
        .must("revealed_places")?;
    assert!(
        !rev2.iter().any(|v| v.as_str() == Some("l4")),
        "hidden secret realm l4 must NEVER be revealed by guide"
    );
    assert!(
        db.event_store
            .get_flag("flag:p1|discovered_place_l4")
            .is_none()
    );
    assert_eq!(db.places.get(l4).must("l4")?.hidden, Some(true));
    let buffs = db
        .people
        .get(p1)
        .and_then(|p| p.interaction_buffs.as_ref())
        .and_then(Value::as_array)
        .must("interaction_buffs")?;
    assert!(
        buffs.iter().any(|b| {
            b.get("source").and_then(Value::as_str) == Some("call_favour")
                && b.get("stat").and_then(Value::as_str) == Some("cultivation_speed_pct")
                && b.get("value").and_then(Value::as_f64) == Some(10.0)
                && b.get("expires_season").and_then(Value::as_i64) == Some(4803)
        }),
        "expected +10% cultivation_speed_pct fallback buff, got: {buffs:?}"
    );
    Ok(())
}

#[test]
fn p1_st28_call_favour_uses_help_dialogue_across_locales() -> Res {
    let gd = shared_gd();
    for (idx, locale) in ["vi", "en", "zh_CN"].into_iter().enumerate() {
        let (mut db, p1, p2, _p3, _s1) = make_world()?;
        db.people.get_mut(p2).must("p2")?.interaction_flags = Some(json!({ "spared_by": true }));
        let out = interact_npc_with_gd(
            &mut db,
            gd,
            p1,
            p2,
            "call_favour",
            &meta(4800 + idx as i64, locale, Some("spared:insight")),
        );
        assert!(out.ok && out.reason.is_empty());
        let line = out.line.as_ref().must("dialogue line")?;
        assert_ne!(
            line.line_key, "composer",
            "call_favour in {locale} must resolve authored `help` dialogue, got composer fallback: {}",
            line.text
        );
        assert!(!line.text.trim().is_empty());
        if locale == "zh_CN" {
            assert!(
                line.text
                    .chars()
                    .any(|c| ('\u{4e00}'..='\u{9fff}').contains(&c)),
                "expected Chinese `help` dialogue under zh_CN, got: {}",
                line.text
            );
        }
    }
    Ok(())
}

#[test]
fn p1_st29_zh_cn_lore_and_rumour_interpolation_no_duplication() -> Res {
    let gd = shared_gd();
    let (mut db, p1, p2, p3, _s1) = make_world()?;
    // Place actor & speaker in Region 1 so `rr_r01_02` (which has a zh_CN overlay) matches.
    let r1 = RegionId::from_u32(1).must("r1")?;
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Hạo Nguyệt".to_owned(),
            ..RegionRecord::default()
        },
    );
    {
        let l1 = db
            .places
            .get_mut(PlaceId::from_u32(1).must("l1")?)
            .must("l1")?;
        l1.region_id = Some("r1".to_owned());
        l1.kind = Some("town".to_owned());
    }
    {
        let a = db.people.get_mut(p1).must("p1")?;
        a.traits.extend([json!("drinker"), json!("mortal_noble")]);
    }
    {
        let n = db.people.get_mut(p2).must("p2")?;
        n.traits.push(json!("chronicler"));
        n.attitude = Some(json!(85));
    }

    let vi_ev = "Bí cảnh Vân Hải sắp mở cửa";
    let en_ev = "Cloud Sea Secret Realm is about to open";
    let zh_ev = "云海秘境即将开启";
    let mut tp = OrdMap::new();
    tp.insert("vi".to_owned(), Value::String(vi_ev.to_owned()));
    tp.insert("en".to_owned(), Value::String(en_ev.to_owned()));
    tp.insert("zh_CN".to_owned(), Value::String(zh_ev.to_owned()));
    let e1 = EventId::from_u32(1).must("e1")?;
    db.upsert_event(
        e1,
        EventRecord {
            id: "e1".to_owned(),
            year: 1200,
            season: 0,
            event_type: Some("world_news".to_owned()),
            text: vi_ev.to_owned(),
            text_params: Some(tp),
            news: Some(true),
            places: vec![json!("l1")],
            people: vec![json!("p3")],
            ..EventRecord::default()
        },
    );

    // 1. `news` in `zh_CN`: interpolates `zh_ev` directly into `{rumour}` exactly ONCE, no VI/EN leak.
    let n1 = interact_npc_with_gd(&mut db, gd, p1, p2, "news", &meta(4800, "zh_CN", None));
    assert!(n1.ok && n1.reason.is_empty());
    let l_n1 = n1.line.as_ref().must("n1 line")?;
    assert_eq!(
        l_n1.text.matches(zh_ev).count(),
        1,
        "news zh_CN must interpolate zh_ev exactly once: {}",
        l_n1.text
    );
    assert!(
        !l_n1.text.contains(vi_ev) && !l_n1.text.contains(en_ev),
        "news zh_CN leaked VI/EN: {}",
        l_n1.text
    );
    assert_eq!(l_n1.text_en.matches(en_ev).count(), 1);
    assert_eq!(l_n1.text_vi.matches(vi_ev).count(), 1);

    // 2. Second `news` in `zh_CN`: pulls `rr_r01_01` regional rumour from `overlays.zh_cn`, interpolated once.
    let n2 = interact_npc_with_gd(&mut db, gd, p1, p2, "news", &meta(4801, "zh_CN", None));
    assert!(n2.ok && n2.reason.is_empty());
    let l_n2 = n2.line.as_ref().must("n2 line")?;
    assert!(
        l_n2.text.contains("皓月湖"),
        "expected zh_CN regional rumour rr_r01_01, got: {}",
        l_n2.text
    );
    assert_eq!(
        l_n2.text.matches("皓月湖").count(),
        1,
        "regional rumour must not duplicate: {}",
        l_n2.text
    );
    assert!(
        !l_n2.text.contains("Hạo Nguyệt") && !l_n2.text.contains("silver mirror-light"),
        "regional rumour zh_CN leaked VI/EN: {}",
        l_n2.text
    );

    // 3. `ask_history` in `zh_CN`: interpolates `zh_ev` directly into `{rumour}` once, no VI/EN leak.
    let h1 = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "ask_history",
        &meta(4802, "zh_CN", None),
    );
    assert!(h1.ok && h1.reason.is_empty());
    let l_h1 = h1.line.as_ref().must("h1 line")?;
    assert_eq!(
        l_h1.text.matches(zh_ev).count(),
        1,
        "ask_history zh_CN must interpolate zh_ev once: {}",
        l_h1.text
    );
    assert!(
        !l_h1.text.contains(vi_ev) && !l_h1.text.contains(en_ev),
        "ask_history zh_CN leaked VI/EN: {}",
        l_h1.text
    );

    // 4. `command_mortals` in `zh_CN`: calm fallback renders Chinese text once when no unseen news.
    db.people.get_mut(p1).must("p1")?.extras.insert(
        "seen_regional_rumours".to_owned(),
        json!(
            gd.npc_dialogue_lines
                .regional_rumours
                .iter()
                .map(|r| r.id.clone())
                .collect::<Vec<_>>()
        ),
    );
    let cm = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "command_mortals",
        &meta(4803, "zh_CN", None),
    );
    assert!(
        cm.ok && cm.reason.is_empty(),
        "command_mortals failed: {}",
        cm.reason
    );
    let l_cm = cm.line.as_ref().must("cm line")?;
    assert_eq!(
        l_cm.text.matches("一带暂且安稳").count(),
        1,
        "command_mortals zh_CN calm fallback must appear once without bogus rumour: {}",
        l_cm.text
    );
    assert!(!l_cm.text.contains("All remains calm") && !l_cm.text.contains("Tình hình quanh"));

    // 5. `drink_with` in `zh_CN` with a fresh unseen event: leaks `zh_ev2` once without bogus rumour.
    let zh_ev2 = "东南灵脉突现异动";
    let mut tp2 = OrdMap::new();
    tp2.insert(
        "vi".to_owned(),
        Value::String("Linh mạch Đông Nam dị động".to_owned()),
    );
    tp2.insert(
        "en".to_owned(),
        Value::String("Southeastern spirit vein stirs".to_owned()),
    );
    tp2.insert("zh_CN".to_owned(), Value::String(zh_ev2.to_owned()));
    let e2 = EventId::from_u32(2).must("e2")?;
    db.upsert_event(
        e2,
        EventRecord {
            id: "e2".to_owned(),
            year: 1201,
            season: 2,
            event_type: Some("world_news".to_owned()),
            text: "Linh mạch Đông Nam dị động".to_owned(),
            text_params: Some(tp2),
            news: Some(true),
            places: vec![json!("l1")],
            ..EventRecord::default()
        },
    );
    let mut leaked_zh = false;
    for off in 0..10 {
        db.people.get_mut(p1).must("p1")?.season_time_used = Some(0.0);
        let dr = interact_npc_with_gd(
            &mut db,
            gd,
            p1,
            p2,
            "drink_with",
            &meta(4806 + off * 3, "zh_CN", None),
        );
        assert!(dr.ok, "drink_with failed: {}", dr.reason);
        let l_dr = dr.line.as_ref().must("dr line")?;
        assert!(
            !l_dr.text.contains("返景林") && !l_dr.text.contains("皓月湖"),
            "drink_with must never leak unrelated regional_rumour: {}",
            l_dr.text
        );
        if l_dr.text.contains(zh_ev2) {
            assert_eq!(l_dr.text.matches(zh_ev2).count(), 1);
            leaked_zh = true;
            break;
        }
    }
    assert!(leaked_zh, "expected drink_with to leak zh_ev2");

    // 6. `about` in `zh_CN`: resolves Chinese target profile + Chinese deed with zero VI/EN leak.
    let tid = TieId::from_u32(9).must("t9")?;
    db.upsert_tie(
        tid,
        TieRecord {
            id: tid.to_string(),
            a: "p1".to_owned(),
            b: "p3".to_owned(),
            pin: Some(json!({ "companion": true })),
            ..TieRecord::default()
        },
    );
    db.people.get_mut(p1).must("p1")?.season_time_used = Some(0.0);
    let ab = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "about",
        &meta(4840, "zh_CN", Some(&p3.to_string())),
    );
    assert!(ab.ok && ab.reason.is_empty(), "about failed: {}", ab.reason);
    let l_ab = ab.line.as_ref().must("ab line")?;
    assert!(
        l_ab.text.contains("印象") && l_ab.text.contains(zh_ev),
        "about zh_CN must use Chinese profile and deed, got: {}",
        l_ab.text
    );
    assert!(!l_ab.text.contains("opinion") && !l_ab.text.contains("ấn tượng"));
    Ok(())
}

#[test]
fn p1_st30_trade_curio_and_gift_release_natal_and_refund_side_tree() -> Res {
    let gd = shared_gd();
    let (mut db, p1, p2, _p3, _s1) = make_world()?;
    db.people.get_mut(p2).must("p2")?.attitude = Some(json!(90));

    let i5 = ItemId::from_u32(5).must("i5")?;
    let i6 = ItemId::from_u32(6).must("i6")?;
    db.upsert_item(
        i5,
        ItemRecord {
            id: "i5".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            name: Some("Thanh Liên Kiếm".to_owned()),
            rarity: Some(3),
            grade: Some(3),
            qty: Some(1.0),
            value: Some(300.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        i6,
        ItemRecord {
            id: "i6".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            name: Some("Bích Ngọc Đỉnh".to_owned()),
            rarity: Some(2),
            grade: Some(2),
            qty: Some(1.0),
            value: Some(150.0),
            ..ItemRecord::default()
        },
    );
    {
        let a = db.people.get_mut(p1).must("p1")?;
        a.traits.push(json!("collector"));
        a.natal_item_id = Some("i5".to_owned());
        a.natal_paused = Some(false);
        a.natal_anchor_season = Some(4790);
        a.tree_points = Some(1);
        a.side_tree_ranks = Some(json!({
            "item:i5": { "n1": 2, "n2": 3 },
            "item:i6": { "n1": 4 }
        }));
    }

    // 1. Confirmed `trade_curio` on Natal Treasure `i5` releases natal refs & refunds 5 Dao Do points.
    let tc = interact_npc_with_gd(
        &mut db,
        gd,
        p1,
        p2,
        "trade_curio",
        &meta(4800, "en", Some("confirm:i5")),
    );
    assert!(
        tc.ok && tc.reason.is_empty(),
        "trade_curio failed: {}",
        tc.reason
    );
    assert_eq!(
        db.items.get(i5).and_then(|it| it.owner_id.as_deref()),
        Some("p2")
    );
    {
        let a = db.people.get(p1).must("p1")?;
        assert!(a.natal_item_id.is_none(), "natal_item_id must be cleared");
        assert!(a.natal_paused.is_none(), "natal_paused must be cleared");
        assert!(
            a.natal_anchor_season.is_none(),
            "natal_anchor_season must be cleared"
        );
        assert_eq!(a.tree_points, Some(6), "5 points from item:i5 must refund");
        assert!(
            a.side_tree_ranks
                .as_ref()
                .and_then(|m| m.get("item:i5"))
                .is_none()
        );
    }

    // 2. Whole-item `gift` of side-tree-invested `i6` refunds 4 Dao Do points & cleans side_tree_ranks.
    let gf = interact_npc_with_gd(&mut db, gd, p1, p2, "gift", &meta(4800, "en", Some("i6")));
    assert!(gf.ok && gf.reason.is_empty(), "gift failed: {}", gf.reason);
    assert_eq!(
        db.items.get(i6).and_then(|it| it.owner_id.as_deref()),
        Some("p2")
    );
    {
        let a = db.people.get(p1).must("p1")?;
        assert_eq!(a.tree_points, Some(10), "4 points from item:i6 must refund");
        assert!(
            a.side_tree_ranks
                .as_ref()
                .and_then(|m| m.get("item:i6"))
                .is_none()
        );
    }
    Ok(())
}
