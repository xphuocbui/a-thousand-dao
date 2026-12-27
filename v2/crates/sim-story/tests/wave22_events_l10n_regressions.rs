//! Wave 22 Lane `w22-r3-story-events-l10n` regression suite:
//! proves `P0-2`, `P1-ST01`, `P1-ST03`, `P1-ST04`, `P1-ST05`, `P1-ST06`, `P1-ST08`,
//! `P1-ST09`, and `P1-ST10`.

use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, IdKey, OrdMap, PersonId, PlaceId, RegionId, SectId, SimError};
use sim_data::{
    AssetSource, DataVal, EventMetaRecord, EventRecord, FsAssetSource, GameData, PersonRecord,
    PlaceRecord, QuestRecord, RegionRecord, SectRecord, TalismanDef, Tier2L10nStore,
};
use sim_state::WorldDb;
use sim_story::data_cache::install_from_game_data;
use sim_story::events::conditions::Condition;
use sim_story::events::gates::EventGates;
use sim_story::events::stories::{
    ChoiceOutcome, EventCheck, EventChoice, EventEffect, EventEngineConfig, EventTemplate,
    LiveEvent, StoryStage, StoryTemplate, TemplateLibrary, materialize_event,
};
use sim_story::events::{
    CombatCheckOutcome, EventEngine, QueuedEvent, StartStoryRequest, cleanup_stale_actor_claims,
    clear_pending_event, deliver_player_event, drain_player_hooks, has_pending_event_in_world,
    is_actor_claimed_synced, localize_live_event, localize_pending_event_json, raise_hook,
    resolve_choice, resolve_choice_with_combat, resolve_choice_with_gd, tick_s8_event_engine,
};
use sim_story::quests::trigger_stage_event;
use sim_story::scripted::{ScriptedBranch, ScriptedEventDef, tick_s8_scripted};
use sim_world::tick_ctx::{ActorClaims, TickCtx};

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

fn pid(n: u32) -> PersonId {
    PersonId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn plid(n: u32) -> PlaceId {
    PlaceId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn rid(n: u32) -> RegionId {
    RegionId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn sid(n: u32) -> SectId {
    SectId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn eid(n: u32) -> EventId {
    EventId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn js<T: DeserializeOwned>(s: &str) -> Res<T> {
    serde_json::from_str(s).must("json")
}

fn load_gd() -> Res<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(&dir, None)).must("load assets/data")
}

fn mk_person(n: u32, name: &str, realm: i64, is_player: bool) -> Res<PersonRecord> {
    js(&format!(
        r#"{{"id":"p{n}","name":"{name}","alive":true,"is_player":{is_player},"gender":"male","age":28.0,"realm_index":{realm},"location_id":"l1","sect_id":"s1","vitality":1.0}}"#
    ))
}

fn base_world() -> Res<WorldDb> {
    let mut db = WorldDb::new();
    db.regions.insert_with_id(
        rid(1),
        RegionRecord {
            id: "r1".to_owned(),
            name: "Đông Hải".to_owned(),
            ..RegionRecord::default()
        },
    );
    db.upsert_place(
        plid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Thanh Phong Trấn".to_owned(),
            region_id: Some("r1".to_owned()),
            kind: Some("city".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.upsert_person(pid(1), mk_person(1, "Lý Phàm", 0, true)?);
    db.upsert_person(pid(2), mk_person(2, "Trương Huyền", 0, false)?);
    db.ledger.set_player_id_raw(Some(pid(1)));
    Ok(db)
}

fn mk_ctx(year: i32, season: u32, seed: u64, player_id: Option<PersonId>) -> TickCtx {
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

fn insert_hook_tpl(lib: &mut TemplateLibrary, tpl: EventTemplate) {
    let hook = tpl.gates.hook.clone();
    let id = tpl.id.clone();
    lib.hook_events.insert(id.clone(), tpl);
    if !hook.is_empty() {
        let mut ids = lib.hooks.get(&hook).cloned().unwrap_or_default();
        ids.push(id);
        lib.hooks.insert(hook, ids);
    }
}

fn write_queue(db: &mut WorldDb, items: &[QueuedEvent]) -> Res {
    let mut fields = OrdMap::new();
    fields.insert(
        "items".to_owned(),
        serde_json::to_value(items).must("serialize queue")?,
    );
    db.event_store.meta.insert(
        "queue".to_owned(),
        EventMetaRecord {
            id: "queue".to_owned(),
            fields,
        },
    );
    Ok(())
}

static CACHE_LOCK: Mutex<()> = Mutex::new(());

fn lock_cache() -> Res<std::sync::MutexGuard<'static, ()>> {
    CACHE_LOCK
        .lock()
        .map_err(|_| "cache lock poisoned".to_owned())
}

struct MemL10nSource {
    files: OrdMap<String, Vec<u8>>,
}

impl AssetSource for MemL10nSource {
    fn read_bytes(&self, logical_path: &str) -> sim_core::SimResult<Vec<u8>> {
        self.files.get(logical_path).cloned().ok_or_else(|| {
            SimError::NotFound {
                kind: "asset",
                id: logical_path.to_owned(),
            }
        })
    }
}

/// `P0-2`: all-locked `visible_when_locked` choices append a `free_exit` choice instead of
/// softlocking the player, while 0-visible-choice templates remain rejected by delivery gates.
#[test]
fn p0_2_all_locked_visible_choices_append_free_exit_and_guard_delivery() -> Res {
    let mut db = base_world()?;
    let locked_only_tpl = EventTemplate {
        id: "ev_w22_all_locked".to_owned(),
        title: "Locked Gate".to_owned(),
        text: "All special branches are locked.".to_owned(),
        weight: 10.0,
        gates: EventGates {
            hook: "on_arrive".to_owned(),
            ..EventGates::default()
        },
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Require Impossible Flag".to_owned(),
            orig_idx: 0,
            visible_when_locked: true,
            show_conditions: Condition::HasFlag {
                flag: "flag_that_does_not_exist".to_owned(),
                scope: Some("root".to_owned()),
            },
            on_success: ChoiceOutcome {
                text: "Should stay locked".to_owned(),
                effects: Vec::new(),
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };

    let live = materialize_event(&db, &locked_only_tpl, "p1", "p2", "", "pulse", "");
    assert_eq!(live.choices.len(), 2, "must keep locked choice + free_exit");
    assert!(live.choices[0].locked, "original choice stays locked");
    assert!(
        !live.choices[1].locked,
        "synthesized free_exit choice must be unlocked"
    );
    assert!(
        live.choices[1].tags.iter().any(|t| t == "free_exit"),
        "synthesized choice must carry free_exit tag"
    );

    let mut rng = GodotPcg32::from_seed(7);
    let ro_locked = resolve_choice(&mut db, &mut rng, &live, 0, 1200, 0, 4800);
    assert!(!ro_locked.ok && ro_locked.reason == "choice_locked");
    let ro_exit = resolve_choice(&mut db, &mut rng, &live, 1, 1200, 0, 4800);
    assert!(ro_exit.ok, "player can resolve free_exit without softlock");

    // 0-visible-choice template (visible_when_locked = false) must still be skipped by delivery.
    let hidden_only_tpl = EventTemplate {
        id: "ev_w22_hidden_only".to_owned(),
        title: "Hidden Gate".to_owned(),
        text: "No visible choices.".to_owned(),
        weight: 10.0,
        gates: EventGates {
            hook: "on_arrive".to_owned(),
            ..EventGates::default()
        },
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Hidden".to_owned(),
            orig_idx: 0,
            visible_when_locked: false,
            show_conditions: Condition::HasFlag {
                flag: "missing_hidden_flag".to_owned(),
                scope: Some("root".to_owned()),
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    let hidden_live = materialize_event(&db, &hidden_only_tpl, "p1", "", "", "pulse", "");
    assert!(
        hidden_live.choices.is_empty(),
        "0-visible-choice event must NOT synthesize free_exit"
    );

    let mut lib = TemplateLibrary::default();
    insert_hook_tpl(&mut lib, hidden_only_tpl);
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let mut ctx = mk_ctx(1200, 0, 11, Some(pid(1)));
    assert!(
        drain_player_hooks(&mut db, &mut engine, pid(1), "on_arrive", "", &ctx).is_none(),
        "delivery gate must reject events with no unlocked choices"
    );
    assert!(!has_pending_event_in_world(&db));
    let _ = deliver_player_event(&mut db, &mut engine, pid(1), &mut rng, &mut ctx, false);
    assert!(!has_pending_event_in_world(&db));
    Ok(())
}

/// `P1-ST01`: `vassal_loyalty` scripted mutations and `sect_loyalty` event effects write
/// canonical `sim_world::sects::loyalty_state` (`independent`/`loyal`/`restless`/`defiant`)
/// and never write invalid `"wavering"` or `"disloyal"`.
#[test]
fn p1_st01_sect_loyalty_writes_canonical_states_and_respects_has_lord() -> Res {
    let mut db = base_world()?;
    db.upsert_sect(
        sid(1),
        SectRecord {
            id: "s1".to_owned(),
            key: "s1".to_owned(),
            name: "Thái Nhất Tông".to_owned(),
            status: Some("active".to_owned()),
            loyalty: Some(70.0),
            lord_id: None,
            ..SectRecord::default()
        },
    );
    db.upsert_sect(
        sid(2),
        SectRecord {
            id: "s2".to_owned(),
            key: "s2".to_owned(),
            name: "Thanh Hà Môn".to_owned(),
            status: Some("active".to_owned()),
            loyalty: Some(70.0),
            lord_id: Some("s1".to_owned()),
            ..SectRecord::default()
        },
    );

    // 1. Scripted `vassal_loyalty` mutation: vassal 70 -> 45 ("restless"), independent 70 -> 15 ("independent").
    let mut muts = OrdMap::new();
    muts.insert(
        "vassal_loyalty".to_owned(),
        json!([
            {"vassal": "s2", "delta": -25.0},
            {"vassal": "s1", "delta": -55.0}
        ]),
    );
    let defs = vec![ScriptedEventDef {
        id: "sc_w22_loyalty".to_owned(),
        year: 1201,
        season: 0,
        sect: "s2".to_owned(),
        branches: vec![ScriptedBranch {
            branch_id: "b0".to_owned(),
            mutations: muts,
            ..ScriptedBranch::default()
        }],
        ..ScriptedEventDef::default()
    }];
    let mut rng = GodotPcg32::from_seed(19);
    let mut claims = ActorClaims::default();
    let mut ctx = mk_ctx(1201, 0, 19, Some(pid(1)));
    let _ = tick_s8_scripted(&mut db, &defs, &mut rng, &mut claims, &mut ctx);

    let s2 = db.sects.get(sid(2)).must("s2")?;
    assert_eq!(
        s2.loyalty_state.as_ref().and_then(Value::as_str),
        Some("restless"),
        "vassal loyalty 45 must be restless, never wavering"
    );
    let s1 = db.sects.get(sid(1)).must("s1")?;
    assert_eq!(
        s1.loyalty_state.as_ref().and_then(Value::as_str),
        Some("independent"),
        "independent sect without lord_id must stay independent"
    );

    // 2. Event `sect_loyalty` custom effect: vassal 45 -> 15 ("defiant"), then +60 -> 75 ("loyal").
    let mk_loy_ev = |amt: f64, sect_key: &str| LiveEvent {
        template_id: "ev_w22_loy".to_owned(),
        root_id: "p1".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Act".to_owned(),
            on_success: ChoiceOutcome {
                text: "Done".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "sect_loyalty".to_owned(),
                    payload: json!({"sect": sect_key, "amount": amt}),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let ro_down = resolve_choice_with_gd(
        &mut db,
        None,
        &mut rng,
        &mk_loy_ev(-30.0, "s2"),
        0,
        1201,
        4804,
    );
    assert!(ro_down.ok);
    assert_eq!(
        db.sects
            .get(sid(2))
            .and_then(|s| s.loyalty_state.as_ref())
            .and_then(Value::as_str),
        Some("defiant"),
        "vassal loyalty 15 must be defiant, never disloyal"
    );

    let ro_up = resolve_choice_with_gd(
        &mut db,
        None,
        &mut rng,
        &mk_loy_ev(60.0, "s2"),
        0,
        1201,
        4804,
    );
    assert!(ro_up.ok);
    assert_eq!(
        db.sects
            .get(sid(2))
            .and_then(|s| s.loyalty_state.as_ref())
            .and_then(Value::as_str),
        Some("loyal")
    );

    let ro_indep = resolve_choice_with_gd(
        &mut db,
        None,
        &mut rng,
        &mk_loy_ev(30.0, "s1"),
        0,
        1201,
        4804,
    );
    assert!(ro_indep.ok);
    assert_eq!(
        db.sects
            .get(sid(1))
            .and_then(|s| s.loyalty_state.as_ref())
            .and_then(Value::as_str),
        Some("independent")
    );
    Ok(())
}

/// `P1-ST03`: event talismans use 0-indexed realm tier for scaled templates, authored `fixed_tier`
/// for fixed templates, and random pools exclude `pha_canh` and respect `rarity_max` & `min_tier`.
#[test]
fn p1_st03_event_talisman_tier_and_random_pool_filtering() -> Res {
    let mut gd = load_gd()?;
    let mut db = base_world()?;
    let mut rng = GodotPcg32::from_seed(101);

    let grant_tal = |db: &mut WorldDb,
                     gd: &GameData,
                     rng: &mut GodotPcg32,
                     payload: Value|
     -> Res<Option<sim_data::ItemRecord>> {
        let before: std::collections::BTreeSet<u32> =
            db.items.iter().map(|(id, _)| id.get()).collect();
        let ev = LiveEvent {
            template_id: "ev_w22_tal".to_owned(),
            root_id: "p1".to_owned(),
            choices: vec![EventChoice {
                id: "choice_0".to_owned(),
                label: "Take".to_owned(),
                on_success: ChoiceOutcome {
                    text: "Taken".to_owned(),
                    effects: vec![EventEffect::Custom {
                        effect_type: "talisman".to_owned(),
                        payload,
                    }],
                },
                ..EventChoice::default()
            }],
            ..LiveEvent::default()
        };
        let ro = resolve_choice_with_gd(db, Some(gd), rng, &ev, 0, 1200, 4800);
        assert!(ro.ok);
        Ok(db
            .items
            .iter()
            .find(|(id, _)| !before.contains(&id.get()))
            .map(|(_, it)| it.clone()))
    };

    // 1. Scaled talisman at realms 0, 1, 2 must get 0-indexed tier == realm (never grade = realm + 1).
    for realm in 0..=2 {
        if let Some(p) = db.people.get_mut(pid(1)) {
            p.realm_index = realm;
        }
        let it = grant_tal(&mut db, &gd, &mut rng, json!({"talisman": "hoa_cau"}))?
            .must("scaled talisman minted")?;
        assert_eq!(it.template_id.as_deref(), Some("hoa_cau"));
        assert_eq!(
            it.tier,
            Some(realm),
            "scaled talisman at realm {realm} must have 0-indexed tier {realm}"
        );
    }

    // 2. Fixed-tier talismans keep authored fixed_tier even at realm 0.
    if let Some(p) = db.people.get_mut(pid(1)) {
        p.realm_index = 0;
    }
    let th = grant_tal(&mut db, &gd, &mut rng, json!({"talisman": "than_hanh"}))?
        .must("than_hanh minted")?;
    assert_eq!(th.tier, Some(1), "than_hanh fixed_tier is 1");
    let sd = grant_tal(&mut db, &gd, &mut rng, json!({"talisman": "suc_dia"}))?
        .must("suc_dia minted")?;
    assert_eq!(sd.tier, Some(2), "suc_dia fixed_tier is 2");

    // 3. Random talisman pool: add a synthetic high-min_tier talisman to prove min_tier <= realm filter.
    let mut high_fields = OrdMap::new();
    high_fields.insert("tier_mode".to_owned(), DataVal::Str("scaled".to_owned()));
    high_fields.insert("min_tier".to_owned(), DataVal::Int(3));
    let _ = gd.crafting_talismans.talismans.intern(
        "test_high_min_tier_tal".to_owned(),
        TalismanDef {
            id: "test_high_min_tier_tal".to_owned(),
            name: "High Tier Tal".to_owned(),
            name_en: "High Tier Tal".to_owned(),
            category: "slotted_combat".to_owned(),
            use_kind: "combat_art".to_owned(),
            element: "hoa".to_owned(),
            fields: high_fields,
        },
    );

    // At realm 0 with rarity_max=1, random drops must never emit pha_canh, fixed higher-rarity
    // talismans (than_hanh/an_than/suc_dia), or test_high_min_tier_tal (min_tier=3 > 0).
    for seed in 1..=40_u64 {
        let mut r = GodotPcg32::from_seed(seed * 97 + 3);
        let it = grant_tal(&mut db, &gd, &mut r, json!({"rarity_max": 1}))?
            .must("random talisman minted")?;
        let tid = it.template_id.as_deref().unwrap_or("");
        assert_ne!(tid, "pha_canh", "random pool must exclude pha_canh");
        assert_ne!(
            tid, "test_high_min_tier_tal",
            "random pool must filter min_tier > realm"
        );
        assert!(
            !matches!(tid, "than_hanh" | "an_than" | "suc_dia"),
            "rarity_max=1 random drop must exclude higher-rarity fixed talisman: {tid}"
        );
        assert_eq!(it.tier, Some(0), "realm 0 scaled drop must be tier 0");
    }

    // Even at realm 4 with rarity_max=5, pha_canh must NEVER appear in random drops.
    if let Some(p) = db.people.get_mut(pid(1)) {
        p.realm_index = 4;
    }
    for seed in 1..=40_u64 {
        let mut r = GodotPcg32::from_seed(seed * 131 + 7);
        let it = grant_tal(&mut db, &gd, &mut r, json!({"rarity_max": 5}))?
            .must("random high-realm talisman minted")?;
        assert_ne!(
            it.template_id.as_deref(),
            Some("pha_canh"),
            "pha_canh must remain co_duyen-only and excluded from random pool"
        );
    }
    Ok(())
}

/// `P1-ST04`: `event.mercy_choice == true` only opens `MercyChoice` when the resolved choice
/// actually uses `EventCheck::Combat`.
#[test]
fn p1_st04_non_combat_choice_never_opens_mercy_offer() -> Res {
    let mut db = base_world()?;
    let ev = LiveEvent {
        template_id: "provoke_duel".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        mercy_choice: true,
        choices: vec![
            EventChoice {
                id: "choice_0".to_owned(),
                label: "Walk away".to_owned(),
                check: EventCheck::None,
                on_success: ChoiceOutcome {
                    text: "You walk away.".to_owned(),
                    effects: Vec::new(),
                },
                ..EventChoice::default()
            },
            EventChoice {
                id: "choice_1".to_owned(),
                label: "Talk them down".to_owned(),
                check: EventCheck::Stat {
                    stat: "dao_tam".to_owned(),
                    difficulty: -1000.0,
                    evade: false,
                    evade_kind: String::new(),
                },
                on_success: ChoiceOutcome {
                    text: "De-escalated.".to_owned(),
                    effects: Vec::new(),
                },
                ..EventChoice::default()
            },
            EventChoice {
                id: "choice_2".to_owned(),
                label: "Fight".to_owned(),
                check: EventCheck::Combat {
                    enemy_id: "event_npc".to_owned(),
                    base_prob: 1.0,
                    situation: "duel".to_owned(),
                    mercy_allowed: false,
                    no_heal: false,
                },
                on_success: ChoiceOutcome {
                    text: "Victory.".to_owned(),
                    effects: Vec::new(),
                },
                ..EventChoice::default()
            },
        ],
        ..LiveEvent::default()
    };

    let mut rng = GodotPcg32::from_seed(55);
    let ro_none = resolve_choice(&mut db, &mut rng, &ev, 0, 1200, 0, 4800);
    assert!(ro_none.ok && ro_none.success);
    assert!(
        ro_none.mercy_offer.is_none(),
        "EventCheck::None must never open mercy_offer"
    );

    let ro_stat = resolve_choice(&mut db, &mut rng, &ev, 1, 1200, 0, 4800);
    assert!(ro_stat.ok && ro_stat.success);
    assert!(
        ro_stat.mercy_offer.is_none(),
        "EventCheck::Stat must never open mercy_offer"
    );

    let mut win_cb = |_: &mut WorldDb,
                      _: &sim_story::events::CombatCheckRequest<'_>,
                      _: &mut GodotPcg32| {
        Some(CombatCheckOutcome {
            won: true,
            lines: Vec::new(),
        })
    };
    let ro_combat = resolve_choice_with_combat(
        &mut db,
        None,
        &mut rng,
        &ev,
        2,
        (1200, 4800),
        Some(&mut win_cb),
    );
    assert!(ro_combat.ok && ro_combat.success);
    assert!(
        ro_combat.mercy_offer.is_some(),
        "EventCheck::Combat with event.mercy_choice=true must open mercy_offer"
    );
    Ok(())
}

/// `P1-ST05`: BOTH authored quest event templates (`!qev_*`) and synthetic `qev_*` stages
/// localize properly in EN & ZH across pending-JSON and deserialized `LiveEvent` resolution.
#[test]
fn p1_st05_quest_stage_events_l10n_authored_and_synthetic() -> Res {
    let _guard = lock_cache()?;
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let lib = TemplateLibrary::from_game_data(&gd);
    let mut db = base_world()?;

    // (A) Authored quest event stage referencing real template `co_duyen_chi_diem`.
    let mut q_authored = QuestRecord {
        id: "q_auth_1".to_owned(),
        ..QuestRecord::default()
    };
    q_authored
        .fields
        .insert("player_id".to_owned(), json!("p1"));
    q_authored
        .fields
        .insert("status".to_owned(), json!("active"));
    q_authored
        .fields
        .insert("total_stages".to_owned(), json!(1));
    q_authored
        .fields
        .insert("template_id".to_owned(), json!("qt_errand_patrol_duty"));
    q_authored
        .fields
        .insert("title".to_owned(), json!("Tuần tra biên giới"));
    q_authored.fields.insert("place_id".to_owned(), json!("l1"));
    q_authored
        .fields
        .insert("issuer_id".to_owned(), json!("p2"));
    q_authored.fields.insert("stage".to_owned(), json!(0));
    q_authored.fields.insert(
        "stages".to_owned(),
        json!([{
            "kind": "event",
            "title": "Gặp gỡ kỳ nhân",
            "text": "Gặp một vị tiền bối tại địa điểm nhiệm vụ.",
            "place": "l1",
            "event_id": "co_duyen_chi_diem"
        }]),
    );
    db.quests.insert("q_auth_1".to_owned(), q_authored);

    let out_auth = trigger_stage_event(&mut db, pid(1), "q_auth_1", 4800);
    assert!(
        out_auth.ok,
        "authored quest event stage must trigger: {}",
        out_auth.reason
    );
    let pending_auth = db
        .world
        .extras
        .get("pending_event")
        .and_then(|m| m.get("event"))
        .and_then(Value::as_object)
        .cloned()
        .must("pending authored event")?;
    assert_eq!(
        pending_auth.get("template_id").and_then(Value::as_str),
        Some("co_duyen_chi_diem")
    );
    assert_ne!(
        pending_auth.get("source_domain").and_then(Value::as_str),
        Some("quests"),
        "authored quest event must preserve its template source_domain"
    );

    let mut pending_auth_en = pending_auth.clone();
    localize_pending_event_json(&mut pending_auth_en, &gd, "en");
    assert_eq!(
        pending_auth_en.get("title").and_then(Value::as_str),
        Some("Fortuitous Encounter: A Senior's Guidance"),
        "authored quest event must NOT be overwritten by quest stage title"
    );
    let ch0_lbl = pending_auth_en["choices"][0]
        .get("label")
        .and_then(Value::as_str)
        .unwrap_or("");
    assert_eq!(
        ch0_lbl, "Seek instruction with humility (Comprehension)",
        "authored quest event choices must localize via event overlay, not stay raw VI"
    );

    let mut live_auth: LiveEvent =
        serde_json::from_value(Value::Object(pending_auth)).must("deserialize LiveEvent")?;
    localize_live_event(&mut live_auth, &gd, "en");
    assert_eq!(
        live_auth.title,
        "Fortuitous Encounter: A Senior's Guidance"
    );
    assert_eq!(
        live_auth.choices[0].label,
        "Seek instruction with humility (Comprehension)"
    );
    assert!(
        live_auth.choices[0]
            .on_success
            .text
            .contains("vermilion-inked talisman"),
        "authored quest event outcome text must localize in LiveEvent"
    );

    // (B) Synthetic `qev_*` quest stage (no `event_id`): `subs` must carry `quest_template_id`
    // and `stage_idx` so deserialized `LiveEvent` localizes for resolution toasts & chronicles.
    clear_pending_event(&mut db);
    let mut q_syn = QuestRecord {
        id: "q_syn_1".to_owned(),
        ..QuestRecord::default()
    };
    q_syn.fields.insert("player_id".to_owned(), json!("p1"));
    q_syn.fields.insert("status".to_owned(), json!("active"));
    q_syn.fields.insert("total_stages".to_owned(), json!(3));
    q_syn
        .fields
        .insert("template_id".to_owned(), json!("qt_errand_patrol_duty"));
    q_syn
        .fields
        .insert("title".to_owned(), json!("Tuần tra biên giới"));
    q_syn.fields.insert("place_id".to_owned(), json!("l1"));
    q_syn.fields.insert("issuer_id".to_owned(), json!("p2"));
    q_syn.fields.insert("stage".to_owned(), json!(2));
    q_syn.fields.insert(
        "stages".to_owned(),
        json!([
            {"kind": "travel", "place": "l1"},
            {"kind": "travel", "place": "l1"},
            {
                "kind": "event",
                "title": "Hồi báo tình hình",
                "text": "Quay về Thanh Phong Trấn và tường trình đầy đủ những gì đã thấy.",
                "place": "l1"
            }
        ]),
    );
    db.quests.insert("q_syn_1".to_owned(), q_syn);

    let out_syn = trigger_stage_event(&mut db, pid(1), "q_syn_1", 4800);
    assert!(out_syn.ok, "synthetic quest event stage must trigger");
    let pending_syn = db
        .world
        .extras
        .get("pending_event")
        .and_then(|m| m.get("event"))
        .and_then(Value::as_object)
        .cloned()
        .must("pending synthetic event")?;
    let subs_obj = pending_syn
        .get("subs")
        .and_then(Value::as_object)
        .must("subs object")?;
    assert_eq!(
        subs_obj.get("quest_template_id").and_then(Value::as_str),
        Some("qt_errand_patrol_duty"),
        "stamp_quest_event_subs must stamp quest_template_id inside subs"
    );
    assert_eq!(
        subs_obj.get("stage_idx").and_then(Value::as_str),
        Some("2"),
        "stamp_quest_event_subs must stamp stage_idx inside subs"
    );

    // Simulate `actions/story.rs:509`: deserialize into `LiveEvent` (drops unknown top-level keys).
    let live_syn: LiveEvent =
        serde_json::from_value(Value::Object(pending_syn)).must("deserialize synthetic LiveEvent")?;
    let mut live_syn_en = live_syn.clone();
    localize_live_event(&mut live_syn_en, &gd, "en");
    assert_eq!(live_syn_en.title, "Report your findings");
    assert!(
        live_syn_en.text.contains("Return to Thanh Phong Trấn"),
        "deserialized synthetic qev LiveEvent must localize EN body, got: {}",
        live_syn_en.text
    );
    assert_eq!(live_syn_en.choices[0].label, "Proceed");

    let mut live_syn_zh = live_syn.clone();
    localize_live_event(&mut live_syn_zh, &gd, "zh_CN");
    assert_ne!(
        live_syn_zh.title, "Hồi báo tình hình",
        "deserialized synthetic qev LiveEvent must localize zh_CN title"
    );
    assert_eq!(live_syn_zh.choices[0].label, "继续");

    // Resolve via EventEngine and verify persisted chronicle record is localized in EN & ZH.
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let mut rng = GodotPcg32::from_seed(77);
    let ctx = mk_ctx(1200, 0, 77, Some(pid(1)));
    let ro = engine.resolve_event_with_gd(&mut db, Some(&gd), &mut rng, &live_syn, 0, &ctx);
    assert!(ro.ok);
    let chron = db
        .events
        .iter()
        .map(|(_, ev)| ev)
        .last()
        .must("chronicle event")?;
    assert!(
        chron.text.contains("Report your findings"),
        "persisted chronicle text must be EN localized, got: {}",
        chron.text
    );
    let zh_tp = chron
        .text_params
        .as_ref()
        .and_then(|tp| tp.get("zh_CN"))
        .and_then(Value::as_str)
        .unwrap_or("");
    assert!(
        !zh_tp.is_empty() && !zh_tp.contains("Hồi báo"),
        "persisted chronicle text_params[zh_CN] must be localized, got: {zh_tp}"
    );
    Ok(())
}

/// `P1-ST06`: `zh_CN` chronicle resolution never leaks multi-paragraph 2nd-person `"text"`
/// modal prompts; when `zh_CN` omits `"log"`, it prefers `"en"`'s `"log"` before `"title"`.
#[test]
fn p1_st06_zh_chronicle_omits_modal_prompt_text_prefers_en_log_then_title() -> Res {
    let _guard = lock_cache()?;
    let gd = load_gd()?;
    install_from_game_data(&gd);

    let probe_tpl = EventTemplate {
        id: "ev_w22_hist_probe".to_owned(),
        title: "Probe".to_owned(),
        text: "History: {npc_history}".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Ok".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };

    // Check BOTH real `st_lang_dao_1` and `st_mqk_1` (zh_CN omits `log`, has 2nd-person `text`; en has `log`).
    for (rec_id, expect_substr, forbid_substr) in [
        ("st_lang_dao_1", "heard the first lead", "老渡夫低声提起"),
        ("st_mqk_1", "begins the tale", "向你抛出"),
    ] {
        let mut db = base_world()?;
        db.upsert_event(
            eid(1),
            EventRecord {
                id: "e1".to_owned(),
                year: 1200,
                season: 0,
                event_type: Some("story".to_owned()),
                people: vec![json!("p2")],
                data: Some(json!({
                    "l10n_domain": "events_stories",
                    "l10n_id": rec_id,
                    "l10n_field": "log",
                    "l10n_subs": {"root": "Trương Huyền", "other": "Lý Phàm", "place": "Thanh Phong Trấn"}
                })),
                ..EventRecord::default()
            },
        );
        let live = materialize_event(&db, &probe_tpl, "p1", "p2", "", "pulse", "");
        let hist_zh = live
            .subs
            .get("npc_history_zh")
            .map(String::as_str)
            .unwrap_or("");
        assert!(
            hist_zh.contains(expect_substr),
            "zh_CN chronicle for {rec_id} missing log must prefer en log, got: {hist_zh}"
        );
        assert!(
            !hist_zh.contains(forbid_substr),
            "zh_CN chronicle for {rec_id} must NEVER leak 2nd-person modal prompt text, got: {hist_zh}"
        );
    }

    // Also prove fallback to `title` (never `text`) when BOTH zh_CN and en omit `log`.
    let mut files = OrdMap::new();
    let zh_json = json!({
        "schema_version": 1,
        "locale": "zh_CN",
        "domain": "events_templates",
        "records": {
            "ev_w22_no_log": {
                "title": "古刹奇遇标题",
                "text": "你走进古刹深处，一段冗长的第二人称弹窗描写。"
            }
        }
    });
    let en_json = json!({
        "schema_version": 1,
        "locale": "en",
        "domain": "events_templates",
        "records": {
            "ev_w22_no_log": {
                "title": "Old Temple Title",
                "text": "You walk into the old temple, a long 2nd-person prompt."
            }
        }
    });
    files.insert(
        "l10n/zh_CN/events_templates.json".to_owned(),
        serde_json::to_vec(&zh_json).must("zh json")?,
    );
    files.insert(
        "l10n/en/events_templates.json".to_owned(),
        serde_json::to_vec(&en_json).must("en json")?,
    );
    let custom_store = Tier2L10nStore::load_core(&MemL10nSource { files }).must("load custom store")?;
    let mut gd_custom = gd.clone();
    gd_custom.l10n_overlays = Arc::new(custom_store);
    install_from_game_data(&gd_custom);

    let mut db2 = base_world()?;
    db2.upsert_event(
        eid(1),
        EventRecord {
            id: "e1".to_owned(),
            year: 1200,
            season: 0,
            event_type: Some("story".to_owned()),
            people: vec![json!("p2")],
            data: Some(json!({
                "l10n_domain": "events_templates",
                "l10n_id": "ev_w22_no_log",
                "l10n_field": "log",
                "l10n_subs": {}
            })),
            ..EventRecord::default()
        },
    );
    let live2 = materialize_event(&db2, &probe_tpl, "p1", "p2", "", "pulse", "");
    let hist_zh2 = live2
        .subs
        .get("npc_history_zh")
        .map(String::as_str)
        .unwrap_or("");
    // Restore canonical story data cache before returning.
    install_from_game_data(&gd);
    assert_eq!(
        hist_zh2, "古刹奇遇标题",
        "when both zh_CN and en omit log, must fall back to title, never modal prompt text"
    );
    Ok(())
}

/// `P1-ST08`: off-screen NPC queued events emit `event_type == "npc_event"` (not `"story"`)
/// and do NOT clobber `rec.stage_fired` after `advance_story` (including self-loop) or `end_story`.
#[test]
fn p1_st08_npc_queued_event_type_and_stage_fired_not_clobbered() -> Res {
    let mut db = base_world()?;
    let mut lib = TemplateLibrary::default();

    // Self-looping NPC story: stage `s1` advances back to `s1` (clears `stage_fired`).
    let loop_ev = EventTemplate {
        id: "ev_w22_npc_loop".to_owned(),
        title: "NPC Loop".to_owned(),
        text: "Looping stage".to_owned(),
        log: "{root} looped".to_owned(),
        npc_capable: true,
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Continue".to_owned(),
            on_success: ChoiceOutcome {
                text: "Looped".to_owned(),
                effects: vec![EventEffect::AdvanceStory {
                    next_stage: "s1".to_owned(),
                }],
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    let end_ev = EventTemplate {
        id: "ev_w22_npc_end".to_owned(),
        title: "NPC End".to_owned(),
        text: "Ending stage".to_owned(),
        log: "{root} ended".to_owned(),
        npc_capable: true,
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Finish".to_owned(),
            on_success: ChoiceOutcome {
                text: "Finished".to_owned(),
                effects: vec![EventEffect::EndStory {
                    status: "done".to_owned(),
                }],
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    lib.events.insert(loop_ev.id.clone(), loop_ev);
    lib.events.insert(end_ev.id.clone(), end_ev);
    lib.stories.insert(
        "st_w22_npc_loop".to_owned(),
        StoryTemplate {
            id: "st_w22_npc_loop".to_owned(),
            name: "Loop Story".to_owned(),
            npc_capable: true,
            stages: vec![StoryStage {
                id: "s1".to_owned(),
                event_id: "ev_w22_npc_loop".to_owned(),
                ..StoryStage::default()
            }],
            ..StoryTemplate::default()
        },
    );
    lib.stories.insert(
        "st_w22_npc_end".to_owned(),
        StoryTemplate {
            id: "st_w22_npc_end".to_owned(),
            name: "End Story".to_owned(),
            npc_capable: true,
            stages: vec![StoryStage {
                id: "s1".to_owned(),
                event_id: "ev_w22_npc_end".to_owned(),
                ..StoryStage::default()
            }],
            ..StoryTemplate::default()
        },
    );

    let cfg = EventEngineConfig {
        stories_active_max_npc: 4,
        ..EventEngineConfig::default()
    };
    let mut engine = EventEngine::new(lib, cfg);
    let scopes = OrdMap::new();
    let r_loop = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_w22_npc_loop",
            root_id: "p2",
            scopes: &scopes,
            is_quest: false,
            year: 1200,
            season: 0,
            abs_season: 4800,
        },
    );
    assert!(r_loop.ok);
    let r_end = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_w22_npc_end",
            root_id: "p2",
            scopes: &scopes,
            is_quest: false,
            year: 1200,
            season: 0,
            abs_season: 4800,
        },
    );
    assert!(r_end.ok);

    write_queue(
        &mut db,
        &[
            QueuedEvent {
                priority: 0,
                kind: "story".to_owned(),
                root_id: "p2".to_owned(),
                story_instance_id: r_loop.instance_id.clone(),
                event_id: "ev_w22_npc_loop".to_owned(),
                scheduled_at: 4800,
                year: 1200,
                season: 0,
                ..QueuedEvent::default()
            },
            QueuedEvent {
                priority: 0,
                kind: "story".to_owned(),
                root_id: "p2".to_owned(),
                story_instance_id: r_end.instance_id.clone(),
                event_id: "ev_w22_npc_end".to_owned(),
                scheduled_at: 4800,
                year: 1200,
                season: 0,
                ..QueuedEvent::default()
            },
        ],
    )?;

    let mut rng = GodotPcg32::from_seed(33);
    let mut ctx = mk_ctx(1200, 0, 33, Some(pid(1)));
    let _ = tick_s8_event_engine(&mut db, &mut engine, &mut rng, &mut ctx);

    // 1. Self-looping NPC story must have cleared `stage_fired` (not clobbered back to "s1").
    let loop_rec = db
        .event_store
        .stories
        .get(&r_loop.instance_id)
        .must("loop story rec")?;
    assert_eq!(loop_rec.status, "active");
    assert_eq!(loop_rec.stage, "s1");
    assert!(
        loop_rec.stage_fired.is_empty(),
        "advance_story self-loop must leave stage_fired empty, got: {}",
        loop_rec.stage_fired
    );

    // 2. Ended NPC story must remain done cleanly.
    let end_rec = db
        .event_store
        .stories
        .get(&r_end.instance_id)
        .must("end story rec")?;
    assert_eq!(end_rec.status, "done");

    // 3. Recorded NPC event logs must carry event_type == "npc_event", NEVER "story".
    let npc_logs: Vec<&EventRecord> = db
        .events
        .iter()
        .map(|(_, ev)| ev)
        .filter(|ev| ev.kind.as_deref() == Some("npc"))
        .collect();
    assert!(
        npc_logs.len() >= 2,
        "expected >=2 off-screen NPC event records, got {}",
        npc_logs.len()
    );
    for ev in npc_logs {
        assert_eq!(
            ev.event_type.as_deref(),
            Some("npc_event"),
            "off-screen NPC event must emit event_type=npc_event, not story"
        );
    }
    Ok(())
}

/// `P1-ST09`: float-encoded `until_season` (`4812.0` from Godot/v1 imports) is coerced cleanly
/// in both `cleanup_stale_actor_claims` and `is_actor_claimed_synced`.
#[test]
fn p1_st09_float_until_season_claims_preserved_and_active() -> Res {
    let mut db = base_world()?;
    db.upsert_person(pid(3), mk_person(3, "Lâm Thanh", 0, false)?);
    let mut arcs_rec = OrdMap::new();
    arcs_rec.insert(
        "actor_claims".to_owned(),
        json!({
            "p2": {
                "owner": "scripted",
                "ref_id": "sc_active_float",
                "until_season": 4812.0
            },
            "p3": {
                "owner": "scripted",
                "ref_id": "sc_expired_float",
                "until_season": 4799.0
            }
        }),
    );
    db.world.w_npc_arcs = Some(arcs_rec);

    let removed = cleanup_stale_actor_claims(&mut db, 4800);
    assert_eq!(removed, 1, "only expired 4799.0 claim should be removed");

    let claims_obj = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(Value::as_object)
        .must("actor_claims map")?;
    assert!(
        claims_obj.contains_key("p2"),
        "active float claim 4812.0 must survive cleanup at 4800"
    );
    assert!(!claims_obj.contains_key("p3"));

    let empty_mem = ActorClaims::default();
    assert!(
        is_actor_claimed_synced(&db, &empty_mem, pid(2), None, 4800),
        "float claim 4812.0 must report active at 4800"
    );
    assert!(
        is_actor_claimed_synced(&db, &empty_mem, pid(2), None, 4812),
        "float claim 4812.0 must report active on boundary season 4812"
    );
    assert!(
        !is_actor_claimed_synced(&db, &empty_mem, pid(2), None, 4813),
        "float claim 4812.0 must report inactive at 4813"
    );
    Ok(())
}

/// `P1-ST10`: repeated same-season `raise_hook` calls for the same `(hook_id, root_id, npc_id)`
/// advance a per-season attempt salt so probabilities roll independently instead of repeating
/// 100% miss or 100% hit.
#[test]
fn p1_st10_repeated_same_season_hooks_roll_independent_rng() -> Res {
    let _guard = lock_cache()?;
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let mut db = base_world()?;

    // Use `on_arrive` (`chance: 0.25`, `max_per_season: 0` in assets/data/events_hooks.json).
    let hook_tpl = EventTemplate {
        id: "ev_w22_hook_arrive".to_owned(),
        title: "Arrival Event".to_owned(),
        text: "Arrived.".to_owned(),
        weight: 10.0,
        gates: EventGates {
            hook: "on_arrive".to_owned(),
            ..EventGates::default()
        },
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Continue".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    let mut lib = TemplateLibrary::default();
    insert_hook_tpl(&mut lib, hook_tpl);
    let engine = EventEngine::new(lib, EventEngineConfig::default());
    let ctx = mk_ctx(1200, 0, 12345, Some(pid(1)));

    let mut hits = 0usize;
    let mut misses = 0usize;
    for _ in 0..32 {
        if raise_hook(&mut db, &engine, "on_arrive", "p1", "", &ctx).is_some() {
            hits += 1;
        } else {
            misses += 1;
        }
    }
    assert!(
        hits > 0 && misses > 0,
        "32 same-season on_arrive rolls at p=0.25 must mix hits ({hits}) and misses ({misses}), proving independent RNG per attempt"
    );
    let try_flag = db
        .event_store
        .get_flag("flag:p1|hook_try_on_arrive_4800")
        .must("attempt counter flag")?;
    assert_eq!(try_flag.value.as_i64(), Some(32));
    assert_eq!(try_flag.expires_season, Some(4801));
    Ok(())
}
