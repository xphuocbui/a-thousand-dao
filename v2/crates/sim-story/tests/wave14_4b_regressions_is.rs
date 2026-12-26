//! Wave 14 Lane 4B mandatory regression tests — Interaction & Succession P0/P1 suite
//! (`RC4B-P0-02`, `RC4B-P1-08`, `RC4B-P1-11`, `RC4B-P1-12`, `RC4B-P1-14`, `RC4B-P1-15`,
//! plus `RC4B-P2-01`, `RC4B-P3-01`).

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
    BilingualLineInput, select_dialogue_line_bilingual, select_greeting_line,
    select_greeting_line_ex,
};
use sim_story::interaction::{
    InteractMeta, co_reside_dao_lu, interact_npc_with_gd, separate_dao_lu,
};
use sim_story::succession::{inherit_abode, settle_heir_estate};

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
    gender: &str,
    is_player: bool,
    realm: i64,
    att: Option<i64>,
) -> PersonRecord {
    PersonRecord {
        id: id.to_owned(),
        name: name.to_owned(),
        gender: Some(gender.to_owned()),
        alive: true,
        is_player,
        age: 26.0,
        realm_index: realm,
        sect_id: Some("s1".to_owned()),
        sect_rank: Some("noi_mon".to_owned()),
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
    PlaceId,
    PlaceId,
    PlaceId,
)> {
    let mut db = WorldDb::new();
    let r1 = RegionId::from_u32(1).must("r1")?;
    let s1 = SectId::from_u32(1).must("s1")?;
    let (l1, l2, l3) = (
        PlaceId::from_u32(1).must("l1")?,
        PlaceId::from_u32(2).must("l2")?,
        PlaceId::from_u32(3).must("l3")?,
    );
    let (p1, p2, p3) = (
        PersonId::from_u32(1).must("p1")?,
        PersonId::from_u32(2).must("p2")?,
        PersonId::from_u32(3).must("p3")?,
    );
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
            key: "thanh_van".to_owned(),
            name: "Thanh Vân Kiếm Phái".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            alignment: Some("chinh".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    for (pid, name, kind) in [
        (l1, "Thanh Vân Thành", "town"),
        (l2, "Động Phủ Thanh Tĩnh", "cave"),
        (l3, "Bạch Lộ Động", "cave"),
    ] {
        db.upsert_place(
            pid,
            PlaceRecord {
                id: pid.to_string(),
                name: name.to_owned(),
                kind: Some(kind.to_owned()),
                region_id: Some("r1".to_owned()),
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
    db.upsert_person(p1, mk_person("p1", "Lâm Phàm", "male", true, 2, None));
    db.upsert_person(p2, mk_person("p2", "Tô Uyển", "female", false, 2, Some(50)));
    db.upsert_person(
        p3,
        mk_person("p3", "Trương Mạnh", "male", false, 2, Some(50)),
    );
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 10_000.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 5_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 5_000.0);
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
    Ok((db, p1, p2, p3, l1, l2, l3))
}

#[test]
fn rc4b_p0_02_separate_dao_lu_blocks_stranger_and_clears_both_endpoints() -> Res {
    let (mut db, p1, p2, p3, _l1, _l2, _l3) = make_world()?;
    db.people.get_mut(p1).must("p1")?.spouse_id = Some("p2".to_owned());
    db.people.get_mut(p2).must("p2")?.spouse_id = Some("p1".to_owned());

    // RC4B-P2-01: self-call refused; unregistered PlaceId refused without mutating.
    assert!(!co_reside_dao_lu(&mut db, p1, p1, 1200, 0).ok);
    db.people.get_mut(p1).must("p1")?.home_id = Some("l999".to_owned());
    let bad = co_reside_dao_lu(&mut db, p1, p2, 1200, 0);
    assert!(!bad.ok && bad.reason == "missing_location");
    assert!(db.people.get(p2).must("p2")?.home_id.is_none());

    // Valid co_reside clears spouse.agent["travel"] and marks both hooks dirty.
    db.people.get_mut(p1).must("p1")?.home_id = Some("l2".to_owned());
    db.people.get_mut(p2).must("p2")?.agent =
        Some(json!({ "tier": 1, "travel": { "dest": "l3", "arrive_season": 4805 } }));
    let _ = db.take_hook_dirty();
    assert!(co_reside_dao_lu(&mut db, p1, p2, 1200, 0).ok);
    assert!(
        db.people
            .get(p2)
            .must("p2")?
            .agent
            .as_ref()
            .and_then(|a| a.get("travel"))
            .is_none()
    );
    let dirty_co = db.take_hook_dirty();
    assert!(dirty_co.contains(&p1) && dirty_co.contains(&p2));

    // (a) Stranger p3 must NOT evict p2 even with bare co_residing == true.
    let evict = separate_dao_lu(&mut db, p3, p2);
    assert!(!evict.ok && evict.reason == "not_dao_lu");
    let p2_intact = db.people.get(p2).must("p2")?;
    assert_eq!(p2_intact.home_id.as_deref(), Some("l2"));
    assert_eq!(
        p2_intact
            .extras
            .get("co_residing_with")
            .and_then(Value::as_str),
        Some("p1")
    );

    // (b) Self separation refused.
    assert!(!separate_dao_lu(&mut db, p1, p1).ok);

    // (c) Independent home_id preserved when distinct; both endpoints cleared + hooks dirty.
    db.people.get_mut(p2).must("p2")?.home_id = Some("l3".to_owned());
    db.people
        .get_mut(p1)
        .must("p1")?
        .extras
        .insert("co_residing_with".to_owned(), json!("p2"));
    let _ = db.take_hook_dirty();
    assert!(separate_dao_lu(&mut db, p1, p2).ok);
    assert_eq!(db.people.get(p1).must("p1")?.home_id.as_deref(), Some("l2"));
    assert_eq!(db.people.get(p2).must("p2")?.home_id.as_deref(), Some("l3"));
    assert!(
        !db.people
            .get(p1)
            .must("p1")?
            .extras
            .contains_key("co_residing_with")
    );
    assert!(
        !db.people
            .get(p2)
            .must("p2")?
            .extras
            .contains_key("co_residing_with")
    );
    let dirty_sep = db.take_hook_dirty();
    assert!(dirty_sep.contains(&p1) && dirty_sep.contains(&p2));

    // (d) Reverse direction: actor holds co_residing_with == "p2" and shares spouse home "l3".
    db.people.get_mut(p1).must("p1")?.home_id = Some("l3".to_owned());
    db.people
        .get_mut(p1)
        .must("p1")?
        .extras
        .insert("co_residing_with".to_owned(), json!("p2"));
    db.people
        .get_mut(p1)
        .must("p1")?
        .extras
        .insert("co_residing".to_owned(), json!(true));
    assert!(separate_dao_lu(&mut db, p1, p2).ok);
    assert!(db.people.get(p1).must("p1")?.home_id.is_none());
    assert_eq!(db.people.get(p2).must("p2")?.home_id.as_deref(), Some("l3"));
    assert!(
        !db.people
            .get(p1)
            .must("p1")?
            .extras
            .contains_key("co_residing_with")
    );
    assert!(db.audit().is_ok());
    Ok(())
}

#[test]
fn rc4b_p1_08_greeting_never_leaks_raw_sect_id_or_snake_key() -> Res {
    let _gd = load_gd()?;
    let (mut db, p1, p2, _p3, _l1, _l2, _l3) = make_world()?;

    // Case 1: Missing/dissolved sect `"s12"` with `db = None` and `db = Some(&db)`.
    let mut speaker = db.people.get(p2).must("p2")?.clone();
    speaker.sect_id = Some("s12".to_owned());
    let g_no_db = select_greeting_line("p2", &speaker, 2, 30);
    assert!(
        !g_no_db.text.contains("s12")
            && !g_no_db.text_vi.contains("s12")
            && !g_no_db.text_en.contains("s12")
    );
    let g_with_db = select_greeting_line_ex(&db, "p2", &speaker, "Lâm Phàm", 2, 30, "en");
    assert!(!g_with_db.text.contains("s12"));

    // Case 2: Existing sect with snake_case `key` and empty `name` on explicit `{sect}`/`{late_spouse}`.
    let s2 = SectId::from_u32(2).must("s2")?;
    db.sects.insert_with_id(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            key: "tuyet_van_tong".to_owned(),
            name: String::new(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    speaker.sect_id = Some("s2".to_owned());
    let mut dl = NpcDialogueLinesDef::default();
    let mut tones = OrdMap::new();
    for band in [
        "hostile", "cold", "neutral", "warm", "friendly", "close", "default",
    ] {
        tones.insert(
            band.to_owned(),
            vec!["Bổn tọa từ {sect} tới, nhớ {late_spouse}.".to_owned()],
        );
    }
    let mut results = OrdMap::new();
    results.insert("accept".to_owned(), tones);
    dl.lines.insert("greet".to_owned(), results);

    let p9 = PersonId::from_u32(9).must("p9")?;
    db.upsert_person(
        p9,
        PersonRecord {
            id: "p9".to_owned(),
            name: "Lâm Thanh".to_owned(),
            alive: false,
            ..PersonRecord::default()
        },
    );
    let render = |sp: &PersonRecord, seed: &str| {
        select_dialogue_line_bilingual(&BilingualLineInput {
            db: &db,
            dl: &dl,
            speaker: sp,
            listener_id: Some(p1),
            listener_name: "Lâm Phàm",
            listener_realm: 2,
            verb: "greet",
            result: "accept",
            attitude: 30,
            bond_ties: &[],
            target_cast_key: "",
            param_text: "",
            seed_key: seed,
            locale: "vi",
        })
    };

    // RC4B-P3-01: non-widowed suppresses late_spouse; widowed suppresses `p_...`/raw cast_key, resolves real name.
    speaker.marital_status = Some("single".to_owned());
    speaker.late_dao_lu = Some(json!("p9"));
    let l1 = render(&speaker, "p108_1");
    assert!(
        !l1.text_vi.contains("s2")
            && !l1.text_vi.contains("tuyet_van_tong")
            && !l1.text_vi.contains("Lâm Thanh")
    );

    speaker.marital_status = Some("vowed_widow".to_owned());
    speaker.late_dao_lu = Some(json!("p_ghost_99"));
    speaker.late_spouse = Some(json!("unresolved_cast_slug"));
    let l2 = render(&speaker, "p108_2");
    assert!(!l2.text_vi.contains("p_ghost_99") && !l2.text_vi.contains("unresolved_cast_slug"));

    speaker.late_dao_lu = Some(json!("p9"));
    let l3 = render(&speaker, "p108_3");
    assert!(l3.text_vi.contains("Lâm Thanh"));
    Ok(())
}

#[test]
fn rc4b_p1_11_seven_interaction_verbs_read_authored_json_effects() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, p3, _l1, _l2, _l3) = make_world()?;
    let s2 = SectId::from_u32(2).must("s2")?;
    db.sects.insert_with_id(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            name: "Hợp Hoan Tông".to_owned(),
            status: Some("active".to_owned()),
            marriage_policy: Some(json!("dual_cultivation")),
            ..SectRecord::default()
        },
    );
    {
        let p = db.people.get_mut(p1).must("p1")?;
        p.traits = vec![
            json!("buddhist_path"),
            json!("tea_master"),
            json!("poet"),
            json!("go_player"),
            json!("qin_player"),
            json!("dual_cultivator"),
        ];
        p.tam_ma = 20.0;
    }
    let tcfg = sim_world::ties::TiesConfig::default();
    sim_world::ties::write_soft(
        &tcfg,
        &mut db,
        &sim_world::ties::SoftWrite {
            holder: p2,
            other: p1,
            kind: "enmity".to_owned(),
            delta_units: 40,
            season: 4800,
            outside_cap: false,
            deed: true,
            floor: false,
            cause: json!({"kind": "test"}),
        },
    );

    // 1. `exhort`: amount=6 + soften_enmity=15.
    let ex = interact_npc_with_gd(&mut db, &gd, p1, p2, "exhort", &meta(4800, "en", None));
    assert!(ex.ok && ex.reason.is_empty() && ex.attitude_delta == 6);
    let tid = db.tie_by_pair(p1, p2).must("enmity tie")?;
    assert_eq!(
        sim_world::ties::soft_s(&tcfg, db.ties.get(tid).must("tie")?, p2, 4800),
        2500
    );

    // 2. `share_tea`: baseline 5 vs synergy 8.
    assert_eq!(
        interact_npc_with_gd(&mut db, &gd, p1, p3, "share_tea", &meta(4800, "en", None))
            .attitude_delta,
        5
    );
    db.people.get_mut(p2).must("p2")?.traits.push(json!("calm"));
    assert_eq!(
        interact_npc_with_gd(&mut db, &gd, p1, p2, "share_tea", &meta(4804, "en", None))
            .attitude_delta,
        8
    );

    // 3. `exchange_poems`: baseline 5, friendly_soft_friend=10, synergy 8.
    db.world.w_tie_queue = None;
    assert_eq!(
        interact_npc_with_gd(
            &mut db,
            &gd,
            p1,
            p3,
            "exchange_poems",
            &meta(4804, "en", None)
        )
        .attitude_delta,
        5
    );
    let has_sf = db
        .world
        .w_tie_queue
        .as_ref()
        .and_then(|m| m.get("queue"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|o| {
                o.get("op").and_then(Value::as_str) == Some("soft")
                    && o.get("payload")
                        .and_then(|p| p.get("sk"))
                        .and_then(Value::as_str)
                        == Some("friend")
                    && o.get("payload")
                        .and_then(|p| p.get("delta"))
                        .and_then(Value::as_i64)
                        == Some(10)
            })
        });
    assert!(has_sf);
    db.people
        .get_mut(p2)
        .must("p2")?
        .traits
        .push(json!("scholar_family"));
    assert_eq!(
        interact_npc_with_gd(
            &mut db,
            &gd,
            p1,
            p2,
            "exchange_poems",
            &meta(4808, "en", None)
        )
        .attitude_delta,
        8
    );

    // 4. `play_go`: baseline 6 vs synergy 9.
    assert_eq!(
        interact_npc_with_gd(&mut db, &gd, p1, p3, "play_go", &meta(4808, "en", None))
            .attitude_delta,
        6
    );
    db.people
        .get_mut(p2)
        .must("p2")?
        .traits
        .push(json!("strategist"));
    assert_eq!(
        interact_npc_with_gd(&mut db, &gd, p1, p2, "play_go", &meta(4812, "en", None))
            .attitude_delta,
        9
    );

    // 5. `counsel`: -4 + (-2 * realms_above).
    {
        let a = db.people.get_mut(p1).must("p1")?;
        a.realm_index = 1;
        a.tam_ma = 20.0;
        a.season_time_used = Some(0.0);
    }
    {
        let n = db.people.get_mut(p3).must("p3")?;
        n.traits.push(json!("temple_raised"));
        n.realm_index = 3;
        n.attitude = Some(json!(80));
    }
    let cns = interact_npc_with_gd(&mut db, &gd, p1, p3, "counsel", &meta(4812, "en", None));
    assert!(cns.ok && cns.reason.is_empty());
    assert!((db.people.get(p1).must("p1")?.tam_ma - 12.0).abs() < 1e-6);

    // 6. `play_for`: -2 equal realm vs -3 senior NPC.
    db.people.get_mut(p1).must("p1")?.tam_ma = 10.0;
    db.people.get_mut(p2).must("p2")?.realm_index = 1;
    assert!(interact_npc_with_gd(&mut db, &gd, p1, p2, "play_for", &meta(4816, "en", None)).ok);
    assert!((db.people.get(p1).must("p1")?.tam_ma - 8.0).abs() < 1e-6);
    assert!(interact_npc_with_gd(&mut db, &gd, p1, p3, "play_for", &meta(4816, "en", None)).ok);
    assert!((db.people.get(p1).must("p1")?.tam_ma - 5.0).abs() < 1e-6);

    // 7. `propose_dual_cultivation`: 15.0 non-spouse vs 20.0 non-spouse with `dual_cultivator`.
    {
        let a = db.people.get_mut(p1).must("p1")?;
        a.realm_index = 2;
        a.season_time_used = Some(0.0);
        a.interaction_buffs = None;
    }
    {
        let n = db.people.get_mut(p2).must("p2")?;
        n.realm_index = 2;
        n.sect_id = Some("s2".to_owned());
        n.attitude = Some(json!(90));
    }
    let read_buff = |w: &WorldDb| {
        w.people
            .get(p1)
            .and_then(|p| p.interaction_buffs.as_ref())
            .and_then(Value::as_array)
            .and_then(|a| a.first())
            .and_then(|b| b.get("value"))
            .and_then(Value::as_f64)
    };
    let dc1 = interact_npc_with_gd(
        &mut db,
        &gd,
        p1,
        p2,
        "propose_dual_cultivation",
        &meta(4820, "en", None),
    );
    assert!(dc1.ok && dc1.reason.is_empty() && read_buff(&db) == Some(15.0));

    db.people
        .get_mut(p2)
        .must("p2")?
        .traits
        .push(json!("dual_cultivator"));
    db.people.get_mut(p1).must("p1")?.season_time_used = Some(0.0);
    let dc2 = interact_npc_with_gd(
        &mut db,
        &gd,
        p1,
        p2,
        "propose_dual_cultivation",
        &meta(4824, "en", None),
    );
    assert!(dc2.ok && dc2.reason.is_empty() && read_buff(&db) == Some(20.0));
    Ok(())
}

#[test]
fn rc4b_p1_12_repay_sworn_sibling_favour_charges_stones_without_free_farming() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, _p3, _l1, _l2, _l3) = make_world()?;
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
    let people: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
    let sects: Vec<_> = db.sects.iter().map(|(id, _)| id).collect();

    // 1. 0 LT -> refused `"insufficient_stones"`, favour preserved.
    db.ledger.seed_balance(&Holder::Player, 0.0);
    db.ledger.begin_season(&people, &sects);
    let broke = interact_npc_with_gd(&mut db, &gd, p1, p2, "repay", &meta(4800, "en", None));
    assert!(!broke.ok && broke.reason == "insufficient_stones");
    assert_eq!(
        db.ties
            .get(tid)
            .and_then(|t| t.pin.as_ref())
            .and_then(|p| p.get("favour"))
            .and_then(Value::as_str),
        Some("p1")
    );

    // 2. 100 LT (p2 realm 2 -> fcost 50): debits 50 LT, clears favour, 0 att, 0 soft_friend.
    db.ledger.seed_balance(&Holder::Player, 100.0);
    db.ledger.begin_season(&people, &sects);
    db.world.w_tie_queue = None;
    let paid = interact_npc_with_gd(&mut db, &gd, p1, p2, "repay", &meta(4800, "en", None));
    assert!(paid.ok && paid.reason.is_empty());
    assert!((paid.stones_moved - 50.0).abs() < 1e-6);
    assert!((db.ledger.balance(&Holder::Player) - 50.0).abs() < 1e-6);
    assert_eq!(paid.attitude_delta, 0);
    assert!(
        db.ties
            .get(tid)
            .and_then(|t| t.pin.as_ref())
            .and_then(|p| p.get("favour"))
            .is_none()
    );
    let has_sf = db
        .world
        .w_tie_queue
        .as_ref()
        .and_then(|m| m.get("queue"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter()
                .any(|o| o.get("op").and_then(Value::as_str) == Some("soft"))
        });
    assert!(!has_sf);
    assert!(db.ledger_gap().abs() < 1e-5 && db.audit().is_ok());
    Ok(())
}

#[test]
fn rc4b_p1_14_settle_heir_estate_matches_inherit_abode_owner_guard() -> Res {
    let (mut db, p1, p2, _p3, _l1, l2, _l3) = make_world()?;
    let p99 = PersonId::from_u32(99).must("p99")?;
    db.upsert_person(
        p99,
        mk_person("p99", "Chủ Động Phủ", "male", false, 3, None),
    );
    db.people.get_mut(p1).must("p1")?.abode_grade = Some(3);
    db.people.get_mut(p1).must("p1")?.home_id = Some("l2".to_owned());
    db.people.get_mut(p2).must("p2")?.abode_grade = Some(0);
    db.people.get_mut(p2).must("p2")?.parent_id = Some("p1".to_owned());
    db.places.get_mut(l2).must("l2")?.qi =
        Some(json!({ "abode": { "grade": 3, "owner": "p99", "state": "active" } }));

    let h1 = ItemId::from_raw(db.alloc_id("items")).must("h1")?;
    db.upsert_item(
        h1,
        ItemRecord {
            id: h1.to_string(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            plot: Some(json!(0)),
            rarity: Some(2),
            value: Some(80.0),
            ..ItemRecord::default()
        },
    );

    let _ = settle_heir_estate(&mut db, p1, p2);
    assert_eq!(inherit_abode(&mut db, p1, p2), 0);
    let herb = db.items.get(h1).must("h1")?;
    assert_ne!(herb.owner_id.as_deref(), Some("p2"));
    assert_eq!(herb.lost, Some(true));
    assert!(db.audit().is_ok() && db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn rc4b_p1_15_first_meeting_greet_awards_zero_attitude_and_preserves_counter() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, _p3, _l1, _l2, _l3) = make_world()?;
    db.people.get_mut(p2).must("p2")?.met_player = Some(false);
    db.people.get_mut(p2).must("p2")?.attitude = Some(json!(20));

    let g1 = interact_npc_with_gd(&mut db, &gd, p1, p2, "greet", &meta(4800, "en", None));
    assert!(g1.ok && g1.reason.is_empty() && g1.attitude_delta == 0 && g1.new_attitude == 20);
    assert_eq!(db.people.get(p2).must("p2")?.met_player, Some(true));
    assert_eq!(
        db.event_store
            .get_flag("flag:p1|greet_cnt_p2_1200")
            .and_then(|r| r.value.as_i64())
            .unwrap_or(0),
        0
    );

    let g2 = interact_npc_with_gd(&mut db, &gd, p1, p2, "greet", &meta(4800, "en", None));
    assert!(g2.ok && g2.reason.is_empty() && g2.attitude_delta == 2 && g2.new_attitude == 22);
    assert_eq!(
        db.event_store
            .get_flag("flag:p1|greet_cnt_p2_1200")
            .and_then(|r| r.value.as_i64())
            .unwrap_or(0),
        1
    );

    let g3 = interact_npc_with_gd(&mut db, &gd, p1, p2, "greet", &meta(4801, "en", None));
    assert!(g3.ok && g3.reason.is_empty() && g3.attitude_delta == 1 && g3.new_attitude == 23);
    Ok(())
}
