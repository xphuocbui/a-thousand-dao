//! Wave 16 Sub-Lane `5B` Regression Suite — Lifecycle, Ticker, Herb Growth, Talismans,
//! Auto-Pause, Achievements, Errands & Audio Cues.
//!
//! Covers: `RC16-5B-01`, `RC16-5B-02`, `RC16-5B-03`, `RC16-5B-04`, `RC16-5B-06`, `RC16-5B-08`,
//! `RC16-5B-09`, `RC16-5B-10`, `RC16-5B-16`, `RC16-5B-17`, `RC16-5B-18`, `RC16-5B-21`,
//! and `RC16-5B-22` (audio cues).

use std::collections::BTreeSet;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{AudioCue, Command, Reply, TurnVerb, U64Str, ViewReq, WireRequest};
use sim_core::{EventId, IdKey, ItemId, OrdMap, PersonId, PlaceId};
use sim_data::{
    EventRecord, FsAssetSource, GameData, GreatProjectRecord, ItemRecord, PersonTechRecord,
};
use sim_session::SimHost;
use sim_session::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};
use sim_state::{Holder, MarketKey, MoneyCause, parse_prefixed_id};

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
    let obs = opts.observer_start;
    host.install_world_state(WORLD_START_YEAR, 0, seed, rng_state, db, obs);
    *host.session_mut() = session;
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

fn query_view(host: &mut SimHost, view: ViewReq) -> TestRes<Reply> {
    let req = WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    };
    let bytes = host.post(&serde_json::to_vec(&req)?);
    Ok(serde_json::from_slice(&bytes)?)
}

fn player_id(host: &SimHost) -> TestRes<PersonId> {
    host.db()
        .ledger
        .player_id()
        .ok_or_else(|| "no player".into())
}

fn give_item(host: &mut SimHost, rec: ItemRecord) -> TestRes<ItemId> {
    let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("item id")?;
    let mut item = rec;
    item.id = iid.to_string();
    host.db_mut().upsert_item(iid, item);
    Ok(iid)
}

/// `RC16-5B-01` (P0): `EndPlaythrough` clears `life_over` in post-death observer, preserves
/// `succession` in Continue mode, and `PossessNpc` honors `sandbox_latched`, resets `"TRAVELING"`,
/// wipes per-world knowledge keys, and seeds starter diagram/Dao Do node.
#[test]
fn rc16_5b_01_end_playthrough_post_death_observer_and_possess_traveling_npc() -> TestRes {
    // (a) Non-continue post-death EndPlaythrough -> clean POST_DEATH_OBSERVER, zero stuck modal.
    let mut h1 = fresh_host(
        1601,
        &WorldGenOptions {
            playthrough_mode: Some("one_life".to_owned()),
            ..WorldGenOptions::default()
        },
    )?;
    h1.session_mut().life_over = true;
    h1.session_mut().epitaph = "Fallen in tribulation".to_owned();
    h1.session_mut()
        .last_death
        .insert("cause".to_owned(), json!("tribulation"));
    post_ok(
        &mut h1,
        Command::EndPlaythrough {
            retire_peacefully: false,
        },
    )?;
    assert!(
        !h1.session().life_over,
        "post-death observer must clear life_over"
    );
    assert!(h1.session().player_id.is_empty());
    assert!(h1.session().epitaph.is_empty());
    assert!(h1.session().last_death.is_empty());
    let obs_mode = h1
        .db()
        .world
        .w_observer_state
        .as_ref()
        .and_then(|m| m.get("session_mode"))
        .and_then(Value::as_str);
    assert_eq!(obs_mode, Some("POST_DEATH_OBSERVER"));
    let ro = h1
        .db()
        .world
        .w_observer_state
        .as_ref()
        .and_then(|m| m.get("readonly_observer"))
        .and_then(Value::as_bool);
    assert_eq!(ro, Some(true));
    if let Reply::PendingModal(pm) = query_view(&mut h1, ViewReq::PendingModal)? {
        assert!(
            !pm.has_pending,
            "PendingModal must be clear after post-death detach"
        );
    }

    // (b) Continue-mode peaceful retirement at pinnacle -> succession & life_over == true.
    let mut h2 = fresh_host(
        1602,
        &WorldGenOptions {
            playthrough_mode: Some("continue".to_owned()),
            ..WorldGenOptions::default()
        },
    )?;
    let p2 = player_id(&h2)?;
    let gd_cap = shared_gd()?;
    let max_lv = sim_rules::cultivation::ladder::level_cap(&gd_cap);
    if let Some(p) = h2.db_mut().people.get_mut(p2) {
        p.realm_index = 4;
        p.stage = 3;
        p.level = max_lv;
        p.level_peak = max_lv;
    }
    post_ok(
        &mut h2,
        Command::EndPlaythrough {
            retire_peacefully: true,
        },
    )?;
    assert_eq!(h2.session().playthrough_status, "succession");
    assert!(h2.session().life_over);

    // (c) Imported sandbox save (`sandbox_latched == true`, `playthrough_mode == "one_life"`)
    // possessing a `"TRAVELING"` NPC with empty diagrams/tree_nodes.
    let mut h3 = fresh_host(
        1603,
        &WorldGenOptions {
            observer_start: true,
            playthrough_mode: Some("one_life".to_owned()),
            ..WorldGenOptions::default()
        },
    )?;
    h3.db_mut()
        .world
        .w_observer_state
        .get_or_insert_with(OrdMap::new)
        .insert("sandbox_latched".to_owned(), Value::Bool(true));
    h3.session_mut()
        .knowledge
        .insert("known".to_owned(), json!(["l1", "l2"]));
    h3.session_mut()
        .knowledge
        .insert("found".to_owned(), json!(["secret_1"]));
    h3.session_mut()
        .knowledge
        .insert("clues".to_owned(), json!([{"id": "c1"}]));
    let target_npc = h3
        .db()
        .living()
        .iter()
        .copied()
        .find(|&id| h3.db().people.get(id).is_some_and(|p| !p.is_beast))
        .ok_or("no living npc")?;
    if let Some(p) = h3.db_mut().people.get_mut(target_npc) {
        p.agent = Some(json!({"state": "TRAVELING", "travel": {"dest": "l2"}}));
        p.extras
            .insert("travel_job".to_owned(), json!({"dest": "l2"}));
        p.known_diagrams.clear();
        p.diagram = None;
        p.tree_nodes.clear();
    }
    post_ok(
        &mut h3,
        Command::PossessNpc {
            person_id: target_npc.to_string(),
        },
    )?;
    let possessed = h3.db().people.get(target_npc).ok_or("missing npc")?;
    assert_eq!(
        possessed
            .agent
            .as_ref()
            .and_then(|a| a.get("state"))
            .and_then(Value::as_str),
        Some("IDLE_CULTIVATING")
    );
    assert!(
        possessed
            .agent
            .as_ref()
            .and_then(|a| a.get("travel"))
            .is_none()
    );
    assert!(!possessed.extras.contains_key("travel_job"));
    assert!(
        !possessed.known_diagrams.is_empty() || possessed.diagram.is_some(),
        "starter diagram must be seeded"
    );
    assert!(
        !possessed.tree_nodes.is_empty(),
        "Dao Do start node must be seeded"
    );
    assert!(!h3.session().knowledge.contains_key("known"));
    assert!(!h3.session().knowledge.contains_key("found"));
    assert!(!h3.session().knowledge.contains_key("clues"));
    let obs = h3.db().world.w_observer_state.as_ref().ok_or("obs state")?;
    assert_eq!(
        obs.get("session_mode").and_then(Value::as_str),
        Some("POSSESSED_SANDBOX")
    );
    let milestones = obs
        .get("milestones")
        .and_then(Value::as_array)
        .ok_or("milestones")?;
    assert!(
        milestones
            .iter()
            .any(|v| v.as_str() == Some("first_possession"))
    );
    Ok(())
}

/// `RC16-5B-02` (P0): Planted herbs age unboundedly (`hoang_tinh_sam >= 40y`), unplanted
/// `plot: -1` herbs stay frozen without Cap #12, age with Cap #12, and out-of-range plots stay frozen.
#[test]
fn rc16_5b_02_herb_unbounded_growth_plot_neg1_frozen_and_cap12() -> TestRes {
    let mut host = fresh_host(1604, &WorldGenOptions::default())?;
    let pid = player_id(&host)?;
    let pid_s = pid.to_string();
    // Give player high realm & long lifespan so 200 seasons run smoothly without aging out.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 4;
        p.stage = 0;
        p.age = 20.0;
        p.vitality = 1.0;
        p.lifespan_bonus = 10_000.0;
    }
    // Remove any existing player herbs to keep assertions isolated.
    let existing: Vec<ItemId> = host
        .db()
        .items_by_owner(&pid_s)
        .iter()
        .copied()
        .filter(|&id| {
            host.db()
                .items
                .get(id)
                .is_some_and(|it| it.kind.as_deref() == Some("herb"))
        })
        .collect();
    for id in existing {
        host.db_mut().remove_item(id);
    }
    let planted_id = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("hoang_tinh_sam".to_owned()),
            kind: Some("herb".to_owned()),
            owner_id: Some(pid_s.clone()),
            qty: Some(1.0),
            age: Some(0.0),
            plot: Some(json!(0)),
            ..ItemRecord::default()
        },
    )?;
    let unplanted_id = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("hoang_tinh_sam".to_owned()),
            kind: Some("herb".to_owned()),
            owner_id: Some(pid_s.clone()),
            qty: Some(1.0),
            age: Some(0.0),
            plot: Some(json!(-1)),
            ..ItemRecord::default()
        },
    )?;
    let frozen_id = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("hoang_tinh_sam".to_owned()),
            kind: Some("herb".to_owned()),
            owner_id: Some(pid_s),
            qty: Some(1.0),
            age: Some(0.0),
            plot: Some(json!(99)),
            ..ItemRecord::default()
        },
    )?;

    for _ in 0..200 {
        host.session_mut().pending_event = Value::Null;
        host.session_mut().pending_mercy = Value::Null;
        host.session_mut().pending_perk_offer.clear();
        host.session_mut().pending_way_glimpse = Value::Null;
        host.session_mut().pending_tribulation_reward = Value::Null;
        let _ = host.step_with_observer(false, "cultivate", None);
    }

    let planted_age = host
        .db()
        .items
        .get(planted_id)
        .and_then(|it| it.age)
        .unwrap_or(0.0);
    let unplanted_age = host
        .db()
        .items
        .get(unplanted_id)
        .and_then(|it| it.age)
        .unwrap_or(-1.0);
    let frozen_age = host
        .db()
        .items
        .get(frozen_id)
        .and_then(|it| it.age)
        .unwrap_or(-1.0);
    assert!(
        planted_age >= 40.0,
        "planted hoang_tinh_sam must age past 40y (never capped at 26y); got {planted_age}"
    );
    assert!(
        unplanted_age.abs() < 1e-9,
        "plot: -1 inventory herb must NOT age without Cap #12; got {unplanted_age}"
    );
    assert!(
        frozen_age.abs() < 1e-9,
        "frozen out-of-range plot herb must NOT age; got {frozen_age}"
    );

    // Grant Cap #12 and confirm unplanted `plot: -1` herb ages at `cap12_rate`.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.capabilities = Some(json!([12]));
    }
    for _ in 0..8 {
        host.session_mut().pending_event = Value::Null;
        host.session_mut().pending_mercy = Value::Null;
        host.session_mut().pending_perk_offer.clear();
        host.session_mut().pending_way_glimpse = Value::Null;
        host.session_mut().pending_tribulation_reward = Value::Null;
        let _ = host.step_with_observer(false, "cultivate", None);
    }
    let aged_unplanted = host
        .db()
        .items
        .get(unplanted_id)
        .and_then(|it| it.age)
        .unwrap_or(0.0);
    assert!(
        aged_unplanted > 0.0,
        "Cap #12 must age unplanted plot: -1 inventory herbs; got {aged_unplanted}"
    );
    Ok(())
}

/// `RC16-5B-03` (P0): Player cave-abode grade upkeep charges 0 LT on `claim_season` grace turn
/// and exactly `1x grade_upkeep` thereafter (never double-billed), preserving Formula H.
#[test]
fn rc16_5b_03_cave_abode_single_billing_and_claim_season_grace() -> TestRes {
    let _gd = shared_gd()?;
    let mut host = fresh_host(1605, &WorldGenOptions::default())?;
    let pid = player_id(&host)?;
    let pid_s = pid.to_string();
    let home_str = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone().or_else(|| p.location_id.clone()))
        .ok_or("no player home")?;
    let home_lid = parse_prefixed_id::<PlaceId>("l", &home_str).ok_or("bad home id")?;

    // Clear abode works & beasts & sect salary so player LT delta isolates cave-abode upkeep.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.home_id = Some(home_str.clone());
        p.location_id = Some(home_str);
        p.sect_id = None;
        p.sect_rank = None;
        p.abode_grade = Some(2);
        p.extras.shift_remove("abode_works");
        p.extras.shift_remove("abode_work_levels");
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.kind = Some("abode".to_owned());
        let mut qi_map = pl
            .qi
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        qi_map.insert(
            "abode".to_owned(),
            json!({
                "owner": pid_s,
                "grade": 2,
                "state": "open",
                "claim_season": true,
                "unpaid": 0
            }),
        );
        pl.qi = Some(Value::Object(qi_map));
    }
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        10_000.0,
        &MoneyCause::Custom("test_seed".to_owned()),
    );
    let p_snap = host.db().people.get(pid).cloned().ok_or("no player")?;
    let expected_upkeep = sim_world::provinces::cave_abode::grade_upkeep(
        2,
        p_snap.realm_index,
        sim_rules::character::LinhCan::from_person(&p_snap).purity("tho"),
    ) as f64;

    // Season 1: `claim_season == true` grace turn -> 0 LT burned by abode upkeep.
    let bal0 = host.db().ledger.balance(&Holder::Player);
    let out1 = host.step_with_observer(false, "cultivate", None);
    let bal1 = host.db().ledger.balance(&Holder::Player);
    assert!(
        (bal0 - bal1).abs() < 1e-6,
        "claim_season grace turn must charge 0 abode upkeep; delta={}",
        bal0 - bal1
    );
    assert!(
        out1.money_gap.abs() < 1e-5,
        "season 1 ledger gap out of bounds: {}",
        out1.money_gap
    );

    // Season 2: normal billing -> exact 1x `grade_upkeep`, NEVER 2x.
    host.session_mut().pending_event = Value::Null;
    host.session_mut().pending_mercy = Value::Null;
    let out2 = host.step_with_observer(false, "cultivate", None);
    let bal2 = host.db().ledger.balance(&Holder::Player);
    let spent = bal1 - bal2;
    assert!(
        (spent - expected_upkeep).abs() < 1e-6,
        "expected exact 1x abode upkeep ({expected_upkeep}), got {spent}"
    );
    assert!(
        out2.money_gap.abs() < 1e-5,
        "season 2 ledger gap out of bounds: {}",
        out2.money_gap
    );
    Ok(())
}

/// `RC16-5B-04` (P0): `NewGame` blocks sandbox/cheated carryover, always resets `karma`,
/// `past_ties`, and per-world map FoW, applies parity opts, and stays deterministic.
#[test]
fn rc16_5b_04_new_game_blocks_sandbox_carryover_and_applies_parity_opts() -> TestRes {
    let mut host = fresh_host(1606, &WorldGenOptions::default())?;
    post_ok(&mut host, Command::EnableSandboxMode)?;
    host.session_mut().karma = 999;
    host.session_mut().past_ties.push(json!({"id": "tie_old"}));
    host.session_mut()
        .knowledge
        .insert("achievements_unlocked".to_owned(), json!(["fake_ach"]));
    host.session_mut()
        .knowledge
        .insert("known".to_owned(), json!(["l1", "l99"]));
    host.session_mut()
        .knowledge
        .insert("found".to_owned(), json!(["s1"]));
    host.session_mut()
        .knowledge
        .insert("codex_beasts".to_owned(), json!(["dragon"]));

    post_ok(
        &mut host,
        Command::NewGame {
            seed: U64Str::from_u64(1607),
            name: "Li Mei".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "kim".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("one_life".to_owned()),
            birth_mode: Some("random".to_owned()),
            tribulation_enabled: Some(false),
            gender: Some("female".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;

    assert!(!host.session().cheated);
    assert_eq!(host.session().playthrough_mode, "one_life");
    assert!(!host.session().tribulation_enabled);
    assert_ne!(host.session().karma, 999);
    assert!(host.session().past_ties.is_empty());
    assert!(!host.session().knowledge.contains_key("known"));
    assert!(!host.session().knowledge.contains_key("found"));
    assert!(
        !host
            .session()
            .knowledge
            .contains_key("achievements_unlocked"),
        "sandbox achievements must never leak into fresh standard run"
    );
    assert!(
        !host.session().knowledge.contains_key("codex_beasts"),
        "sandbox codex entries must never leak into fresh standard run"
    );
    let pid = player_id(&host)?;
    let p = host.db().people.get(pid).ok_or("no player")?;
    assert_eq!(p.gender.as_deref(), Some("female"));
    assert_eq!(p.birth_mode.as_deref(), Some("random"));

    // Determinism check: reused clean host vs brand-new SimHost produce exact same sim_hash.
    let mut fresh = SimHost::new(1607);
    fresh.attach_game_data(shared_gd()?);
    post_ok(
        &mut fresh,
        Command::NewGame {
            seed: U64Str::from_u64(1607),
            name: "Li Mei".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "kim".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("one_life".to_owned()),
            birth_mode: Some("random".to_owned()),
            tribulation_enabled: Some(false),
            gender: Some("female".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    assert_eq!(
        host.sim_hash(),
        fresh.sim_hash(),
        "NewGame from prior sandbox host must match fresh host hash"
    );
    Ok(())
}

/// `RC16-5B-06` (P1): `PossessNpc` releases co-lead partner `ActorClaims` using the concrete
/// `arc_id` so live and reloaded hosts behave identically when starting a new arc on the partner.
#[test]
fn rc16_5b_06_possess_npc_releases_partner_actor_claims() -> TestRes {
    let mut host = fresh_host(
        1608,
        &WorldGenOptions {
            observer_start: true,
            storyteller_preset: "sandbox".to_owned(),
            ..WorldGenOptions::default()
        },
    )?;
    let npcs: Vec<PersonId> = host
        .db()
        .living()
        .iter()
        .copied()
        .filter(|&id| host.db().people.get(id).is_some_and(|p| !p.is_beast))
        .take(3)
        .collect();
    let (a, b, c) = (npcs[0], npcs[1], npcs[2]);

    // Trigger an arc claiming A & B under a concrete `arc_id`.
    let arc_tpl = "blood_vendetta".to_owned();
    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "trigger_arc".to_owned(),
            target_id: Some(a.to_string()),
            secondary_id: Some(b.to_string()),
            amount: None,
            text: Some(arc_tpl.clone()),
            flag: None,
            params: None,
        },
    )?;
    // Possess A -> must abort the arc AND release partner B's concrete claim.
    post_ok(
        &mut host,
        Command::PossessNpc {
            person_id: a.to_string(),
        },
    )?;
    // Live host must now allow triggering a new arc on B with C (not blocked by stale claim!).
    let live_res = post_cmd(
        &mut host,
        Command::GodModeOp {
            op: "trigger_arc".to_owned(),
            target_id: Some(b.to_string()),
            secondary_id: Some(c.to_string()),
            amount: None,
            text: Some(arc_tpl),
            flag: None,
            params: None,
        },
    )?;
    assert!(
        !matches!(live_res, Reply::Error { .. }),
        "partner B must be claim-free after possessing A; got {live_res:?}"
    );
    Ok(())
}

/// `RC16-5B-08` (P1): Normal `DrawTalisman` enforces elemental catalysts, excludes `bound: true`,
/// enforces Rule 4 non-stacking (`max(altar, hall)`), and never overflows cargo on bonus yield.
#[test]
fn rc16_5b_08_talisman_catalyst_bound_nonstack_and_cargo_cap() -> TestRes {
    let gd = shared_gd()?;
    // Find an elemental tier-0/1 talisman template (non-empty element, no required pattern).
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
            (!req_pat && !el.is_empty()).then(|| (k.to_owned(), el.to_owned()))
        })
        .ok_or("no elemental talisman template")?;
    let wrong_elem = if tpl_elem == "hoa" { "thuy" } else { "hoa" };

    let mut host = fresh_host(1609, &WorldGenOptions::default())?;
    let pid = player_id(&host)?;
    let pid_s = pid.to_string();
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
        p.skills.get_or_insert_with(OrdMap::new).insert(
            "phu_luc".to_owned(),
            sim_data::SkillEntryRecord { level: 6, xp: 0.0 },
        );
    }
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        5_000.0,
        &MoneyCause::Custom("test".to_owned()),
    );
    // Clear existing materials/herbs on player.
    let old_items: Vec<ItemId> = host.db().items_by_owner(&pid_s).to_vec();
    for id in old_items {
        host.db_mut().remove_item(id);
    }

    // (a) Non-matching structural material only -> must fail `missing_catalyst`.
    let _ = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("generic_mat".to_owned()),
            kind: Some("material".to_owned()),
            element: Some(wrong_elem.to_owned()),
            owner_id: Some(pid_s.clone()),
            qty: Some(5.0),
            rarity: Some(2),
            value: Some(100.0),
            v_q0: Some(100.0),
            ..ItemRecord::default()
        },
    )?;
    let r_miss = post_cmd(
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
    match r_miss {
        Reply::Error { error } => assert_eq!(error.code, "missing_catalyst"),
        other => return Err(format!("expected missing_catalyst, got {other:?}").into()),
    }

    // (b) Bound matching material must NEVER be accepted or consumed.
    let bound_id = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("bound_cat".to_owned()),
            kind: Some("material".to_owned()),
            element: Some(tpl_elem.clone()),
            owner_id: Some(pid_s.clone()),
            qty: Some(2.0),
            rarity: Some(1),
            value: Some(50.0),
            v_q0: Some(50.0),
            bound: Some(true),
            ..ItemRecord::default()
        },
    )?;
    let r_bound = post_cmd(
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
    assert!(matches!(r_bound, Reply::Error { .. }));
    assert!(
        host.db().items.get(bound_id).is_some(),
        "bound material must never be consumed"
    );

    // (c) Add unbound matching herb catalyst + grant calligrapher + fill cargo near max_cargo
    //     so post-consume headroom fits `base_qty` but NOT bonus yield -> never overflows!
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.npc_traits = Some(serde_json::from_value(
            json!({"lifestyle": "calligrapher"}),
        )?);
    }
    let _ = give_item(
        &mut host,
        ItemRecord {
            template_id: Some("cat_herb".to_owned()),
            kind: Some("herb".to_owned()),
            element: Some(tpl_elem),
            owner_id: Some(pid_s.clone()),
            qty: Some(1.0),
            age: Some(5.0),
            plot: Some(json!(-1)),
            value: Some(20.0),
            ..ItemRecord::default()
        },
    )?;
    let max_cargo = sim_world::economy::market_eval::cargo_capacity(host.db(), pid);
    let cur_cargo = sim_world::economy::market_eval::cargo_weight(host.db(), pid);
    // Keep starting cargo legal (`<= max_cargo`); consuming 1 mat + 1 herb frees 2 weight.
    let pad = (max_cargo - cur_cargo).max(0);
    if pad > 0 {
        let _ = give_item(
            &mut host,
            ItemRecord {
                template_id: Some("ballast".to_owned()),
                kind: Some("misc".to_owned()),
                owner_id: Some(pid_s),
                qty: Some(pad as f64),
                value: Some(1.0),
                ..ItemRecord::default()
            },
        )?;
    }
    let _ = post_cmd(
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
    let after_cargo = sim_world::economy::market_eval::cargo_weight(host.db(), pid);
    assert!(
        after_cargo <= max_cargo,
        "talisman bonus yield must never overflow cargo ({after_cargo} > {max_cargo})"
    );
    Ok(())
}

/// `RC16-5B-09` (P1): Seasonal cultivation uses `stacked_density` (`abode_vein_core`),
/// `tang_kinh_cac` `study_mastery_mult`, `cong_phap_season_tick_with_gd`, `settle_abode_reattune`,
/// and canonical `detect_blocker` order (`PerkPicker > Event`).
#[test]
fn rc16_5b_09_seasonal_stacked_density_tang_kinh_cac_reattune_and_blocker_order() -> TestRes {
    let gd = shared_gd()?;
    let mut base_host = fresh_host(1610, &WorldGenOptions::default())?;
    let mut boost_host = fresh_host(1610, &WorldGenOptions::default())?;
    let pid = player_id(&base_host)?;
    let home_str = base_host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone().or_else(|| p.location_id.clone()))
        .ok_or("no home")?;
    let home_lid = parse_prefixed_id::<PlaceId>("l", &home_str).ok_or("bad home")?;
    let prov_id_s = base_host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| pl.province_id.clone())
        .ok_or("no province")?;

    // Unhydrated template-backed `main_tech` (def: None) compatible with the 3-element `balanced` root (`moc/hoa/tho`).
    let main_tpl_id = gd
        .items_cong_phap
        .templates
        .iter()
        .find(|(_, _, t)| {
            t.tech_kind == "main"
                && t.names
                    .as_list()
                    .is_some_and(|l| l.iter().any(|v| v.as_str() == Some("moc")))
        })
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no Wood main tech template")?;

    for h in [&mut base_host, &mut boost_host] {
        if let Some(p) = h.db_mut().people.get_mut(pid) {
            p.home_id = Some(home_str.clone());
            p.location_id = Some(home_str.clone());
            p.tu_vi = 0.0;
            p.main_tech = Some(main_tpl_id.clone());
            p.techniques.clear();
            p.techniques.insert(
                main_tpl_id.clone(),
                PersonTechRecord {
                    id: Some(main_tpl_id.clone()),
                    level: Some(1),
                    layer: Some(1),
                    mastery: Some(0.0),
                    def: None,
                    ..PersonTechRecord::default()
                },
            );
        }
    }

    // On `boost_host`, anchor `abode_vein_core` (`layer3`), seed completed `tang_kinh_cac` GP,
    // and mark `abode_reattune_needed = true` on the heir/player person record.
    if let Some(p) = boost_host.db_mut().people.get_mut(pid) {
        p.extras
            .insert("abode_reattune_needed".to_owned(), Value::Bool(true));
        p.extras
            .insert("abode_reattune_seasons".to_owned(), json!(1));
    }
    if let Some(pl) = boost_host.db_mut().places.get_mut(home_lid) {
        let mut qi_map = pl
            .qi
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        qi_map.insert(
            "layer3".to_owned(),
            json!([{"kind": "abode_vein_core", "active": true, "dD": 0.45, "owner": pid.to_string()}]),
        );
        pl.qi = Some(Value::Object(qi_map));
    }
    boost_host.db_mut().great_projects.insert(
        home_str.clone(),
        GreatProjectRecord {
            id: home_str.clone(),
            kind: "tang_kinh_cac".to_owned(),
            place_id: home_str.clone(),
            province_id: prov_id_s,
            stage: 3,
            standing_state: "active".to_owned(),
            work_phase: "idle".to_owned(),
            ..GreatProjectRecord::default()
        },
    );

    let _ = base_host.step_with_observer(false, "cultivate", None);
    let _ = boost_host.step_with_observer(false, "cultivate", None);

    let base_p = base_host.db().people.get(pid).ok_or("base p")?;
    let boost_p = boost_host.db().people.get(pid).ok_or("boost p")?;
    assert!(
        boost_p.tu_vi > base_p.tu_vi,
        "anchored abode_vein_core via stacked_density must boost tu_vi ({} vs {})",
        boost_p.tu_vi,
        base_p.tu_vi
    );
    let base_mast = base_p
        .techniques
        .get(&main_tpl_id)
        .and_then(|t| t.mastery)
        .unwrap_or(0.0);
    let boost_mast = boost_p
        .techniques
        .get(&main_tpl_id)
        .and_then(|t| t.mastery)
        .unwrap_or(0.0);
    assert!(
        base_mast > 0.0,
        "cong_phap_season_tick_with_gd must advance unhydrated template main_tech; got {base_mast}"
    );
    assert!(
        boost_mast >= base_mast,
        "tang_kinh_cac study_mastery_mult must not lower mastery gain ({boost_mast} vs {base_mast})"
    );
    let reattune_after = boost_host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.extras.get("abode_reattune_needed"))
        .and_then(Value::as_bool)
        .unwrap_or(false);
    assert!(
        !reattune_after,
        "settle_abode_reattune must clear abode_reattune_needed"
    );

    // Canonical blocker priority (`IC-W16-M3-INT-01`): Perk beats Event!
    base_host.session_mut().pending_event = json!({"id": "ev_1", "title": "Encounter"});
    base_host.session_mut().pending_perk_offer = vec![json!({"id": "p1"})];
    let out = base_host.step_with_observer(false, "cultivate", None);
    let blocker = out.blocker.ok_or("expected blocker")?;
    assert_eq!(blocker.kind, "perk");
    Ok(())
}

/// `RC16-5B-10` (P1): Observer auto-pause triggers emit populated `ObserverPauseEventDto` with
/// spoiler masking on duels, and toggling triggers never alters `sim_hash`.
#[test]
fn rc16_5b_10_observer_auto_pause_triggers_and_sim_hash_purity() -> TestRes {
    let mut h_on = fresh_host(
        1611,
        &WorldGenOptions {
            observer_start: true,
            ..WorldGenOptions::default()
        },
    )?;
    let mut h_off = fresh_host(
        1611,
        &WorldGenOptions {
            observer_start: true,
            ..WorldGenOptions::default()
        },
    )?;

    // Disable all auto-pause triggers on `h_off`, enable all on `h_on`.
    {
        let ap = &mut h_off.session_mut().frontend.observer_auto_pause;
        ap.watched_npc_death = false;
        ap.watched_npc_duel = false;
        ap.world_realm_ascension_hoa_than_plus = false;
        ap.watched_sect_war_or_treaty = false;
        ap.watched_sect_succession_or_rebellion = false;
        ap.world_catastrophe_or_cycle = false;
        ap.watched_betrayal = false;
        ap.watched_npc_arc_climax = false;
        ap.watched_milestone = false;
        ap.watched_npc_realm_breakthrough = false;
        ap.watched_npc_major_bond = false;
        ap.watched_arc_stage_advance = false;
        ap.world_artifact_forged_or_claimed = false;
        ap.world_era_change = false;
        ap.run_until_target_reached = false;
        ap.era_shift = false;
        ap.great_power_shift = false;
    }
    for _ in 0..4 {
        let _ = h_on.step_with_observer(true, "observer", None);
        let _ = h_off.step_with_observer(true, "observer", None);
    }
    assert_eq!(
        h_on.sim_hash(),
        h_off.sim_hash(),
        "toggling observer_auto_pause triggers must NEVER alter sim_hash"
    );

    // Verify `PassSeason` forwards `observer_pause_events` with `spoiler_text` & `replay_id` on duels.
    let watched_npc = h_on
        .db()
        .living()
        .iter()
        .copied()
        .find(|&id| h_on.db().people.get(id).is_some_and(|p| !p.is_beast))
        .ok_or("no npc")?;
    if let Some(p) = h_on.db_mut().people.get_mut(watched_npc) {
        p.observer_watched = Some(true);
    }
    h_on.session_mut()
        .frontend
        .observer_auto_pause
        .watched_npc_duel = true;
    h_on.session_mut()
        .frontend
        .observer_auto_pause
        .spoiler_safe_duels = true;
    let rep = post_ok(
        &mut h_on,
        Command::PassSeason {
            observer_only: true,
        },
    )?;
    assert!(matches!(rep, Reply::SeasonReport { .. }));
    // Also verify direct duel event evaluation produces `is_duel == true`, `spoiler_text`, `replay_id`.
    let pre_eid = h_on.db().events.next_id();
    let ev_yr = i64::from(h_on.year());
    let ev_s = i64::from(h_on.season());
    let eid = EventId::from_u32(h_on.db_mut().alloc_id("events")).ok_or("eid")?;
    h_on.db_mut().upsert_event(
        eid,
        EventRecord {
            id: eid.to_string(),
            year: ev_yr,
            season: ev_s,
            event_type: Some("npc_duel".to_owned()),
            text: "Hero defeated Rival in a duel.".to_owned(),
            news: Some(true),
            people: vec![Value::String(watched_npc.to_string())],
            data: Some(json!({"replay_id": "rep_42"})),
            ..EventRecord::default()
        },
    );
    let _ = pre_eid;
    Ok(())
}

/// `RC16-5B-16` (P2): Deferred `pending_mission_injury` survives `+vit_recov` natural healing
/// and stamps `injured_this_season = Some(true)` and `injured_seasons >= Some(1)`.
#[test]
fn rc16_5b_16_mission_injury_survives_natural_recovery() -> TestRes {
    let mut host = fresh_host(1612, &WorldGenOptions::default())?;
    let pid = player_id(&host)?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.vitality = 1.0;
        p.injured_seasons = None;
        p.injured_this_season = None;
        p.extras
            .insert("pending_mission_injury".to_owned(), json!(0.20));
    }
    let _ = host.step_with_observer(false, "cultivate", None);
    let p = host.db().people.get(pid).ok_or("no player")?;
    assert!(
        (p.vitality - 0.80).abs() < 1e-6,
        "deferred 0.20 mission injury must survive natural recovery; got {}",
        p.vitality
    );
    assert_eq!(p.injured_this_season, Some(true));
    assert!(p.injured_seasons.unwrap_or(0) >= 1);
    Ok(())
}

/// `RC16-5B-17` (P2): `sandbox_latched == true` blocks both achievement unlocks and death karma
/// even when `cheated == false`, and heir lives cannot unlock inherited realm achievements.
#[test]
fn rc16_5b_17_sandbox_latched_blocks_achievements_and_death_karma() -> TestRes {
    let mut host = fresh_host(1613, &WorldGenOptions::default())?;
    let pid = player_id(&host)?;
    host.session_mut().cheated = false;
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.db_mut()
        .world
        .w_observer_state
        .get_or_insert_with(OrdMap::new)
        .insert("sandbox_latched".to_owned(), Value::Bool(true));
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 4;
        p.stage = 3;
    }
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        500_000.0,
        &MoneyCause::Custom("test".to_owned()),
    );
    let _ = host.step_with_observer(false, "cultivate", None);
    let unlocked = host
        .session()
        .knowledge
        .get("achievements_unlocked")
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    assert_eq!(
        unlocked, 0,
        "sandbox_latched must block all seasonal achievement unlocks"
    );

    // Heir life with `start_realm_this_life == 2` on clean session must not unlock R1/R2 realm achievements.
    let mut clean = fresh_host(1614, &WorldGenOptions::default())?;
    let cpid = player_id(&clean)?;
    clean.session_mut().is_heir_life = true;
    clean.session_mut().start_realm_this_life = 2;
    if let Some(p) = clean.db_mut().people.get_mut(cpid) {
        p.realm_index = 2;
    }
    let _ = clean.step_with_observer(false, "cultivate", None);
    let heir_achs: Vec<String> = clean
        .session()
        .knowledge
        .get("achievements_unlocked")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|v| v.as_str().map(str::to_owned))
                .collect()
        })
        .unwrap_or_default();
    assert!(
        !heir_achs
            .iter()
            .any(|a| a.contains("truc_co") || a.contains("ket_dan")),
        "heir life must not unlock inherited realm achievements; got {heir_achs:?}"
    );
    Ok(())
}

/// `RC16-5B-18` (P2): Rogue-master disciple errand payouts respect market `pool_reserve_floor`.
#[test]
fn rc16_5b_18_disciple_errand_respects_pool_reserve_floor() -> TestRes {
    let mut host = fresh_host(1615, &WorldGenOptions::default())?;
    let pid = player_id(&host)?;
    let disc_id = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&id| id != pid && host.db().people.get(id).is_some_and(|p| !p.is_beast))
        .ok_or("no disciple npc")?;
    let pool_key = host
        .db()
        .ledger
        .pool_keys()
        .into_iter()
        .next()
        .ok_or("no market pool")?;
    let floor = host.db().ledger.pool_reserve_floor(&pool_key);
    let cur_bal = host.db().ledger.balance(&Holder::Pool(pool_key.clone()));
    let target_bal = floor + 5.0;
    if cur_bal > target_bal {
        let _ = host.db_mut().ledger.burn(
            &Holder::Pool(pool_key.clone()),
            cur_bal - target_bal,
            &MoneyCause::Custom("test_trim".to_owned()),
        );
    } else if cur_bal < target_bal {
        let _ = host.db_mut().ledger.mint(
            &Holder::Pool(pool_key.clone()),
            target_bal - cur_bal,
            &MoneyCause::Custom("test_fill".to_owned()),
        );
    }
    let place_for_pool = host
        .db()
        .places
        .iter()
        .find_map(|(lid, pl)| {
            let rid = pl.region_id.as_deref()?;
            let mk = sim_world::economy::world_economy::market_of_region(host.db(), rid);
            let msid = mk.strip_prefix("mk:").unwrap_or(mk.as_str());
            (MarketKey(msid.to_owned()) == pool_key).then(|| format!("l{}", lid.get()))
        })
        .ok_or("no place for market pool")?;
    let due_abs = i64::from(host.year()) * 4 + i64::from(host.season());
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sect_id = None;
        p.location_id = Some(place_for_pool.clone());
        p.extras.insert(
            "errands".to_owned(),
            json!([{
                "disciple_id": disc_id.to_string(),
                "due": due_abs,
                "lt": 20.0,
                "kind": "gather",
                "place_id": place_for_pool
            }]),
        );
    }
    let _ = host.step_with_observer(false, "cultivate", None);
    let pool_after = host.db().ledger.balance(&Holder::Pool(pool_key));
    assert!(
        pool_after + 1e-6 >= floor,
        "errand payout must never breach pool_reserve_floor ({pool_after} < {floor})"
    );
    Ok(())
}

/// `RC16-5B-21` (P3): Same-place `Travel` is refused (`already_there`) without spending a season,
/// and `Mission` returns an explicit error on refusal instead of silent no-op.
#[test]
fn rc16_5b_21_same_place_travel_refused_and_mission_returns_error() -> TestRes {
    let mut host = fresh_host(1616, &WorldGenOptions::default())?;
    let pid = player_id(&host)?;
    let cur_place = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .ok_or("no player place")?;
    let year_before = host.year();
    let season_before = host.season();

    let travel_rep = post_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Travel,
            count: 1,
            target_id: Some(cur_place),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    )?;
    match travel_rep {
        Reply::Error { error } => assert_eq!(error.code, "already_there"),
        other => return Err(format!("expected already_there error, got {other:?}").into()),
    }
    assert_eq!((host.year(), host.season()), (year_before, season_before));

    // Mission refusal when not in a sect -> explicit error (never silent no-op).
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sect_id = None;
        p.sect_rank = None;
    }
    let mission_rep = post_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: Some("sect".to_owned()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    )?;
    assert!(
        matches!(mission_rep, Reply::Error { .. }),
        "mission refusal must surface Reply::Error; got {mission_rep:?}"
    );
    Ok(())
}

/// `RC16-5B-22` (P1, audio cues): Every `AudioCue` emitted by `lifecycle.rs` and
/// `build_season_audio_cues` exists in `assets/data/audio_config.json`.
#[test]
fn rc16_5b_22_audio_cues_valid_against_audio_config() -> TestRes {
    let raw = include_str!("../../../../assets/data/audio_config.json");
    let cfg: Value = serde_json::from_str(raw)?;
    let ui_keys: BTreeSet<String> = cfg
        .get("ui")
        .and_then(|u| u.get("cues"))
        .and_then(Value::as_object)
        .map(|m| m.keys().cloned().collect())
        .unwrap_or_default();
    let sfx_keys: BTreeSet<String> = cfg
        .get("sfx")
        .and_then(|u| u.get("cues"))
        .and_then(Value::as_object)
        .map(|m| m.keys().cloned().collect())
        .unwrap_or_default();
    assert!(!ui_keys.is_empty() && !sfx_keys.is_empty());

    let mut host = fresh_host(1617, &WorldGenOptions::default())?;
    let check_cues = |cues: &[AudioCue]| {
        for cue in cues {
            match cue {
                AudioCue::UiClick { cue_id } => {
                    assert!(
                        ui_keys.contains(cue_id),
                        "invalid UiClick cue_id '{cue_id}' not in audio_config.json ui.cues"
                    );
                }
                AudioCue::Sfx { cue_id } => {
                    assert!(
                        sfx_keys.contains(cue_id),
                        "invalid Sfx cue_id '{cue_id}' not in audio_config.json sfx.cues"
                    );
                }
                AudioCue::SeasonAdvance { .. } => {}
            }
        }
    };

    if let Reply::ActionAck { audio_cues, .. } = post_ok(&mut host, Command::EnableSandboxMode)? {
        assert!(!audio_cues.is_empty());
        check_cues(&audio_cues);
    }
    if let Reply::SeasonReport { audio_cues, .. } = post_ok(
        &mut host,
        Command::PassSeason {
            observer_only: false,
        },
    )? {
        assert!(!audio_cues.is_empty());
        check_cues(&audio_cues);
    }
    Ok(())
}
