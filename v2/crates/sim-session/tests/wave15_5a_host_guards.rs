//! Wave 15 Sub-Lane `5A` regression tests, Part 1: host, modal guards, observer rules, `sim_hash`
//! coverage, and save/load parity (`RC15-5A-01/02/03/08/10/21/26/36/54/57/60/65`).

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, FocusBaselineDto, FrontendBlock, Reply, TurnVerb, WireError, WireRequest};
use sim_core::{IdKey, ItemId, PersonId, PlaceId, SectId};
use sim_data::{EventFollowupRecord, FsAssetSource, GameData, PersonDiagramRecord, PersonRecord};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause};
use sim_story::events::{EventChoice, LiveEvent};

type Res = Result<(), String>;

fn gd() -> Result<Arc<GameData>, String> {
    static CELL: OnceLock<Arc<GameData>> = OnceLock::new();
    if let Some(d) = CELL.get() {
        return Ok(d.clone());
    }
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let loaded =
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| e.to_string())?);
    Ok(CELL.get_or_init(|| loaded).clone())
}

fn decode(bytes: &[u8]) -> Reply {
    serde_json::from_slice(bytes).unwrap_or_else(|e| Reply::Error {
        error: WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
}

fn cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
}

fn code_of(reply: &Reply) -> &str {
    match reply {
        Reply::Error { error } => error.code.as_str(),
        _ => "",
    }
}

#[track_caller]
fn assert_ack(reply: &Reply) {
    assert!(
        matches!(reply, Reply::ActionAck { .. }),
        "expected ActionAck, got {reply:?}"
    );
}

#[track_caller]
fn assert_err(reply: &Reply, want: &str) {
    assert_eq!(
        code_of(reply),
        want,
        "expected Error({want}), got {reply:?}"
    );
}

fn pid(n: u32) -> PersonId {
    PersonId::from_raw(n).unwrap_or(PersonId::new(NonZeroU32::MIN))
}
fn iid(n: u32) -> ItemId {
    ItemId::from_raw(n).unwrap_or(ItemId::new(NonZeroU32::MIN))
}
fn lid(n: u32) -> PlaceId {
    PlaceId::from_raw(n).unwrap_or(PlaceId::new(NonZeroU32::MIN))
}

fn host_with_player(seed: u64, realm: i64) -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    let hi = sim_rules::cultivation::ladder::band(&g, realm)[1];
    for (n, raw) in [
        (
            1,
            json!({"id": "l1", "name": "Home Peak", "kind": "abode", "density": 2.0, "tile": [50, 50],
                   "qi": {"shares": {"moc": 40.0, "hoa": 30.0, "kim": 15.0, "thuy": 10.0, "tho": 5.0},
                          "abode": {"owner": "p1", "grade": 2, "state": "open"}}}),
        ),
        (
            2,
            json!({"id": "l2", "name": "Veiled Hollow", "kind": "site", "hidden": true, "tile": [54, 50]}),
        ),
    ] {
        let rec = serde_json::from_value(raw).map_err(|e| e.to_string())?;
        host.db_mut().upsert_place(lid(n), rec);
    }
    for (n, name) in [(1, "Test Cultivator"), (2, "Beaten Rival")] {
        let rec: PersonRecord = serde_json::from_value(json!({
            "id": format!("p{n}"), "name": name, "alive": true, "is_player": n == 1,
            "age": 25.0, "realm_index": realm, "level": hi, "level_peak": hi, "stage": 1,
            "tu_vi": 10.0, "vitality": 1.0, "birth_mode": "thien_dinh",
            "location_id": "l1", "home_id": "l1", "abode_grade": 2, "tree_points": 5,
            "linh_can": {"elements": {"moc": 70.0, "hoa": 65.0}},
            "thien_phu": {"ngo_tinh": 60.0, "can_cot": 60.0, "than_hon": 60.0, "khi_van": 60.0,
                          "dao_tam": 60.0, "mi_luc": 50.0, "nghi_luc": 50.0}
        }))
        .map_err(|e| e.to_string())?;
        host.db_mut().upsert_person(pid(n), rec);
    }
    host.db_mut().ledger.set_player_id_raw(Some(pid(1)));
    host.db_mut().rebuild_indices();
    let _ = host
        .db_mut()
        .ledger
        .mint(&Holder::Player, 10_000.0, &MoneyCause::Custom("t".into()));
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    Ok((host, g))
}

fn edit(host: &mut SimHost, f: impl FnOnce(&mut PersonRecord)) {
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        f(p);
    }
}

fn tam_tai() -> Option<PersonDiagramRecord> {
    Some(PersonDiagramRecord {
        id: "tam_tai".to_owned(),
        level: 1,
        ..PersonDiagramRecord::default()
    })
}

fn add_item(host: &mut SimHost, n: u32, raw: Value) -> Result<String, String> {
    let mut rec: sim_data::ItemRecord = serde_json::from_value(raw).map_err(|e| e.to_string())?;
    rec.id = format!("i{n}");
    host.db_mut().upsert_item(iid(n), rec);
    Ok(format!("i{n}"))
}

/// A resolvable one-choice event with no effects.
fn quiet_event() -> Value {
    serde_json::to_value(LiveEvent {
        template_id: "ev_quiet".to_owned(),
        root_id: "p1".to_owned(),
        title: "A Quiet Road".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Walk on".to_owned(),
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    })
    .unwrap_or_default()
}

fn resolve_quiet() -> Command {
    Command::ResolveEventChoice {
        event_id: "ev_quiet".to_owned(),
        choice_id: "choice_0".to_owned(),
        use_check_talisman: None,
        prep_preset: None,
    }
}

fn pass_season() -> Command {
    Command::PassSeason {
        observer_only: false,
    }
}

fn abode(op: &str) -> Command {
    Command::AbodeOp {
        op: op.to_owned(),
        place_id: None,
        work_id: None,
        herb_id: None,
        plot_index: Some(0),
        seasons: Some(1),
    }
}

fn talisman(op: &str) -> Command {
    Command::TalismanOp {
        op: op.to_owned(),
        pattern_id: None,
        item_id: None,
        slot_index: Some(0),
        flag: Some(true),
    }
}

fn observe(enabled: bool, detach: bool) -> Command {
    Command::SetObserverMode { enabled, detach }
}

fn rules(preset: &str, kv: &[(&str, &str)]) -> Command {
    Command::SetStorytellerRules {
        preset: preset.to_owned(),
        overrides: kv
            .iter()
            .map(|(k, v)| ((*k).to_owned(), (*v).to_owned()))
            .collect(),
    }
}

#[test]
fn rc15_5a_01_glimpse_slip_never_opens_a_second_modal() -> Res {
    let (mut host, g) = host_with_player(1, 2)?;
    let slip = g
        .items_treasures
        .iter()
        .find(|(_, _, t)| {
            t.effect.get("type").and_then(sim_data::DataVal::as_str) == Some("dao_glimpse_slip")
        })
        .map(|(_, k, _)| k.to_owned())
        .ok_or("dao_glimpse_slip treasure")?;
    let item = add_item(
        &mut host,
        10,
        json!({"owner_id": "p1", "kind": "treasure", "template_id": slip, "qty": 1.0}),
    )?;
    let use_slip = || Command::UseItem {
        item_id: item.clone(),
        target_id: None,
    };
    host.session_mut().pending_event = quiet_event();
    assert_err(&cmd(&mut host, use_slip()), "event_waiting");
    host.session_mut().pending_event = Value::Null;
    host.session_mut().pending_mercy = json!({"fight_id": "f1", "npc_id": "p2"});
    assert_err(&cmd(&mut host, use_slip()), "mercy_waiting");
    assert!(host.session().pending_way_glimpse.is_null());
    assert_eq!(host.db().items.get(iid(10)).and_then(|i| i.qty), Some(1.0));
    // With nothing waiting the same slip opens its glimpse.
    host.session_mut().pending_mercy = Value::Null;
    assert_ack(&cmd(&mut host, use_slip()));
    assert!(host.session().pending_way_glimpse.is_object());
    Ok(())
}

#[test]
fn rc15_5a_01_coexisting_modals_drain_in_priority_order() -> Res {
    let (mut host, _) = host_with_player(2, 2)?;
    let s = host.session_mut();
    s.pending_event = quiet_event();
    s.pending_mercy = json!({"fight_id": "f1", "npc_id": "p2", "root_id": "p1", "reason": "duel"});
    s.pending_tribulation_reward = json!({
        "target_realm_index": 2,
        "choices": [{"reward_id": "rew_lt", "kind": "material", "template": "tinh_thiet"}]
    });
    s.pending_way_glimpse = json!({"slot_key": "2", "realm": 2, "offer": ["x"], "offers": ["x"]});
    s.pending_perk_offer = vec![json!({
        "offer_id": "o1", "root_id": "p1", "options": ["dao_cot", "bat_diet_dao_tam"]
    })];

    let perk = || Command::CommitPerk {
        perk_id: "dao_cot".to_owned(),
    };
    let glimpse = || Command::WayApply {
        way_id: "decline".to_owned(),
        node_id: 0,
    };
    let reward = || Command::ChooseTribulationReward {
        reward_id: "rew_lt".to_owned(),
    };
    let mercy = || Command::ChooseMercy {
        fight_id: "f1".to_owned(),
        action: "spare".to_owned(),
    };
    // Every lower closer names the modal that has to go first, then the top one always closes.
    for blocked in [glimpse(), reward(), mercy(), resolve_quiet()] {
        assert_err(&cmd(&mut host, blocked), "perk_waiting");
    }
    assert_ack(&cmd(&mut host, perk()));
    assert_err(&cmd(&mut host, reward()), "glimpse_waiting");
    assert_ack(&cmd(&mut host, glimpse()));
    assert_err(&cmd(&mut host, mercy()), "tribulation_reward_waiting");
    assert_ack(&cmd(&mut host, reward()));
    assert_ack(&cmd(&mut host, mercy()));
    assert_ack(&cmd(&mut host, resolve_quiet()));
    let s0 = (host.year(), host.season());
    let pass = cmd(&mut host, pass_season());
    assert!(matches!(pass, Reply::SeasonReport { .. }), "{pass:?}");
    assert_ne!((host.year(), host.season()), s0);
    Ok(())
}

#[test]
fn rc15_5a_01_each_pair_with_an_event_drains_without_deadlock() -> Res {
    let perk = Command::CommitPerk {
        perk_id: "dao_cot".to_owned(),
    };
    let glimpse = Command::WayApply {
        way_id: "decline".to_owned(),
        node_id: 0,
    };
    let reward = Command::ChooseTribulationReward {
        reward_id: "rew_lt".to_owned(),
    };
    let mercy = Command::ChooseMercy {
        fight_id: "f1".to_owned(),
        action: "spare".to_owned(),
    };
    for (n, closer) in [perk, glimpse, reward, mercy].into_iter().enumerate() {
        let (mut host, _) = host_with_player(3, 2)?;
        let s = host.session_mut();
        s.pending_event = quiet_event();
        match n {
            0 => s.pending_perk_offer = vec![json!("dao_cot")],
            1 => s.pending_way_glimpse = json!({"slot_key": "2", "offer": ["x"]}),
            2 => {
                s.pending_tribulation_reward = json!({"choices": [
                    {"reward_id": "rew_lt", "kind": "material", "template": "tinh_thiet"}
                ]});
            }
            _ => s.pending_mercy = json!({"fight_id": "f1", "npc_id": "p2", "root_id": "p1"}),
        }
        assert_ack(&cmd(&mut host, closer));
        assert_ack(&cmd(&mut host, resolve_quiet()));
    }
    Ok(())
}

#[test]
fn rc15_5a_02_embodied_observer_cannot_launder_storyteller_cheats() -> Res {
    let (mut host, _) = host_with_player(4, 1)?;
    assert!(!host.session().cheated);
    assert_ack(&cmd(&mut host, observe(true, false)));
    assert_err(
        &cmd(&mut host, rules("sandbox", &[("bypass_caps", "true")])),
        "forbidden_in_mortal",
    );
    assert_err(
        &cmd(&mut host, rules("standard", &[("bypass_caps", "true")])),
        "forbidden_in_mortal",
    );
    assert!(!host.session().cheated);
    assert_ack(&cmd(
        &mut host,
        rules("turbulent_jianghu", &[("arc_tempo_mult", "2.0")]),
    ));
    assert!(host.session().cheated, "a custom dial marks the run");
    assert_ack(&cmd(&mut host, observe(false, false)));
    assert!(host.session().cheated, "and stays marked after resuming");

    // Legacy/imported state: bypass_caps already stored in the world must not resume clean.
    let (mut legacy, _) = host_with_player(5, 1)?;
    assert_ack(&cmd(&mut legacy, observe(true, false)));
    let mut stored = sim_core::OrdMap::new();
    stored.insert("bypass_caps".to_owned(), json!(true));
    legacy.db_mut().world.w_storyteller_rules = Some(stored);
    assert_ack(&cmd(&mut legacy, observe(false, false)));
    assert!(legacy.session().cheated);
    assert_eq!(legacy.session().playthrough_mode, "sandbox");

    // A detached observer owns nobody and may set sandbox rules after explicit sandbox consent (`RC16-5A-30`).
    let (mut detached, _) = host_with_player(6, 1)?;
    assert_ack(&cmd(&mut detached, observe(true, true)));
    assert!(detached.session().player_id.is_empty());
    assert_err(
        &cmd(&mut detached, rules("sandbox", &[("bypass_caps", "true")])),
        "needs_sandbox_consent",
    );
    assert_ack(&cmd(&mut detached, Command::EnableSandboxMode));
    assert_ack(&cmd(
        &mut detached,
        rules("sandbox", &[("bypass_caps", "true")]),
    ));
    Ok(())
}

#[test]
fn rc15_5a_03_event_modal_splits_prep_from_season_spending() -> Res {
    let (mut host, _) = host_with_player(7, 1)?;
    host.session_mut().pending_event = quiet_event();
    // Each of these may fail for its own reason, but never because an event is waiting (`RC16-5A-05`).
    for op in [
        abode("abode_sleep"),
        abode("harvest_and_replant"),
        talisman("set_phu_bao_safety_latch"),
        talisman("unslot_talisman"),
        Command::CraftAction {
            action: "slot_talisman".to_owned(),
            recipe_id: "hoa_cau".to_owned(),
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
        Command::CraftAction {
            action: "plant".to_owned(),
            recipe_id: "ngung_khi_thao".to_owned(),
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    ] {
        let label = format!("{op:?}");
        let reply = cmd(&mut host, op);
        assert_ne!(code_of(&reply), "event_waiting", "{label}");
    }
    for op in [
        abode("take_residence"),
        abode("apply_plant_plan"),
        talisman("set_talisman_guard"),
        talisman("set_phu_bao_blind_auto_arm"),
    ] {
        assert_err(&cmd(&mut host, op), "event_waiting");
    }
    host.session_mut().pending_event = Value::Null;
    host.session_mut().pending_mercy = json!({"fight_id": "f1", "npc_id": "p2"});
    for op in [
        abode("take_residence"),
        abode("apply_plant_plan"),
        talisman("set_talisman_guard"),
    ] {
        assert_err(&cmd(&mut host, op), "mercy_waiting");
    }
    Ok(())
}

/// Recomputes the cached hash with a command whose own effect is the same every time.
fn rehash(host: &mut SimHost) -> u64 {
    let _ = cmd(
        host,
        Command::SetRetreatWakePrefs {
            wake_on_event: true,
            wake_on_season_cap: true,
            max_seasons: 4,
            wake_quest_deadline: None,
            wake_heart_demon: None,
            wake_watched_auction: None,
            wake_upkeep_shortfall: None,
            wake_open_secret_realm: None,
            wake_ripe_herb: None,
        },
    );
    host.sim_hash()
}

fn reload(host: &mut SimHost, g: &Arc<GameData>) -> Result<SimHost, String> {
    let Reply::SaveSnapshot { ttd2_base64, .. } = cmd(host, Command::SaveSnapshot) else {
        return Err("expected SaveSnapshot".to_owned());
    };
    let mut fresh = SimHost::new(999);
    fresh.attach_game_data(g.clone());
    let rep = cmd(
        &mut fresh,
        Command::LoadTtd2 {
            base64_bytes: ttd2_base64,
        },
    );
    if matches!(rep, Reply::WorldSummary(_)) {
        Ok(fresh)
    } else {
        Err(format!("reload failed: {rep:?}"))
    }
}

#[test]
fn rc15_5a_08_sim_hash_sees_every_gameplay_field_and_survives_reload() -> Res {
    let (mut host, g) = host_with_player(8, 1)?;
    add_item(
        &mut host,
        20,
        json!({"owner_id": "p1", "kind": "artifact", "base": "phi_kiem", "tier": 1, "grade": 1, "qty": 1.0}),
    )?;
    let sect = SectId::from_raw(1).ok_or("s1")?;
    let sect_rec = serde_json::from_value(json!({
        "id": "s1", "key": "k", "name": "S", "status": "active", "hq_place_id": "l1"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_sect(sect, sect_rec);
    let gp = serde_json::from_value(json!({
        "id": "l1", "place_id": "l1", "kind": "tinh_that", "stage": 1, "standing_state": "intact"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().great_projects.insert("l1".to_owned(), gp);
    edit(&mut host, |p| {
        p.techniques.insert("tech_a".to_owned(), Default::default());
        p.diagram = tam_tai();
    });
    host.db_mut().event_store.followups.insert(
        "fu1".to_owned(),
        EventFollowupRecord {
            id: "fu1".to_owned(),
            event_id: "ev_a".to_owned(),
            root_id: "p1".to_owned(),
            due_season: 99_999,
            ..EventFollowupRecord::default()
        },
    );

    type Mutation = (&'static str, fn(&mut SimHost));
    let mutations: [Mutation; 12] = [
        ("pending_perk_offer[0]", |h| {
            h.session_mut().pending_perk_offer = vec![json!("dao_cot")];
        }),
        ("fight_meters", |h| {
            edit(h, |p| p.fight_meters = Some(json!({"rage": 3.0})));
        }),
        ("npc_traits", |h| {
            edit(h, |p| p.npc_traits = Some(Default::default()));
        }),
        ("visited", |h| {
            edit(h, |p| p.visited = Some(json!({"l1": true})));
        }),
        ("injured_seasons", |h| {
            edit(h, |p| p.injured_seasons = Some(2));
        }),
        ("tech.layer", |h| {
            edit(h, |p| {
                if let Some(t) = p.techniques.get_mut("tech_a") {
                    t.layer = Some(4);
                }
            });
        }),
        ("diagram.placement", |h| {
            edit(h, |p| {
                if let Some(d) = p.diagram.as_mut() {
                    d.placement = vec!["hoa_cau".to_owned()];
                }
            });
        }),
        ("item.modifiers", |h| {
            if let Some(it) = h.db_mut().items.get_mut(iid(20)) {
                it.modifiers = Some(json!([{"stat": "attack", "value": 1.0}]));
            }
        }),
        ("item.quality", |h| {
            if let Some(it) = h.db_mut().items.get_mut(iid(20)) {
                it.quality = Some(json!(2));
            }
        }),
        ("sect.compact_breach", |h| {
            if let Some(s) = SectId::from_raw(1).and_then(|s| h.db_mut().sects.get_mut(s)) {
                s.compact_breach = Some(2.0);
            }
        }),
        ("gp.owner_player_id", |h| {
            if let Some(gp) = h.db_mut().great_projects.get_mut("l1") {
                gp.owner_player_id = Some("p1".to_owned());
            }
        }),
        ("followup.event_id", |h| {
            if let Some(f) = h.db_mut().event_store.followups.get_mut("fu1") {
                f.event_id = "ev_b".to_owned();
            }
        }),
    ];
    // Loading fills in derived sect defaults, so measure from an already-loaded world.
    let mut host = reload(&mut host, &g)?;
    let mut last = rehash(&mut host);
    for (name, mutate) in mutations {
        assert_eq!(rehash(&mut host), last, "hash must be stable before {name}");
        mutate(&mut host);
        let now = rehash(&mut host);
        assert_ne!(now, last, "`{name}` must change sim_hash");
        last = now;
    }
    let mut fresh = reload(&mut host, &g)?;
    assert_eq!(fresh.sim_hash(), last, "hash must survive a save/load");
    assert_eq!(rehash(&mut fresh), last);

    // ADR-0007: presentation-only state stays out.
    host.session_mut().playthrough_id = "another-id".to_owned();
    assert_eq!(rehash(&mut host), last);
    Ok(())
}

#[test]
fn rc15_5a_10_dead_or_missing_player_never_advances_the_calendar() -> Res {
    let (mut host, _) = host_with_player(9, 1)?;
    let at = (host.year(), host.season());
    edit(&mut host, |p| p.alive = false);
    assert!(!host.session().life_over);
    let stepped = host.step();
    assert_err(&decode(&stepped), "life_over");
    assert_err(&cmd(&mut host, pass_season()), "life_over");
    assert_eq!((host.year(), host.season()), at);

    let (mut lost, _) = host_with_player(10, 1)?;
    lost.session_mut().player_id = "p999999".to_owned();
    let stepped = lost.step();
    assert_err(&decode(&stepped), "no_player");
    assert_err(&cmd(&mut lost, pass_season()), "no_player");
    assert_eq!((lost.year(), lost.season()), at);
    Ok(())
}

#[test]
fn rc15_5a_21_full_season_acts_need_an_unspent_season() -> Res {
    let (mut host, _) = host_with_player(11, 1)?;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.season_time_used = Some(0.25);
        p.tam_ma = 30.0;
    }
    host.session_mut().season_time_used = 0.25;
    let at = (host.year(), host.season());
    for act in [
        Command::MeditateHeartDemon,
        Command::AttemptBreakthrough {
            pill_item_id: None,
            use_talisman: false,
            burn_life: None,
            confirm_bare: None,
        },
        abode("formation_build"),
    ] {
        assert_err(&cmd(&mut host, act), "season_time_exhausted");
    }
    assert_eq!((host.year(), host.season()), at);
    edit(&mut host, |p| p.season_time_used = Some(0.0));
    host.session_mut().season_time_used = 0.0;
    let reply = cmd(&mut host, Command::MeditateHeartDemon);
    assert_ack(&reply);
    assert_ne!((host.year(), host.season()), at);
    Ok(())
}

#[test]
fn rc15_5a_26_hidden_places_are_not_travel_targets() -> Res {
    let (mut host, _) = host_with_player(12, 1)?;
    let go = cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Travel,
            count: 1,
            target_id: Some("l2".to_owned()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    );
    assert_err(&go, "unknown_place");
    let p = host.db().people.get(pid(1)).ok_or("p1")?;
    assert_eq!(p.location_id.as_deref(), Some("l1"));
    Ok(())
}

#[test]
fn rc15_5a_36_diagram_presets_are_whitelisted_and_seeded_from_default() -> Res {
    let (mut host, _) = host_with_player(13, 1)?;
    edit(&mut host, |p| {
        p.known_diagrams = vec![json!("tam_tai")];
        p.diagram = tam_tai();
    });
    let lay = |slot: &str, mode: &str| Command::SetDiagramLay {
        preset_slot: slot.to_owned(),
        lay_mode: mode.to_owned(),
    };
    assert_err(
        &cmd(
            &mut host,
            Command::SetDiagram {
                preset_slot: "bogus".to_owned(),
                diagram_id: "tam_tai".to_owned(),
            },
        ),
        "invalid_preset_slot",
    );
    assert_err(
        &cmd(&mut host, lay("bogus", "always")),
        "invalid_preset_slot",
    );
    assert_err(
        &cmd(&mut host, lay("ambush", "always")),
        "ambush_always_carried",
    );
    assert_ack(&cmd(&mut host, lay("foreseen", "always")));
    let p = host.db().people.get(pid(1)).ok_or("p1")?;
    let fs = p.diagram_preset_foreseen.as_ref().ok_or("foreseen")?;
    assert_eq!(fs.id, "tam_tai", "a new preset copies the default diagram");
    Ok(())
}

#[test]
fn rc15_5a_54_65_preset_fight_seq_and_focus_baselines_persist() -> Res {
    let (mut host, g) = host_with_player(14, 1)?;
    edit(&mut host, |p| p.known_diagrams = vec![json!("tam_tai")]);
    assert_ack(&cmd(
        &mut host,
        Command::SetDiagram {
            preset_slot: "foreseen".to_owned(),
            diagram_id: "tam_tai".to_owned(),
        },
    ));
    let mut block = FrontendBlock::default();
    block.focus_baselines_structured.insert(
        "p9".to_owned(),
        FocusBaselineDto {
            risk_band: "low".to_owned(),
        },
    );
    // RC15-5A-65: an empty raw map beside a filled structured map must not wipe the baselines.
    let _ = cmd(
        &mut host,
        Command::UpdateFrontend {
            frontend: block.clone(),
        },
    );
    let rep = cmd(&mut host, Command::UpdateFrontend { frontend: block });
    let Reply::FrontendState { frontend } = rep else {
        return Err(format!("expected FrontendState, got {rep:?}"));
    };
    assert_eq!(
        frontend.focus_baselines.get("p9").map(String::as_str),
        Some("low")
    );

    let before = rehash(&mut host);
    let mut fresh = reload(&mut host, &g)?;
    let (a, b) = (fresh.session(), host.session());
    assert_eq!(a.active_diagram_preset, b.active_diagram_preset);
    assert_eq!(a.next_fight_seq, b.next_fight_seq);
    assert_eq!(rehash(&mut fresh), before);
    Ok(())
}

#[test]
fn rc15_5a_57_60_watchlist_and_blocker_codes_have_one_source() -> Res {
    let (mut host, _) = host_with_player(15, 1)?;
    let auc = serde_json::from_value(json!({
        "id": "c1", "status": "announced", "place_id": "l1", "place_name": "Home Peak"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut()
        .upsert_auction(sim_core::AuctionId::from_raw(1).ok_or("c1")?, auc);
    assert_ack(&cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "watch_auction".to_owned(),
            auction_id: "c1".to_owned(),
            lot_id: None,
            bid_lt: None,
            watch: None,
        },
    ));
    let saved = host
        .db()
        .world
        .w_observer_state
        .as_ref()
        .map(|m| serde_json::to_string(m).unwrap_or_default())
        .unwrap_or_default();
    assert!(saved.contains("c1"), "watch must be persisted: {saved}");

    // `step`, `PassSeason`, and turn verbs all name the same highest blocker.
    host.session_mut().pending_mercy = json!({"fight_id": "f1", "npc_id": "p2"});
    host.session_mut().pending_way_glimpse = json!({"slot_key": "1", "offer": ["x"]});
    let stepped = host.step();
    assert_err(&decode(&stepped), "glimpse_waiting");
    for act in [
        pass_season(),
        Command::RunTurnVerb {
            verb: TurnVerb::Cultivate,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    ] {
        assert_err(&cmd(&mut host, act), "glimpse_waiting");
    }
    Ok(())
}
