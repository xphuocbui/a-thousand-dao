//! Wave 13 Lane 4B mandatory regression tests — Agency, Dynamic Ages & Evergreen
//! (`RC6-04-P0-07`, `P1-29..P1-34`, `P1-38..P1-41`, `P1-43..P1-44`, `P2-26..P2-30`, `P3-08`, `P3-10..P3-14`).

use serde_json::{Value, json};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::{
    ItemRecord, MarketRecord, PersonRecord, PlaceRecord, RatingRecord, RegionRecord, SectRecord,
    TieRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::agency::{
    AgencyConfig, DynamicAgesConfig, derived_floor, downsample_annual_series, form_ruin,
    preview_arc_loser_fatal_prob, tick_annual_spring, tick_s8_3_agency_cached,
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

impl<T, E: std::error::Error + 'static> MustExt<T> for Result<T, E> {
    fn must(self, _msg: &str) -> Res<T> {
        self.map_err(Into::into)
    }
}

fn make_ctx(year: i32, season: u32, seed: u64, player_id: Option<PersonId>) -> TickCtx {
    TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id,
        observer_only: false,
        news: Vec::new(),
    }
}

#[test]
fn w13_4b_tier2_ambition_selects_cultivate_diligently() -> Res {
    let mut db = WorldDb::new();
    let l1 = PlaceId::from_u32(1).must("l1")?;
    let l2 = PlaceId::from_u32(2).must("l2")?;
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "L1".to_owned(),
            open: Some(json!(true)),
            hidden: Some(false),
            tile: Some(json!([10, 10])),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "L2".to_owned(),
            open: Some(json!(true)),
            hidden: Some(false),
            tile: Some(json!([12, 10])),
            ..PlaceRecord::default()
        },
    );
    // Spawn 200 Tier-2 cultivators (realm 0, no sect rank, no named items, pre-seeded with `agent` so clearing is observable).
    for i in 1..=200_u32 {
        let pid = PersonId::from_u32(i).must("pid")?;
        db.upsert_person(
            pid,
            PersonRecord {
                id: format!("p{i}"),
                name: format!("Tu Sĩ {i}"),
                alive: true,
                age: 22.0,
                realm_index: 0,
                location_id: Some("l1".to_owned()),
                agent: Some(json!({ "tier": 2, "sticky_tier": 2, "state": "PURSUING_LOCAL" })),
                ..PersonRecord::default()
            },
        );
        db.ledger.seed_balance(&Holder::Npc(pid), 50.0);
    }
    let people: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people, &[]);

    let mut cfg = AgencyConfig {
        cadences: [1, 1, 1],
        max_encounters_per_season: 0,
        arc_hard_max: 0,
        ..AgencyConfig::default()
    };
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1200, 0, 42, None);
    let _ = &mut cfg;
    let _ = tick_s8_3_agency_cached(&mut db, &mut claims, &cfg, &mut ctx);

    let cleared = (1..=200_u32)
        .filter(|&i| {
            PersonId::from_u32(i)
                .and_then(|pid| db.people.get(pid))
                .is_some_and(|p| p.agent.is_none())
        })
        .count();
    assert!(
        cleared > 120,
        "expected > 60% (>120/200) of Tier-2 cultivators to select cultivate_diligently & clear agent, got {cleared}/200"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_arc_mortality_talisman_typed_injury_reckless() -> Res {
    let mut db = WorldDb::new();
    let p1 = PersonId::from_u32(1).must("p1")?;
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Đấu Sĩ".to_owned(),
            alive: true,
            realm_index: 0,
            ..PersonRecord::default()
        },
    );
    let mut base_by_kind = OrdMap::new();
    base_by_kind.insert("vendetta_ambush".to_owned(), 0.40);
    let realm_esc = [0.0, 0.10, 0.22, 0.35, 0.45];

    let baseline = preview_arc_loser_fatal_prob(
        &db,
        p1,
        "vendetta_ambush",
        1250,
        0.40,
        &base_by_kind,
        realm_esc,
    );
    assert!((baseline - 0.40).abs() < 1e-6);

    // 1. Canonical escape talisman `than_hanh` grants +0.25 mitigation -> 0.40 * (1 - 0.25) = 0.30.
    let tid = ItemId::from_raw(1).must("i1")?;
    db.upsert_item(
        tid,
        ItemRecord {
            id: "i1".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("talisman".to_owned()),
            template_id: Some("than_hanh".to_owned()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let with_tal = preview_arc_loser_fatal_prob(
        &db,
        p1,
        "vendetta_ambush",
        1250,
        0.40,
        &base_by_kind,
        realm_esc,
    );
    assert!((with_tal - 0.30).abs() < 1e-6, "got {with_tal}");

    // Excluded when `is_phu_bao == Some(true)` or `reserved == Some(true)`.
    db.items.get_mut(tid).must("it")?.is_phu_bao = Some(true);
    let pb_ignored = preview_arc_loser_fatal_prob(
        &db,
        p1,
        "vendetta_ambush",
        1250,
        0.40,
        &base_by_kind,
        realm_esc,
    );
    assert!((pb_ignored - 0.40).abs() < 1e-6);
    db.items.get_mut(tid).must("it")?.is_phu_bao = Some(false);
    db.items.get_mut(tid).must("it")?.reserved = Some(true);
    let res_ignored = preview_arc_loser_fatal_prob(
        &db,
        p1,
        "vendetta_ambush",
        1250,
        0.40,
        &base_by_kind,
        realm_esc,
    );
    assert!((res_ignored - 0.40).abs() < 1e-6);

    // 2. Typed `injured_seasons = Some(2)` (-0.15) + reckless `"bloodthirsty"` (-0.15) => escape_mit = -0.30 => 0.40 * 1.30 = 0.52.
    db.people.get_mut(p1).must("p1")?.injured_seasons = Some(2);
    db.people
        .get_mut(p1)
        .must("p1")?
        .traits
        .push(json!("bloodthirsty"));
    let hurt_reckless = preview_arc_loser_fatal_prob(
        &db,
        p1,
        "vendetta_ambush",
        1250,
        0.40,
        &base_by_kind,
        realm_esc,
    );
    assert!(
        (hurt_reckless - 0.52).abs() < 1e-6,
        "typed injury + bloodthirsty must yield 0.52, got {hurt_reckless}"
    );
    Ok(())
}

#[test]
fn w13_4b_agency_skips_hidden_places_and_writes_cooldowns() -> Res {
    let mut db = WorldDb::new();
    let l1 = PlaceId::from_u32(1).must("l1")?;
    let l_hid = PlaceId::from_u32(2).must("l2")?;
    let l_closed = PlaceId::from_u32(3).must("l3")?;
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Open Town".to_owned(),
            open: Some(json!(true)),
            hidden: Some(false),
            tile: Some(json!([0, 0])),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l_hid,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Hidden Realm".to_owned(),
            open: Some(json!(true)),
            hidden: Some(true),
            tile: Some(json!([5, 0])),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l_closed,
        PlaceRecord {
            id: "l3".to_owned(),
            name: "Closed Gate".to_owned(),
            open: Some(json!(false)),
            hidden: Some(false),
            tile: Some(json!([6, 0])),
            ..PlaceRecord::default()
        },
    );

    let p_player = PersonId::from_u32(1).must("p1")?;
    let p_top = PersonId::from_u32(2).must("p2")?;
    let p_tied = PersonId::from_u32(3).must("p3")?;
    let p_prod = PersonId::from_u32(4).must("p4")?;
    for (pid, is_pl) in [
        (p_player, true),
        (p_top, false),
        (p_tied, false),
        (p_prod, false),
    ] {
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: pid.to_string(),
                alive: true,
                is_player: is_pl,
                realm_index: 0,
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
        db.ledger.seed_balance(&Holder::Npc(pid), 500.0);
    }
    db.ledger.set_player_id_raw(Some(p_player));
    let people: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people, &[]);
    db.ratings.insert(
        "p2".to_owned(),
        RatingRecord {
            id: "p2".to_owned(),
            base: Some(1500.0),
            state: Some("rated".to_owned()),
            ..RatingRecord::default()
        },
    );
    db.upsert_tie(
        TieId::from_u32(1).must("t1")?,
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p3".to_owned(),
            ..TieRecord::default()
        },
    );
    let mut eg_map = OrdMap::new();
    eg_map.insert("active_prodigy_ids".to_owned(), json!(["p4"]));
    db.world
        .extras
        .insert("w_evergreen_cycles".to_owned(), eg_map);

    // Top-50 (`p2`) & player-tie (`p3`) hold floor `<= 1`; active prodigy (`p4`) holds floor `0`.
    assert_eq!(derived_floor(db.people.get(p_top).must("p2")?, &db), 1);
    assert_eq!(derived_floor(db.people.get(p_tied).must("p3")?, &db), 1);
    assert_eq!(derived_floor(db.people.get(p_prod).must("p4")?, &db), 0);

    // Force `seek_treasure` (travel goal with cooldown = 8) on `p2`: must never route to `l2`/`l3` AND must write `goal_cooldowns["seek_treasure"]`.
    let mut cfg = AgencyConfig {
        cadences: [1, 1, 1],
        max_encounters_per_season: 0,
        arc_hard_max: 0,
        ..AgencyConfig::default()
    };
    cfg.ambitions.retain(|a| a.id == "seek_treasure");
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1200, 0, 11, Some(p_player));
    let _ = tick_s8_3_agency_cached(&mut db, &mut claims, &cfg, &mut ctx);

    let ag = db
        .people
        .get(p_top)
        .and_then(|p| p.agent.as_ref())
        .and_then(Value::as_object)
        .must("agent written")?;
    assert!(
        ag.get("travel").is_none(),
        "agency must never route to hidden (l2) or closed (l3) places"
    );
    assert_eq!(
        ag.get("goal_cooldowns")
            .and_then(|c| c.get("seek_treasure"))
            .and_then(Value::as_i64),
        Some(4808),
        "goal_cooldowns must persist abs_season + cooldown_seasons"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_dynamic_ages_gp_hysteresis_and_demotion_disjunction() -> Res {
    let mut db = WorldDb::new();
    let cfg = DynamicAgesConfig {
        demote_sustain_years: 1,
        gp_entry_hysteresis_margin: 0.12,
        gp_reentry_cooldown_seasons: 40,
        ..DynamicAgesConfig::default()
    };

    // Seed 7 Great Sects (`s1..s6` incumbents, `s7` challenger with 1.05x of s6, plus `s8` landless/elderless GP with 60 weak members).
    for i in 1..=8_u32 {
        let sid = SectId::from_u32(i).must("sid")?;
        let pl_id = PlaceId::from_u32(i).must("pl")?;
        let r_id = RegionId::from_u32(i).must("rid")?;
        db.upsert_place(
            pl_id,
            PlaceRecord {
                id: format!("l{i}"),
                name: format!("HQ {i}"),
                region_id: Some(format!("r{i}")),
                ..PlaceRecord::default()
            },
        );
        db.regions.insert_with_id(
            r_id,
            RegionRecord {
                id: format!("r{i}"),
                name: format!("R{i}"),
                holder: if i == 8 {
                    None
                } else {
                    Some(json!(format!("s{i}")))
                },
                ..RegionRecord::default()
            },
        );
        db.sects.insert_with_id(
            sid,
            SectRecord {
                id: format!("s{i}"),
                name: format!("Sect {i}"),
                status: Some("active".to_owned()),
                kind: Some("great".to_owned()),
                hq_place_id: Some(format!("l{i}")),
                ..SectRecord::default()
            },
        );
        let treasury = match i {
            1..=5 => 80_000.0,
            6 => 10_000.0,
            7 => 11_000.0, // ~1.05x score of s6 (< +12% hysteresis)
            _ => 100.0,    // s8 weak & landless & 0 high elders
        };
        db.ledger.seed_balance(&Holder::Sect(sid), treasury);
        let mut p_base = i * 100;
        if i <= 7 {
            for _k in 0..3 {
                p_base += 1;
                let pid = PersonId::from_u32(p_base).must("p")?;
                db.upsert_person(
                    pid,
                    PersonRecord {
                        id: pid.to_string(),
                        name: pid.to_string(),
                        alive: true,
                        realm_index: 3,
                        sect_id: Some(format!("s{i}")),
                        location_id: Some(format!("l{i}")),
                        ..PersonRecord::default()
                    },
                );
            }
        } else {
            // s8 has 60 realm-0 members (`>= demote_min_members = 45`), 0 high elders, 0 regions -> MUST demote!
            for k in 0..60 {
                let pid = PersonId::from_u32(p_base + 1 + k).must("p")?;
                db.upsert_person(
                    pid,
                    PersonRecord {
                        id: pid.to_string(),
                        name: pid.to_string(),
                        alive: true,
                        realm_index: 0,
                        sect_id: Some("s8".to_owned()),
                        location_id: Some("l8".to_owned()),
                        ..PersonRecord::default()
                    },
                );
            }
        }
    }

    // Seed previous Top-6 (`s1..s6`) and put `s7` on `gp_exit_season` cooldown for first check.
    let prev_ranked = json!([
        {"rank": 1, "sect_id": "s1"}, {"rank": 2, "sect_id": "s2"},
        {"rank": 3, "sect_id": "s3"}, {"rank": 4, "sect_id": "s4"},
        {"rank": 5, "sect_id": "s5"}, {"rank": 6, "sect_id": "s6"}
    ]);
    let mut led_map = OrdMap::new();
    led_map.insert(
        "great_powers".to_owned(),
        json!({ "ranked": prev_ranked, "gp_exit_season": { "s7": 4790 } }),
    );
    db.world.w_world_ledgers = Some(led_map);
    let people: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
    let sects: Vec<_> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people, &sects);

    let out = tick_annual_spring(&mut db, 1200, 1, &cfg);
    let s8 = SectId::from_u32(8).must("s8")?;
    assert!(
        out.demoted_sects.contains(&s8),
        "0-region/0-elder GP s8 must demote even with 60 members"
    );
    assert_eq!(
        db.sects.get(s8).and_then(|s| s.kind.as_deref()),
        Some("minor")
    );
    // `s7` blocked both by `gp_exit_season` (4800 - 4790 = 10 < 40) AND by +12% hysteresis!
    let ranked_ids: Vec<String> = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("great_powers"))
        .and_then(|g| g.get("ranked"))
        .and_then(Value::as_array)
        .must("ranked")?
        .iter()
        .filter_map(|v| v.get("sect_id").and_then(Value::as_str).map(str::to_owned))
        .collect();
    assert!(ranked_ids.contains(&"s6".to_owned()));
    assert!(!ranked_ids.contains(&"s7".to_owned()));

    // Clear `gp_exit_season` so ONLY +12% hysteresis guards `s6` vs 1.05x `s7`!
    if let Some(gp) = db
        .world
        .w_world_ledgers
        .as_mut()
        .and_then(|l| l.get_mut("great_powers"))
        .and_then(Value::as_object_mut)
    {
        gp.insert("gp_exit_season".to_owned(), json!({}));
    }
    let _ = tick_annual_spring(&mut db, 1201, 1, &cfg);
    let ranked_ids_2: Vec<String> = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("great_powers"))
        .and_then(|g| g.get("ranked"))
        .and_then(Value::as_array)
        .must("ranked")?
        .iter()
        .filter_map(|v| v.get("sect_id").and_then(Value::as_str).map(str::to_owned))
        .collect();
    assert!(
        ranked_ids_2.contains(&"s6".to_owned()) && !ranked_ids_2.contains(&"s7".to_owned()),
        "+12% hysteresis must block 1.05x challenger s7 from displacing incumbent s6"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_ruin_status_ruined_and_detached_market_sweep() -> Res {
    let mut db = WorldDb::new();
    let r1 = RegionId::from_u32(1).must("r1")?;
    let s1 = SectId::from_u32(1).must("s1")?;
    let l1 = PlaceId::from_u32(1).must("l1")?;
    let l2 = PlaceId::from_u32(2).must("l2")?;
    let p1 = PersonId::from_u32(1).must("p1")?;
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "R1".to_owned(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "HQ Sect".to_owned(),
            status: Some("active".to_owned()),
            hq_place_id: Some("l2".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Normal Town".to_owned(),
            region_id: Some("r1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Sect HQ".to_owned(),
            region_id: Some("r1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Donor".to_owned(),
            alive: true,
            realm_index: 4,
            ..PersonRecord::default()
        },
    );
    // `mk:s1` is DETACHED, `mk:s2` is active continental fallback!
    let mut det_fields = OrdMap::new();
    det_fields.insert("detached".to_owned(), json!(true));
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: det_fields,
        },
    );
    db.markets.insert(
        "mk:s2".to_owned(),
        MarketRecord {
            id: "mk:s2".to_owned(),
            fields: OrdMap::new(),
        },
    );
    db.ledger.seed_balance(&Holder::Npc(p1), 2_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 100.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s2".to_owned())), 100.0);
    let people: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
    let sects: Vec<_> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people, &sects);

    // 1. Normal place stamps `"ruined"`; HQ stamps `"scarred_landmark"`.
    let r_norm = form_ruin(&mut db, "l1", "mega_battle", 1200, 0, Some(p1), 500.0);
    assert!(r_norm.ok);
    assert_eq!(
        db.places
            .get(l1)
            .and_then(|p| p.extras.get("status"))
            .and_then(Value::as_str),
        Some("ruined")
    );
    let r_hq = form_ruin(&mut db, "l2", "sect_fall", 1201, 0, None, 0.0);
    assert!(r_hq.ok);
    assert_eq!(
        db.places
            .get(l2)
            .and_then(|p| p.extras.get("status"))
            .and_then(Value::as_str),
        Some("scarred_landmark")
    );

    // 2. Evicting `r_norm` under tight `ruin_map_cap = 1, ruin_ledger_cap = 1` sweeps its 500 LT stash into active fallback `mk:s2` (NOT detached `mk:s1`)!
    let cfg = DynamicAgesConfig {
        ruin_map_cap: 1,
        ruin_ledger_cap: 1,
        ..DynamicAgesConfig::default()
    };
    let _ = sim_story::agency::dynamic_ages::form_ruin_with_cfg(
        &mut db,
        &sim_story::agency::dynamic_ages::RuinFormSpec {
            place_id: "l2",
            kind: "god_shatter",
            year: 1202,
            season: 0,
            source_person: None,
            divert_estate: 0.0,
        },
        &cfg,
    );
    assert!(
        (db.ledger.balance(&Holder::Pool(MarketKey("s2".to_owned()))) - 600.0).abs() < 1e-5,
        "detached mk:s1 must fall back to active mk:s2"
    );
    assert!((db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned()))) - 100.0).abs() < 1e-5);

    // P3-11: `fold_series_slice` left-pads shorter legacy columns cleanly.
    let mut ser = serde_json::Map::new();
    ser.insert(
        "years".to_owned(),
        json!([1200, 1201, 1202, 1203, 1204, 1205]),
    );
    ser.insert("resolution_years".to_owned(), json!([1, 1, 1, 1, 1, 1]));
    ser.insert("high_bt_4s".to_owned(), json!([2, 3]));
    downsample_annual_series(&mut ser, 1, 200);
    assert_eq!(ser["years"].as_array().must("y")?.len(), 2);
    assert_eq!(ser["high_bt_4s"].as_array().must("bt")?.len(), 2);

    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}
