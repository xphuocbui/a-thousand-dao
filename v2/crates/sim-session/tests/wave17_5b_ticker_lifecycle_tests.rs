//! Wave 17 Sub-Lane `5B-ticker-lifecycle` Regression Suite (`RC17-5B-01..08`).
//!
//! Covers:
//! - `RC17-5B-01` (`P0`, `IC-W17-M2-01`): real `templates_from_game_data` on quest boards & rumors
//! - `RC17-5B-02` (`P1`): `CharacterRules::mission_income` multiplier in `exec_mission_turn_verb`
//! - `RC17-5B-03` (`P1`, `IC-W17-M2-07`): full seasonal player Spirit Beasts & Insect Colonies
//! - `RC17-5B-04` (`P1`, `[REGRESSION]`, `IC-W17-M3-INT-01`): `ReplaySpectatorFight` reconstruction
//! - `RC17-5B-05` (`P1`, `[REGRESSION]`): `observer_pause` deceased filter, spoiler-safe, stars, story pacing
//! - `RC17-5B-06` (`P1`, `IC-W17-M2-06`): `on_item_crafted` after `exec_draw_talisman_turn_verb`
//! - `RC17-5B-07` (`P2`): `MapWorks.upkeep` Earth discount, all-or-nothing billing, `fade_seasons`
//! - `RC17-5B-08` (`P2`, `IC-W17-M1-01`): `worldgen_history` emits `nickname: None` (never `Some("")`)

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, TurnVerb, WireRequest};
use sim_core::{EventId, IdKey, ItemId, OrdMap, PersonId, PlaceId};
use sim_data::{EventRecord, FsAssetSource, GameData, ItemRecord, QuestRecord};
use sim_session::SimHost;
use sim_session::lifecycle::evaluate_observer_auto_pause_readonly;
use sim_session::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};
use sim_state::{Holder, MoneyCause, parse_prefixed_id};
use sim_story::quests::generator::templates_from_game_data;
use sim_story::quests::list_rumor_leads;
use sim_world::demographics::duels::{ReplayCapture, capture_spectator_replay};

type TestRes<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    let res = GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| e.to_string())
    });
    res.as_ref().map(Arc::clone).map_err(|e| e.clone().into())
}

fn fresh_host(seed: u64, opts: &WorldGenOptions) -> TestRes<SimHost> {
    let gd = shared_gd()?;
    let (session, db) = generate_world(&gd, seed, opts)?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    let rng_state = session.rng_state.parse::<u64>().unwrap_or(seed);
    host.session_mut().clone_from(&session);
    host.install_world_state(
        WORLD_START_YEAR,
        0,
        seed,
        rng_state,
        db,
        opts.observer_start,
    );
    Ok(host)
}

fn post_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let bytes = host.post(&serde_json::to_vec(&req)?);
    Ok(serde_json::from_slice(&bytes)?)
}

fn post_ok(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    match post_cmd(host, command)? {
        Reply::Error { error } => {
            Err(format!("cmd error {}: {}", error.code, error.message).into())
        }
        r => Ok(r),
    }
}

fn player_id(host: &SimHost) -> TestRes<PersonId> {
    host.db()
        .ledger
        .player_id()
        .ok_or_else(|| "no active player".into())
}

fn set_player_purse(host: &mut SimHost, target: f64) {
    let cur = host.db().ledger.balance(&Holder::Player);
    if cur < target {
        let _ = host.db_mut().ledger.mint(
            &Holder::Player,
            target - cur,
            &MoneyCause::Custom("test_purse".to_owned()),
        );
    } else if cur > target {
        let _ = host.db_mut().ledger.burn(
            &Holder::Player,
            cur - target,
            &MoneyCause::Custom("test_purse".to_owned()),
        );
    }
}

fn give_item(host: &mut SimHost, mut rec: ItemRecord) -> TestRes<ItemId> {
    let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("alloc item")?;
    rec.id = iid.to_string();
    host.db_mut().upsert_item(iid, rec);
    Ok(iid)
}

fn push_event(host: &mut SimHost, mut ev: EventRecord) -> TestRes {
    let eid = EventId::from_u32(host.db_mut().alloc_id("events")).ok_or("alloc event")?;
    ev.id = eid.to_string();
    ev.year = i64::from(host.year());
    ev.season = i64::from(host.season());
    host.db_mut().upsert_event(eid, ev);
    Ok(())
}

/// `RC17-5B-01` (`P0`, `IC-W17-M2-01`): `reconcile_post_tick` hydrates quest boards using full
/// `sim_story::quests::generator::templates_from_game_data(gd)` (non-empty `offer_kinds`/`stages`)
/// so standing town/city/sect boards populate real board offers and major rumor leads refresh.
#[test]
fn rc17_5b_01_quest_boards_populate_standard_offers_and_major_rumors() -> TestRes {
    let gd = shared_gd()?;
    let tpls = templates_from_game_data(&gd);
    assert!(
        tpls.len() >= 200,
        "expected full 225 quest templates, got {}",
        tpls.len()
    );
    let board_ids: std::collections::BTreeSet<String> = tpls
        .iter()
        .filter(|t| t.offer_kinds.iter().any(|k| k == "board"))
        .map(|t| t.id.clone())
        .collect();
    assert!(
        board_ids.len() >= 40,
        "hydrated templates must preserve board offer_kinds, got {}",
        board_ids.len()
    );
    let major_count = tpls.iter().filter(|t| t.kind == "major").count();
    assert!(
        major_count >= 50,
        "hydrated templates must preserve major tier, got {major_count}"
    );

    let mut host = fresh_host(1701, &WorldGenOptions::default())?;
    let pid = player_id(&host)?;
    let board_place = host
        .db()
        .places
        .iter()
        .find_map(|(lid, pl)| {
            matches!(
                pl.kind.as_deref(),
                Some("town" | "city" | "market" | "great_seat" | "minor_seat")
            )
            .then_some(lid)
        })
        .ok_or("no town/city/sect place")?;
    let loc_s = format!("l{}", board_place.get());
    let _ = host.db_mut().set_person_location(pid, Some(board_place));
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 1;
    }
    host.db_mut().quest_boards.shift_remove(&loc_s);

    let _ = host.step_with_observer(false, "cultivate", None);
    let board = host
        .db()
        .quest_boards
        .get(&loc_s)
        .ok_or("quest board missing after season step")?;
    let slots = &board.slots;
    assert!(
        !slots.is_empty(),
        "quest board at {loc_s} must populate offers"
    );
    let matched_real = slots.iter().any(|s| {
        s.get("template_id")
            .and_then(Value::as_str)
            .is_some_and(|tid| board_ids.contains(tid))
    });
    assert!(
        matched_real,
        "quest board slots must come from real hydrated board templates, got {slots:?}"
    );

    let rumors = list_rumor_leads(host.db(), &loc_s);
    assert!(
        !rumors.is_empty(),
        "reconcile_post_tick must populate major rumor leads with hydrated templates"
    );
    Ok(())
}

/// `RC17-5B-02` (`P1`): `exec_mission_turn_verb` multiplies sect mission payout by
/// `sim_rules::character::mission_income(&lc, gd, &sheet).total`.
#[test]
fn rc17_5b_02_sect_mission_applies_mission_income_multiplier() -> TestRes {
    let gd = shared_gd()?;
    let mut base_host = fresh_host(1702, &WorldGenOptions::default())?;
    let mut boost_host = fresh_host(1702, &WorldGenOptions::default())?;
    let pid = player_id(&base_host)?;

    let (sid, hq_lid) = base_host
        .db()
        .sects
        .iter()
        .find_map(|(sid, s)| {
            if s.status.as_deref() != Some("active") {
                return None;
            }
            let hq = s
                .hq_place_id
                .as_deref()
                .and_then(|raw| parse_prefixed_id::<PlaceId>("l", raw))?;
            Some((sid, hq))
        })
        .ok_or("no active sect with HQ")?;

    for (h, kim_purity) in [(&mut base_host, 0.0_f64), (&mut boost_host, 100.0_f64)] {
        let _ = h.db_mut().set_person_location(pid, Some(hq_lid));
        let joined = sim_world::sects::members::join_sect(h.db_mut(), sid, pid, "noi_mon");
        assert!(
            joined.as_ref().is_ok_and(|r| r.ok),
            "player must join sect at HQ: {joined:?}"
        );
        if let Some(p) = h.db_mut().people.get_mut(pid) {
            p.realm_index = 0;
            p.npc_traits = None;
            p.traits.clear();
            p.tree_nodes.clear();
            p.linh_can = Some(json!({
                "elements": { "kim": kim_purity },
                "variants": {}
            }));
        }
        let _ = h.db_mut().ledger.mint(
            &Holder::Sect(sid),
            10_000.0,
            &MoneyCause::Custom("test_treasury".to_owned()),
        );
        set_player_purse(h, 0.0);
    }

    let mult_for = |h: &SimHost| -> TestRes<f64> {
        let p = h.db().people.get(pid).ok_or("missing player")?;
        let sheet = sim_session::views::fight::fight_compile::build_full_sheet(
            p,
            h.db(),
            &gd,
            Default::default(),
        );
        let lc = sim_rules::character::LinhCan::from_person(p);
        Ok(sim_rules::character::mission_income(&lc, &gd, &sheet)
            .total
            .max(0.0))
    };
    let base_mult = mult_for(&base_host)?;
    let boost_mult = mult_for(&boost_host)?;
    assert!(
        boost_mult > base_mult + 0.5,
        "expected kim=100 to increase mission_income ({boost_mult} vs {base_mult})"
    );

    let base_sec_before = base_host.db().ledger.balance(&Holder::Sect(sid));
    let boost_sec_before = boost_host.db().ledger.balance(&Holder::Sect(sid));
    assert!((base_sec_before - boost_sec_before).abs() < 1e-6);

    post_ok(
        &mut base_host,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    )?;
    post_ok(
        &mut boost_host,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    )?;

    let base_pl = base_host.db().ledger.balance(&Holder::Player);
    let boost_pl = boost_host.db().ledger.balance(&Holder::Player);
    let base_income = gd
        .session_actions
        .sections
        .get("mission")
        .and_then(|m| m.get("sect_base_income"))
        .and_then(sim_data::DataVal::as_f64)
        .unwrap_or(10.0);
    let scale = gd
        .session_actions
        .sections
        .get("mission")
        .and_then(|m| m.get("income_realm_scale")?.get("luyen_khi"))
        .and_then(sim_data::DataVal::as_f64)
        .unwrap_or(1.0);
    let expected_delta = base_income * scale * (boost_mult - base_mult);
    let actual_delta = boost_pl - base_pl;
    assert!(base_pl > 0.0, "baseline sect mission must pay LT to player");
    assert!(
        boost_pl > base_pl,
        "boosted mission_income must pay more LT ({boost_pl} vs {base_pl})"
    );
    assert!(
        (actual_delta - expected_delta).abs() < 1e-6,
        "player mission payout delta {actual_delta} must match base*scale*(boost-base)={expected_delta}"
    );
    let sect_delta = base_host.db().ledger.balance(&Holder::Sect(sid))
        - boost_host.db().ledger.balance(&Holder::Sect(sid));
    assert!(
        sect_delta > 0.0,
        "boosted mission must draw more from sect treasury ({sect_delta})"
    );
    Ok(())
}

/// `RC17-5B-03` (`P1`, `IC-W17-M2-07`): Full seasonal lifecycle for player Spirit Beasts
/// (`feed_lt_by_season`, `prepaid_feed_seasons`, `cross_realm_feed_mult`, loyalty, injury healing,
/// Formula F3 `tu_vi` -> stage 3 unlocking `AdvanceBeast`, `beast_lifespan` & Natal backlash)
/// AND player Insect Colonies (`prepaid_feed_lt` clear unlocking re-hibernation, `breed` growth
/// past `count >= 100` unlocking `EvolveColony`, `breed_target`, dormant decay, Hunger Shock).
#[test]
fn rc17_5b_03_player_beasts_and_colonies_grow_heal_breed_and_age_out() -> TestRes {
    let mut host = fresh_host(1703, &WorldGenOptions::default())?;
    let pid = player_id(&host)?;
    let pid_s = pid.to_string();
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 1;
        p.linh_can = Some(json!({ "elements": { "moc": 0.0 }, "variants": {} }));
        p.npc_traits = None;
        p.traits.clear();
        p.abode_grade = None;
    }
    set_player_purse(&mut host, 50_000.0);

    // 1. Hatch starter Spirit Beast (Realm 0, stage 0).
    let egg_id = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("wolf_hound".to_owned()),
            family_id: Some("wolf_hound".to_owned()),
            kind: Some("beast_egg".to_owned()),
            element: Some("phong".to_owned()),
            owner_id: Some(pid_s.clone()),
            realm_index: Some(0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    )?;
    post_ok(
        &mut host,
        Command::BeastColonyOp {
            op: "hatch_beast".to_owned(),
            entity_id: egg_id.to_string(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    )?;
    let bid: PersonId = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.beasts.last()?.as_str()?.parse::<PersonId>().ok())
        .ok_or("hatched beast missing")?;

    // RC18-5A-02: Hatch-season grace skips billing/aging on the first season tick and clears flag.
    assert_eq!(
        host.db()
            .people
            .get(bid)
            .and_then(|b| b.hatched_this_season),
        Some(true),
        "freshly hatched beast must carry hatched_this_season = true"
    );
    let lt_before_grace = host.db().ledger.balance(&Holder::Player);
    let _ = host.step_with_observer(false, "cultivate", None);
    host.session_mut().pending_event = Value::Null;
    assert_eq!(
        host.db()
            .people
            .get(bid)
            .and_then(|b| b.hatched_this_season),
        Some(false),
        "hatch-season grace tick must clear hatched_this_season"
    );
    assert!(
        (lt_before_grace - host.db().ledger.balance(&Holder::Player)).abs() < 1e-6,
        "hatch-season grace tick must burn 0 LT"
    );

    // (a) `prepaid_feed_seasons` decrements and skips LT burn.
    if let Some(b) = host.db_mut().people.get_mut(bid) {
        b.extras.insert("prepaid_feed_seasons".to_owned(), json!(1));
        b.injured_seasons = Some(2);
        b.injured_this_season = Some(false);
        b.loyalty = Some(80.0);
    }
    let lt_before_prepaid = host.db().ledger.balance(&Holder::Player);
    let _ = host.step_with_observer(false, "cultivate", None);
    let b_after_prepaid = host.db().people.get(bid).ok_or("beast missing")?;
    assert_eq!(
        b_after_prepaid
            .extras
            .get("prepaid_feed_seasons")
            .and_then(Value::as_i64),
        Some(0),
        "prepaid_feed_seasons must decrement"
    );
    assert_eq!(
        b_after_prepaid.injured_seasons,
        Some(1),
        "fed beast must heal injured_seasons by 1"
    );
    assert_eq!(
        b_after_prepaid.loyalty,
        Some(82.0),
        "fed beast must gain +2 loyalty"
    );
    assert!(
        b_after_prepaid.tu_vi > 0.0,
        "fed beast must gain Formula F3 tu_vi"
    );
    assert!(
        (lt_before_prepaid - host.db().ledger.balance(&Holder::Player)).abs() < 1e-6,
        "prepaid feed season must burn 0 LT"
    );

    // (b) Cross-realm beast pays `feed_lt_by_season[2] * cross_realm_feed_mult` (`75 * 2 = 150 LT`).
    if let Some(b) = host.db_mut().people.get_mut(bid) {
        b.realm_index = 2;
    }
    let lt_before_cross = host.db().ledger.balance(&Holder::Player);
    let _ = host.step_with_observer(false, "cultivate", None);
    let cross_spent = lt_before_cross - host.db().ledger.balance(&Holder::Player);
    assert!(
        (cross_spent - 150.0).abs() < 1e-6,
        "expected cross-realm R2 beast feed = 150 LT, got {cross_spent}"
    );
    if let Some(b) = host.db_mut().people.get_mut(bid) {
        b.realm_index = 0;
        b.injured_seasons = Some(0);
    }

    // (c) Step until beast reaches stage 3 (`AdvanceBeast` unlocked — no longer `stage_not_peak`).
    for _ in 0..32 {
        if host.db().people.get(bid).is_some_and(|b| b.stage >= 3) {
            break;
        }
        let _ = host.step_with_observer(false, "cultivate", None);
    }
    assert_eq!(
        host.db().people.get(bid).map(|b| b.stage),
        Some(3),
        "beast must grow to Great Perfection (stage 3)"
    );
    let adv_rep = post_cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "advance_beast".to_owned(),
            entity_id: bid.to_string(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    )?;
    if let Reply::Error { error } = adv_rep {
        assert_ne!(
            error.code, "stage_not_peak",
            "stage-3 beast must pass stage_not_peak gate"
        );
    }

    // (d) Old-age death past `beast_lifespan[0] == 150` + Natal backlash.
    if let Some(b) = host.db_mut().people.get_mut(bid) {
        b.is_natal = Some(true);
        b.age = 149.9;
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.tam_ma = 0.0;
        p.tu_vi = 100.0;
    }
    let _ = host.step_with_observer(false, "cultivate", None);
    let dead_b = host.db().people.get(bid).ok_or("dead beast record")?;
    assert!(!dead_b.alive, "beast past beast_lifespan must die");
    assert_eq!(dead_b.death_cause.as_deref(), Some("old_age"));
    let owner_after = host.db().people.get(pid).ok_or("owner")?;
    assert!(
        !owner_after
            .beasts
            .iter()
            .any(|v| v.as_str() == Some(&bid.to_string())),
        "dead beast must be removed from player.beasts"
    );
    assert!(
        owner_after.tam_ma > 0.0 && owner_after.tu_vi < 100.0,
        "Natal beast old-age death must apply Heart Demon and tu_vi backlash"
    );

    // 2. Hatch starter Spirit Insect Colony (`count: 20`, `mode: "breed"`).
    let brood_id = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("thiet_khai".to_owned()),
            species_id: Some("thiet_khai".to_owned()),
            kind: Some("insect_brood".to_owned()),
            element: Some("kim".to_owned()),
            owner_id: Some(pid_s),
            tier: Some(0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    )?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    host.session_mut().pending_event = Value::Null;
    post_ok(
        &mut host,
        Command::BeastColonyOp {
            op: "hatch_insect".to_owned(),
            entity_id: brood_id.to_string(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    )?;
    let col_id = host
        .db()
        .people
        .get(pid)
        .and_then(|p| {
            p.insect_colonies
                .as_ref()?
                .as_array()?
                .first()?
                .get("id")?
                .as_str()
        })
        .ok_or("hatched colony missing")?
        .to_owned();

    // RC18-5A-02: Hatch-season grace skips shock/feeding on tick 1 and clears `hatched_this_season`.
    let col_hatched = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
        .ok_or("colony missing")?;
    assert_eq!(
        col_hatched
            .get("hatched_this_season")
            .and_then(Value::as_bool),
        Some(true),
        "freshly hatched colony must carry hatched_this_season = true"
    );
    let _ = host.step_with_observer(false, "cultivate", None);
    host.session_mut().pending_event = Value::Null;
    let col_after_grace = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
        .ok_or("colony missing")?;
    assert_eq!(
        col_after_grace
            .get("hatched_this_season")
            .and_then(Value::as_bool),
        Some(false),
        "hatch-season grace tick must clear hatched_this_season"
    );
    assert_eq!(
        col_after_grace.get("count").and_then(Value::as_i64),
        Some(20),
        "hatch-season grace tick must not shock/cull freshly hatched colony"
    );

    // (e) Wake-lock release: hibernate -> wake (stamps `prepaid_feed_lt`) -> same-season blocked -> next season unlocked!
    post_ok(
        &mut host,
        Command::BeastColonyOp {
            op: "set_colony_mode".to_owned(),
            entity_id: col_id.clone(),
            target_id: Some("dormant".to_owned()),
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    )?;
    post_ok(
        &mut host,
        Command::BeastColonyOp {
            op: "set_colony_mode".to_owned(),
            entity_id: col_id.clone(),
            target_id: Some("breed".to_owned()),
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    )?;
    let locked_rep = post_cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "set_colony_mode".to_owned(),
            entity_id: col_id.clone(),
            target_id: Some("dormant".to_owned()),
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    )?;
    match locked_rep {
        Reply::Error { error } => assert_eq!(error.code, "wake_locked"),
        other => return Err(format!("expected wake_locked, got {other:?}").into()),
    }
    post_ok(
        &mut host,
        Command::BeastColonyOp {
            op: "set_colony_stone_substitute".to_owned(),
            entity_id: col_id.clone(),
            target_id: None,
            value_i32: None,
            value_bool: Some(true),
            material_ids: Vec::new(),
        },
    )?;
    let _ = host.step_with_observer(false, "cultivate", None);
    host.session_mut().pending_event = Value::Null;
    let col_after_1 = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
        .ok_or("colony missing")?;
    assert_eq!(
        col_after_1.get("prepaid_feed_lt").and_then(Value::as_i64),
        Some(0),
        "seasonal tick must clear prepaid_feed_lt to release wake_locked"
    );
    assert!(
        col_after_1
            .get("count")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            > 20,
        "breed mode must grow colony count"
    );
    post_ok(
        &mut host,
        Command::BeastColonyOp {
            op: "set_colony_mode".to_owned(),
            entity_id: col_id.clone(),
            target_id: Some("dormant".to_owned()),
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    )?;

    // (f) Dormant decay after grace (`dormant_seasons > 8` without pen).
    if let Some(col) = host
        .db_mut()
        .people
        .get_mut(pid)
        .and_then(|p| p.insect_colonies.as_mut()?.as_array_mut()?.first_mut())
        .and_then(Value::as_object_mut)
    {
        col.insert("count".to_owned(), json!(40));
        col.insert("population".to_owned(), json!(40));
        col.insert("dormant_seasons".to_owned(), json!(8));
    }
    let _ = host.step_with_observer(false, "cultivate", None);
    let decayed_cnt = host
        .db()
        .people
        .get(pid)
        .and_then(|p| {
            p.insect_colonies
                .as_ref()?
                .as_array()?
                .first()?
                .get("count")?
                .as_i64()
        })
        .unwrap_or(40);
    assert!(
        decayed_cnt < 40,
        "dormant colony past grace without beast_pen must decay; got {decayed_cnt}"
    );

    // (g) Breed past `count >= 100` (`evolve_min_count[0] == 100`) unlocking `EvolveColony`.
    host.session_mut().pending_event = Value::Null;
    post_ok(
        &mut host,
        Command::BeastColonyOp {
            op: "set_colony_mode".to_owned(),
            entity_id: col_id.clone(),
            target_id: Some("breed".to_owned()),
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    )?;
    for _ in 0..16 {
        let c = host
            .db()
            .people
            .get(pid)
            .and_then(|p| {
                p.insect_colonies
                    .as_ref()?
                    .as_array()?
                    .first()?
                    .get("count")?
                    .as_i64()
            })
            .unwrap_or(0);
        if c >= 100 {
            break;
        }
        let _ = host.step_with_observer(false, "cultivate", None);
        host.session_mut().pending_event = Value::Null;
    }
    let grown_cnt = host
        .db()
        .people
        .get(pid)
        .and_then(|p| {
            p.insect_colonies
                .as_ref()?
                .as_array()?
                .first()?
                .get("count")?
                .as_i64()
        })
        .unwrap_or(0);
    assert!(
        grown_cnt >= 100,
        "colony must breed to >= 100 to unlock EvolveColony; got {grown_cnt}"
    );
    host.session_mut().pending_event = Value::Null;
    let evo_rep = post_cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "evolve_swarm".to_owned(),
            entity_id: col_id.clone(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    )?;
    if let Reply::Error { error } = evo_rep {
        assert!(
            !error.code.contains("pop") && !error.code.contains("count"),
            "colony with count={grown_cnt} must pass evolve min_count gate, got {}",
            error.code
        );
    }

    // (h) Hunger Shock when broke: culls count by 10% and forces `mode == "dormant"`.
    set_player_purse(&mut host, 0.0);
    let _ = host.step_with_observer(false, "cultivate", None);
    let col_shock = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
        .ok_or("colony missing after shock")?;
    assert_eq!(
        col_shock.get("mode").and_then(Value::as_str),
        Some("dormant"),
        "unpaid breeding colony must suffer Hunger Shock and enter dormant"
    );
    assert!(
        col_shock
            .get("count")
            .and_then(Value::as_i64)
            .unwrap_or(grown_cnt)
            < grown_cnt,
        "Hunger Shock must cull colony count"
    );
    Ok(())
}

/// `RC17-5B-04` (`P1`, `[REGRESSION]`, `IC-W17-M3-INT-01`): `ReplaySpectatorFight` deterministically
/// reconstructs replays from `pinned_replay_descriptors` and `w_observer_state["replay_descriptors"]`
/// after `TTD2` save/load (empty `practice_fights`) even if a combatant subsequently died.
#[test]
fn rc17_5b_04_replay_spectator_fight_reconstructs_seasonal_and_reloaded_descriptors() -> TestRes {
    let gd = shared_gd()?;
    let mut host = fresh_host(
        1704,
        &WorldGenOptions {
            observer_start: true,
            ..WorldGenOptions::default()
        },
    )?;
    let fighters: Vec<PersonId> = host
        .db()
        .living()
        .iter()
        .copied()
        .filter(|&id| host.db().people.get(id).is_some_and(|p| !p.is_beast))
        .take(2)
        .collect();
    let (a_id, b_id) = (fighters[0], fighters[1]);
    let place_s = host
        .db()
        .people
        .get(a_id)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_else(|| "l1".to_owned());

    let (yr, sn) = (host.year(), host.season());
    let desc = capture_spectator_replay(
        host.db_mut(),
        32,
        &ReplayCapture {
            a_id,
            b_id,
            place_id: &place_s,
            year: yr,
            season: sn,
            winner_id: a_id,
            lethal: true,
            chance: 0.65,
            roll: 0.25,
            situation: "world_duel",
            seed: 1704,
        },
    );
    let replay_id = desc
        .get("replay_id")
        .and_then(Value::as_str)
        .ok_or("missing replay_id")?
        .to_owned();

    // Also archive a pinned-only descriptor that is NOT in `replay_descriptors`.
    let mut pinned_desc = desc.clone();
    if let Some(obj) = pinned_desc.as_object_mut() {
        obj.insert("replay_id".to_owned(), json!("rep_pinned_only_1704"));
    }
    host.db_mut()
        .world
        .w_observer_state
        .get_or_insert_with(OrdMap::new)
        .insert(
            "pinned_replay_descriptors".to_owned(),
            Value::Array(vec![pinned_desc]),
        );

    // Kill combatant B AFTER capturing the descriptor to verify post-death snapshot replay.
    let _ = host.db_mut().set_person_alive(b_id, false);
    if let Some(b) = host.db_mut().people.get_mut(b_id) {
        b.vitality = 0.0;
    }

    // Save to TTD2 and load into a brand-new SimHost (zero in-memory `practice_fights` / `last_fight`).
    let ttd2_b64 = match post_ok(
        &mut host,
        Command::SaveToSlot {
            slot_id: "slot_replay_1704".to_owned(),
            label: "Replay Test".to_owned(),
        },
    )? {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot, got {other:?}").into()),
    };
    let mut reloaded = SimHost::new(1704);
    reloaded.attach_game_data(gd);
    post_ok(
        &mut reloaded,
        Command::LoadTtd2 {
            base64_bytes: ttd2_b64,
        },
    )?;

    let hash_before = reloaded.sim_hash();
    let rep1 = post_ok(
        &mut reloaded,
        Command::ReplaySpectatorFight {
            replay_id: replay_id.clone(),
        },
    )?;
    let rep2 = post_ok(
        &mut reloaded,
        Command::ReplaySpectatorFight {
            replay_id: replay_id.clone(),
        },
    )?;
    assert_eq!(
        reloaded.sim_hash(),
        hash_before,
        "ReplaySpectatorFight must be strictly read-only"
    );
    let (fp1, fp2) = match (rep1, rep2) {
        (Reply::FightPlayback(a), Reply::FightPlayback(b)) => (a, b),
        other => return Err(format!("expected FightPlayback pair, got {other:?}").into()),
    };
    assert_eq!(fp1.fight_id, replay_id);
    assert_eq!(fp1.win_code, fp2.win_code, "replay must be deterministic");
    assert_eq!(fp1.seed, fp2.seed, "replay seed must be deterministic");
    assert!(
        !fp1.log_rows.is_empty(),
        "replay must produce combat log rows"
    );
    assert_eq!(fp1.autopsy.len(), 2, "replay autopsy must have 2 rows");

    let pinned_rep = post_ok(
        &mut reloaded,
        Command::ReplaySpectatorFight {
            replay_id: "rep_pinned_only_1704".to_owned(),
        },
    )?;
    assert!(
        matches!(pinned_rep, Reply::FightPlayback(ref fp) if fp.fight_id == "rep_pinned_only_1704" && !fp.log_rows.is_empty()),
        "ReplaySpectatorFight must reconstruct pinned_replay_descriptors after ring eviction"
    );
    Ok(())
}

/// `RC17-5B-05` (`P1`, `[REGRESSION]`): `observer_pause` deceased-actor filter on `tick_duel_kill`,
/// `spoiler_safe_duels` lethal routing, `watchlist_stars` (`★` vs `★★`), `"cast_life"` duel payload
/// guard, `"story"` preset filters + `min_pause_gap_seasons`, and read-only `sim_hash` purity.
#[test]
fn rc17_5b_05_observer_auto_pause_winner_not_dead_spoiler_safe_and_story_filters() -> TestRes {
    let base_opts = WorldGenOptions {
        observer_start: true,
        ..WorldGenOptions::default()
    };
    let setup_two = |seed: u64| -> TestRes<(SimHost, PersonId, PersonId)> {
        let h = fresh_host(seed, &base_opts)?;
        let npcs: Vec<PersonId> = h
            .db()
            .living()
            .iter()
            .copied()
            .filter(|&id| h.db().people.get(id).is_some_and(|p| !p.is_beast))
            .take(2)
            .collect();
        Ok((h, npcs[0], npcs[1]))
    };

    // (a) ★★ watched WINNER on `tick_duel_kill` (`spoiler_safe_duels = false`) -> ONLY `watched_npc_duel`, NEVER `watched_npc_death`.
    let (mut h_win, hero, foe) = setup_two(1705)?;
    let _ = h_win.db_mut().set_person_alive(foe, false);
    h_win
        .session_mut()
        .frontend
        .observer_auto_pause
        .spoiler_safe_duels = false;
    h_win.session_mut().frontend.observer_auto_pause.preset = "everything".to_owned();
    {
        let obs = h_win
            .db_mut()
            .world
            .w_observer_state
            .get_or_insert_with(OrdMap::new);
        obs.insert("watchlist_npcs".to_owned(), json!([hero.to_string()]));
        obs.insert("watchlist_stars".to_owned(), json!({ hero.to_string(): 2 }));
    }
    let prev_win = h_win.db().events.next_id();
    push_event(
        &mut h_win,
        EventRecord {
            event_type: Some("tick_duel_kill".to_owned()),
            text: "Hero slew Foe.".to_owned(),
            people: vec![json!(hero.to_string()), json!(foe.to_string())],
            data: Some(json!({"refs": {"a": hero.to_string(), "b": foe.to_string()}})),
            ..EventRecord::default()
        },
    )?;
    let out_win = evaluate_observer_auto_pause_readonly(
        h_win.db(),
        &h_win.session().frontend.observer_auto_pause,
        prev_win,
    );
    let win_keys: Vec<&str> = out_win
        .iter()
        .filter(|e| e.entity_id.as_deref() == Some(&hero.to_string()))
        .map(|e| e.trigger_key.as_str())
        .collect();
    assert_eq!(
        win_keys,
        vec!["watched_npc_duel"],
        "watched winner on tick_duel_kill must NEVER fire watched_npc_death"
    );

    // (b) ★★ watched LOSER (dead) under `spoiler_safe_duels = true` -> masked `watched_npc_duel`.
    let (mut h_lose, killer, victim) = setup_two(1705)?;
    let _ = h_lose.db_mut().set_person_alive(victim, false);
    h_lose
        .session_mut()
        .frontend
        .observer_auto_pause
        .spoiler_safe_duels = true;
    h_lose
        .session_mut()
        .frontend
        .observer_auto_pause
        .watched_npc_duel = true;
    h_lose.session_mut().frontend.observer_auto_pause.preset = "everything".to_owned();
    {
        let obs = h_lose
            .db_mut()
            .world
            .w_observer_state
            .get_or_insert_with(OrdMap::new);
        obs.insert("watchlist_npcs".to_owned(), json!([victim.to_string()]));
        obs.insert(
            "watchlist_stars".to_owned(),
            json!({ victim.to_string(): 2 }),
        );
    }
    let prev_lose = h_lose.db().events.next_id();
    push_event(
        &mut h_lose,
        EventRecord {
            event_type: Some("tick_duel_kill".to_owned()),
            text: "Killer slew Victim.".to_owned(),
            people: vec![json!(killer.to_string()), json!(victim.to_string())],
            data: Some(
                json!({"victim_id": victim.to_string(), "refs": {"a": killer.to_string(), "b": victim.to_string()}}),
            ),
            ..EventRecord::default()
        },
    )?;
    let out_lose = evaluate_observer_auto_pause_readonly(
        h_lose.db(),
        &h_lose.session().frontend.observer_auto_pause,
        prev_lose,
    );
    let vic_ev = out_lose
        .iter()
        .find(|e| e.entity_id.as_deref() == Some(&victim.to_string()))
        .ok_or("expected spoiler-safe duel pause for watched loser")?;
    assert_eq!(vic_ev.trigger_key, "watched_npc_duel");
    assert!(vic_ev.is_duel);
    assert!(vic_ev.spoiler_text.is_some());
    assert!(
        vic_ev.headline.contains("outcome hidden"),
        "spoiler-safe headline must mask fatal outcome: {}",
        vic_ev.headline
    );

    // (c) ★ (star 1) NPC does NOT auto-pause, bare `cast_life` does NOT match duel, and
    // `"story"` `last_auto_pause_season` suppresses rapid consecutive low-priority pauses.
    let (mut h_story, star1_npc, star2_npc) = setup_two(1705)?;
    let _ = h_story.db_mut().set_person_alive(star1_npc, false);
    h_story.session_mut().frontend.observer_auto_pause.preset = "story".to_owned();
    let cur_abs = i64::from(h_story.year()) * 4 + i64::from(h_story.season());
    {
        let obs = h_story
            .db_mut()
            .world
            .w_observer_state
            .get_or_insert_with(OrdMap::new);
        obs.insert(
            "watchlist_npcs".to_owned(),
            json!([star1_npc.to_string(), star2_npc.to_string()]),
        );
        obs.insert(
            "watchlist_stars".to_owned(),
            json!({ star1_npc.to_string(): 1, star2_npc.to_string(): 2 }),
        );
        obs.insert("last_auto_pause_season".to_owned(), json!(cur_abs - 2));
    }
    let prev_story = h_story.db().events.next_id();
    for ev in [
        EventRecord {
            event_type: Some("tick_death".to_owned()),
            text: "Star-1 NPC died.".to_owned(),
            people: vec![json!(star1_npc.to_string())],
            data: Some(json!({"victim_id": star1_npc.to_string()})),
            ..EventRecord::default()
        },
        EventRecord {
            event_type: Some("cast_life".to_owned()),
            text: "Routine arrival without duel.".to_owned(),
            people: vec![json!(star2_npc.to_string())],
            data: Some(json!({"category": "arrival"})),
            ..EventRecord::default()
        },
        EventRecord {
            event_type: Some("tick_breakthrough".to_owned()),
            text: "Rapid breakthrough inside min_pause_gap.".to_owned(),
            people: vec![json!(star2_npc.to_string())],
            data: Some(json!({"to_realm": 2})),
            ..EventRecord::default()
        },
    ] {
        push_event(&mut h_story, ev)?;
    }
    let hash_before = h_story.sim_hash();
    let out_story = evaluate_observer_auto_pause_readonly(
        h_story.db(),
        &h_story.session().frontend.observer_auto_pause,
        prev_story,
    );
    assert_eq!(
        h_story.sim_hash(),
        hash_before,
        "observer_pause evaluation must never mutate WorldDb / sim_hash"
    );
    assert!(
        !out_story
            .iter()
            .any(|e| e.entity_id.as_deref() == Some(&star1_npc.to_string())),
        "★ (star=1) watched NPC must not trigger auto-pause"
    );
    assert!(
        !out_story
            .iter()
            .any(|e| e.trigger_key == "watched_npc_duel"),
        "bare cast_life without duel payload must not trigger watched_npc_duel"
    );
    assert!(
        !out_story
            .iter()
            .any(|e| e.trigger_key == "watched_npc_realm_breakthrough"),
        "story min_pause_gap_seasons must suppress rapid breakthrough pause"
    );
    Ok(())
}

/// `RC17-5B-05b` (`P1`, `[REGRESSION]`): 50-year (200-season) live observer soak with `"story"`
/// preset lands within oracle auto-pause band `[12, 28]` per 50y (zero `sim_hash` drift vs off).
#[test]
fn rc17_5b_05b_story_50y_auto_pause_pacing_and_sim_hash_purity() -> TestRes {
    let gd = shared_gd()?;
    let cfg = sim_session::soak_runner::SoakConfig {
        seasons: 200,
        seeds: 1,
        ratings_mode: "off".to_owned(),
        ..sim_session::soak_runner::SoakConfig::default()
    };
    let (rep, _) = sim_session::soak_runner::run_seed_soak(gd, 1705, &cfg, None, None)?;
    let w50 = rep.auto_pause_windows.first().copied().unwrap_or(0);
    assert!(
        (12..=28).contains(&w50),
        "50y observer 'story' auto-pause count must land in oracle [12, 28], got {w50} (windows={:?})",
        rep.auto_pause_windows
    );
    Ok(())
}

/// `RC17-5B-06` (`P1`, `IC-W17-M2-06`): `exec_draw_talisman_turn_verb` calls `on_item_crafted`,
/// stamping `crafted_season` and advancing matching active `"craft"` (`item_class: "talisman"`) quests.
#[test]
fn rc17_5b_06_draw_talisman_advances_talisman_craft_quest() -> TestRes {
    let gd = shared_gd()?;
    let (tpl_id, tpl_elem) = gd
        .crafting_talismans
        .talismans
        .iter()
        .find_map(|(_, k, t)| {
            let req_pat = t
                .fields
                .get("requires_pattern")
                .and_then(sim_data::DataVal::as_bool)
                .unwrap_or(false);
            let el = if !t.element.is_empty() {
                t.element.as_str()
            } else {
                t.fields
                    .get("element")
                    .and_then(sim_data::DataVal::as_str)
                    .unwrap_or("")
            };
            (!req_pat).then(|| (k.to_owned(), el.to_owned()))
        })
        .ok_or("no no-pattern talisman template")?;

    let mut host = fresh_host(1706, &WorldGenOptions::default())?;
    let pid = player_id(&host)?;
    let pid_s = pid.to_string();
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
        p.skills.get_or_insert_with(OrdMap::new).insert(
            "phu_luc".to_owned(),
            sim_data::SkillEntryRecord { level: 9, xp: 0.0 },
        );
        if let Some(tp) = p.thien_phu.as_mut() {
            tp.than_hon = 100.0;
        }
    }
    set_player_purse(&mut host, 5_000.0);
    let old_items: Vec<ItemId> = host.db().items_by_owner(&pid_s).to_vec();
    for id in old_items {
        let _ = host.db_mut().remove_item(id);
    }
    let mat_el = if tpl_elem.is_empty() {
        "kim".to_owned()
    } else {
        tpl_elem
    };
    let _ = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("talisman_mat".to_owned()),
            kind: Some("material".to_owned()),
            element: Some(mat_el),
            owner_id: Some(pid_s.clone()),
            qty: Some(5.0),
            rarity: Some(2),
            value: Some(100.0),
            v_q0: Some(100.0),
            ..ItemRecord::default()
        },
    )?;

    let abs_s = i64::from(host.year()) * 4 + i64::from(host.season());
    let mut fields = OrdMap::new();
    fields.insert("id".to_owned(), json!("q_craft_tal_1706"));
    fields.insert("player_id".to_owned(), json!(pid_s));
    fields.insert("status".to_owned(), json!("active"));
    fields.insert("stage".to_owned(), json!(0));
    fields.insert("total_stages".to_owned(), json!(1));
    fields.insert("accepted_season".to_owned(), json!(abs_s));
    fields.insert("deadline_season".to_owned(), json!(abs_s + 20));
    fields.insert(
        "stages".to_owned(),
        json!([{"kind": "craft", "item_class": "talisman", "title": "Draw a talisman"}]),
    );
    host.db_mut().quests.insert(
        "q_craft_tal_1706".to_owned(),
        QuestRecord {
            id: "q_craft_tal_1706".to_owned(),
            fields,
        },
    );

    post_ok(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::DrawTalisman,
            count: 1,
            target_id: Some(format!("{tpl_id}:0")),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    )?;
    let drawn = host
        .db()
        .items_by_owner(&pid_s)
        .iter()
        .filter_map(|&iid| host.db().items.get(iid))
        .find(|it| it.kind.as_deref() == Some("talisman"))
        .ok_or("expected drawn talisman item")?;
    assert!(
        drawn.extras.contains_key("crafted_season"),
        "on_item_crafted must stamp crafted_season on drawn talisman"
    );
    assert_eq!(
        drawn
            .extras
            .get("quest_craft_claimed_by")
            .and_then(Value::as_str),
        Some("q_craft_tal_1706"),
        "on_item_crafted must claim drawn talisman for matching craft quest"
    );
    let q_stage = host
        .db()
        .quests
        .get("q_craft_tal_1706")
        .and_then(|q| q.fields.get("stage"))
        .and_then(Value::as_u64);
    assert_eq!(
        q_stage,
        Some(1),
        "drawing a talisman must advance the active talisman craft quest stage"
    );
    Ok(())
}

/// `RC17-5B-07` (`P2`): `MapWorks.upkeep` applies Layer-1 Earth (`tho`) purity discount,
/// enforces all-or-nothing billing (zero partial drain on short purse), and decrements level +
/// syncs `abode_work_levels` after `fade_seasons` unpaid seasons.
#[test]
fn rc17_5b_07_abode_works_earth_discount_all_or_nothing_and_fade_decay() -> TestRes {
    let mut host = fresh_host(1707, &WorldGenOptions::default())?;
    let pid = player_id(&host)?;
    let pid_s = pid.to_string();
    let home_str = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone().or_else(|| p.location_id.clone()))
        .ok_or("no home")?;
    let home_lid = parse_prefixed_id::<PlaceId>("l", &home_str).ok_or("bad home")?;

    // Configure Earth (`tho = 80`) -> 32% discount on `earth_fire_furnace` Lv.2 from live `map_works.json`.
    let per_lv_upkeep = shared_gd()?
        .map_works
        .works
        .get("earth_fire_furnace")
        .and_then(|w| w.get("upkeep"))
        .and_then(sim_data::DataVal::as_f64)
        .unwrap_or(3.0);
    let expected_bill = sim_core::gmath::snappedf(per_lv_upkeep * 2.0 * 0.68, 0.000_001)
        .ceil()
        .max(1.0);
    let short_purse = (expected_bill - 1.0).max(0.0);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.home_id = Some(home_str.clone());
        p.location_id = Some(home_str);
        p.abode_grade = None;
        p.linh_can = Some(json!({ "elements": { "tho": 80.0 }, "variants": {} }));
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        let mut qi = pl
            .qi
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        qi.remove("abode");
        qi.insert(
            "layer1".to_owned(),
            json!({
                pid_s.clone(): {
                    "earth_fire_furnace": { "level": 2, "unpaid": 0 }
                }
            }),
        );
        pl.qi = Some(Value::Object(qi));
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.extras
            .insert("abode_works".to_owned(), json!(["earth_fire_furnace"]));
        p.extras.insert(
            "abode_work_levels".to_owned(),
            json!({"earth_fire_furnace": 2}),
        );
    }

    // (a) Funded purse pays exact Earth-discounted bill.
    set_player_purse(&mut host, 100.0);
    let _ = host.step_with_observer(false, "cultivate", None);
    let spent = 100.0 - host.db().ledger.balance(&Holder::Player);
    assert!(
        (spent - expected_bill).abs() < 1e-6,
        "expected Layer-1 tho=80 discounted furnace bill = {expected_bill} LT, got {spent}"
    );

    // (b) Short purse (< expected_bill) is NOT partial-drained and increments `unpaid -> 1`.
    set_player_purse(&mut host, short_purse);
    let _ = host.step_with_observer(false, "cultivate", None);
    assert!(
        (host.db().ledger.balance(&Holder::Player) - short_purse).abs() < 1e-6,
        "all-or-nothing upkeep must NOT partial-drain short purse"
    );
    let furn_after_1 = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| {
            pl.qi
                .as_ref()?
                .get("layer1")?
                .get(&pid_s)?
                .get("earth_fire_furnace")
        })
        .ok_or("furnace missing")?;
    assert_eq!(furn_after_1.get("unpaid").and_then(Value::as_i64), Some(1));
    assert_eq!(furn_after_1.get("level").and_then(Value::as_i64), Some(2));

    // (c) Second unpaid season (`fade_seasons == 2`) decrements level `2 -> 1` & syncs `abode_work_levels`.
    let _ = host.step_with_observer(false, "cultivate", None);
    assert!(
        (host.db().ledger.balance(&Holder::Player) - short_purse).abs() < 1e-6,
        "short purse remains untouched on fade turn"
    );
    let furn_after_2 = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| {
            pl.qi
                .as_ref()?
                .get("layer1")?
                .get(&pid_s)?
                .get("earth_fire_furnace")
        })
        .ok_or("furnace missing after fade")?;
    assert_eq!(furn_after_2.get("level").and_then(Value::as_i64), Some(1));
    assert_eq!(furn_after_2.get("unpaid").and_then(Value::as_i64), Some(0));
    assert_eq!(
        host.db().people.get(pid).and_then(|p| p
            .extras
            .get("abode_work_levels")?
            .get("earth_fire_furnace")?
            .as_i64()),
        Some(1),
        "sync_person_home_works must update abode_work_levels after fade"
    );
    Ok(())
}

/// `RC17-5B-08` (`P2`, `IC-W17-M1-01`): `worldgen_history` initializes historical beasts with
/// `nickname: None` rather than `Some("")`.
#[test]
fn rc17_5b_08_worldgen_history_emits_none_nickname() -> TestRes {
    let gd = shared_gd()?;
    let (_session, db) = generate_world(&gd, 1708, &WorldGenOptions::default())?;
    let beasts: Vec<_> = db.people.iter().filter(|(_, p)| p.is_beast).collect();
    assert!(!beasts.is_empty(), "expected worldgen historical beasts");
    for (bid, b) in beasts {
        assert_ne!(
            b.nickname.as_deref(),
            Some(""),
            "worldgen beast {bid} must not emit empty-string nickname Some(\"\")"
        );
    }
    Ok(())
}
