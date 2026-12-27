//! Wave 22 Lane `w22-r4-story-quests` regression tests (`P1-ST12..P1-ST17`).

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId, TieId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{
    EventFlagRecord, FsAssetSource, GameData, ItemRecord, NpcTraitsRecord, PersonRecord,
    PlaceRecord, ProvinceRecord, QuestRecord, RegionRecord, SectRecord, TieRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::events::stories::TemplateLibrary;
use sim_story::quests::{
    QuestOfferParams, QuestOutcomeEntry, QuestStageMeta, QuestTemplate, abandon_quest,
    accept_quest, advance_quest_stage, deliver_quest, generate_offer, mark_quest_stage_progress,
    refresh_place_board, templates_from_game_data,
};

type Res<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn gd() -> &'static GameData {
    static GD: OnceLock<GameData> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let loaded = GameData::load(&FsAssetSource::new(dir, None)).unwrap_or_default();
        let _ = TemplateLibrary::from_game_data(&loaded);
        loaded
    })
}

fn pid(n: u32) -> PersonId {
    PersonId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn plid(n: u32) -> PlaceId {
    PlaceId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn sid(n: u32) -> SectId {
    SectId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn tid(n: u32) -> TieId {
    TieId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn make_world() -> Res<WorldDb> {
    let mut db = WorldDb::new();
    db.regions.insert_with_id(
        RegionId::from_u32(1).ok_or("r1")?,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Dong Hai".to_owned(),
            holder: Some(Value::String("s1".to_owned())),
            ..RegionRecord::default()
        },
    );
    db.provinces.insert_with_id(
        ProvinceId::from_u32(1).ok_or("v1")?,
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Dong Hai Phu".to_owned(),
            region_id: "r1".to_owned(),
            places: vec!["l1".to_owned(), "l2".to_owned(), "l3".to_owned()],
            ..ProvinceRecord::default()
        },
    );
    db.sects.insert_with_id(
        sid(1),
        SectRecord {
            id: "s1".to_owned(),
            name: "Thanh Van".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            region_id: Some("r1".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    db.sects.insert_with_id(
        sid(2),
        SectRecord {
            id: "s2".to_owned(),
            name: "Huyet Sat".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            region_id: Some("r1".to_owned()),
            hq_place_id: Some("l2".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_place(
        plid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Thanh Van Town".to_owned(),
            kind: Some("town".to_owned()),
            place_type: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            holder: Some(Value::String("s1".to_owned())),
            open: Some(Value::Bool(true)),
            hidden: Some(false),
            links: vec![
                PlaceLinkEntry {
                    to: "l2".to_owned(),
                    seasons: 1.0,
                    kind: "road".to_owned(),
                    km: 40.0,
                },
                PlaceLinkEntry {
                    to: "l3".to_owned(),
                    seasons: 3.0,
                    kind: "track".to_owned(),
                    km: 120.0,
                },
            ],
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        plid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Bach Hac Market".to_owned(),
            kind: Some("market".to_owned()),
            place_type: Some("market".to_owned()),
            region_id: Some("r1".to_owned()),
            holder: Some(Value::String("s1".to_owned())),
            open: Some(Value::Bool(true)),
            hidden: Some(false),
            links: vec![PlaceLinkEntry {
                to: "l1".to_owned(),
                seasons: 1.0,
                kind: "road".to_owned(),
                km: 40.0,
            }],
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        plid(3),
        PlaceRecord {
            id: "l3".to_owned(),
            name: "Thanh Phong Peak".to_owned(),
            kind: Some("peak".to_owned()),
            place_type: Some("peak".to_owned()),
            region_id: Some("r1".to_owned()),
            open: Some(Value::Bool(true)),
            hidden: Some(false),
            links: vec![PlaceLinkEntry {
                to: "l1".to_owned(),
                seasons: 3.0,
                kind: "track".to_owned(),
                km: 120.0,
            }],
            ..PlaceRecord::default()
        },
    );
    db.markets.insert(
        "mk:s1".to_owned(),
        serde_json::from_str(r#"{"id":"mk:s1"}"#)?,
    );
    db.upsert_person(
        pid(1),
        PersonRecord {
            id: "p1".to_owned(),
            name: "Lam Pham".to_owned(),
            alive: true,
            is_player: true,
            age: 26.0,
            realm_index: 2,
            stage: 1,
            level: 21,
            vitality: 1.0,
            sect_id: Some("s1".to_owned()),
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(0)),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        pid(2),
        PersonRecord {
            id: "p2".to_owned(),
            name: "Tran Steward".to_owned(),
            alive: true,
            age: 40.0,
            realm_index: 2,
            stage: 2,
            level: 22,
            vitality: 1.0,
            sect_id: Some("s1".to_owned()),
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(20)),
            ..PersonRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(pid(1)));
    db.ledger.seed_balance(&Holder::Player, 1_000.0);
    db.ledger.seed_balance(&Holder::Npc(pid(2)), 2_000.0);
    db.ledger.seed_balance(&Holder::Sect(sid(1)), 40_000.0);
    db.ledger.seed_balance(&Holder::Sect(sid(2)), 40_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 80_000.0);
    db.ledger
        .seed_balance(&Holder::Stash(MarketKey("s1".to_owned())), 10_000.0);
    db.ledger.begin_season(&[pid(1), pid(2)], &[sid(1), sid(2)]);
    db.world.w_clock = Some(serde_json::from_str(
        r#"{"year":1200,"season_i":0,"season":4800}"#,
    )?);
    Ok(db)
}

fn put_quest(db: &mut WorldDb, qid: &str, fields: OrdMap<String, Value>) {
    db.quests.insert(
        qid.to_owned(),
        QuestRecord {
            id: qid.to_owned(),
            fields,
        },
    );
}

#[test]
fn p1_st12_quest_reward_artifacts_omit_quest_id_so_discardable() -> Res {
    let _ = gd();
    let mut db = make_world()?;

    let mut f = OrdMap::new();
    f.insert("status".to_owned(), json!("active"));
    f.insert("kind".to_owned(), json!("legendary"));
    f.insert("source".to_owned(), json!("person"));
    f.insert("realm_index".to_owned(), json!(2));
    f.insert("issuer_id".to_owned(), json!("p2"));
    f.insert("player_id".to_owned(), json!("p1"));
    f.insert("place_id".to_owned(), json!("l1"));
    f.insert("stage".to_owned(), json!(1));
    f.insert("total_stages".to_owned(), json!(1));
    f.insert("deadline_season".to_owned(), json!(4820));
    f.insert("has_rare_reward".to_owned(), json!(true));
    f.insert(
        "rare_reward".to_owned(),
        json!({ "type": "above_cap_item", "kind": "artifact", "name": "Skyblade" }),
    );
    f.insert(
        "stages".to_owned(),
        json!([{
            "kind": "deliver",
            "place_id": "l1",
            "target_id": "p2",
            "done": true,
            "rewards": [
                { "type": "linh_thach", "amount": 50.0 },
                { "type": "artifact", "value": 450.0 }
            ]
        }]),
    );
    put_quest(&mut db, "q_st12", f);

    let out = deliver_quest(&mut db, pid(1), "q_st12", 4805);
    assert!(out.ok, "deliver failed: {}", out.reason);

    let arts: Vec<&ItemRecord> = db
        .items_by_owner("p1")
        .iter()
        .filter_map(|&id| db.items.get(id))
        .filter(|it| it.kind.as_deref() == Some("artifact"))
        .collect();
    assert_eq!(arts.len(), 2, "expected stage + above_cap reward artifacts");

    let mut saw_stage = false;
    let mut saw_above_cap = false;
    for art in &arts {
        assert!(art.base.is_some(), "artifact must retain generated base");
        assert!(
            art.attack.unwrap_or(0.0) + art.defense.unwrap_or(0.0) > 0.0,
            "artifact must carry combat stats"
        );
        assert!(
            !art.extras.contains_key("quest_id"),
            "reward artifact must NOT stamp extras[quest_id] (blocks DiscardBoundArtifact): {:?}",
            art.extras
        );
        assert!(
            art.extras.get("quest_token").and_then(Value::as_bool) != Some(true)
                && art.extras.get("is_quest_item").and_then(Value::as_bool) != Some(true),
            "reward artifact must not be flagged as quest_token"
        );
        if art.extras.contains_key("quest_stage") {
            saw_stage = true;
        }
        if art.extras.get("above_cap").and_then(Value::as_bool) == Some(true) {
            saw_above_cap = true;
        }
    }
    assert!(saw_stage && saw_above_cap);
    Ok(())
}

#[test]
fn p1_st13_cong_phap_reward_uses_zero_indexed_tier_and_preserves_tier_zero() -> Res {
    let data = gd();
    let mut db = make_world()?;

    // 1. Realm 0 stage cong_phap must pick Tier-0 templates and preserve `tier == Some(0)`.
    if let Some(p1) = db.people.get_mut(pid(1)) {
        p1.realm_index = 0;
    }
    for i in 0..8_u32 {
        let qid = format!("q_st13_r0_{i}");
        let mut f = OrdMap::new();
        f.insert("status".to_owned(), json!("active"));
        f.insert("kind".to_owned(), json!("ordinary"));
        f.insert("source".to_owned(), json!("person"));
        f.insert("realm_index".to_owned(), json!(0));
        f.insert("issuer_id".to_owned(), json!("p2"));
        f.insert("player_id".to_owned(), json!("p1"));
        f.insert("place_id".to_owned(), json!("l1"));
        f.insert("stage".to_owned(), json!(1));
        f.insert("total_stages".to_owned(), json!(1));
        f.insert("deadline_season".to_owned(), json!(4820));
        f.insert(
            "stages".to_owned(),
            json!([{
                "kind": "deliver",
                "place_id": "l1",
                "target_id": "p2",
                "done": true,
                "rewards": [{ "type": "cong_phap", "value": 120.0 }]
            }]),
        );
        put_quest(&mut db, &qid, f);
        let r = deliver_quest(&mut db, pid(1), &qid, 4805);
        assert!(r.ok, "realm-0 deliver failed: {}", r.reason);
    }
    let r0_manuals: Vec<&ItemRecord> = db
        .items_by_owner("p1")
        .iter()
        .filter_map(|&id| db.items.get(id))
        .filter(|it| it.kind.as_deref() == Some("cong_phap"))
        .collect();
    assert_eq!(r0_manuals.len(), 8);
    for m in &r0_manuals {
        assert_eq!(
            m.tier,
            Some(0),
            "Realm-0 cong_phap manual must preserve 0-indexed tier=0, got {:?}",
            m.tier
        );
        let tid = m.template_id.as_deref().ok_or("missing template_id")?;
        let def = data
            .items_cong_phap
            .templates
            .iter()
            .map(|(_, _, t)| t)
            .find(|t| t.id == tid)
            .ok_or("template lookup")?;
        assert_eq!(def.tier, 0, "Realm-0 manual template {tid} must be tier 0");
    }

    // 2. Realm 3 and Realm 4 above_cap cong_phap must always pick Tier-3 templates (never fallback to 0/1/2).
    for (realm, prefix) in [(3_i64, "r3"), (4_i64, "r4")] {
        if let Some(p1) = db.people.get_mut(pid(1)) {
            p1.realm_index = realm;
        }
        let before_count = db.items_by_owner("p1").len();
        for i in 0..10_u32 {
            let qid = format!("q_st13_{prefix}_{i}");
            let mut f = OrdMap::new();
            f.insert("status".to_owned(), json!("active"));
            f.insert("kind".to_owned(), json!("legendary"));
            f.insert("source".to_owned(), json!("person"));
            f.insert("realm_index".to_owned(), json!(realm));
            f.insert("issuer_id".to_owned(), json!("p2"));
            f.insert("player_id".to_owned(), json!("p1"));
            f.insert("place_id".to_owned(), json!("l1"));
            f.insert("stage".to_owned(), json!(1));
            f.insert("total_stages".to_owned(), json!(1));
            f.insert("deadline_season".to_owned(), json!(4820));
            f.insert("has_rare_reward".to_owned(), json!(true));
            f.insert(
                "rare_reward".to_owned(),
                json!({ "type": "above_cap_item", "item_class": "cong_phap" }),
            );
            f.insert(
                "stages".to_owned(),
                json!([{ "kind": "deliver", "place_id": "l1", "target_id": "p2", "done": true }]),
            );
            put_quest(&mut db, &qid, f);
            let r = deliver_quest(&mut db, pid(1), &qid, 4805);
            assert!(r.ok, "realm-{realm} deliver failed: {}", r.reason);
        }
        let new_manuals: Vec<&ItemRecord> = db
            .items_by_owner("p1")
            .iter()
            .skip(before_count)
            .filter_map(|&id| db.items.get(id))
            .filter(|it| it.kind.as_deref() == Some("cong_phap"))
            .collect();
        assert_eq!(new_manuals.len(), 10);
        for m in &new_manuals {
            assert_eq!(
                m.tier,
                Some(3),
                "Realm-{realm} cong_phap must pick Tier-3 template, got {:?}",
                m.tier
            );
            let tid = m.template_id.as_deref().ok_or("missing template_id")?;
            let def = data
                .items_cong_phap
                .templates
                .iter()
                .map(|(_, _, t)| t)
                .find(|t| t.id == tid)
                .ok_or("template lookup")?;
            assert_eq!(
                def.tier, 3,
                "Realm-{realm} manual template {tid} must be tier 3"
            );
        }
    }
    Ok(())
}

#[test]
fn p1_st14_defeat_slot_pickers_enforce_adversary_attitude_max_and_close_bonds() -> Res {
    let _ = gd();
    let mut db = make_world()?;

    // Add candidates across calling="duelist", sect_id="s1", and archetype="tan_tu":
    // p3: high attitude (55 > 30) at l1 (closest!)
    // p4: player's spouse (`dao_lu` + `spouse_id`) at l1
    // p5: player's sworn sibling (`ket_nghia` pin) at l1
    // p6: player's master (`master_id`) at l1
    // p7: player's parent (`parent_id` / kin) at l1
    // p8: eligible neutral candidate (attitude 10 <= 30, no close bond) at l3 (farther!)
    let specs = [
        (3_u32, "l1", 55_i64, Some("s1"), None, None),
        (4_u32, "l1", 10_i64, Some("s1"), Some("p1"), None),
        (5_u32, "l1", 10_i64, Some("s1"), None, None),
        (6_u32, "l1", 10_i64, Some("s1"), None, None),
        (7_u32, "l1", 10_i64, Some("s1"), None, None),
        (8_u32, "l3", 10_i64, Some("s1"), None, None),
    ];
    for (n, loc, att, sect, spouse, master) in specs {
        db.upsert_person(
            pid(n),
            PersonRecord {
                id: format!("p{n}"),
                name: format!("NPC {n}"),
                alive: true,
                age: 30.0,
                realm_index: 2,
                stage: 1,
                level: 20,
                vitality: 1.0,
                sect_id: sect.map(str::to_owned),
                location_id: Some(loc.to_owned()),
                attitude: Some(json!(att)),
                archetype: Some("tan_tu".to_owned()),
                spouse_id: spouse.map(str::to_owned),
                master_id: master.map(str::to_owned),
                npc_traits: Some(NpcTraitsRecord {
                    calling: Some("duelist".to_owned()),
                    ..NpcTraitsRecord::default()
                }),
                ..PersonRecord::default()
            },
        );
    }
    if let Some(p1) = db.people.get_mut(pid(1)) {
        p1.spouse_id = Some("p4".to_owned());
        p1.master_id = Some("p6".to_owned());
        p1.parent_id = Some("p7".to_owned());
    }
    db.upsert_tie(
        tid(1),
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p5".to_owned(),
            pin: Some(json!({"ket_nghia": true})),
            ..TieRecord::default()
        },
    );

    let mk_defeat_tpl = |id: &str, bind_val: Value| -> QuestTemplate {
        let mut slots = OrdMap::new();
        slots.insert("target_person".to_owned(), bind_val);
        QuestTemplate {
            id: id.to_owned(),
            kind: "ordinary".to_owned(),
            title: id.to_owned(),
            realm_min: 0,
            realm_max: 4,
            weight: 1.0,
            offer_kinds: vec!["person".to_owned(), "sect".to_owned()],
            total_stages: 1,
            stage_kinds: vec!["defeat".to_owned()],
            stages: vec![QuestStageMeta {
                kind: "defeat".to_owned(),
                target_slot: "target_person".to_owned(),
                ..QuestStageMeta::default()
            }],
            slots,
            ..QuestTemplate::default()
        }
    };

    // 1. `nearest_living_calling` on defeat stage must skip p3..p7 and bind p8.
    let t_call = mk_defeat_tpl(
        "qt_st14_calling",
        json!({"bind": "nearest_living_calling", "calling": "duelist"}),
    );
    let o_call = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(&t_call),
            source: "person",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 2,
            seed: 10,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("calling defeat offer")?;
    assert_eq!(o_call.target_id, "p8");
    assert_eq!(
        o_call.slots.get("target_person").map(String::as_str),
        Some("p8")
    );

    // 2. `sect_mate` on defeat stage must skip p3..p7 and bind p8.
    let t_sect = mk_defeat_tpl("qt_st14_sect_mate", json!({"bind": "sect_mate"}));
    let o_sect = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(&t_sect),
            source: "sect",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 2,
            seed: 11,
            abs_season: 4800,
            offer_idx: 1,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("sect_mate defeat offer")?;
    assert_eq!(o_sect.target_id, "p8");

    // 3. `new_person` (`archetype`) on defeat stage must skip p3..p7 and bind p8.
    let t_arch = mk_defeat_tpl(
        "qt_st14_archetype",
        json!({"bind": "new_person", "archetype": "tan_tu", "realm_offset": 0}),
    );
    let o_arch = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(&t_arch),
            source: "person",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 2,
            seed: 12,
            abs_season: 4800,
            offer_idx: 2,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("archetype defeat offer")?;
    assert_eq!(o_arch.target_id, "p8");

    // 4. Non-defeat friendly `"visit"` stage with `sect_mate` still allows friendly high-att p3.
    let mut friendly_slots = OrdMap::new();
    friendly_slots.insert("target_person".to_owned(), json!({"bind": "sect_mate"}));
    let t_visit = QuestTemplate {
        id: "qt_st14_friendly_visit".to_owned(),
        kind: "errand".to_owned(),
        title: "Friendly Visit".to_owned(),
        realm_min: 0,
        realm_max: 4,
        weight: 1.0,
        offer_kinds: vec!["sect".to_owned()],
        total_stages: 1,
        stage_kinds: vec!["visit".to_owned()],
        stages: vec![QuestStageMeta {
            kind: "visit".to_owned(),
            target_slot: "target_person".to_owned(),
            ..QuestStageMeta::default()
        }],
        slots: friendly_slots,
        ..QuestTemplate::default()
    };
    let o_visit = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(&t_visit),
            source: "sect",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 2,
            seed: 13,
            abs_season: 4800,
            offer_idx: 3,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("friendly visit offer")?;
    assert_eq!(
        o_visit.target_id, "p3",
        "non-defeat visit slot must still permit friendly sect_mate p3"
    );
    Ok(())
}

#[test]
fn p1_st15_major_and_legendary_cash_rewards_scale_with_cap_mult_not_raw_er() -> Res {
    let _ = gd();
    let mut db = make_world()?;

    // Realm 2: I_r = 600, E_r = 5000.
    // Make S_plan = 10 so reward_mult * I_r * S_plan exceeds cap_mult * E_r:
    // - major (cap_mult = 2.0): B = min(2.0 * 600 * 10 = 12000, 2.0 * 5000 = 10000) = 10000.
    //   With cash_share = 0.20 -> cash_max = 2000 (NOT truncated to 0.20 * E_r = 1000!).
    // - legendary (cap_mult = 3.0): B = min(2.5 * 600 * 10 = 15000, 3.0 * 5000 = 15000) = 15000.
    //   With cash_share = 0.20 -> cash_max = 3000 (NOT truncated to 0.20 * E_r = 1000!).
    let ten_season_stages = vec![
        QuestStageMeta {
            kind: "mission".to_owned(),
            seasons: 5,
            ..QuestStageMeta::default()
        },
        QuestStageMeta {
            kind: "mission".to_owned(),
            seasons: 5,
            ..QuestStageMeta::default()
        },
    ];
    let mk_tpl = |id: &str, tier: &str| QuestTemplate {
        id: id.to_owned(),
        kind: tier.to_owned(),
        title: id.to_owned(),
        realm_min: 0,
        realm_max: 4,
        weight: 1.0,
        offer_kinds: vec!["person".to_owned()],
        total_stages: 2,
        stage_kinds: vec!["mission".to_owned(), "mission".to_owned()],
        stages: ten_season_stages.clone(),
        cash_share_range: Some((0.20, 0.20)),
        ..QuestTemplate::default()
    };

    let t_major = mk_tpl("qt_st15_major", "major");
    let o_major = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(&t_major),
            source: "person",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 2,
            seed: 42,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("major offer")?;
    assert!((o_major.budget_b - 10_000.0).abs() < 1e-6);
    assert!(
        (o_major.reward_stones - 2_000.0).abs() < 1e-6,
        "Realm-2 major cash_share=0.20 must pay 2000 LT (2x E_r*0.20), got {}",
        o_major.reward_stones
    );

    let t_leg = mk_tpl("qt_st15_legendary", "legendary");
    let o_leg = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(&t_leg),
            source: "person",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 2,
            seed: 43,
            abs_season: 4800,
            offer_idx: 1,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("legendary offer")?;
    assert!((o_leg.budget_b - 15_000.0).abs() < 1e-6);
    assert!(
        (o_leg.reward_stones - 3_000.0).abs() < 1e-6,
        "Realm-2 legendary cash_share=0.20 must pay 3000 LT (3x E_r*0.20), got {}",
        o_leg.reward_stones
    );

    // Evergreen defense bounty (explicit 0.40 cash_share override) keeps >= 12,000 LT at Realm 4.
    db.event_store.set_flag(EventFlagRecord {
        id: "flag:world|evergreen_defense_quest_region_r1".to_owned(),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: "evergreen_defense_quest_region_r1".to_owned(),
        value: json!({
            "tag": "evergreen_defense_demonic_incursion_r1_st15",
            "kind": "demonic_incursion",
            "region_id": "r1",
            "expires_season": 4804,
        }),
        expires_season: Some(4804),
        ..EventFlagRecord::default()
    });
    let board = refresh_place_board(&mut db, "l2", &[], 4, 99, 4800, 3);
    let def = board
        .iter()
        .find(|q| q.template_id == "evergreen_beast_tide_defense")
        .ok_or("evergreen defense bounty")?;
    assert!(
        def.reward_stones >= 12_000.0,
        "evergreen defense bounty 0.40 override must remain >= 12000 LT, got {}",
        def.reward_stones
    );
    Ok(())
}

#[test]
fn p1_st16_abandon_at_stage_zero_skips_failed_outcomes_but_keeps_penalty_and_cooldown() -> Res {
    let _ = gd();
    let mut db = make_world()?;

    let mk_tpl = |id: &str| QuestTemplate {
        id: id.to_owned(),
        kind: "ordinary".to_owned(),
        title: id.to_owned(),
        realm_min: 0,
        realm_max: 4,
        weight: 1.0,
        offer_kinds: vec!["person".to_owned()],
        total_stages: 2,
        stage_kinds: vec!["mission".to_owned(), "mission".to_owned()],
        stages: vec![
            QuestStageMeta {
                kind: "mission".to_owned(),
                seasons: 1,
                ..QuestStageMeta::default()
            },
            QuestStageMeta {
                kind: "mission".to_owned(),
                seasons: 1,
                ..QuestStageMeta::default()
            },
        ],
        outcomes: vec![
            QuestOutcomeEntry {
                on: "failed".to_owned(),
                role: "offerer".to_owned(),
                effect: "injury".to_owned(),
                amount: Some(0.20),
                amount_share: None,
                resolved_amount: None,
            },
            QuestOutcomeEntry {
                on: "failed".to_owned(),
                role: "offerer".to_owned(),
                effect: "wealth".to_owned(),
                amount: Some(-100.0),
                amount_share: None,
                resolved_amount: None,
            },
            QuestOutcomeEntry {
                on: "failed".to_owned(),
                role: "offerer_sect".to_owned(),
                effect: "standing".to_owned(),
                amount: Some(-5.0),
                amount_share: None,
                resolved_amount: None,
            },
        ],
        ..QuestTemplate::default()
    };

    // Case A: Abandon at stage 0 skips failed world outcomes, retains attitude loss & 16-season CD.
    let t0 = mk_tpl("qt_st16_stage0");
    let o0 = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(&t0),
            source: "person",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 2,
            seed: 20,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("o0")?;
    assert!(accept_quest(&mut db, pid(1), &o0, 4800).ok);

    let vit_before = db.people.get(pid(2)).ok_or("p2")?.vitality;
    let bal_before = db.ledger.balance(&Holder::Npc(pid(2)));
    let att_before = db
        .people
        .get(pid(2))
        .and_then(|p| p.attitude.as_ref())
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let s1_k = sim_world::sects::members::standing_key(sid(1), pid(1));
    let stand_before = db.standing.get(&s1_k).map_or(0.0, |r| r.standing);

    let res0 = abandon_quest(&mut db, pid(1), &o0.id);
    assert!(res0.ok && res0.status == "abandoned");
    assert!(
        (db.people.get(pid(2)).ok_or("p2")?.vitality - vit_before).abs() < 1e-9,
        "stage-0 abandon must skip offerer injury outcome"
    );
    assert!(
        (db.ledger.balance(&Holder::Npc(pid(2))) - bal_before).abs() < 1e-6,
        "stage-0 abandon must skip offerer wealth loss outcome"
    );
    assert!(
        (db.standing.get(&s1_k).map_or(0.0, |r| r.standing) - stand_before).abs() < 1e-6,
        "stage-0 abandon must skip sect standing loss outcome"
    );
    let att_after_0 = db
        .people
        .get(pid(2))
        .and_then(|p| p.attitude.as_ref())
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert_eq!(
        att_after_0,
        att_before - 15,
        "stage-0 abandon must retain failure relationship penalty"
    );
    let cd0 = db
        .world
        .extras
        .get("w_quest_meta")
        .and_then(|m| m.get("cd:p2:qt_st16_stage0"))
        .and_then(Value::as_i64);
    assert_eq!(
        cd0,
        Some(4816),
        "stage-0 abandon must retain 16-season failure cooldown"
    );

    // Case B: Abandon at stage > 0 (after completing stage 0 -> stage == 1) applies failed outcomes.
    let t1 = mk_tpl("qt_st16_stage1");
    let o1 = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(&t1),
            source: "person",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 2,
            seed: 21,
            abs_season: 4800,
            offer_idx: 1,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("o1")?;
    assert!(accept_quest(&mut db, pid(1), &o1, 4800).ok);
    mark_quest_stage_progress(&mut db, pid(1), &o1.id, 0);
    assert!(advance_quest_stage(&mut db, pid(1), &o1.id).ok);
    assert_eq!(
        db.quests
            .get(&o1.id)
            .and_then(|q| q.fields.get("stage"))
            .and_then(Value::as_u64),
        Some(1)
    );

    let res1 = abandon_quest(&mut db, pid(1), &o1.id);
    assert!(res1.ok && res1.status == "abandoned");
    assert!(
        (db.people.get(pid(2)).ok_or("p2")?.vitality - 0.80).abs() < 1e-6,
        "stage-1 abandon must apply failed offerer injury outcome"
    );
    assert!(
        (db.standing.get(&s1_k).map_or(0.0, |r| r.standing) + 5.0).abs() < 1e-6,
        "stage-1 abandon must apply failed sect standing outcome"
    );
    assert!(db.audit().is_ok() && db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn p1_st17_active_non_board_quests_fallback_to_pool_stash_while_orphaned_never_do() -> Res {
    let _ = gd();
    let mut db = make_world()?;

    // Add rogue issuer p3 (no sect) with only 10 LT, and illiquid sect issuer p4 (s2) with 5 LT.
    db.upsert_person(
        pid(3),
        PersonRecord {
            id: "p3".to_owned(),
            name: "Poor Rogue".to_owned(),
            alive: true,
            age: 32.0,
            realm_index: 1,
            stage: 1,
            level: 10,
            vitality: 1.0,
            sect_id: None,
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(15)),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        pid(4),
        PersonRecord {
            id: "p4".to_owned(),
            name: "Dead Rogue".to_owned(),
            alive: false,
            age: 35.0,
            realm_index: 1,
            stage: 1,
            level: 10,
            vitality: 0.0,
            sect_id: None,
            location_id: Some("l1".to_owned()),
            estate_at_death: Some(json!(20.0)),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(pid(3)), 10.0);
    db.ledger.seed_balance(&Holder::Npc(pid(4)), 20.0);
    // Re-seed Pool(s1) to exactly 50 LT (with 0 reserve floor) and Stash(s1) to 60 LT.
    let mk_s1 = MarketKey("s1".to_owned());
    db.ledger.seed_balance(&Holder::Pool(mk_s1.clone()), 50.0);
    db.ledger.seed_balance(&Holder::Stash(mk_s1.clone()), 60.0);
    db.ledger.seed_balance(&Holder::Sect(sid(1)), 40_000.0);
    db.ledger.seed_balance(&Holder::Sect(sid(2)), 15.0);
    db.ledger.begin_season(
        &[pid(1), pid(2), pid(3), pid(4)],
        &[sid(1), sid(2)],
    );

    // Case A: Active rogue "person" quest (reward 100 LT): 10 from p3 + 50 from Pool + 40 from Stash.
    // Neutral place-holder sect s1 treasury (40,000 LT) MUST NOT be touched!
    let mut fa = OrdMap::new();
    fa.insert("status".to_owned(), json!("active"));
    fa.insert("kind".to_owned(), json!("ordinary"));
    fa.insert("source".to_owned(), json!("person"));
    fa.insert("issuer_id".to_owned(), json!("p3"));
    fa.insert("sect_id".to_owned(), json!(""));
    fa.insert("player_id".to_owned(), json!("p1"));
    fa.insert("place_id".to_owned(), json!("l1"));
    fa.insert("stage".to_owned(), json!(1));
    fa.insert("total_stages".to_owned(), json!(1));
    fa.insert("reward_stones".to_owned(), json!(100.0));
    fa.insert("deadline_season".to_owned(), json!(4820));
    fa.insert(
        "stages".to_owned(),
        json!([{ "kind": "visit", "place_id": "l1", "done": true }]),
    );
    put_quest(&mut db, "q_st17_active_person", fa);

    let ra = deliver_quest(&mut db, pid(1), "q_st17_active_person", 4805);
    assert!(ra.ok && ra.status == "completed");
    assert!(
        (ra.stones_paid - 100.0).abs() < 1e-6,
        "active rogue person quest must fall back to Pool+Stash for full 100 LT, paid {}",
        ra.stones_paid
    );
    assert!(
        (db.ledger.balance(&Holder::Sect(sid(1))) - 40_000.0).abs() < 1e-6,
        "rogue person quest must not raid town-holding sect s1 treasury"
    );
    assert!((db.ledger.balance(&Holder::Npc(pid(3))) - 0.0).abs() < 1e-6);
    assert!((db.ledger.balance(&Holder::Pool(mk_s1.clone())) - 0.0).abs() < 1e-6);
    assert!((db.ledger.balance(&Holder::Stash(mk_s1.clone())) - 20.0).abs() < 1e-6);

    // Case B: Active "sect" quest with illiquid issuer (5 LT) + illiquid sect s2 (15 LT) falls back to Pool.
    db.ledger.seed_balance(&Holder::Npc(pid(3)), 5.0);
    db.ledger.seed_balance(&Holder::Pool(mk_s1.clone()), 100.0);
    db.ledger.begin_season(
        &[pid(1), pid(2), pid(3), pid(4)],
        &[sid(1), sid(2)],
    );
    let mut fb = OrdMap::new();
    fb.insert("status".to_owned(), json!("active"));
    fb.insert("kind".to_owned(), json!("ordinary"));
    fb.insert("source".to_owned(), json!("sect"));
    fb.insert("issuer_id".to_owned(), json!("p3"));
    fb.insert("sect_id".to_owned(), json!("s2"));
    fb.insert("player_id".to_owned(), json!("p1"));
    fb.insert("place_id".to_owned(), json!("l1"));
    fb.insert("stage".to_owned(), json!(1));
    fb.insert("total_stages".to_owned(), json!(1));
    fb.insert("reward_stones".to_owned(), json!(80.0));
    fb.insert("deadline_season".to_owned(), json!(4820));
    fb.insert(
        "stages".to_owned(),
        json!([{ "kind": "visit", "place_id": "l1", "done": true }]),
    );
    put_quest(&mut db, "q_st17_active_sect", fb);

    let rb = deliver_quest(&mut db, pid(1), "q_st17_active_sect", 4805);
    assert!(rb.ok && rb.status == "completed");
    assert!(
        (rb.stones_paid - 80.0).abs() < 1e-6,
        "active sect quest must draw 5 issuer + 15 sect + 60 Pool = 80 LT, paid {}",
        rb.stones_paid
    );
    assert!((db.ledger.balance(&Holder::Pool(mk_s1.clone())) - 40.0).abs() < 1e-6);

    // Case C: Orphaned "person" quest MUST NOT draw from Pool or Stash (AC-QS-54).
    let pool_before_c = db.ledger.balance(&Holder::Pool(mk_s1.clone()));
    let stash_before_c = db.ledger.balance(&Holder::Stash(mk_s1.clone()));
    let mut fc = OrdMap::new();
    fc.insert("status".to_owned(), json!("orphaned"));
    fc.insert("kind".to_owned(), json!("ordinary"));
    fc.insert("source".to_owned(), json!("person"));
    fc.insert("issuer_id".to_owned(), json!("p4"));
    fc.insert("sect_id".to_owned(), json!(""));
    fc.insert("player_id".to_owned(), json!("p1"));
    fc.insert("place_id".to_owned(), json!("l1"));
    fc.insert("stage".to_owned(), json!(1));
    fc.insert("total_stages".to_owned(), json!(1));
    fc.insert("budget_b".to_owned(), json!(200.0));
    fc.insert("stage_pays".to_owned(), json!([200.0]));
    fc.insert("deadline_season".to_owned(), json!(4820));
    fc.insert(
        "stages".to_owned(),
        json!([{ "kind": "visit", "place_id": "l1", "done": true }]),
    );
    put_quest(&mut db, "q_st17_orphaned_person", fc);

    let rc = deliver_quest(&mut db, pid(1), "q_st17_orphaned_person", 4805);
    assert!(rc.ok && rc.status == "completed");
    assert!(
        (rc.stones_paid - 20.0).abs() < 1e-6,
        "orphaned person quest must cap payout at dead issuer estate (20 LT), paid {}",
        rc.stones_paid
    );
    assert!(
        (db.ledger.balance(&Holder::Pool(mk_s1.clone())) - pool_before_c).abs() < 1e-6,
        "orphaned non-board quest must NEVER draw from market Pool"
    );
    assert!(
        (db.ledger.balance(&Holder::Stash(mk_s1)) - stash_before_c).abs() < 1e-6,
        "orphaned non-board quest must NEVER draw from market Stash"
    );
    assert!(db.audit().is_ok() && db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn p1_st12_to_st17_live_catalog_sanity_all_templates_load() -> Res {
    let templates = templates_from_game_data(gd());
    assert!(
        templates.len() >= 200,
        "expected full quest_templates catalog, got {}",
        templates.len()
    );
    Ok(())
}
