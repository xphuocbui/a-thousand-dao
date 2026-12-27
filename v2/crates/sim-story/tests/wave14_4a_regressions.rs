//! Wave 14 Sub-Lane `4A` mandatory P0 + P1 regression tests (`1 P0 + P1-01..P1-05`).
//!
//! P1-06..P1-12 live in `wave14_4a_regressions_a2.rs`; P2 + P3 live in `wave14_4a_regressions_b.rs`.

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    DataVal, EventCheckDef, EventMetaRecord, EventRecord, EventTemplateDef, FsAssetSource,
    GameData, ItemRecord, MarketRecord, PersonRecord, PlaceRecord, RegionRecord, SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::cast_life::natal_sync::tick_s8_natal_sync;
use sim_story::data_cache::install_from_game_data;
use sim_story::events::convert::convert_event_template;
use sim_story::events::gates::{
    mark_template_fired, note_season_event, pacing_allows, season_event_count,
};
use sim_story::events::materialize::materialize_event;
use sim_story::events::mercy_perk::{MercyChoice, choose_mercy};
use sim_story::events::stories::{
    ChoiceOutcome, EventChoice, EventEffect, EventTemplate, LiveEvent,
};
use sim_story::events::{resolve_choice, resolve_choice_with_gd};
use sim_world::pruning::prune_expired_event_state;
use sim_world::tick_ctx::TickCtx;

type Res<T = ()> = Result<T, String>;

trait Must<T> {
    fn must(self, msg: &str) -> Res<T>;
}
impl<T> Must<T> for Option<T> {
    fn must(self, msg: &str) -> Res<T> {
        self.ok_or_else(|| msg.to_owned())
    }
}
impl<T, E: std::fmt::Display> Must<T> for Result<T, E> {
    fn must(self, msg: &str) -> Res<T> {
        self.map_err(|e| format!("{msg}: {e}"))
    }
}

fn nz(n: u32) -> std::num::NonZeroU32 {
    std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN)
}
fn pid(n: u32) -> PersonId {
    PersonId::new(nz(n))
}
fn plid(n: u32) -> PlaceId {
    PlaceId::new(nz(n))
}
fn sid(n: u32) -> SectId {
    SectId::new(nz(n))
}
fn rid(n: u32) -> RegionId {
    RegionId::new(nz(n))
}
fn iid(n: u32) -> ItemId {
    ItemId::new(nz(n))
}
fn eid(n: u32) -> EventId {
    EventId::new(nz(n))
}

fn load_gd() -> Res<GameData> {
    let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(&data_dir, None)).must("load assets/data")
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

fn make_person(n: u32, name: &str, gender: Option<&str>, realm: i64) -> PersonRecord {
    PersonRecord {
        id: pid(n).to_string(),
        name: name.to_owned(),
        alive: true,
        gender: gender.map(str::to_owned),
        realm_index: realm,
        age: 24.0,
        location_id: Some("l1".to_owned()),
        vitality: 1.0,
        ..PersonRecord::default()
    }
}

fn base_world() -> WorldDb {
    let mut db = WorldDb::new();
    for (n, cid) in [(1u32, 1i64), (2, 2)] {
        db.regions.insert_with_id(
            rid(n),
            RegionRecord {
                id: format!("r{n}"),
                name: format!("Region {n}"),
                continent_id: Some(cid),
                ..RegionRecord::default()
            },
        );
        db.places.insert_with_id(
            plid(n),
            PlaceRecord {
                id: format!("l{n}"),
                name: format!("Place {n}"),
                continent_id: Some(cid),
                region_id: Some(format!("r{n}")),
                sect_id: Some(format!("s{n}")),
                kind: Some("town".to_owned()),
                ..PlaceRecord::default()
            },
        );
        db.sects.insert_with_id(
            sid(n),
            SectRecord {
                id: format!("s{n}"),
                key: if n == 1 {
                    "alpha".to_owned()
                } else {
                    "beta".to_owned()
                },
                name: format!("Sect {n}"),
                status: Some("active".to_owned()),
                hq_place_id: Some(format!("l{n}")),
                region_id: Some(format!("r{n}")),
                ..SectRecord::default()
            },
        );
        let mut mf = OrdMap::new();
        mf.insert("regions".to_owned(), json!({ format!("r{n}"): true }));
        mf.insert(
            "classes".to_owned(),
            json!({ "herb": { "kind": "herb", "p": 1.0 } }),
        );
        db.markets.insert(
            format!("mk:s{n}"),
            MarketRecord {
                id: format!("mk:s{n}"),
                fields: mf,
            },
        );
    }
    let mut p1 = make_person(1, "Player", Some("male"), 0);
    p1.is_player = true;
    p1.sect_id = Some("s1".to_owned());
    db.upsert_person(pid(1), p1);
    db.ledger.set_player_id_raw(Some(pid(1)));
    db.ledger.seed_balance(&Holder::Player, 500.0);
    db.ledger.seed_balance(&Holder::Sect(sid(1)), 400.0);
    db.ledger.seed_balance(&Holder::Sect(sid(2)), 400.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 1000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s2".to_owned())), 1000.0);
    db.ledger.begin_season(&[pid(1)], &[sid(1), sid(2)]);
    db
}

/// `RC4A-P0-01`: Dead-NPC purse trap eliminated, `source: "sect"` falls back to place sect/market,
/// and off-screen NPC pulses with empty markets return 0 without mint/burn.
#[test]
fn rc4a_p0_01_event_and_mercy_stones_never_credit_dead_npc() -> Res {
    let mut db = base_world();
    let mut dead_npc = make_person(2, "DeadMark", Some("male"), 1);
    dead_npc.alive = false;
    db.upsert_person(pid(2), dead_npc);
    db.ledger.seed_balance(&Holder::Npc(pid(2)), 0.0);

    let mut rng = GodotPcg32::from_seed(11);
    let pool1 = Holder::Pool(MarketKey("s1".to_owned()));
    let pool1_before = db.ledger.balance(&pool1);

    // (a) Charge with source="other_purse" targeting dead NPC -> burns cleanly (`RC16-4A-P1-06`),
    // never crediting the dead NPC or an unrelated market pool.
    let ev_dead_pay = LiveEvent {
        template_id: "ev_dead_pay".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            label: "Pay".to_owned(),
            stone_cost: 30.0,
            stone_cost_source: "other_purse".to_owned(),
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out = resolve_choice(&mut db, &mut rng, &ev_dead_pay, 0, 1205, 0, 4820);
    assert!(out.ok);
    assert_eq!(db.ledger.balance(&Holder::Npc(pid(2))), 0.0);
    assert!((db.ledger.balance(&pool1) - pool1_before).abs() < 1e-6);

    // (b) Mercy ransom targeting dead NPC -> routes to local pool, NOT dead NPC.
    let offer = MercyChoice {
        reason: "duel".to_owned(),
        cost_stones: 25.0,
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
    };
    let m_out = choose_mercy(&mut db, &offer, true, 4820);
    assert!(m_out.ok && m_out.granted);
    assert_eq!(db.ledger.balance(&Holder::Npc(pid(2))), 0.0);
    assert!((db.ledger.balance(&pool1) - (pool1_before + 25.0)).abs() < 1e-6);

    // (c) `source: "sect"` with empty event.sect_id and sectless player at sect-held place l2.
    db.people.get_mut(pid(1)).must("p1")?.sect_id = None;
    db.people.get_mut(pid(1)).must("p1")?.location_id = Some("l2".to_owned());
    let s2_before = db.ledger.balance(&Holder::Sect(sid(2)));
    let ev_sect_charge = LiveEvent {
        template_id: "ev_sect_io".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l2".to_owned(),
        sect_id: String::new(),
        choices: vec![EventChoice {
            label: "Sect".to_owned(),
            stone_cost: 20.0,
            stone_cost_source: "sect".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::StonesDelta {
                    amount: 15.0,
                    cause: "sect".to_owned(),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out_s = resolve_choice(&mut db, &mut rng, &ev_sect_charge, 0, 1205, 0, 4820);
    assert!(out_s.ok);
    assert!(
        (db.ledger.balance(&Holder::Sect(sid(2))) - (s2_before + 5.0)).abs() < 1e-6,
        "sect fallback must route through place.sect_id s2 without burn/zero"
    );
    assert!(db.ledger_gap().abs() < 1e-5);

    // (d) Off-screen NPC pulse with empty markets returns 0 without mint/burn.
    let mut empty_mk_db = WorldDb::new();
    empty_mk_db.upsert_person(pid(3), make_person(3, "Npc", Some("male"), 0));
    empty_mk_db.ledger.seed_balance(&Holder::Npc(pid(3)), 50.0);
    empty_mk_db.ledger.begin_season(&[pid(3)], &[]);
    let ev_npc = LiveEvent {
        template_id: "ev_npc_lt".to_owned(),
        source: "npc".to_owned(),
        root_id: "p3".to_owned(),
        choices: vec![EventChoice {
            label: "Go".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![
                    EventEffect::StonesDelta {
                        amount: 40.0,
                        cause: "event_reward".to_owned(),
                    },
                    EventEffect::StonesDelta {
                        amount: -20.0,
                        cause: "event_cost".to_owned(),
                    },
                ],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out_npc = resolve_choice(&mut empty_mk_db, &mut rng, &ev_npc, 0, 1205, 0, 4820);
    assert!(out_npc.ok);
    assert!((empty_mk_db.ledger.balance(&Holder::Npc(pid(3))) - 50.0).abs() < 1e-9);
    assert!(empty_mk_db.ledger_gap().abs() < 1e-5);
    Ok(())
}

/// `RC4A-P1-01`: `convert_check` preserves `hide`/`flee`/`evade` and `evaluate_check` honors
/// derived `stealth`, `flee_score`, and trait-buffed effective `thien_phu`.
#[test]
fn rc4a_p1_01_evade_hide_checks_honor_stealth_and_effective_stats() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let mut db = base_world();

    // Equip an artifact granting +80 stealth (0 flee_score) and +40 ngo_tinh.
    let mut cloak = ItemRecord {
        id: "i1".to_owned(),
        owner_id: Some("p1".to_owned()),
        kind: Some("artifact".to_owned()),
        base: Some("ngoc_boi".to_owned()),
        grade: Some(1),
        tier: Some(1),
        affixes: Some(json!([
            { "stat": "stealth", "value": 80.0 },
            { "stat": "ngo_tinh", "value": 40.0 }
        ])),
        ..ItemRecord::default()
    };
    cloak.qty = Some(1.0);
    db.upsert_item(iid(1), cloak);
    let p1 = db.people.get_mut(pid(1)).must("p1")?;
    p1.thien_phu = Some(sim_data::records_entities::ThienPhuRecord {
        ngo_tinh: 50.0,
        can_cot: 50.0,
        than_hon: 50.0,
        dao_tam: 50.0,
        mi_luc: 50.0,
        khi_van: 50.0,
        nghi_luc: 50.0,
    });
    p1.equipped = Some(json!(["i1"]));

    let make_tpl = |flag_key: &str| {
        let mut extra = OrdMap::new();
        extra.insert(flag_key.to_owned(), DataVal::Bool(true));
        let def = EventTemplateDef {
            id: format!("ev_{flag_key}"),
            kind: "pulse".to_owned(),
            choices: vec![sim_data::EventChoiceDef {
                label: "Act".to_owned(),
                check: EventCheckDef {
                    check_type: "stat".to_owned(),
                    stat: "can_cot".to_owned(),
                    difficulty: Some(90.0),
                    extra,
                },
                ..sim_data::EventChoiceDef::default()
            }],
            ..EventTemplateDef::default()
        };
        convert_event_template(&def, "events_templates")
    };

    let hide_tpl = make_tpl("hide");
    let flee_tpl = make_tpl("flee");
    let evade_tpl = make_tpl("evade");

    let run_rate = |db: &mut WorldDb, tpl: &EventTemplate| -> f64 {
        let ev = materialize_event(db, tpl, "p1", "", "", "pulse", "");
        let mut rng = GodotPcg32::from_seed(777);
        let mut wins = 0usize;
        for _ in 0..300 {
            if resolve_choice_with_gd(db, Some(&gd), &mut rng, &ev, 0, 1205, 4820).success {
                wins += 1;
            }
        }
        wins as f64 / 300.0
    };
    let hide_rate = run_rate(&mut db, &hide_tpl);
    let flee_rate = run_rate(&mut db, &flee_tpl);
    let evade_rate = run_rate(&mut db, &evade_tpl);
    assert!(
        hide_rate > 0.75,
        "hide must use stealth (+0.80 -> ~0.90), got {hide_rate:.2}"
    );
    assert!(
        flee_rate < 0.25,
        "flee must use flee_score (0 -> ~0.10), got {flee_rate:.2}"
    );
    assert!(
        evade_rate > 0.75,
        "evade must include stealth, got {evade_rate:.2}"
    );

    // Effective stat check: ngo_tinh raw 50 + item +40 = 90 vs difficulty 90 -> ~0.50 (not ~0.10).
    let eff_tpl = EventTemplate {
        id: "ev_eff_stat".to_owned(),
        choices: vec![EventChoice {
            label: "Think".to_owned(),
            check: sim_story::events::EventCheck::Stat {
                stat: "ngo_tinh".to_owned(),
                difficulty: 90.0,
                evade: false,
                evade_kind: String::new(),
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    let eff_rate = run_rate(&mut db, &eff_tpl);
    assert!(
        eff_rate > 0.35,
        "effective ngo_tinh (+40 buff) must raise rate from ~0.10 to ~0.50, got {eff_rate:.2}"
    );
    Ok(())
}

/// `RC4A-P1-02`: `natal_sync` with `StoryFacts::from_game_data(gd)` counts Cap #2 and Cap #3
/// extra artifact slots so Kết Đan+ Natal bonds are not falsely paused.
#[test]
fn rc4a_p1_02_natal_sync_counts_cap2_cap3_and_dao_extra_slots() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let cached_cfg = sim_rules::items::EquipConfig::from_game_data(
        &sim_story::data_cache::story_data().facts.rules,
    );
    assert!(
        cached_cfg.cap2_slots > 0 && cached_cfg.cap3_slots > 0,
        "StoryFacts.rules must clone dao_do_capabilities Cap #2/#3 extra slot grants"
    );
    let base_extra = cached_cfg
        .extra_slots_by_realm
        .get(2)
        .copied()
        .unwrap_or(4)
        .max(0) as usize;
    let cap_bonus = (cached_cfg.cap2_slots.max(0) + cached_cfg.cap3_slots.max(0)) as usize;
    let total_extra = base_extra + cap_bonus;

    let mut db = base_world();
    let setup_npc = |db: &mut WorldDb, n: u32, with_caps: bool, item_base_id: u32| {
        let mut p = make_person(n, &format!("Kd{n}"), Some("male"), 2);
        let mut eq_ids = Vec::new();
        let mut eq_slots = OrdMap::new();
        // Base-slot weapon carrying `-base_extra` `artifact_slots` so `limit == 0` without Cap #2/#3
        // and `limit == cap_bonus` with Cap #2/#3.
        let wep_id = format!("i{}", item_base_id + 90);
        db.upsert_item(
            iid(item_base_id + 90),
            ItemRecord {
                id: wep_id.clone(),
                owner_id: Some(pid(n).to_string()),
                kind: Some("artifact".to_owned()),
                base: Some("phi_kiem".to_owned()),
                tier: Some(1),
                grade: Some(0),
                qty: Some(1.0),
                affixes: Some(json!([{ "stat": "artifact_slots", "value": -(base_extra as f64) }])),
                ..ItemRecord::default()
            },
        );
        eq_slots.insert(wep_id.clone(), "weapon".to_owned());
        eq_ids.push(wep_id);
        for k in 0..total_extra {
            let id_num = item_base_id + k as u32;
            let id_s = format!("i{id_num}");
            db.upsert_item(
                iid(id_num),
                ItemRecord {
                    id: id_s.clone(),
                    owner_id: Some(pid(n).to_string()),
                    kind: Some("artifact".to_owned()),
                    base: Some("ho_lo".to_owned()),
                    tier: Some(1),
                    grade: Some(0),
                    qty: Some(1.0),
                    ..ItemRecord::default()
                },
            );
            eq_slots.insert(id_s.clone(), "extra".to_owned());
            eq_ids.push(id_s);
        }
        let natal_s = eq_ids.last().cloned().unwrap_or_default();
        p.equipped = Some(json!(eq_ids));
        p.equip_slots = Some(eq_slots);
        p.natal_item_id = Some(natal_s);
        p.natal_paused = Some(false);
        p.natal_anchor_season = Some(4810);
        p.natal_base_seasons = Some(0);
        if with_caps {
            p.capabilities = Some(json!([2, 3]));
        }
        db.upsert_person(pid(n), p);
    };
    setup_npc(&mut db, 10, true, 100);
    setup_npc(&mut db, 11, false, 200);
    db.events.insert_with_id(
        eid(1),
        EventRecord {
            id: "e1".to_owned(),
            event_type: Some("cast_life".to_owned()),
            people: vec![json!("p10"), json!("p11")],
            ..EventRecord::default()
        },
    );

    let ctx = make_ctx(1205, 0, 1, Some(pid(1)));
    let res = tick_s8_natal_sync(&mut db, &[eid(1)], &ctx);
    assert_eq!(res.synced_count, 2);
    assert_ne!(
        db.people.get(pid(10)).must("p10")?.natal_paused,
        Some(true),
        "Cap #2 + Cap #3 must provide extra slots and keep Natal bond active"
    );
    assert_eq!(
        db.people.get(pid(11)).must("p11")?.natal_paused,
        Some(true),
        "control NPC without Cap #2/#3 must overflow EXTRA and pause Natal bond"
    );
    Ok(())
}

/// `RC4A-P1-03`: Event artifacts set real `base` (equippable in base slots), `build_piece`
/// diagrams mint real `diagram_manual` items, and blocked unique drops emit `:empty` + `empty_text`.
#[test]
fn rc4a_p1_03_event_artifacts_set_base_and_build_piece_diagrams_valid() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let eq_cfg = sim_rules::items::EquipConfig::from_game_data(&gd);
    let mut db = base_world();
    let mut rng = GodotPcg32::from_seed(42);

    // (a) Event artifact sets `base` and passes `can_equip_in_slot`.
    let ev_art = LiveEvent {
        template_id: "ev_art".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            label: "Take".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "artifact".to_owned(),
                    payload: json!({ "base": "phi_kiem", "grade": 1, "element": "kim" }),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    assert!(resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev_art, 0, 1205, 4820).ok);
    let art = db
        .items_by_owner("p1")
        .iter()
        .filter_map(|&id| db.items.get(id))
        .find(|it| it.kind.as_deref() == Some("artifact"))
        .must("artifact granted")?;
    assert_eq!(art.base.as_deref(), Some("phi_kiem"));
    assert!(
        sim_rules::items::slots::can_equip_in_slot(art, "weapon", &eq_cfg),
        "event-granted weapon artifact must be equippable in weapon slot"
    );

    // (b) `build_piece` with `pool: "diagram"` mints real `diagram_manual` from `crafting_diagrams`.
    let ev_diag = LiveEvent {
        template_id: "ev_diag".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            label: "Read".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "build_piece".to_owned(),
                    payload: json!({ "pool": "diagram" }),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    assert!(resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev_diag, 0, 1205, 4820).ok);
    let diag = db
        .items_by_owner("p1")
        .iter()
        .filter_map(|&id| db.items.get(id))
        .find(|it| it.kind.as_deref() == Some("diagram_manual"))
        .must("diagram_manual granted")?;
    let did = diag.diagram_id.as_deref().unwrap_or("");
    assert_ne!(did, "diagram");
    assert!(gd.crafting_diagrams.diagrams.get_by_key(did).is_some());

    // (c) Blocked unique named drop emits `artifact:empty` and selects `success_empty_text`.
    let unique_key = gd
        .named_items
        .iter()
        .find(|(_, _, n)| n.unique)
        .map(|(_, k, _)| k.to_owned())
        .must("at least one unique named item")?;
    db.upsert_item(
        iid(999),
        ItemRecord {
            id: "i999".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            named: Some(unique_key.clone()),
            unique: Some(true),
            ..ItemRecord::default()
        },
    );
    let ev_dup = LiveEvent {
        template_id: "ev_dup".to_owned(),
        root_id: "p1".to_owned(),
        choices: vec![EventChoice {
            label: "Open".to_owned(),
            success_empty_text: "Empty chest.".to_owned(),
            on_success: ChoiceOutcome {
                text: "Treasure!".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "artifact".to_owned(),
                    payload: json!({ "named": unique_key }),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out_dup = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev_dup, 0, 1205, 4820);
    assert!(out_dup.lines.iter().any(|l| l == "artifact:empty"));
    assert_eq!(out_dup.text, "Empty chest.");
    Ok(())
}

/// `RC4A-P1-04`: Event `market_shock` without `"sect"` shocks ONLY local market for 2 seasons.
#[test]
fn rc4a_p1_04_event_market_shock_targets_local_market_for_2_seasons() -> Res {
    let mut db = base_world();
    let mut rng = GodotPcg32::from_seed(5);
    let ev = LiveEvent {
        template_id: "ev_shock".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            label: "Shock".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "market_shock".to_owned(),
                    payload: json!({ "good_kind": "herb", "delta": 0.25 }),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    assert!(resolve_choice(&mut db, &mut rng, &ev, 0, 1205, 0, 4820).ok);

    let s1_shocks = db
        .markets
        .get("mk:s1")
        .must("mk:s1")?
        .fields
        .get("event_shocks")
        .and_then(Value::as_array)
        .must("mk:s1 shocked")?;
    assert_eq!(s1_shocks.len(), 1);
    assert_eq!(
        s1_shocks[0].get("expires_season").and_then(Value::as_i64),
        Some(4822)
    );
    assert!(
        db.markets
            .get("mk:s2")
            .must("mk:s2")?
            .fields
            .get("event_shocks")
            .is_none(),
        "remote market mk:s2 must NOT be shocked"
    );
    Ok(())
}

/// `RC4A-P1-05` (`IC-W14-M2-07`): Pacing reads v1 imported `meta["pacing"]`, writes strictly to
/// `meta["pacing"]` (0 new `flag:*|ev_*`), and 3B's pruner cleans expired entries.
#[test]
fn rc4a_p1_05_event_pacing_reads_and_writes_canonical_meta_pacing() -> Res {
    let mut db = base_world();
    db.upsert_person(pid(2), {
        let mut p = make_person(2, "DeadNpc", Some("male"), 0);
        p.alive = false;
        p
    });
    let mut pf = OrdMap::new();
    pf.insert(
        "fired_life".to_owned(),
        json!({ "p1|ev_v1_life": true, "p2|ev_dead_life": true }),
    );
    pf.insert(
        "last_fired".to_owned(),
        json!({ "p1|ev_v1_cd": 4818, "p2|ev_dead_cd": 4000 }),
    );
    pf.insert("season_counts".to_owned(), json!({ "4000": 2 }));
    db.event_store.meta.insert(
        "pacing".to_owned(),
        EventMetaRecord {
            id: "pacing".to_owned(),
            fields: pf,
        },
    );

    let t_life = EventTemplate {
        id: "ev_v1_life".to_owned(),
        once_per_life: true,
        ..EventTemplate::default()
    };
    let t_cd = EventTemplate {
        id: "ev_v1_cd".to_owned(),
        cooldown_seasons: 8,
        ..EventTemplate::default()
    };
    assert!(!pacing_allows(&db, &t_life, "p1", 4820));
    assert!(!pacing_allows(&db, &t_cd, "p1", 4820));
    assert!(pacing_allows(&db, &t_cd, "p1", 4826));

    let t_new = EventTemplate {
        id: "ev_v2_new".to_owned(),
        once_per_world: true,
        once_per_life: true,
        cooldown_seasons: 6,
        ..EventTemplate::default()
    };
    mark_template_fired(&mut db, &t_new, "p1", 4820);
    note_season_event(&mut db, "p1", 4820);
    assert!(
        !db.event_store
            .flags
            .keys()
            .any(|k| k.contains("|ev_once_") || k.contains("|ev_life_") || k.contains("|ev_cd_")),
        "mark_template_fired must write 0 legacy flag:*|ev_* rows"
    );
    assert_eq!(season_event_count(&db, "p1", 4820), 1);
    assert!(!pacing_allows(&db, &t_new, "p1", 4820));

    let pruned = prune_expired_event_state(&mut db, 4820, Some(pid(1)));
    assert!(
        pruned >= 3,
        "pruner must remove dead NPC & old season_counts entries"
    );
    let pacing = db.event_store.meta.get("pacing").must("pacing meta")?;
    let sc = pacing.fields.get("season_counts").must("season_counts")?;
    assert!(sc.get("4000").is_none());
    assert_eq!(sc.get("4820"), Some(&json!(1)));
    Ok(())
}
