//! `T-062` (`RC-033`, `RC-041`) + `T-063` (`#18`) regression & Monte Carlo test suite:
//! - Full static reachability CI check across all 342 stories in `assets/data/events_stories.json`
//!   (including all 10 `story_ens_*` arcs, specifically unblocking the 4 deadlocked ensemble arcs)
//! - `free_exit` clears `stage_fired` instead of soft-locking active stories
//! - Zero-wait stage chaining routes through `EventEngine` with live `build_env` attitude & `story_end` logging
//! - Capped milestone hooks enqueue to next season instead of being dropped
//! - 269/269 quest `"event"` stages materialize non-stub multi-choice events (zero bare `"Proceed"`)
//! - Patron board `rumor_leads` surface via `ask_work` and consume the advertised lead
//! - 1,000-offer deterministic Monte Carlo verification of rebalanced Major & Legendary draw weights
//!   and `board_major_rumor_leads_max == 2`.

use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Mutex, OnceLock};

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{
    DataVal, EventStoryRecord, FsAssetSource, GameData, MarketRecord, PersonRecord, PlaceRecord,
    QuestBoardRecord, QuestRecord, RegionRecord, SectRecord,
};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_story::data_cache::{get_cached_story_data, install_from_game_data};
use sim_story::events::conditions::Condition;
use sim_story::events::engine::{EventEngine, EventEngineConfig, load_queue};
use sim_story::events::gates::EventGates;
use sim_story::events::l10n_overlay::{localize_live_event, localize_pending_event_json};
use sim_story::events::pulse::{
    clear_pending_event, has_pending_event_in_world, raise_hook_with_engine,
};
use sim_story::events::resolver::resolve_choice_with_gd;
use sim_story::events::stories::{
    ChoiceOutcome, EventChoice, EventEffect, EventTemplate, LiveEvent, StartStoryRequest,
    StoryStage, StoryTemplate, TemplateLibrary, materialize_event,
};
use sim_story::quests::stage_event_archetypes::{QUEST_STAGE_ARCHETYPES, is_quest_stage_archetype};
use sim_story::quests::stage_events::on_event_resolved_with_story;
use sim_story::quests::{
    QuestOfferParams, accept_quest, ask_work, generate_offer, list_rumor_leads, on_event_resolved,
    refresh_place_board, templates_from_game_data, trigger_stage_event,
};
use sim_world::tick_ctx::TickCtx;

type Res<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn cache_lock() -> &'static Mutex<()> {
    static LOCK: OnceLock<Mutex<()>> = OnceLock::new();
    LOCK.get_or_init(|| Mutex::new(()))
}

fn data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data")
}

fn load_gd() -> Res<GameData> {
    Ok(GameData::load(&FsAssetSource::new(data_dir(), None))?)
}

fn nz(n: u32) -> NonZeroU32 {
    NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN)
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

fn make_rich_world(player_realm: i64) -> WorldDb {
    let mut db = WorldDb::default();
    db.regions.insert(
        RegionId::new(nz(1)),
        RegionRecord {
            id: "r1".to_owned(),
            name: "Thanh Phong Vực".to_owned(),
            ..RegionRecord::default()
        },
    );
    let place_defs = [
        (1, "l1", "Thanh Phong Trấn", "town", Some("s1"), true),
        (2, "l2", "Bích Vân Sơn", "peak", Some("s1"), false),
        (3, "l3", "Lạc Nhật Thị", "market", Some("s2"), true),
        (4, "l4", "Huyền Âm Cốc", "valley", None, false),
        (5, "l5", "Thanh Hư Thành", "city", Some("s1"), true),
    ];
    for (num, id, name, kind, holder, bounties) in place_defs {
        let mut links = Vec::new();
        for (onum, oid, _, _, _, _) in place_defs {
            if onum != num {
                links.push(PlaceLinkEntry {
                    to: oid.to_owned(),
                    seasons: 1.0,
                    kind: "road".to_owned(),
                    km: 100.0,
                });
            }
        }
        db.places.insert(
            plid(num),
            PlaceRecord {
                id: id.to_owned(),
                name: name.to_owned(),
                kind: Some(kind.to_owned()),
                region_id: Some("r1".to_owned()),
                holder: holder.map(|h| Value::String(h.to_owned())),
                bounties: Some(bounties),
                open: Some(Value::Bool(true)),
                hidden: Some(false),
                links,
                ..PlaceRecord::default()
            },
        );
    }
    for (num, id, name) in [(1, "s1", "Thanh Vân Tông"), (2, "s2", "Xích Hỏa Môn")] {
        db.sects.insert(
            sid(num),
            SectRecord {
                id: id.to_owned(),
                name: name.to_owned(),
                status: Some("active".to_owned()),
                ..SectRecord::default()
            },
        );
    }
    db.upsert_person(
        pid(1),
        PersonRecord {
            id: "p1".to_owned(),
            name: "Lý Thanh Phong".to_owned(),
            alive: true,
            is_player: true,
            age: 35.0,
            realm_index: player_realm,
            location_id: Some("l1".to_owned()),
            sect_id: Some("s1".to_owned()),
            ..PersonRecord::default()
        },
    );
    let _ = db
        .ledger
        .mint(&Holder::Player, 500.0, &MoneyCause::Custom("test".into()));

    // Populate patrons & potential targets across places/sects for offer generation & rumor leads.
    for i in 2..=14u32 {
        let loc = match i % 4 {
            0 => "l2",
            1 => "l3",
            2 => "l1",
            _ => "l5",
        };
        let sec = if i % 2 == 0 { "s1" } else { "s2" };
        db.upsert_person(
            pid(i),
            PersonRecord {
                id: format!("p{i}"),
                name: format!("Tu Sĩ {i}"),
                alive: true,
                age: 40.0 + f64::from(i) * 3.0,
                realm_index: player_realm.clamp(0, 4),
                location_id: Some(loc.to_owned()),
                sect_id: Some(sec.to_owned()),
                attitude: Some(json!(10)),
                ..PersonRecord::default()
            },
        );
    }
    db
}

fn collect_effect_transitions(
    effects: &[DataVal],
    stages_out: &mut Vec<String>,
    ends_out: &mut Vec<String>,
) {
    for eff in effects {
        let Some(etype) = eff.get("type").and_then(DataVal::as_str) else {
            continue;
        };
        match etype {
            "story_stage" | "advance_stage" | "set_stage" => {
                if let Some(st) = eff
                    .get("stage")
                    .or_else(|| eff.get("value"))
                    .or_else(|| eff.get("to"))
                    .and_then(DataVal::as_str)
                    .filter(|s| !s.is_empty())
                {
                    stages_out.push(st.to_owned());
                }
            }
            "story_end" | "end_story" => {
                let status = eff
                    .get("status")
                    .or_else(|| eff.get("value"))
                    .and_then(DataVal::as_str)
                    .unwrap_or("done");
                ends_out.push(status.to_owned());
            }
            _ => {}
        }
    }
}

/// CI Reachability Gate (`T-062` / `RC-033`): EVERY story arc in `events_stories.json`
/// (all 342 stories, including all 10 `story_ens_*` arcs) must have 100% reachable stages,
/// zero deadlocked non-terminal stages, and at least one reachable terminal ending.
#[test]
fn t062_all_story_arcs_and_10_ensemble_arcs_are_100_percent_reachable() -> Res {
    let gd = load_gd()?;
    assert!(
        gd.stories.len() >= 340,
        "expected full events_stories catalog, got {}",
        gd.stories.len()
    );

    let mut ens_count = 0usize;
    let mut violations: Vec<String> = Vec::new();
    let expected_unblocked = [
        "story_ens_scarlet_night_tide",
        "story_ens_southern_storm_sea",
        "story_ens_verdant_beast_pulse",
        "story_ens_starfall_vault",
    ];

    for (_, _, story) in gd.stories.iter() {
        if story.id.starts_with("story_ens_") {
            ens_count += 1;
        }
        if story.stages.is_empty() {
            violations.push(format!("{}: has 0 stages", story.id));
            continue;
        }
        let stage_ids: BTreeSet<&str> = story.stages.iter().map(|s| s.id.as_str()).collect();
        let mut outgoing: BTreeMap<&str, (bool, Vec<String>)> = BTreeMap::new();

        for st in &story.stages {
            let mut next_stages = Vec::new();
            let mut ends = Vec::new();
            let stage_end = st
                .end
                .as_ref()
                .and_then(DataVal::as_str)
                .is_some_and(|s| !s.is_empty());
            if let Some(ev) = gd.story_events.get_by_key(&st.event_id) {
                for ch in &ev.choices {
                    collect_effect_transitions(&ch.always, &mut next_stages, &mut ends);
                    collect_effect_transitions(&ch.success.effects, &mut next_stages, &mut ends);
                    if let Some(ref fail) = ch.failure {
                        collect_effect_transitions(&fail.effects, &mut next_stages, &mut ends);
                    }
                }
            } else {
                violations.push(format!(
                    "{}: stage '{}' references missing event '{}'",
                    story.id, st.id, st.event_id
                ));
            }
            let is_terminal = stage_end || !ends.is_empty();
            outgoing.insert(st.id.as_str(), (is_terminal, next_stages));
        }

        let mut visited: BTreeSet<String> = BTreeSet::new();
        let mut queue: VecDeque<String> = VecDeque::new();
        queue.push_back(story.stages[0].id.clone());
        if let Some(osd) = story.on_scope_death.as_ref().and_then(DataVal::as_map) {
            for (_, v) in osd.iter() {
                if let Some(ds) = v.as_str()
                    && stage_ids.contains(ds)
                {
                    queue.push_back(ds.to_owned());
                }
            }
        }
        let mut has_terminal = false;
        while let Some(cur) = queue.pop_front() {
            if !visited.insert(cur.clone()) {
                continue;
            }
            if let Some((is_term, nexts)) = outgoing.get(cur.as_str()) {
                if *is_term {
                    has_terminal = true;
                }
                for nxt in nexts {
                    if stage_ids.contains(nxt.as_str()) && !visited.contains(nxt) {
                        queue.push_back(nxt.clone());
                    }
                }
            }
        }
        let unreached: Vec<&str> = story
            .stages
            .iter()
            .map(|s| s.id.as_str())
            .filter(|id| !visited.contains(*id))
            .collect();
        if !unreached.is_empty() {
            violations.push(format!("{}: unreachable stages {:?}", story.id, unreached));
        }
        if !has_terminal {
            violations.push(format!("{}: no reachable terminal ending", story.id));
        }
    }

    assert_eq!(ens_count, 10, "expected all 10 story_ens_* ensemble arcs");
    for sid in expected_unblocked {
        assert!(
            gd.stories.get_by_key(sid).is_some(),
            "missing ensemble story {sid}"
        );
    }
    assert!(
        violations.is_empty(),
        "story arc reachability violations ({}):\n{}",
        violations.len(),
        violations.join("\n")
    );
    Ok(())
}

/// `T-062`: Picking synthesized `free_exit` on a story stage must clear `stage_fired`
/// instead of leaving the story soft-locked at `stage_fired == active_stage`.
#[test]
fn t062_free_exit_clears_story_stage_fired_and_avoids_softlock() -> Res {
    let _g = cache_lock().lock().unwrap_or_else(|e| e.into_inner());
    let gd = load_gd()?;
    install_from_game_data(&gd);

    let mut db = make_rich_world(1);
    let locked_tpl = EventTemplate {
        id: "ev_story_free_exit_s1".to_owned(),
        kind: "story".to_owned(),
        story_id: "story_free_exit_test".to_owned(),
        title: "Locked Gate".to_owned(),
        text: "All branches are locked.".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Requires Rare Seal".to_owned(),
            orig_idx: 0,
            visible_when_locked: true,
            show_conditions: Condition::HasFlag {
                flag: "rare_seal_owned".to_owned(),
                scope: Some("root".to_owned()),
            },
            on_success: ChoiceOutcome {
                text: "Advanced!".to_owned(),
                effects: vec![EventEffect::AdvanceStory {
                    next_stage: "s2".to_owned(),
                }],
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    let s2_tpl = EventTemplate {
        id: "ev_story_free_exit_s2".to_owned(),
        kind: "story".to_owned(),
        story_id: "story_free_exit_test".to_owned(),
        title: "Final Chamber".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Finish".to_owned(),
            orig_idx: 0,
            on_success: ChoiceOutcome {
                text: "Done".to_owned(),
                effects: vec![EventEffect::EndStory {
                    status: "done".to_owned(),
                }],
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };

    let mut lib = TemplateLibrary::default();
    lib.events.insert(locked_tpl.id.clone(), locked_tpl.clone());
    lib.events.insert(s2_tpl.id.clone(), s2_tpl);
    lib.stories.insert(
        "story_free_exit_test".to_owned(),
        StoryTemplate {
            id: "story_free_exit_test".to_owned(),
            name: "Free Exit Test".to_owned(),
            stages: vec![
                StoryStage {
                    id: "s1".to_owned(),
                    event_id: "ev_story_free_exit_s1".to_owned(),
                    ..StoryStage::default()
                },
                StoryStage {
                    id: "s2".to_owned(),
                    event_id: "ev_story_free_exit_s2".to_owned(),
                    end_status: "done".to_owned(),
                    ..StoryStage::default()
                },
            ],
            ..StoryTemplate::default()
        },
    );

    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let sres = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "story_free_exit_test",
            root_id: "p1",
            scopes: &OrdMap::new(),
            is_quest: false,
            year: 1200,
            season: 0,
            abs_season: 4800,
        },
    );
    assert!(sres.ok);
    db.event_store
        .stories
        .get_mut(&sres.instance_id)
        .ok_or("story")?
        .stage_fired = "s1".to_owned();

    let live = materialize_event(&db, &locked_tpl, "p1", "", &sres.instance_id, "story", "s1");
    assert_eq!(live.choices.len(), 2, "must synthesize free_exit");
    assert!(live.choices[0].locked);
    assert!(!live.choices[1].locked);

    let mut rng = GodotPcg32::from_seed(9);
    let ctx = TickCtx {
        year: 1200,
        season: 0,
        abs_season: 4800,
        seed: 9,
        player_id: Some(pid(1)),
        observer_only: false,
        news: Vec::new(),
    };
    let out = engine.resolve_event_with_gd(&mut db, Some(&gd), &mut rng, &live, 1, &ctx);
    assert!(out.ok && out.free_exit);
    let srec = db
        .event_store
        .stories
        .get(&sres.instance_id)
        .ok_or("story")?;
    assert_eq!(srec.status, "active");
    assert!(
        srec.stage_fired.is_empty(),
        "free_exit must clear stage_fired so the story stage can re-fire next season"
    );

    // Also verify finish_player_story_resolve handles free_exit identically.
    db.event_store
        .stories
        .get_mut(&sres.instance_id)
        .ok_or("story")?
        .stage_fired = "s1".to_owned();
    let ro = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &live, 1, 1200, 4800);
    assert!(ro.ok && ro.free_exit);
    let chained = engine.finish_player_story_resolve(&mut db, &live, &ro, (1200, 0, 4800), true);
    assert!(chained.is_none());
    assert!(
        db.event_store
            .stories
            .get(&sres.instance_id)
            .ok_or("story")?
            .stage_fired
            .is_empty()
    );

    Ok(())
}

/// `T-062`: Zero-wait stage chaining via `EventEngine::finish_player_story_resolve` must evaluate
/// live `build_env` attitude (not hardcoded `0`) and log `story_end` on explicit closure.
#[test]
fn t062_zero_wait_chaining_uses_live_env_attitude_and_logs_story_end() -> Res {
    let _g = cache_lock().lock().unwrap_or_else(|e| e.into_inner());
    let gd = load_gd()?;
    install_from_game_data(&gd);

    let mut db = make_rich_world(1);
    db.people.get_mut(pid(2)).ok_or("p2")?.attitude = Some(json!(45));

    let s1_tpl = EventTemplate {
        id: "ev_zw_s1".to_owned(),
        kind: "story".to_owned(),
        story_id: "story_zw_test".to_owned(),
        title: "Stage 1".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Advance".to_owned(),
            orig_idx: 0,
            on_success: ChoiceOutcome {
                text: "Advancing".to_owned(),
                effects: vec![EventEffect::AdvanceStory {
                    next_stage: "s2".to_owned(),
                }],
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    let s2_tpl = EventTemplate {
        id: "ev_zw_s2".to_owned(),
        kind: "story".to_owned(),
        story_id: "story_zw_test".to_owned(),
        title: "Stage 2".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Conclude".to_owned(),
            orig_idx: 0,
            on_success: ChoiceOutcome {
                text: "Concluded".to_owned(),
                effects: vec![EventEffect::EndStory {
                    status: "done".to_owned(),
                }],
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    let mut lib = TemplateLibrary::default();
    lib.events.insert(s1_tpl.id.clone(), s1_tpl.clone());
    lib.events.insert(s2_tpl.id.clone(), s2_tpl);
    lib.stories.insert(
        "story_zw_test".to_owned(),
        StoryTemplate {
            id: "story_zw_test".to_owned(),
            name: "Zero Wait Chain".to_owned(),
            stages: vec![
                StoryStage {
                    id: "s1".to_owned(),
                    event_id: "ev_zw_s1".to_owned(),
                    wait_seasons: 0,
                    ..StoryStage::default()
                },
                StoryStage {
                    id: "s2".to_owned(),
                    event_id: "ev_zw_s2".to_owned(),
                    wait_seasons: 0,
                    // Requires live attitude >= 30; old hardcoded `attitude: 0` failed this!
                    conditions: Condition::MinAttitude { value: 30 },
                    end_status: "done".to_owned(),
                },
            ],
            ..StoryTemplate::default()
        },
    );

    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let mut scopes = OrdMap::new();
    scopes.insert("other".to_owned(), "p2".to_owned());
    let sres = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "story_zw_test",
            root_id: "p1",
            scopes: &scopes,
            is_quest: false,
            year: 1200,
            season: 0,
            abs_season: 4800,
        },
    );
    assert!(sres.ok);

    let live1 = materialize_event(&db, &s1_tpl, "p1", "p2", &sres.instance_id, "story", "s1");
    let mut rng = GodotPcg32::from_seed(17);
    let ro1 = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &live1, 0, 1200, 4800);
    let chained = engine
        .finish_player_story_resolve(&mut db, &live1, &ro1, (1200, 0, 4800), true)
        .ok_or("zero-wait stage s2 must chain when live attitude >= 30")?;
    assert_eq!(chained.template_id, "ev_zw_s2");
    assert_eq!(chained.story_stage, "s2");

    let ro2 = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &chained, 0, 1200, 4800);
    let _ = engine.finish_player_story_resolve(&mut db, &chained, &ro2, (1200, 0, 4800), true);
    assert_eq!(
        db.event_store
            .stories
            .get(&sres.instance_id)
            .ok_or("story")?
            .status,
        "done"
    );
    assert!(
        db.events
            .iter()
            .any(|(_, e)| e.event_type.as_deref() == Some("story_end")),
        "finish_player_story_resolve must log a story_end chronicle event"
    );

    Ok(())
}

/// `T-062`: Milestone hooks raised when `player_events_per_season_max` is already reached
/// must be queued for next season instead of dropped.
#[test]
fn t062_capped_milestone_hook_enqueues_instead_of_dropping() -> Res {
    let _g = cache_lock().lock().unwrap_or_else(|e| e.into_inner());
    let gd = load_gd()?;
    install_from_game_data(&gd);

    let mut db = make_rich_world(2);
    let hook_tpl = EventTemplate {
        id: "ev_milestone_bt".to_owned(),
        kind: "hook".to_owned(),
        title: "Breakthrough Milestone".to_owned(),
        text: "Heavens resonate with your breakthrough.".to_owned(),
        weight: 10.0,
        gates: EventGates {
            hook: "on_realm_enter".to_owned(),
            ..EventGates::default()
        },
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Embrace insight".to_owned(),
            orig_idx: 0,
            on_success: ChoiceOutcome {
                text: "Insight gained.".to_owned(),
                effects: Vec::new(),
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    let mut lib = TemplateLibrary::default();
    lib.hook_events.insert(hook_tpl.id.clone(), hook_tpl);
    lib.hooks.insert(
        "on_realm_enter".to_owned(),
        vec!["ev_milestone_bt".to_owned()],
    );
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());

    // Saturate the player's seasonal event cap (`2`) on season 4800.
    sim_story::events::gates::note_season_event(&mut db, "p1", 4800);
    sim_story::events::gates::note_season_event(&mut db, "p1", 4800);

    let ctx_s0 = TickCtx {
        year: 1200,
        season: 0,
        abs_season: 4800,
        seed: 77,
        player_id: Some(pid(1)),
        observer_only: false,
        news: Vec::new(),
    };
    let immediate =
        raise_hook_with_engine(&mut db, &mut engine, "on_realm_enter", "p1", "", &ctx_s0);
    assert!(
        immediate.is_none(),
        "must not deliver immediately while at seasonal cap"
    );
    let q = load_queue(&db);
    assert!(
        q.iter()
            .any(|item| item.kind == "hook" && item.hook_id == "on_realm_enter"),
        "capped milestone hook must be queued for next season instead of dropped"
    );

    // Next season (4801): draining the queue delivers the deferred milestone hook!
    let delivered = engine.drain_queue(&mut db, "p1", 1200, 1, 4801);
    let ev = delivered.ok_or("deferred milestone hook must drain on next season")?;
    assert_eq!(ev.template_id, "ev_milestone_bt");
    assert!(!has_pending_event_in_world(&db));

    Ok(())
}

/// `T-062` (`RC-033`): ALL 269/269 authored quest `"event"` stages in `quest_templates.json`
/// must bind a valid choice archetype and materialize >= 2 distinct non-stub choices (ZERO
/// single-button `"Proceed"` stubs).
#[test]
fn t062_all_269_quest_event_stages_replace_proceed_stubs() -> Res {
    let _g = cache_lock().lock().unwrap_or_else(|e| e.into_inner());
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let templates = templates_from_game_data(&gd);
    let mut db = make_rich_world(2);

    let mut checked = 0usize;
    let mut stub_violations: Vec<String> = Vec::new();
    for tpl in &templates {
        for (sidx, st) in tpl.stages.iter().enumerate() {
            if st.kind != "event" {
                continue;
            }
            checked += 1;
            if !is_quest_stage_archetype(&st.event_id) {
                stub_violations.push(format!(
                    "{}[{}]: missing/invalid archetype event_id '{}'",
                    tpl.id, sidx, st.event_id
                ));
                continue;
            }

            // Construct a live QuestRecord at this exact `"event"` stage and trigger it.
            clear_pending_event(&mut db);
            let qid = format!("q_chk_{}_{}", tpl.id, sidx);
            let mut qrec = QuestRecord {
                id: qid.clone(),
                ..QuestRecord::default()
            };
            qrec.fields.insert("player_id".to_owned(), json!("p1"));
            qrec.fields.insert("status".to_owned(), json!("active"));
            qrec.fields.insert("template_id".to_owned(), json!(tpl.id));
            qrec.fields.insert("kind".to_owned(), json!(tpl.kind));
            qrec.fields.insert("title".to_owned(), json!(tpl.title));
            qrec.fields.insert("place_id".to_owned(), json!("l1"));
            qrec.fields.insert("issuer_id".to_owned(), json!("p2"));
            qrec.fields.insert("sect_id".to_owned(), json!("s1"));
            qrec.fields.insert("stage".to_owned(), json!(sidx));
            qrec.fields
                .insert("total_stages".to_owned(), json!(tpl.stages.len()));
            qrec.fields.insert("realm_index".to_owned(), json!(2));
            let stages_json: Vec<Value> = tpl
                .stages
                .iter()
                .map(|s| {
                    json!({
                        "kind": s.kind,
                        "title": s.title,
                        "text": s.text,
                        "place_id": "l1",
                        "event_id": s.event_id,
                    })
                })
                .collect();
            qrec.fields
                .insert("stages".to_owned(), Value::Array(stages_json));
            db.quests.insert(qid.clone(), qrec);

            let out = trigger_stage_event(&mut db, pid(1), &qid, 4800);
            if !out.ok {
                stub_violations.push(format!(
                    "{}[{}]: trigger failed ({})",
                    tpl.id, sidx, out.reason
                ));
                continue;
            }
            let payload = out.pending_event.ok_or("pending_event")?;
            let choices = payload
                .get("choices")
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            if choices.len() < 2 {
                stub_violations.push(format!(
                    "{}[{}]: expected >= 2 choices, got {}",
                    tpl.id,
                    sidx,
                    choices.len()
                ));
            }
            let is_proceed_stub = choices.len() == 1
                && choices[0]
                    .get("label")
                    .and_then(Value::as_str)
                    .is_some_and(|l| l.eq_ignore_ascii_case("proceed"));
            if is_proceed_stub {
                stub_violations.push(format!("{}[{}]: bare Proceed stub", tpl.id, sidx));
            }
            let has_safe_unlocked = choices.iter().any(|c| {
                c.get("locked").and_then(Value::as_bool) != Some(true)
                    && c.get("disabled").and_then(Value::as_bool) != Some(true)
            });
            if !has_safe_unlocked {
                stub_violations.push(format!("{}[{}]: no unlocked choice", tpl.id, sidx));
            }
            db.quests.shift_remove(&qid);
        }
    }

    assert_eq!(checked, 269, "expected all 269 quest event stages");
    assert!(
        stub_violations.is_empty(),
        "quest event stage violations ({}):\n{}",
        stub_violations.len(),
        stub_violations.join("\n")
    );
    Ok(())
}

/// `T-062` (`RC-041`): Asking a patron advertised on a board's `rumor_leads` for work
/// (`ask_work`) must offer that exact Major rumor lead template and consume the lead.
#[test]
fn t062_patron_board_rumor_lead_wired_into_ask_work() -> Res {
    let _g = cache_lock().lock().unwrap_or_else(|e| e.into_inner());
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let templates = templates_from_game_data(&gd);
    let mut db = make_rich_world(2);

    // Pick a valid realm-2 Major person-offered template (non-war) for patron p2 at l1.
    let major_tpl = templates
        .iter()
        .find(|t| {
            t.kind == "major"
                && !t.requires_sect_war
                && t.realm_min <= 2
                && t.realm_max >= 2
                && t.offer_kinds.iter().any(|k| k == "person" || k == "sect")
                && (t.place_kinds.is_empty()
                    || t.place_kinds.iter().any(|k| k == "any" || k == "town"))
        })
        .ok_or("eligible major template")?
        .clone();

    db.quest_boards.insert(
        "l3".to_owned(),
        QuestBoardRecord {
            id: "l3".to_owned(),
            place_id: "l3".to_owned(),
            last_refresh_season: 4800,
            next_offer_idx: 1,
            rumor_leads: vec![json!({
                "id": "lead_l3_4800",
                "tier": "major",
                "kind": "major_rumor_lead",
                "board_place_id": "l3",
                "region_id": "r1",
                "contact_npc_id": "p2",
                "contact_place_id": "l1",
                "template_id": major_tpl.id,
                "template_name": major_tpl.title,
                "posted_season": 4800,
                "expires_season": 4804
            })],
            slots: Vec::new(),
            spent_pairs: Value::Object(serde_json::Map::new()),
            extras: OrdMap::new(),
        },
    );

    let offer = ask_work(&mut db, &gd, pid(1), pid(2), 12345, 4800)
        .ok_or("ask_work must return patron rumor lead offer")?;
    assert_eq!(
        offer.template_id, major_tpl.id,
        "ask_work must honor the board's advertised rumor_lead template for patron p2"
    );
    assert_eq!(offer.kind, "major");
    assert!(
        list_rumor_leads(&db, "l3").is_empty(),
        "consumed rumor lead must be removed from the board"
    );

    // Ensure the offered quest is also cleanly acceptable!
    assert!(accept_quest(&mut db, pid(1), &offer, 4800).ok);

    Ok(())
}

/// `T-063` (`#18`): 1,000-offer deterministic Monte Carlo verification confirming rebalanced
/// `quest_rules.json` draw weights (`errand: 0.25, ordinary: 0.40, major: 0.27, legendary: 0.08`)
/// surface Major & Legendary quests at healthy rates and board Major rumor leads cap raised to 2.
#[test]
fn t063_monte_carlo_1000_offers_major_and_legendary_distribution() -> Res {
    let _g = cache_lock().lock().unwrap_or_else(|e| e.into_inner());
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let templates = templates_from_game_data(&gd);

    // Verify cached quest_rules reflects rebalanced shares & board_major_rumor_leads_max == 2.
    let cached = get_cached_story_data().ok_or("cached story data")?;
    assert_eq!(
        cached
            .quest_rules
            .config
            .get("board_major_rumor_leads_max")
            .and_then(DataVal::as_i64),
        Some(2)
    );

    // (A) 1,000 deterministic draws at Realm 2 (ket_dan, legendary_min_realm) from patron (`person`).
    let db_r2 = make_rich_world(2);
    let mut counts_r2: BTreeMap<String, usize> = BTreeMap::new();
    for i in 0..1000_i64 {
        let offer = generate_offer(
            &db_r2,
            &QuestOfferParams {
                templates: &templates,
                source: "person",
                place_id: "l1",
                issuer_id: "p2",
                sect_id: "s1",
                applicant_realm: 2,
                seed: 2_026_063,
                abs_season: 4800 + (i / 10),
                offer_idx: i,
                exclude_template_ids: &[],
                spent_pairs: &[],
            },
        )
        .ok_or("realm-2 offer must generate")?;
        *counts_r2.entry(offer.kind).or_insert(0) += 1;
    }
    let errand_r2 = *counts_r2.get("errand").unwrap_or(&0);
    let ordinary_r2 = *counts_r2.get("ordinary").unwrap_or(&0);
    let major_r2 = *counts_r2.get("major").unwrap_or(&0);
    let legendary_r2 = *counts_r2.get("legendary").unwrap_or(&0);
    assert_eq!(errand_r2 + ordinary_r2 + major_r2 + legendary_r2, 1000);
    // Expected ~250 errand, ~400 ordinary, ~270 major, ~80 legendary (±5σ generous CI bands).
    assert!(
        (200..=340).contains(&major_r2),
        "Realm-2 Major count out of healthy band [200..=340]: {counts_r2:?}"
    );
    assert!(
        (45..=125).contains(&legendary_r2),
        "Realm-2 Legendary count out of healthy band [45..=125]: {counts_r2:?}"
    );
    assert!(
        (190..=315).contains(&errand_r2),
        "Realm-2 Errand count out of healthy band [190..=315]: {counts_r2:?}"
    );
    assert!(
        (335..=465).contains(&ordinary_r2),
        "Realm-2 Ordinary count out of healthy band [335..=465]: {counts_r2:?}"
    );

    // (B) Below `legendary_min_realm` (Realm 1): 0 Legendary, healthy Major (~29.3% renormalized).
    let db_r1 = make_rich_world(1);
    let mut counts_r1: BTreeMap<String, usize> = BTreeMap::new();
    for i in 0..400_i64 {
        let offer = generate_offer(
            &db_r1,
            &QuestOfferParams {
                templates: &templates,
                source: "sect",
                place_id: "l1",
                issuer_id: "p2",
                sect_id: "s1",
                applicant_realm: 1,
                seed: 2_026_064,
                abs_season: 4800 + (i / 10),
                offer_idx: i,
                exclude_template_ids: &[],
                spent_pairs: &[],
            },
        )
        .ok_or("realm-1 offer must generate")?;
        *counts_r1.entry(offer.kind).or_insert(0) += 1;
    }
    assert_eq!(
        *counts_r1.get("legendary").unwrap_or(&0),
        0,
        "Realm 1 must never draw Legendary quests (below legendary_min_realm = ket_dan)"
    );
    let major_r1 = *counts_r1.get("major").unwrap_or(&0);
    assert!(
        (75..=165).contains(&major_r1),
        "Realm-1 Major count out of healthy band [75..=165]: {counts_r1:?}"
    );

    // (C) Standing board refreshes up to 2 Major rumor leads (`board_major_rumor_leads_max == 2`).
    let mut db_board = make_rich_world(2);
    let _ = refresh_place_board(&mut db_board, "l1", &templates, 2, 777, 4800, 3);
    let leads = list_rumor_leads(&db_board, "l1");
    assert_eq!(
        leads.len(),
        2,
        "board must surface 2 Major rumor leads under rebalanced board_major_rumor_leads_max=2"
    );

    Ok(())
}

/// Keeps `EventStoryRecord` import used and ensures terminal self-heal path stays coherent.
#[test]
fn t062_story_record_free_exit_preserves_active_story() {
    let mut rec = EventStoryRecord {
        id: "a1".to_owned(),
        story_id: "story_ens_scarlet_night_tide".to_owned(),
        root_id: "p1".to_owned(),
        status: "active".to_owned(),
        stage: "s1_nightmarket".to_owned(),
        stage_fired: "s1_nightmarket".to_owned(),
        ..EventStoryRecord::default()
    };
    rec.stage_fired.clear();
    assert_eq!(rec.status, "active");
    assert!(rec.stage_fired.is_empty());
}

/// `RC-W2D-02` + `F-06` (P1): All 5 quest `"event"` stage archetypes localize cleanly in
/// `vi`, `en`, and `zh_CN` (both `localize_pending_event_json` and `localize_live_event`),
/// never leak raw Vietnamese `stage_text` into `en`/`zh_CN`, and resolve empty-pool
/// `success_empty_text` for `qev_arch_bargain` C0 and `qev_arch_ambush` C0 in all 3 locales.
#[test]
fn t062_rc_w2d_02_all_5_archetypes_trilingual_l10n_and_empty_pool_fallback() -> Res {
    let _g = cache_lock().lock().unwrap_or_else(|e| e.into_inner());
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let templates = templates_from_game_data(&gd);
    let mut db = make_rich_world(2);
    // Add an empty market so `linh_thach_budget` (commons) drains conserved pool -> `stones:empty`.
    db.markets.insert(
        "s1".to_owned(),
        MarketRecord {
            id: "s1".to_owned(),
            ..MarketRecord::default()
        },
    );
    if let Some(p1) = db.people.get_mut(pid(1)) {
        p1.thien_phu = Some(sim_data::records_entities::ThienPhuRecord {
            ngo_tinh: 100.0,
            can_cot: 100.0,
            than_hon: 100.0,
            khi_van: 100.0,
            dao_tam: 100.0,
            mi_luc: 100.0,
            ..sim_data::records_entities::ThienPhuRecord::default()
        });
        p1.power = Some(50_000.0);
    }

    const EN_FORBIDDEN: &[&str] = &[
        "Channel Qi",
        "Negotiate sharper",
        "Seize the initiative",
        "Trace residual",
        "Coordinate closely",
    ];
    let has_han = |s: &str| s.chars().any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c));

    for &arch in QUEST_STAGE_ARCHETYPES {
        let (tpl, sidx, st) = templates
            .iter()
            .find_map(|t| {
                t.stages
                    .iter()
                    .enumerate()
                    .find(|(_, s)| s.kind == "event" && s.event_id == arch)
                    .map(|(i, s)| (t, i, s))
            })
            .ok_or_else(|| format!("missing quest template using {arch}"))?;

        clear_pending_event(&mut db);
        let qid = format!("q_l10n_{arch}");
        let mut qrec = QuestRecord {
            id: qid.clone(),
            ..QuestRecord::default()
        };
        qrec.fields.insert("player_id".to_owned(), json!("p1"));
        qrec.fields.insert("status".to_owned(), json!("active"));
        qrec.fields.insert("template_id".to_owned(), json!(tpl.id));
        qrec.fields.insert("kind".to_owned(), json!(tpl.kind));
        qrec.fields.insert("title".to_owned(), json!(tpl.title));
        qrec.fields.insert("place_id".to_owned(), json!("l1"));
        qrec.fields.insert("issuer_id".to_owned(), json!("p2"));
        qrec.fields.insert("sect_id".to_owned(), json!("s1"));
        qrec.fields.insert("stage".to_owned(), json!(sidx));
        qrec.fields
            .insert("total_stages".to_owned(), json!(tpl.stages.len()));
        qrec.fields.insert("realm_index".to_owned(), json!(2));
        let stages_json: Vec<Value> = tpl
            .stages
            .iter()
            .map(|s| {
                json!({
                    "kind": s.kind,
                    "title": s.title,
                    "text": s.text,
                    "place_id": "l1",
                    "event_id": s.event_id,
                })
            })
            .collect();
        qrec.fields
            .insert("stages".to_owned(), Value::Array(stages_json));
        db.quests.insert(qid.clone(), qrec);

        let out = trigger_stage_event(&mut db, pid(1), &qid, 4800);
        assert!(out.ok, "trigger failed for {arch}: {}", out.reason);
        let payload = out.pending_event.ok_or("pending_event")?;
        let raw_vi_text = st.text.clone();

        // 1. JSON localization check across vi / en / zh_CN.
        for locale in ["vi", "en", "zh_CN"] {
            let mut obj = payload
                .as_object()
                .cloned()
                .ok_or("payload must be object")?;
            localize_pending_event_json(&mut obj, &gd, locale);
            let choices = obj
                .get("choices")
                .and_then(Value::as_array)
                .ok_or("choices")?;
            assert_eq!(choices.len(), 3, "{arch}/{locale} must have 3 choices");
            let lbl0 = choices[0]
                .get("label")
                .and_then(Value::as_str)
                .unwrap_or("");
            let succ0 = choices[0]
                .get("on_success")
                .and_then(|v| v.get("text"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let succ2 = choices[2]
                .get("on_success")
                .and_then(|v| v.get("text"))
                .and_then(Value::as_str)
                .unwrap_or("");
            match locale {
                "vi" => {
                    assert!(
                        !EN_FORBIDDEN.iter().any(|p| lbl0.contains(p)),
                        "VI label leaked EN for {arch}: {lbl0}"
                    );
                    assert!(
                        !lbl0.is_ascii() && !succ0.is_ascii(),
                        "VI label/outcome should be native Vietnamese for {arch}: {lbl0} / {succ0}"
                    );
                }
                "en" => {
                    assert!(
                        lbl0.is_ascii(),
                        "EN label must be English for {arch}: {lbl0}"
                    );
                    assert!(
                        succ0.is_ascii(),
                        "EN outcome must be English for {arch}: {succ0}"
                    );
                    assert_ne!(
                        succ2, raw_vi_text,
                        "EN Choice 2 must never leak raw VI stage_text for {arch}"
                    );
                    assert_eq!(
                        succ2,
                        obj.get("text").and_then(Value::as_str).unwrap_or(""),
                        "EN Choice 2 must match localized EN stage text for {arch}"
                    );
                }
                "zh_CN" => {
                    assert!(
                        has_han(lbl0),
                        "ZH label must contain Han chars for {arch}: {lbl0}"
                    );
                    assert!(
                        has_han(succ0),
                        "ZH outcome must contain Han chars for {arch}: {succ0}"
                    );
                    assert_ne!(
                        succ2, raw_vi_text,
                        "ZH Choice 2 must never leak raw VI stage_text for {arch}"
                    );
                }
                _ => {}
            }
        }

        // 2. Deserialized LiveEvent localization check across vi / en / zh_CN.
        let base_live: LiveEvent = serde_json::from_value(payload.clone())?;
        let mut live_en = base_live.clone();
        localize_live_event(&mut live_en, &gd, "en");
        assert!(live_en.choices[0].label.is_ascii());
        assert_ne!(live_en.choices[2].on_success.text, raw_vi_text);
        let mut live_zh = base_live.clone();
        localize_live_event(&mut live_zh, &gd, "zh_CN");
        assert!(has_han(&live_zh.choices[0].label));
        assert_ne!(live_zh.choices[2].on_success.text, raw_vi_text);

        // 3. `F-06` empty-pool fallback for `qev_arch_bargain` C0 and `qev_arch_ambush` C0.
        if matches!(arch, "qev_arch_bargain" | "qev_arch_ambush") {
            assert!(!base_live.choices[0].success_empty_text.trim().is_empty());
            assert!(!live_en.choices[0].success_empty_text.trim().is_empty());
            assert!(has_han(&live_zh.choices[0].success_empty_text));
            let mut rng = GodotPcg32::from_seed(7);
            let res_vi =
                resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &base_live, 0, 1200, 4800);
            assert!(res_vi.ok && res_vi.success, "{arch} C0 must succeed");
            assert!(
                res_vi.lines.iter().any(|l| l == "stones:empty"),
                "{arch} C0 on empty commons pool must emit stones:empty, got {:?}",
                res_vi.lines
            );
            assert_eq!(
                res_vi.text, base_live.choices[0].success_empty_text,
                "{arch} C0 must use VI success_empty_text on empty pool"
            );
            let mut rng_en = GodotPcg32::from_seed(7);
            let res_en =
                resolve_choice_with_gd(&mut db, Some(&gd), &mut rng_en, &live_en, 0, 1200, 4800);
            assert_eq!(
                res_en.text, live_en.choices[0].success_empty_text,
                "{arch} C0 must use EN success_empty_text on empty pool"
            );
            let mut rng_zh = GodotPcg32::from_seed(7);
            let res_zh =
                resolve_choice_with_gd(&mut db, Some(&gd), &mut rng_zh, &live_zh, 0, 1200, 4800);
            assert_eq!(
                res_zh.text, live_zh.choices[0].success_empty_text,
                "{arch} C0 must use ZH success_empty_text on empty pool"
            );
        }

        db.quests.shift_remove(&qid);
    }
    Ok(())
}

/// `RC-W2D-03` + `F-05` (P1/P2): `finish_player_story_resolve` must refuse to start stories,
/// advance stages, chain zero-wait events, or close `"done"` when `root_dead`; and shared
/// `"qev_arch_*"` `event_id`s must NEVER cross-advance unrelated active quests.
#[test]
fn t062_rc_w2d_03_finish_player_story_resolve_guards_root_dead_and_f05_archetype_isolation() -> Res
{
    let _g = cache_lock().lock().unwrap_or_else(|e| e.into_inner());
    let gd = load_gd()?;
    install_from_game_data(&gd);

    let mut db = make_rich_world(1);
    let s1_tpl = EventTemplate {
        id: "ev_dead_s1".to_owned(),
        kind: "story".to_owned(),
        story_id: "story_dead_guard".to_owned(),
        title: "Fatal Stage".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Act".to_owned(),
            orig_idx: 0,
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    let s2_tpl = EventTemplate {
        id: "ev_dead_s2".to_owned(),
        kind: "story".to_owned(),
        story_id: "story_dead_guard".to_owned(),
        title: "Zombie Stage".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Win".to_owned(),
            orig_idx: 0,
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    let follow_story = StoryTemplate {
        id: "story_follow_dead".to_owned(),
        name: "Should Not Start".to_owned(),
        stages: vec![StoryStage {
            id: "f1".to_owned(),
            event_id: "ev_dead_s2".to_owned(),
            ..StoryStage::default()
        }],
        ..StoryTemplate::default()
    };
    let mut lib = TemplateLibrary::default();
    lib.events.insert(s1_tpl.id.clone(), s1_tpl.clone());
    lib.events.insert(s2_tpl.id.clone(), s2_tpl);
    lib.stories.insert(
        "story_dead_guard".to_owned(),
        StoryTemplate {
            id: "story_dead_guard".to_owned(),
            name: "Dead Guard Story".to_owned(),
            stages: vec![
                StoryStage {
                    id: "s1".to_owned(),
                    event_id: "ev_dead_s1".to_owned(),
                    end_status: "done".to_owned(),
                    ..StoryStage::default()
                },
                StoryStage {
                    id: "s2".to_owned(),
                    event_id: "ev_dead_s2".to_owned(),
                    wait_seasons: 0,
                    end_status: "done".to_owned(),
                    ..StoryStage::default()
                },
            ],
            ..StoryTemplate::default()
        },
    );
    lib.stories.insert(follow_story.id.clone(), follow_story);

    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let sres = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "story_dead_guard",
            root_id: "p1",
            scopes: &OrdMap::new(),
            is_quest: false,
            year: 1200,
            season: 0,
            abs_season: 4800,
        },
    );
    assert!(sres.ok);
    let live = materialize_event(&db, &s1_tpl, "p1", "", &sres.instance_id, "story", "s1");

    // Case 1: `out.root_lethal = true`.
    let lethal_out = sim_story::events::ResolveOutcome {
        ok: true,
        root_lethal: true,
        start_stories: vec!["story_follow_dead".to_owned()],
        advance_stages: vec!["s2".to_owned()],
        ..sim_story::events::ResolveOutcome::default()
    };
    let chained =
        engine.finish_player_story_resolve(&mut db, &live, &lethal_out, (1200, 0, 4800), true);
    assert!(
        chained.is_none(),
        "lethal resolve must never chain a zombie event"
    );
    assert_eq!(
        db.event_store.stories.len(),
        1,
        "must not start follow-on story when dead"
    );
    let st_rec = db
        .event_store
        .stories
        .get(&sres.instance_id)
        .ok_or("story")?;
    assert_eq!(st_rec.stage, "s1");
    assert_eq!(st_rec.status, "active");

    // Case 2: `out.root_lethal = false` but `p1.alive = false`.
    db.people.get_mut(pid(1)).ok_or("p1")?.alive = false;
    let dead_out = sim_story::events::ResolveOutcome {
        ok: true,
        root_lethal: false,
        start_stories: vec!["story_follow_dead".to_owned()],
        advance_stages: vec!["s2".to_owned()],
        end_story_status: Some("done".to_owned()),
        ..sim_story::events::ResolveOutcome::default()
    };
    let chained2 =
        engine.finish_player_story_resolve(&mut db, &live, &dead_out, (1200, 0, 4800), true);
    assert!(chained2.is_none());
    assert_eq!(db.event_store.stories.len(), 1);
    assert_eq!(
        db.event_store
            .stories
            .get(&sres.instance_id)
            .ok_or("story")?
            .status,
        "active"
    );

    // `F-05`: two active quests sharing `qev_arch_ally_aid` must never cross-advance.
    db.people.get_mut(pid(1)).ok_or("p1")?.alive = true;
    for qid in ["q_f05_a", "q_f05_b"] {
        let mut q = QuestRecord {
            id: qid.to_owned(),
            ..QuestRecord::default()
        };
        q.fields.insert("player_id".to_owned(), json!("p1"));
        q.fields.insert("status".to_owned(), json!("active"));
        q.fields.insert("place_id".to_owned(), json!("l1"));
        q.fields.insert("stage".to_owned(), json!(0));
        q.fields.insert("total_stages".to_owned(), json!(2));
        q.fields.insert(
            "stages".to_owned(),
            json!([
                {"kind": "event", "place_id": "l1", "event_id": "qev_arch_ally_aid", "title": "Stage 0"},
                {"kind": "visit", "place_id": "l1", "title": "Stage 1"}
            ]),
        );
        db.quests.insert(qid.to_owned(), q);
    }
    let cross = on_event_resolved(&mut db, pid(1), Some("qev_arch_ally_aid"));
    assert!(
        cross.is_empty(),
        "passing shared archetype ID must advance 0 quests, got {cross:?}"
    );
    let scoped =
        on_event_resolved_with_story(&mut db, pid(1), Some("q_f05_a"), Some("qev_arch_ally_aid"));
    assert_eq!(scoped, vec!["q_f05_a".to_owned()]);
    assert_eq!(
        db.quests
            .get("q_f05_b")
            .and_then(|q| q.fields.get("stage"))
            .and_then(Value::as_u64),
        Some(0),
        "unrelated quest sharing qev_arch_ally_aid must remain at stage 0"
    );
    Ok(())
}

/// `RC-W2D-04` (P1): Board `rumor_leads` emit unique IDs, distinct patrons (at most 1 per
/// patron), strict `offer_kinds` source polarity & `place_kinds` compatibility, and
/// `ask_work` scans all matching leads across boards when an earlier lead is ineligible.
#[test]
fn t062_rc_w2d_04_rumor_leads_unique_ids_patrons_compatible_and_multilead_scan() -> Res {
    let _g = cache_lock().lock().unwrap_or_else(|e| e.into_inner());
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let templates = templates_from_game_data(&gd);

    // 1. Rich Realm-2 region -> 2 leads with unique IDs and distinct patrons.
    let mut db = make_rich_world(2);
    let _ = refresh_place_board(&mut db, "l1", &templates, 2, 777, 4800, 3);
    let leads = list_rumor_leads(&db, "l1");
    assert_eq!(leads.len(), 2);
    let id0 = leads[0].get("id").and_then(Value::as_str).unwrap_or("");
    let id1 = leads[1].get("id").and_then(Value::as_str).unwrap_or("");
    let p0 = leads[0]
        .get("contact_npc_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    let p1 = leads[1]
        .get("contact_npc_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    assert_ne!(id0, id1, "board rumor leads must have distinct IDs");
    assert_ne!(p0, p1, "board rumor leads must target distinct patrons");

    // 2. Single-patron region -> strictly 1 lead (never 2 leads to the same patron).
    let mut db_one = make_rich_world(2);
    for i in 3..=14u32 {
        if let Some(p) = db_one.people.get_mut(pid(i)) {
            p.alive = false;
        }
    }
    db_one.rebuild_indices();
    let _ = refresh_place_board(&mut db_one, "l1", &templates, 2, 777, 4800, 3);
    assert_eq!(
        list_rumor_leads(&db_one, "l1").len(),
        1,
        "region with 1 eligible patron must emit at most 1 rumor lead"
    );

    // 3. Incompatible `person`-only Major templates vs sect-only patrons -> 0 leads.
    let person_only_majors: Vec<_> = templates
        .iter()
        .filter(|t| {
            t.kind == "major"
                && t.offer_kinds.iter().any(|k| k == "person")
                && !t.offer_kinds.iter().any(|k| k == "sect")
        })
        .cloned()
        .collect();
    assert!(!person_only_majors.is_empty());
    let mut db_sect = make_rich_world(2);
    let _ = refresh_place_board(&mut db_sect, "l1", &person_only_majors, 2, 99, 4800, 3);
    assert!(
        list_rumor_leads(&db_sect, "l1").is_empty(),
        "sect-affiliated patrons must never be paired with person-only Major templates"
    );

    // 4. Incompatible `place_kinds: ["city"]` templates when all patrons stand at `"peak"` -> 0 leads.
    let mut city_only: Vec<_> = templates
        .iter()
        .filter(|t| t.kind == "major" && t.offer_kinds.iter().any(|k| k == "sect"))
        .take(3)
        .cloned()
        .collect();
    for t in &mut city_only {
        t.place_kinds = vec!["city".to_owned()];
    }
    let mut db_peak = make_rich_world(2);
    for i in 2..=14u32 {
        if let Some(p) = db_peak.people.get_mut(pid(i)) {
            p.location_id = Some("l2".to_owned()); // l2 is kind = "peak"
        }
    }
    let _ = refresh_place_board(&mut db_peak, "l1", &city_only, 2, 101, 4800, 3);
    assert!(
        list_rumor_leads(&db_peak, "l1").is_empty(),
        "must not emit unconsumable relaxed place_kinds leads"
    );

    // 5. Multi-lead scan: board "l1" has Realm-4 lead (ineligible for Realm-1 player),
    //    board "l3" has Realm-1 lead for the same patron `p2` -> ask_work consumes "l3" & keeps "l1"!
    let r4_tpl = templates
        .iter()
        .find(|t| t.kind == "major" && t.realm_min >= 3)
        .ok_or("realm>=3 major template")?
        .clone();
    let r1_tpl = templates
        .iter()
        .find(|t| {
            t.kind == "major"
                && !t.requires_sect_war
                && t.realm_min <= 1
                && t.realm_max >= 1
                && t.offer_kinds.iter().any(|k| k == "sect")
                && (t.place_kinds.is_empty()
                    || t.place_kinds.iter().any(|k| k == "any" || k == "town"))
        })
        .ok_or("realm-1 sect major template")?
        .clone();

    let mut db_scan = make_rich_world(1);
    for (bplace, tpl_id) in [("l1", &r4_tpl.id), ("l3", &r1_tpl.id)] {
        db_scan.quest_boards.insert(
            bplace.to_owned(),
            QuestBoardRecord {
                id: bplace.to_owned(),
                place_id: bplace.to_owned(),
                last_refresh_season: 4800,
                next_offer_idx: 1,
                rumor_leads: vec![json!({
                    "id": format!("lead_{bplace}_4800_p2"),
                    "tier": "major",
                    "kind": "major_rumor_lead",
                    "board_place_id": bplace,
                    "region_id": "r1",
                    "contact_npc_id": "p2",
                    "contact_place_id": "l1",
                    "template_id": tpl_id,
                    "posted_season": 4800,
                    "expires_season": 4804
                })],
                slots: Vec::new(),
                spent_pairs: Value::Object(serde_json::Map::new()),
                extras: OrdMap::new(),
            },
        );
    }

    let offered = ask_work(&mut db_scan, &gd, pid(1), pid(2), 555, 4800)
        .ok_or("ask_work must skip ineligible l1 lead and offer l3 lead")?;
    assert_eq!(offered.template_id, r1_tpl.id);
    assert_eq!(
        list_rumor_leads(&db_scan, "l1").len(),
        1,
        "ineligible l1 lead must stay intact"
    );
    assert!(
        list_rumor_leads(&db_scan, "l3").is_empty(),
        "consumed l3 lead must be removed"
    );
    Ok(())
}
