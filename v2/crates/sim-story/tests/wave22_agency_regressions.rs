//! Wave 22 Lane `w22-r5-story-agency` regression tests (`P0-1`, `P1-ST18..ST24`).

use serde_json::{Value, json};
use sim_core::{
    AuctionId, EventId, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId, TieId,
};
use sim_data::{
    AuctionRecord, EventRecord, GreatProjectRecord, ItemRecord, MarketRecord, PersonRecord,
    PlaceRecord, ProvinceRecord, RegionRecord, SectRecord, TieRecord,
};
use sim_state::{FeeLotKey, Holder, MarketKey, WorldDb};
use sim_story::agency::{
    DynamicAgesConfig, MilestoneResult, NpcArcEngine, SeasonStatsInput,
    collect_season_stats_and_ht_falls, compute_power_score, dao_lineages,
    milestones::step_milestones_for, tick_annual_spring,
};
use sim_world::tick_ctx::{ActorClaims, TickCtx};

type Res<T = ()> = Result<T, Box<dyn std::error::Error>>;

trait MustExt<T> {
    fn must(self, msg: &str) -> Res<T>;
}
impl<T> MustExt<T> for Option<T> {
    fn must(self, msg: &str) -> Res<T> {
        self.ok_or_else(|| msg.into())
    }
}

fn pid(n: u32) -> Res<PersonId> {
    PersonId::from_u32(n).must("pid")
}
fn plid(n: u32) -> Res<PlaceId> {
    PlaceId::from_u32(n).must("plid")
}
fn sid(n: u32) -> Res<SectId> {
    SectId::from_u32(n).must("sid")
}
fn rid(n: u32) -> Res<RegionId> {
    RegionId::from_u32(n).must("rid")
}
fn vid(n: u32) -> Res<ProvinceId> {
    ProvinceId::from_u32(n).must("vid")
}
fn aid(n: u32) -> Res<AuctionId> {
    AuctionId::from_u32(n).must("aid")
}
fn eid(n: u32) -> Res<EventId> {
    EventId::from_u32(n).must("eid")
}
fn iid(n: u32) -> Res<ItemId> {
    ItemId::from_u32(n).must("iid")
}
fn tid(n: u32) -> Res<TieId> {
    TieId::from_u32(n).must("tid")
}

fn mk_person(
    id: &str,
    name: &str,
    realm: i64,
    sect: Option<&str>,
    loc: Option<&str>,
) -> PersonRecord {
    PersonRecord {
        id: id.to_owned(),
        name: name.to_owned(),
        alive: true,
        age: 30.0,
        realm_index: realm,
        stage: 1,
        level: 10 + realm * 10,
        vitality: 1.0,
        sect_id: sect.map(str::to_owned),
        location_id: loc.map(str::to_owned),
        attitude: Some(json!(10.0)),
        ..PersonRecord::default()
    }
}

fn mk_ctx(year: i32, season: u32, seed: u64, player_id: Option<PersonId>) -> TickCtx {
    TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id,
        observer_only: player_id.is_none(),
        news: Vec::new(),
    }
}

fn mk_demotion_world(s2_regions_val: Value) -> Res<(WorldDb, SectId, SectId, PersonId, ItemId)> {
    let mut db = WorldDb::new();
    let (s1, s2, s3) = (sid(1)?, sid(2)?, sid(3)?);
    let (r1, r2, r3, r4) = (rid(1)?, rid(2)?, rid(3)?, rid(4)?);
    let (l1, l2, l3) = (plid(1)?, plid(2)?, plid(3)?);

    for (r, id_s, holder_s, pl_s) in [
        (r1, "r1", "s1", "l1"),
        (r2, "r2", "s2", "l2"),
        (r3, "r3", "s2", "l2"),
        (r4, "r4", "s3", "l3"),
    ] {
        db.regions.insert_with_id(
            r,
            RegionRecord {
                id: id_s.to_owned(),
                name: id_s.to_owned(),
                holder: Some(json!(holder_s)),
                places: vec![pl_s.to_owned()],
                ..RegionRecord::default()
            },
        );
    }
    for (pl, id_s, reg_s, sect_s) in [
        (l1, "l1", "r1", "s1"),
        (l2, "l2", "r2", "s2"),
        (l3, "l3", "r4", "s3"),
    ] {
        db.upsert_place(
            pl,
            PlaceRecord {
                id: id_s.to_owned(),
                name: id_s.to_owned(),
                region_id: Some(reg_s.to_owned()),
                sect_id: Some(sect_s.to_owned()),
                holder: Some(json!(sect_s)),
                market: Some(true),
                ..PlaceRecord::default()
            },
        );
    }
    for (s, id_s, hq, regs) in [
        (s1, "s1", "l1", vec!["r1".to_owned()]),
        (s2, "s2", "l2", vec!["r2".to_owned(), "r3".to_owned()]),
        (s3, "s3", "l3", vec!["r4".to_owned()]),
    ] {
        db.sects.insert_with_id(
            s,
            SectRecord {
                id: id_s.to_owned(),
                name: id_s.to_owned(),
                status: Some("active".to_owned()),
                kind: Some("great".to_owned()),
                hq_place_id: Some(hq.to_owned()),
                regions: regs,
                ..SectRecord::default()
            },
        );
    }

    // Make s1 and s3 strong Great Powers; s2 stays tiny so demote streak triggers.
    let mut member_ids = Vec::new();
    for i in 10..=60 {
        let p = pid(i)?;
        let sect = if i <= 35 { "s1" } else { "s3" };
        let loc = if i <= 35 { "l1" } else { "l3" };
        db.upsert_person(
            p,
            mk_person(&format!("p{i}"), "Elder", 3, Some(sect), Some(loc)),
        );
        member_ids.push(p);
    }
    let player = pid(1)?;
    let mut p_rec = mk_person("p1", "Player", 2, Some("s1"), Some("l2"));
    p_rec.is_player = true;
    db.upsert_person(player, p_rec);
    member_ids.push(player);

    let mut mk1 = OrdMap::new();
    mk1.insert("id".to_owned(), json!("mk:s1"));
    mk1.insert("sect_id".to_owned(), json!("s1"));
    mk1.insert("regions".to_owned(), json!({"r1": {"acc": 0.9}}));
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mk1,
        },
    );
    let mut mk2 = OrdMap::new();
    mk2.insert("id".to_owned(), json!("mk:s2"));
    mk2.insert("sect_id".to_owned(), json!("s2"));
    mk2.insert("regions".to_owned(), s2_regions_val);
    db.markets.insert(
        "mk:s2".to_owned(),
        MarketRecord {
            id: "mk:s2".to_owned(),
            fields: mk2,
        },
    );
    let mut mk3 = OrdMap::new();
    mk3.insert("id".to_owned(), json!("mk:s3"));
    mk3.insert("sect_id".to_owned(), json!("s3"));
    mk3.insert("regions".to_owned(), json!({"r4": {"acc": 0.85}}));
    db.markets.insert(
        "mk:s3".to_owned(),
        MarketRecord {
            id: "mk:s3".to_owned(),
            fields: mk3,
        },
    );
    let mut links = OrdMap::new();
    links.insert("id".to_owned(), json!("mk_links"));
    links.insert("sig".to_owned(), json!(999_999_u64));
    links.insert(
        "links".to_owned(),
        json!([
            {"a": "mk:s1", "b": "mk:s2", "d": 10.0},
            {"a": "mk:s2", "b": "mk:s3", "d": 12.0},
            {"a": "mk:s1", "b": "mk:s3", "d": 18.0}
        ]),
    );
    db.markets.insert(
        "mk_links".to_owned(),
        MarketRecord {
            id: "mk_links".to_owned(),
            fields: links,
        },
    );

    db.ledger.set_player_id_raw(Some(player));
    db.ledger.seed_balance(&Holder::Player, 1000.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 80_000.0);
    db.ledger.seed_balance(&Holder::Sect(s3), 80_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 5000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s2".to_owned())), 600.0);
    db.ledger
        .seed_balance(&Holder::Stash(MarketKey("s2".to_owned())), 250.0);
    db.ledger.begin_season(&member_ids, &[s1, s2, s3]);

    // Player-consigned item with held escrow on s2's announced auction `c1`.
    let lot_item = iid(1)?;
    db.upsert_item(
        lot_item,
        ItemRecord {
            id: "i1".to_owned(),
            name: Some("Azure Blade".to_owned()),
            owner_id: Some("auction:c1".to_owned()),
            consigned: Some(true),
            consignor_id: Some("p1".to_owned()),
            consigned_auction_id: Some("c1".to_owned()),
            ..ItemRecord::default()
        },
    );
    db.ledger
        .hold_fee(FeeLotKey("c1:lot_1".to_owned()), &Holder::Player, 50)
        .map_err(|e| format!("hold_fee failed: {e:?}"))?;

    db.upsert_auction(
        aid(1)?,
        AuctionRecord {
            id: "c1".to_owned(),
            status: "announced".to_owned(),
            place_id: "l2".to_owned(),
            holder_sect_id: "s2".to_owned(),
            market_sect_id: "s2".to_owned(),
            lots: vec![json!({
                "lot_id": "lot_1",
                "item_id": "i1",
                "consignor_id": "p1",
                "reserved_listing_fee": 50,
                "escrow_held": true,
                "status": "pending"
            })],
            ..AuctionRecord::default()
        },
    );
    db.upsert_auction(
        aid(2)?,
        AuctionRecord {
            id: "c2".to_owned(),
            status: "open".to_owned(),
            place_id: "l2".to_owned(),
            holder_sect_id: "s1".to_owned(),
            market_sect_id: "s2".to_owned(),
            ..AuctionRecord::default()
        },
    );
    db.upsert_auction(
        aid(3)?,
        AuctionRecord {
            id: "c3".to_owned(),
            status: "announced".to_owned(),
            place_id: "l1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            market_sect_id: "s1".to_owned(),
            ..AuctionRecord::default()
        },
    );

    let cfg = DynamicAgesConfig::default();
    let mut wl = OrdMap::new();
    wl.insert(
        "great_powers".to_owned(),
        json!({
            "streaks": { "s2": { "promote": 0, "demote": cfg.demote_sustain_years - 1 } }
        }),
    );
    db.world.w_world_ledgers = Some(wl);
    Ok((db, s1, s2, player, lot_item))
}

#[test]
fn w22_p0_1_gp_demotion_removes_ghost_market_migrates_object_and_array_regions_and_cancels_auctions()
-> Res {
    let cfg = DynamicAgesConfig {
        great_power_slots: 2,
        ..DynamicAgesConfig::default()
    };
    // Case A: Object -> Object regions migration, ghost market removal, mk_links strip, auction cancel.
    let (mut db, _s1, s2, _player, lot_item) =
        mk_demotion_world(json!({"r2": {"acc": 0.65}, "r3": {"acc": 0.4}}))?;
    let pool1_before = db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned())));
    let out = tick_annual_spring(&mut db, 1205, 7, &cfg);
    assert!(out.demoted_sects.contains(&s2), "s2 must be demoted");
    assert!(
        !db.markets.contains_key("mk:s2"),
        "P0-1: mk:s2 must be removed from db.markets (no ghost detached market)"
    );
    let s1_regs = db
        .markets
        .get("mk:s1")
        .and_then(|m| m.fields.get("regions"))
        .and_then(Value::as_object)
        .must("mk:s1 regions object")?;
    assert_eq!(s1_regs.get("r1"), Some(&json!({"acc": 0.9})));
    assert_eq!(s1_regs.get("r2"), Some(&json!({"acc": 0.65})));
    assert_eq!(s1_regs.get("r3"), Some(&json!({"acc": 0.4})));

    // Step 3 transfers r2/r3 via map_change::transfer (which invalidates mk_links), so no stale
    // mk:s2 edge may survive in mk_links.
    assert!(
        db.markets.get("mk_links").is_none_or(|m| {
            m.fields
                .get("links")
                .and_then(Value::as_array)
                .is_none_or(|arr| {
                    arr.iter().all(|l| {
                        l.get("a").and_then(Value::as_str) != Some("mk:s2")
                            && l.get("b").and_then(Value::as_str) != Some("mk:s2")
                    })
                })
        }),
        "no stale mk:s2 edge may remain in mk_links"
    );

    assert_eq!(
        db.auctions.get(aid(1)?).map(|a| a.status.as_str()),
        Some("cancelled")
    );
    assert_eq!(
        db.auctions
            .get(aid(1)?)
            .and_then(|a| a.extras.get("cancel_reason"))
            .and_then(Value::as_str),
        Some("sect_fallen")
    );
    assert_eq!(
        db.auctions.get(aid(2)?).map(|a| a.status.as_str()),
        Some("cancelled")
    );
    assert_eq!(
        db.auctions.get(aid(3)?).map(|a| a.status.as_str()),
        Some("announced")
    );
    assert_eq!(
        db.items.get(lot_item).and_then(|i| i.owner_id.as_deref()),
        Some("p1"),
        "cancelled auction lot item must return to consignor"
    );
    assert!((db.ledger.balance(&Holder::Player) - 1000.0).abs() < 1e-6);
    assert!(
        db.ledger
            .balance(&Holder::Pool(MarketKey("s2".to_owned())))
            .abs()
            < 1e-6
    );
    assert!(
        db.ledger
            .balance(&Holder::Stash(MarketKey("s2".to_owned())))
            .abs()
            < 1e-6
    );
    let pool1_after = db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned())));
    assert!(((pool1_after - pool1_before) - 850.0).abs() < 1e-6);
    assert!(db.ledger_gap().abs() < 1e-6);

    // Case B: Array own_mk.regions -> Object dst_mk.regions must NOT wipe existing dst_mk.regions.
    let (mut db_arr, _, s2_arr, _, _) = mk_demotion_world(json!(["r2", "r3"]))?;
    let out_b = tick_annual_spring(&mut db_arr, 1205, 7, &cfg);
    assert!(out_b.demoted_sects.contains(&s2_arr));
    assert!(!db_arr.markets.contains_key("mk:s2"));
    let s1_regs_b = db_arr
        .markets
        .get("mk:s1")
        .and_then(|m| m.fields.get("regions"))
        .and_then(Value::as_object)
        .must("mk:s1 regions must stay Object")?;
    assert_eq!(s1_regs_b.get("r1"), Some(&json!({"acc": 0.9})));
    assert_eq!(s1_regs_b.get("r2"), Some(&json!({"acc": 1.0})));
    assert_eq!(s1_regs_b.get("r3"), Some(&json!({"acc": 1.0})));

    // Case C: Regionless demotion exercises direct mk_links edge stripping in detach_demoted_sect_market.
    let (mut db_c, _, s2_c, _, _) = mk_demotion_world(json!({}))?;
    for rid_k in [rid(2)?, rid(3)?] {
        if let Some(r) = db_c.regions.get_mut(rid_k) {
            r.holder = Some(json!("s1"));
        }
    }
    if let Some(pl) = db_c.places.get_mut(plid(2)?) {
        pl.holder = Some(json!("s1"));
        pl.territory = Some(json!("s1"));
    }
    let out_c = tick_annual_spring(&mut db_c, 1205, 7, &cfg);
    assert!(out_c.demoted_sects.contains(&s2_c));
    assert!(!db_c.markets.contains_key("mk:s2"));
    let mk_links_c = db_c.markets.get("mk_links").must("mk_links preserved")?;
    assert!(!mk_links_c.fields.contains_key("sig"));
    let links_c = mk_links_c
        .fields
        .get("links")
        .and_then(Value::as_array)
        .must("mk_links links array")?;
    assert_eq!(links_c.len(), 1, "only mk:s1 <-> mk:s3 edge may remain");
    assert_eq!(links_c[0].get("a"), Some(&json!("mk:s1")));
    assert_eq!(links_c[0].get("b"), Some(&json!("mk:s3")));
    Ok(())
}

#[test]
fn w22_p1_st18_mortal_auction_vol_counts_pre_rollover_settlement_once_without_double_counting()
-> Res {
    let mut db = WorldDb::new();
    let player = pid(1)?;
    let mut p_rec = mk_person("p1", "Mortal Hero", 2, None, Some("l1"));
    p_rec.is_player = true;
    db.upsert_person(player, p_rec);
    db.ledger.set_player_id_raw(Some(player));

    let settle_abs = 1205_i64 * 4 + 1;
    // Two auctions settled during mortal turn `settle_abs` (one live attendance, one S0_auctions).
    for (id_n, s_abs, hammer) in [
        (1, settle_abs, 1200.0),
        (2, settle_abs, 800.0),
        (3, settle_abs - 1, 5000.0),
    ] {
        let mut auc = AuctionRecord {
            id: format!("c{id_n}"),
            status: "settled".to_owned(),
            settled_season: Some(s_abs),
            lots: vec![json!({"lot_id": "lot_1", "status": "sold", "hammer": hammer})],
            ..AuctionRecord::default()
        };
        auc.extras.insert("settled_season".to_owned(), json!(s_abs));
        auc.extras.insert("total_hammer".to_owned(), json!(hammer));
        db.upsert_auction(aid(id_n)?, auc);
    }

    // S10b runs post-rollover at `settle_abs + 1` (year 1205, season 2).
    let res_t1 = collect_season_stats_and_ht_falls(
        &mut db,
        &SeasonStatsInput {
            year: 1205,
            season: 2,
            births: 0,
            war_deaths: 0,
            agency_deaths: 0,
            season_event_ids: &[],
        },
    );
    assert!(
        (res_t1.stats.auction_vol - 2000.0).abs() < 1e-6,
        "mortal S10b must count S0/player-attended auctions settled at cur_abs - 1: got {}",
        res_t1.stats.auction_vol
    );

    // Next season S10b (`settle_abs + 2`, season 3) must NOT double-count those auctions.
    let res_t2 = collect_season_stats_and_ht_falls(
        &mut db,
        &SeasonStatsInput {
            year: 1205,
            season: 3,
            births: 0,
            war_deaths: 0,
            agency_deaths: 0,
            season_event_ids: &[],
        },
    );
    assert!(
        res_t2.stats.auction_vol.abs() < 1e-6,
        "next season must not double-count previous auctions: got {}",
        res_t2.stats.auction_vol
    );
    Ok(())
}

#[test]
fn w22_p1_st19_power_score_active_sites_and_completed_gp_use_real_sites_and_paying_sect() -> Res {
    let mut db = WorldDb::new();
    let (s1, s2) = (sid(1)?, sid(2)?);
    let (r1, v1) = (rid(1)?, vid(1)?);
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "r1".to_owned(),
            holder: Some(json!("s1")),
            places: vec!["l1".to_owned()],
            ..RegionRecord::default()
        },
    );
    db.provinces.insert_with_id(
        v1,
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "v1".to_owned(),
            region_id: "r1".to_owned(),
            places: vec!["l1".to_owned()],
            ..ProvinceRecord::default()
        },
    );
    for (s, id_s) in [(s1, "s1"), (s2, "s2")] {
        db.sects.insert_with_id(
            s,
            SectRecord {
                id: id_s.to_owned(),
                name: id_s.to_owned(),
                status: Some("active".to_owned()),
                kind: Some("great".to_owned()),
                ..SectRecord::default()
            },
        );
    }

    let (base_s1, _) = compute_power_score(&db, s1);
    let (base_s2, _) = compute_power_score(&db, s2);

    // 4 non-qualifying places held by s1: plain town, empty site {}, hidden site, ruined site.
    db.upsert_place(
        plid(1)?,
        PlaceRecord {
            id: "l1".to_owned(),
            region_id: Some("r1".to_owned()),
            province_id: Some("v1".to_owned()),
            holder: Some(json!("s1")),
            hidden: Some(false),
            site: None,
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        plid(2)?,
        PlaceRecord {
            id: "l2".to_owned(),
            holder: Some(json!("s1")),
            hidden: Some(false),
            site: Some(json!({})),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        plid(3)?,
        PlaceRecord {
            id: "l3".to_owned(),
            holder: Some(json!("s1")),
            hidden: Some(true),
            site: Some(json!({"kind": "spirit_mine"})),
            ..PlaceRecord::default()
        },
    );
    let mut ruined_extras = OrdMap::new();
    ruined_extras.insert("status".to_owned(), json!("ruined"));
    db.upsert_place(
        plid(4)?,
        PlaceRecord {
            id: "l4".to_owned(),
            holder: Some(json!("s1")),
            hidden: Some(false),
            site: Some(json!({"kind": "spirit_mine"})),
            extras: ruined_extras,
            ..PlaceRecord::default()
        },
    );
    let (after_non_sites, _) = compute_power_score(&db, s1);
    assert!(
        (after_non_sites - base_s1).abs() < 1e-6,
        "non-sites / empty / hidden / ruined places must add 0 active_sites score"
    );

    // 1 real visible non-ruined resource site -> +1.6 * 45.0 = +72.0.
    db.upsert_place(
        plid(5)?,
        PlaceRecord {
            id: "l5".to_owned(),
            holder: Some(json!("s1")),
            hidden: Some(false),
            site: Some(json!({"kind": "spirit_mine", "grade": 2})),
            ..PlaceRecord::default()
        },
    );
    let (after_real_site, _) = compute_power_score(&db, s1);
    assert!(
        ((after_real_site - base_s1) - 72.0).abs() < 1e-6,
        "one real active site must add exactly +72.0: got {}",
        after_real_site - base_s1
    );

    // Completed GP founded by deposed s2, now at s1's place l1 -> s1 gets +288.0, s2 gets +0.0.
    db.great_projects.insert(
        "gp_1".to_owned(),
        GreatProjectRecord {
            id: "gp_1".to_owned(),
            kind: "linh_dien".to_owned(),
            place_id: "l1".to_owned(),
            province_id: "v1".to_owned(),
            founder_sect_id: Some("s2".to_owned()),
            stage: 5,
            damaged_stage: 0,
            standing_state: "intact".to_owned(),
            ..GreatProjectRecord::default()
        },
    );
    let (s1_with_gp, _) = compute_power_score(&db, s1);
    let (s2_with_gp, _) = compute_power_score(&db, s2);
    assert!(
        ((s1_with_gp - after_real_site) - 288.0).abs() < 1e-6,
        "current paying_sect s1 must get +288.0 for conquered completed GP: got {}",
        s1_with_gp - after_real_site
    );
    assert!(
        (s2_with_gp - base_s2).abs() < 1e-6,
        "deposed founder s2 must get +0.0 for conquered completed GP: got {}",
        s2_with_gp - base_s2
    );
    Ok(())
}

#[test]
fn w22_p1_st20_same_season_arc_close_to_forced_arc_persists_new_actor_claims() -> Res {
    let mut db = WorldDb::new();
    let (p2, p3, p4) = (pid(2)?, pid(3)?, pid(4)?);
    let mut rec_p2 = mk_person("p2", "Actor A", 2, Some("s1"), Some("l1"));
    rec_p2
        .extras
        .insert("forced_arc_family".to_owned(), json!("prodigy_rivalry"));
    db.upsert_person(p2, rec_p2);
    db.upsert_person(p3, mk_person("p3", "Actor B", 2, Some("s1"), Some("l1")));
    db.upsert_person(p4, mk_person("p4", "Actor C", 2, Some("s1"), Some("l1")));

    let abs_s = 1205_i64 * 4;
    let mut w_arcs = OrdMap::new();
    w_arcs.insert(
        "active".to_owned(),
        json!([{
            "arc_id": "arc_old",
            "family": "prodigy_rivalry",
            "variant_id": "prodigy_rivalry_v1",
            "state": "STAGE_ACTIVE",
            "stage": 4,
            "roles": { "lead_a": "p2", "lead_b": "p3" },
            "stage_entered_season": abs_s - 4,
            "next_eligible_season": abs_s
        }]),
    );
    w_arcs.insert(
        "actor_claims".to_owned(),
        json!({
            "p2": { "owner": "arc", "ref_id": "arc_old", "until_season": abs_s + 12 },
            "p3": { "owner": "arc", "ref_id": "arc_old", "until_season": abs_s + 12 }
        }),
    );
    db.world.w_npc_arcs = Some(w_arcs);

    let mut claims = ActorClaims::new();
    claims.upsert_from_db(p2, "arc_old", abs_s + 12);
    claims.upsert_from_db(p3, "arc_old", abs_s + 12);

    let mut engine = NpcArcEngine::new(80, 0.35)
        .with_tuning(16, 64, 1.0, 0.0)
        .with_seeding_caps(0, 0);
    let mut ctx = mk_ctx(1205, 0, 42, None);
    let res = engine.tick_season_for(&mut db, &[p2, p3, p4], &mut claims, &mut ctx);
    assert_eq!(res.seeded, 1, "forced arc for p2 must seed in same season");

    let ac = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(Value::as_object)
        .must("actor_claims")?;
    let expected_new = format!("arc_forced_{abs_s}_2");
    assert_eq!(
        ac.get("p2")
            .and_then(|v| v.get("ref_id"))
            .and_then(Value::as_str),
        Some(expected_new.as_str()),
        "P1-ST20: claim_clears must run before claim_writes so new forced arc claim persists"
    );
    let other_partner_claimed = ac
        .get("p3")
        .or_else(|| ac.get("p4"))
        .and_then(|v| v.get("ref_id"))
        .and_then(Value::as_str)
        == Some(expected_new.as_str());
    assert!(
        other_partner_claimed,
        "new forced arc partner must also hold claim"
    );
    assert!(
        ac.values()
            .all(|v| v.get("ref_id").and_then(Value::as_str) != Some("arc_old")),
        "old closed arc_old claim must be cleared"
    );
    Ok(())
}

#[test]
fn w22_p1_st21_pair_cooldown_honors_both_numeric_and_lexicographic_key_orders() -> Res {
    let mut db = WorldDb::new();
    let (p446, p1996) = (pid(446)?, pid(1996)?);
    db.upsert_person(p446, mk_person("p446", "A", 2, Some("s1"), Some("l1")));
    db.upsert_person(p1996, mk_person("p1996", "B", 2, Some("s1"), Some("l1")));
    let abs_s = 1205_i64 * 4;
    let mut w_arcs = OrdMap::new();
    // Lexicographically ordered key (`"p1996|p446"`) where numeric order is `"p446|p1996"`.
    w_arcs.insert(
        "pair_cooldowns".to_owned(),
        json!({ "p1996|p446": abs_s + 20 }),
    );
    db.world.w_npc_arcs = Some(w_arcs);

    let mut engine = NpcArcEngine::new(80, 0.35).with_seeding_caps(2, 2);
    // Try many seeds so both (p1996, p446) and (p446, p1996) draw orders occur.
    for seed in 1_u64..=24 {
        let mut claims = ActorClaims::new();
        let mut ctx = mk_ctx(1205, 0, seed, None);
        let res = engine.tick_season_for(&mut db, &[p446, p1996], &mut claims, &mut ctx);
        assert_eq!(
            res.seeded, 0,
            "seed {seed}: active lexicographic pair cooldown p1996|p446 must block seeding"
        );
    }

    // Expire cooldown -> pair must now be eligible to seed.
    if let Some(m) = db.world.w_npc_arcs.as_mut() {
        m.insert(
            "pair_cooldowns".to_owned(),
            json!({ "p1996|p446": abs_s - 1 }),
        );
    }
    let mut seeded_any = false;
    for seed in 1_u64..=24 {
        let mut claims = ActorClaims::new();
        let mut ctx = mk_ctx(1205, 0, seed, None);
        let res = engine.tick_season_for(&mut db, &[p446, p1996], &mut claims, &mut ctx);
        if res.seeded > 0 {
            seeded_any = true;
            break;
        }
    }
    assert!(seeded_any, "pair must seed once cooldown expires");
    Ok(())
}

#[test]
fn w22_p1_st22_war_metrics_and_recent_wins_recognize_d_defender_key() -> Res {
    let mut db = WorldDb::new();
    let (s1, s2, s3) = (sid(1)?, sid(2)?, sid(3)?);
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Righteous Sect".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            alignment: Some("chinh".to_owned()),
            ..SectRecord::default()
        },
    );
    db.sects.insert_with_id(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            name: "Demonic Sect".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            alignment: Some("ma".to_owned()),
            ..SectRecord::default()
        },
    );
    db.sects.insert_with_id(
        s3,
        SectRecord {
            id: "s3".to_owned(),
            name: "Neutral Righteous".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            alignment: Some("chinh".to_owned()),
            ..SectRecord::default()
        },
    );
    let mut ck = OrdMap::new();
    ck.insert("year".to_owned(), json!(1250));
    db.world.w_clock = Some(ck);

    // (A) `war_winner_sect_id` must credit defender `d` for `defender_won` and `failed` outcomes.
    let (score_before, _) = compute_power_score(&db, s2);
    let mut wl = OrdMap::new();
    wl.insert(
        "wars".to_owned(),
        json!([
            { "id": "w_def_1", "a": "s1", "d": "s2", "outcome": "defender_won", "end_year": 1248 },
            { "id": "w_def_2", "a": "s1", "d": "s2", "outcome": "failed", "end_year": 1249 }
        ]),
    );
    db.world.w_world_ledgers = Some(wl);
    let (score_after, _) = compute_power_score(&db, s2);
    assert!(
        ((score_after - score_before) - 125.0).abs() < 1e-6,
        "2 defender wins via 'd' key must add 1.25 * (2 * 50.0) = +125.0: got {}",
        score_after - score_before
    );

    // (B) Active war with demonic defender in `"d"` must raise `demon_war_share` (0.0 -> 1.0 -> +0.34).
    let run_era_shift = |defender_id: &str| -> Option<String> {
        let mut wdb = db.clone();
        // Add 4 living HT cultivators so `waning_qi` low-HT term stays 0, plus 2 collapsed sects.
        for i in 100..104_u32 {
            if let Some(hp) = PersonId::from_u32(i) {
                wdb.upsert_person(hp, mk_person(&format!("p{i}"), "HT", 4, Some("s1"), None));
            }
        }
        for (idx, id_s) in [(4, "s4"), (5, "s5")] {
            if let Some(xs) = SectId::from_u32(idx) {
                wdb.sects.insert_with_id(
                    xs,
                    SectRecord {
                        id: id_s.to_owned(),
                        status: Some("collapsing".to_owned()),
                        kind: Some("minor".to_owned()),
                        ..SectRecord::default()
                    },
                );
            }
        }
        let mut w_wars = OrdMap::new();
        w_wars.insert(
            "wars".to_owned(),
            json!([
                { "id": "w_act", "a": "s1", "d": defender_id, "status": "active", "start_year": 1249 }
            ]),
        );
        wdb.world.w_wars = Some(w_wars);
        let mut led = OrdMap::new();
        led.insert("active_era_id".to_owned(), json!("warring_sects"));
        led.insert("active_era_start_year".to_owned(), json!(1230));
        led.insert(
            "ruins".to_owned(),
            json!([{"year": 1248}, {"year": 1249}, {"year": 1249}]),
        );
        wdb.world.w_world_ledgers = Some(led);
        let cfg = DynamicAgesConfig {
            era_min_years: 10,
            era_soft_min_years: 10,
            era_max_years: 60,
            era_margin_hi: 0.0,
            era_margin_lo: 0.0,
            era_score_floor: 0.85,
            ..DynamicAgesConfig::default()
        };
        tick_annual_spring(&mut wdb, 1250, 3, &cfg).era_shifted_to
    };
    let shift_demon_d = run_era_shift("s2");
    let shift_chinh_d = run_era_shift("s3");
    assert_eq!(
        shift_demon_d.as_deref(),
        Some("demon_tide"),
        "active war with demonic defender in 'd' must push demon_tide over floor"
    );
    assert_ne!(
        shift_chinh_d.as_deref(),
        Some("demon_tide"),
        "active war with righteous defender in 'd' must not get demon_war_share boost"
    );
    Ok(())
}

#[test]
fn w22_p1_st23_take_protege_rebuilds_evicted_lineage_and_enforces_bonds_ancestors_and_realm() -> Res
{
    let mut db = WorldDb::new();
    let master = pid(10)?;
    let elder_same_sect = pid(11)?;
    let spouse = pid(12)?;
    let sworn = pid(13)?;
    let kin_child = pid(14)?;
    let feud_rival = pid(15)?;
    let grand_master = pid(16)?;
    let direct_master = pid(17)?;
    let valid_junior = pid(18)?;

    // Master has evicted/dangling su_mon_lineage_id + depth-2 ancestor chain (p16 -> p17 -> p10).
    let mut m_rec = mk_person("p10", "Master Lin", 2, Some("s1"), Some("l1"));
    m_rec.su_mon_lineage_id = Some("lin_su_mon_evicted".to_owned());
    m_rec.master_id = Some("p17".to_owned());
    m_rec.spouse_id = Some("p12".to_owned());
    m_rec.agent = Some(json!({
        "milestone": {
            "kind": "take_protege",
            "primary": "took_protege",
            "started_season": 4796,
            "finish_season": 4800,
            "is_sc": true
        }
    }));
    db.upsert_person(master, m_rec);

    // 1. Higher-realm same-sect elder (would have won tier 2 before fix).
    db.upsert_person(
        elder_same_sect,
        mk_person("p11", "High Elder", 3, Some("s1"), Some("l1")),
    );
    // 2. Spouse in same sect.
    let mut sp_rec = mk_person("p12", "Spouse", 1, Some("s1"), Some("l1"));
    sp_rec.spouse_id = Some("p10".to_owned());
    db.upsert_person(spouse, sp_rec);
    // 3. Sworn sibling in same sect.
    db.upsert_person(
        sworn,
        mk_person("p13", "Sworn Sib", 1, Some("s1"), Some("l1")),
    );
    db.upsert_tie(
        tid(1)?,
        TieRecord {
            id: "t1".to_owned(),
            a: "p10".to_owned(),
            b: "p13".to_owned(),
            pin: Some(json!({"ket_nghia": true})),
            ..TieRecord::default()
        },
    );
    // 4. Kin (child) in same sect.
    let mut kin_rec = mk_person("p14", "Child", 1, Some("s1"), Some("l1"));
    kin_rec.parent_id = Some("p10".to_owned());
    db.upsert_person(kin_child, kin_rec);
    // 5. Feud rival in same sect.
    db.upsert_person(
        feud_rival,
        mk_person("p15", "Feud Rival", 1, Some("s1"), Some("l1")),
    );
    db.upsert_tie(
        tid(2)?,
        TieRecord {
            id: "t2".to_owned(),
            a: "p10".to_owned(),
            b: "p15".to_owned(),
            feud: Some(json!({"p10": {"cause": "murder"}})),
            ..TieRecord::default()
        },
    );
    // 6. Depth-2 ancestor (`p16` -> `p17` -> `p10`) with no master_id and lower realm.
    db.upsert_person(
        grand_master,
        mk_person("p16", "Grandmaster", 1, Some("s1"), Some("l1")),
    );
    let mut dm_rec = mk_person("p17", "Direct Master", 2, Some("s1"), Some("l1"));
    dm_rec.master_id = Some("p16".to_owned());
    db.upsert_person(direct_master, dm_rec);
    // 7. Only valid candidate (tier 0 distant junior, realm <= 2).
    db.upsert_person(
        valid_junior,
        mk_person("p18", "Valid Junior", 1, None, Some("l9")),
    );

    let ctx = mk_ctx(1200, 0, 17, None);
    let mut ms_res = MilestoneResult::default();
    step_milestones_for(&mut db, &[master], &ctx, &mut ms_res);
    assert_eq!(ms_res.resolved, 1);

    let m_after = db.people.get(master).must("master")?;
    let new_lid = m_after
        .su_mon_lineage_id
        .as_deref()
        .must("rebuilt su_mon_lineage_id")?
        .to_owned();
    assert_ne!(
        new_lid, "lin_su_mon_evicted",
        "evicted su_mon_lineage_id must be replaced with freshly registered lineage"
    );
    let lin_store = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("dao_lineages"))
        .and_then(Value::as_object)
        .must("dao_lineages store")?;
    assert!(lin_store.contains_key(&new_lid));

    for bad in [
        elder_same_sect,
        spouse,
        sworn,
        kin_child,
        feud_rival,
        grand_master,
        direct_master,
    ] {
        let rec = db.people.get(bad).must("bad candidate")?;
        assert_ne!(
            rec.master_id.as_deref(),
            Some("p10"),
            "excluded candidate {} must NOT be adopted as protege",
            rec.id
        );
        assert_ne!(rec.su_mon_lineage_id.as_deref(), Some(new_lid.as_str()));
    }
    let vj = db.people.get(valid_junior).must("valid_junior")?;
    assert_eq!(vj.master_id.as_deref(), Some("p10"));
    assert_eq!(vj.su_mon_lineage_id.as_deref(), Some(new_lid.as_str()));
    assert!(
        dao_lineages::get_lineage_bonus(&db, vj).cult_bonus >= 0.0,
        "valid junior must be cleanly enrolled"
    );
    Ok(())
}

#[test]
fn w22_p1_st24_hoa_than_war_casualty_not_double_counted_in_deaths_viol() -> Res {
    let mut db = WorldDb::new();
    let l1 = plid(1)?;
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Peak".to_owned(),
            ..PlaceRecord::default()
        },
    );
    let ht_war = pid(2)?;
    let mut ht_rec = mk_person("p2", "Slain HT", 4, Some("s1"), Some("l1"));
    ht_rec.alive = false;
    db.upsert_person(ht_war, ht_rec);

    let duel_dead = pid(3)?;
    let mut d_rec = mk_person("p3", "Duel Casualty", 2, Some("s1"), Some("l1"));
    d_rec.alive = false;
    db.upsert_person(duel_dead, d_rec);

    let e_war = eid(1)?;
    db.upsert_event(
        e_war,
        EventRecord {
            id: "e1".to_owned(),
            year: 1210,
            season: 1,
            event_type: Some("npc_agency_death".to_owned()),
            people: vec![json!("p2")],
            places: vec![json!("l1")],
            data: Some(json!({
                "victim_id": "p2",
                "dead": "p2",
                "lethal": true,
                "cause": "war",
                "realm_index": 4
            })),
            ..EventRecord::default()
        },
    );
    let e_duel = eid(2)?;
    db.upsert_event(
        e_duel,
        EventRecord {
            id: "e2".to_owned(),
            year: 1210,
            season: 1,
            event_type: Some("npc_agency_death".to_owned()),
            people: vec![json!("p3")],
            places: vec![json!("l1")],
            data: Some(json!({
                "victim_id": "p3",
                "dead": "p3",
                "lethal": true,
                "cause": "duel",
                "realm_index": 2
            })),
            ..EventRecord::default()
        },
    );

    let res = collect_season_stats_and_ht_falls(
        &mut db,
        &SeasonStatsInput {
            year: 1210,
            season: 1,
            births: 0,
            war_deaths: 1,
            agency_deaths: 0,
            season_event_ids: &[e_war, e_duel],
        },
    );
    assert_eq!(
        res.stats.deaths_viol, 2,
        "P1-ST24: Hoa Than war death must not be double-counted (1 war + 1 duel = 2, not 3)"
    );
    let has_ht_ruin = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("ruins"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter()
                .any(|r| r.get("kind").and_then(Value::as_str) == Some("ht_fall"))
        });
    assert!(
        has_ht_ruin,
        "Hoa Than war death must still trigger ht_fall ruin formation"
    );
    Ok(())
}
