//! Wave 5A Lane 7 Regression Suite — `T-080`, `T-100`, `T-102`:
//! - `T-080`: Observer per-speed real-time pause spacing metadata, active-story follow-up
//!   cooldown bypass, reliable 2-star VIP pausing, top-5 headline dramas out of 75 active arcs,
//!   selectable `40 / 120 / 400` season Run Until caps scoped to watched / top dramas,
//!   watchlist auto-refill explanations with heir/rival suggestions on death, and God Mode /
//!   Story Seed actor auto-pinning.
//! - `T-100`: `Command::BirthIntoEvolvedEra` spawns a fresh Fated QR1 mortal into a clean
//!   read-only evolved Observer world while preserving full Achievements, Codex, and Karma
//!   eligibility; rejects sandbox-tainted, cheated, and decree-edited worlds explicitly.
//! - `T-102`: Post-death Observer detach auto-pins living children, disciples, Dao Companion,
//!   sworn kin, former sect, and known killer with 2-star priority and returns a structured
//!   summary toast in the detach `ActionAck`.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, ObserverDashboardView, Reply, U64Str, ViewReq, WireRequest};
use sim_core::{EventId, OrdMap, PersonId, SectId};
use sim_data::{EventRecord, FsAssetSource, GameData};
use sim_session::SimHost;
use sim_world::ties::add_pinned;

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

fn post_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let bytes = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&bytes))?)
}

fn query_view(host: &mut SimHost, view: ViewReq, locale: &str) -> TestRes<Reply> {
    let bytes = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some(locale.to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&bytes))?)
}

fn query_obs_dashboard(host: &mut SimHost, locale: &str) -> TestRes<ObserverDashboardView> {
    match query_view(host, ViewReq::ObserverDashboard, locale)? {
        Reply::ObserverDashboard(v) => Ok(v),
        other => Err(format!("expected ObserverDashboard, got {other:?}").into()),
    }
}

fn new_host(seed: u64, observer_start: bool, origin_id: &str) -> TestRes<SimHost> {
    let mut host = SimHost::new(seed);
    host.attach_game_data(shared_gd()?);
    let reply = post_cmd(
        &mut host,
        Command::NewGame {
            seed: U64Str::from_u64(seed),
            name: "EraTester".to_owned(),
            origin_id: origin_id.to_owned(),
            root_id: "balanced".to_owned(),
            observer_start,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some(if observer_start {
                "observer".to_owned()
            } else {
                "one_life".to_owned()
            }),
            birth_mode: Some("thien_dinh".to_owned()),
            tribulation_enabled: Some(true),
            gender: Some("m".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    assert!(
        matches!(reply, Reply::WorldSummary(_)),
        "new_game: {reply:?}"
    );
    Ok(host)
}

fn pick_living_npcs(host: &SimHost, n: usize) -> Vec<PersonId> {
    let me = host.db().ledger.player_id();
    host.db()
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            Some(pid) != me
                && host
                    .db()
                    .people
                    .get(pid)
                    .is_some_and(|p| p.alive && !p.is_beast && !p.is_player)
        })
        .take(n)
        .collect()
}

fn push_event(
    host: &mut SimHost,
    year: i64,
    season: i64,
    et: &str,
    people: Vec<&str>,
    data: Option<Value>,
    text: &str,
) -> TestRes<u32> {
    let raw = host.db_mut().alloc_id("events");
    let eid = EventId::from_u32(raw).ok_or("alloc event id")?;
    host.db_mut().upsert_event(
        eid,
        EventRecord {
            id: eid.to_string(),
            year,
            season,
            event_type: Some(et.to_owned()),
            kind: Some(et.to_owned()),
            text: text.to_owned(),
            people: people
                .into_iter()
                .map(|s| Value::String(s.to_owned()))
                .collect(),
            data,
            news: Some(true),
            ..EventRecord::default()
        },
    );
    Ok(raw)
}

fn assert_err_code(reply: Reply, expected: &str, ctx: &str) -> TestRes {
    match reply {
        Reply::Error { error } => {
            assert_eq!(
                error.code, expected,
                "{ctx}: expected '{expected}', got '{}' ({})",
                error.code, error.message
            );
            Ok(())
        }
        other => Err(format!("{ctx}: expected error '{expected}', got {other:?}").into()),
    }
}

/// `T-080` (Part 1): Per-speed real-time pause spacing metadata, active-story follow-up cooldown
/// bypass, and reliable 2-star VIP pausing vs 1-star silent tracking.
#[test]
fn t080_per_speed_pacing_followup_bypass_and_vip_reliability() -> TestRes {
    let mut host = new_host(5080, true, "tan_tu")?;
    let dash1 = query_obs_dashboard(&mut host, "en")?;
    let pacing = dash1.pause_pacing.ok_or("missing pause_pacing metadata")?;
    assert_eq!(pacing.active_speed, "1x");
    assert_eq!(pacing.active_min_gap_ms, 6_000);
    assert_eq!(pacing.followup_bypass_window_seasons, 8);
    assert_eq!(pacing.vip_star_threshold, 2);
    assert_eq!(pacing.run_until_cap_options, vec![40, 120, 400]);
    assert_eq!(pacing.active_run_until_cap, 40);
    assert_eq!(pacing.speed_spacing.len(), 3);
    assert_eq!(
        pacing
            .speed_spacing
            .iter()
            .map(|s| (s.speed.as_str(), s.min_pause_gap_ms))
            .collect::<Vec<_>>(),
        vec![("1x", 6_000), ("4x", 8_000), ("10x", 10_000)]
    );

    // Updating speed to 10x updates active_min_gap_ms without altering sim_hash (ADR-0007).
    let pre_hash = host.state_hash();
    let mut fe = match query_view(&mut host, ViewReq::FrontendState, "en")? {
        Reply::FrontendState { frontend } => frontend,
        other => return Err(format!("expected FrontendState, got {other:?}").into()),
    };
    fe.observer_last_run_speed = "10x".to_owned();
    assert!(matches!(
        post_cmd(&mut host, Command::UpdateFrontend { frontend: fe })?,
        Reply::FrontendState { .. }
    ));
    assert_eq!(
        host.state_hash(),
        pre_hash,
        "UpdateFrontend speed change must keep sim_hash invariant"
    );
    let dash10 = query_obs_dashboard(&mut host, "en")?;
    let p10 = dash10.pause_pacing.ok_or("missing pause_pacing @ 10x")?;
    assert_eq!(p10.active_speed, "10x");
    assert_eq!(p10.active_min_gap_ms, 10_000);

    // Watch 3 NPCs (small tier: global gap = 12, death gap = 10); set A=2★, B=1★, C=2★.
    let npcs = pick_living_npcs(&host, 4);
    let (a, b, c) = (npcs[0], npcs[1], npcs[2]);
    let (a_s, b_s, c_s) = (a.to_string(), b.to_string(), c.to_string());
    for pid_s in [&a_s, &b_s, &c_s] {
        assert!(matches!(
            post_cmd(
                &mut host,
                Command::ObserverWatch {
                    watch_kind: "person".to_owned(),
                    target_id: pid_s.clone(),
                    watched: true,
                }
            )?,
            Reply::ActionAck { .. }
        ));
    }
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "set_watch_star".to_owned(),
                target_id: Some(b_s.clone()),
                aux_id: Some("1".to_owned()),
                flag: None,
                use_treasury_copay: false,
            }
        )?,
        Reply::ActionAck { .. }
    ));

    // Record a recent pause 2 seasons ago on entity C so story pacing is inside its 12-season gap.
    let y = i64::from(host.year());
    let s = i64::from(host.season());
    let cur_abs = y * 4 + s;
    {
        let obs = host
            .db_mut()
            .world
            .w_observer_state
            .get_or_insert_with(OrdMap::new);
        obs.insert("last_auto_pause_season".to_owned(), json!(cur_abs - 2));
        obs.insert(
            "last_auto_pause_entity_id".to_owned(),
            Value::String(c_s.clone()),
        );
    }

    // Kill 2★ VIP A and 1★ silent-tracked B; emit follow-up breakthrough on active-story entity C
    // AND an unrelated world great_power_shift inside the 12-season cooldown window.
    let _ = host.db_mut().set_person_alive(a, false);
    let _ = host.db_mut().set_person_alive(b, false);
    let prev_max = host.db().events.next_id();
    push_event(
        &mut host,
        y,
        s,
        "tick_death",
        vec![&a_s],
        Some(json!({"victim_id": a_s})),
        "2-star VIP fell",
    )?;
    push_event(
        &mut host,
        y,
        s,
        "tick_death",
        vec![&b_s],
        Some(json!({"victim_id": b_s})),
        "1-star silent tracked fell",
    )?;
    push_event(
        &mut host,
        y,
        s,
        "tick_breakthrough",
        vec![&c_s],
        Some(json!({"person_id": c_s, "to_realm": 2})),
        "Active-story follow-up breakthrough",
    )?;
    push_event(
        &mut host,
        y,
        s,
        "great_power_shift",
        vec![],
        Some(json!({"sect_id": "s1"})),
        "Unrelated great power shift inside cooldown",
    )?;

    let ap = sim_state::AutoPauseState::default();
    let pauses =
        sim_session::lifecycle::evaluate_observer_auto_pause_readonly(host.db(), &ap, prev_max);
    // 2★ VIP death MUST pause reliably.
    let vip_death = pauses
        .iter()
        .find(|e| e.trigger_key == "watched_npc_death" && e.entity_id.as_deref() == Some(&a_s))
        .ok_or("2-star VIP death must reliably pause")?;
    assert_eq!(vip_death.vip_priority, Some(true));
    // 1★ silent-tracked death MUST NOT pause.
    assert!(
        pauses.iter().all(|e| e.entity_id.as_deref() != Some(&b_s)),
        "1-star silent tracked NPC must not auto-pause"
    );
    // Follow-up breakthrough on active-story entity C MUST bypass cooldown.
    let followup = pauses
        .iter()
        .find(|e| {
            e.trigger_key == "watched_npc_realm_breakthrough"
                && e.entity_id.as_deref() == Some(&c_s)
        })
        .ok_or("active-story follow-up on C must bypass cooldown")?;
    assert_eq!(followup.followup_bypass, Some(true));
    // Unrelated great_power_shift inside cooldown window MUST stay suppressed.
    assert!(
        pauses.iter().all(|e| e.trigger_key != "great_power_shift"),
        "unrelated world trigger within story cooldown must stay suppressed"
    );
    Ok(())
}

/// `T-080` (Part 2): Ranks top 3–5 headline dramas out of 75+ active arcs deterministically.
#[test]
fn t080_top5_headline_dramas_from_75_active_arcs() -> TestRes {
    let mut host = new_host(5081, true, "tan_tu")?;
    let npcs = pick_living_npcs(&host, 6);
    let watched_lead = npcs[0].to_string();
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::ObserverWatch {
                watch_kind: "person".to_owned(),
                target_id: watched_lead.clone(),
                watched: true,
            }
        )?,
        Reply::ActionAck { .. }
    ));

    // Seed 75 active arcs with varied stage, climax, divine, and watched signals.
    let mut raw_arcs = Vec::with_capacity(75);
    for i in 0..75_u32 {
        let is_featured = i < 5;
        let lead_a = if i == 0 {
            watched_lead.clone()
        } else {
            npcs[(i as usize % (npcs.len() - 1)) + 1].to_string()
        };
        let stage = if is_featured { 3 } else { 1 };
        let family = if is_featured {
            "blood_vendetta"
        } else {
            "prodigy_rivalry"
        };
        raw_arcs.push(json!({
            "arc_id": format!("arc_test_{i:03}"),
            "family": family,
            "stage": stage,
            "state": if is_featured { "CLIMAX" } else { "ACTIVE" },
            "climax_imminent": is_featured,
            "divine": i == 1,
            "roles": { "lead_a": lead_a },
        }));
    }
    let mut w_arcs = OrdMap::new();
    w_arcs.insert("active".to_owned(), Value::Array(raw_arcs));
    host.db_mut().world.w_npc_arcs = Some(w_arcs);

    let dash = query_obs_dashboard(&mut host, "en")?;
    assert_eq!(dash.active_drama_count, 75);
    assert_eq!(dash.arcs.len(), 75);
    let headlines = dash
        .headline_dramas
        .as_ref()
        .ok_or("missing headline_dramas")?;
    assert_eq!(headlines.len(), 5, "must select top 5 headline dramas");
    assert_eq!(
        headlines[0].id, "arc_test_000",
        "watched-lead climax arc must rank #1"
    );
    for (idx, h) in headlines.iter().enumerate() {
        assert_eq!(h.headline_rank, Some((idx + 1) as u8));
        assert_eq!(h.is_headline, Some(true));
        assert!(h.drama_score.unwrap_or(0) > 0);
        if idx > 0 {
            assert!(
                headlines[idx - 1].drama_score >= h.drama_score,
                "headline dramas must be sorted descending by drama_score"
            );
        }
    }
    let non_headlines = dash
        .arcs
        .iter()
        .filter(|a| a.is_headline == Some(false))
        .count();
    assert_eq!(non_headlines, 70);
    assert!(
        dash.arcs
            .iter()
            .skip(5)
            .all(|a| a.headline_rank.is_none() && a.is_headline == Some(false))
    );
    Ok(())
}

/// `T-080` (Part 3): Selectable `40 / 120 / 400` season Run Until caps scoped to watched / top
/// dramas, plus safety-cap firing & automatic disarming.
#[test]
fn t080_run_until_selectable_caps_and_drama_scoping() -> TestRes {
    let mut host = new_host(5082, true, "tan_tu")?;

    // Invalid cap is refused explicitly.
    assert_err_code(
        post_cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "set_run_until_cap".to_owned(),
                target_id: None,
                aux_id: Some("99".to_owned()),
                flag: None,
                use_treasury_copay: false,
            },
        )?,
        "invalid_run_until_cap",
        "reject cap=99",
    )?;

    // All three canonical selectable caps (`40`, `120`, `400`) are accepted cleanly.
    for cap in [40_u32, 120, 400] {
        let rep = post_cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "set_run_until".to_owned(),
                target_id: Some("next_arc_climax".to_owned()),
                aux_id: Some(format!("{cap}:watched_and_top")),
                flag: Some(true),
                use_treasury_copay: false,
            },
        )?;
        assert!(matches!(rep, Reply::ActionAck { .. }), "cap {cap}: {rep:?}");
        let dash = query_obs_dashboard(&mut host, "en")?;
        let ru = dash.run_until.ok_or("missing run_until state")?;
        assert!(ru.active);
        assert_eq!(ru.cap_seasons, cap);
        assert_eq!(ru.scope, "watched_and_top");
        assert_eq!(ru.predicate.as_deref(), Some("next_arc_climax"));
    }

    // Seed 10 arcs so `arc_top` is #1 headline and `arc_low_9` is outside top 5.
    let npcs = pick_living_npcs(&host, 2);
    let mut raw_arcs = vec![json!({
        "arc_id": "arc_top",
        "family": "blood_vendetta",
        "stage": 4,
        "state": "CLIMAX",
        "climax_imminent": true,
        "divine": true,
        "roles": { "lead_a": npcs[0].to_string() },
    })];
    for i in 1..10_u32 {
        raw_arcs.push(json!({
            "arc_id": format!("arc_low_{i}"),
            "family": "prodigy_rivalry",
            "stage": 1,
            "state": "ACTIVE",
            "climax_imminent": false,
            "roles": { "lead_a": npcs[1].to_string() },
        }));
    }
    let mut w_arcs = OrdMap::new();
    w_arcs.insert("active".to_owned(), Value::Array(raw_arcs));
    host.db_mut().world.w_npc_arcs = Some(w_arcs);

    // Scope `watched_and_top` ignores `arc_low_9` climax but triggers on `arc_top` climax!
    let y = i64::from(host.year());
    let s = i64::from(host.season());
    let ap = sim_state::AutoPauseState::default();
    let prev1 = host.db().events.next_id();
    push_event(
        &mut host,
        y,
        s,
        "arc_climax",
        vec![],
        Some(json!({"arc_id": "arc_low_9"})),
        "Low-ranked arc climax",
    )?;
    let p_low =
        sim_session::lifecycle::evaluate_observer_auto_pause_readonly(host.db(), &ap, prev1);
    assert!(
        p_low
            .iter()
            .all(|e| e.trigger_key != "run_until_target_reached"),
        "non-headline unwatched arc must not trigger watched_and_top Run Until"
    );

    let prev2 = host.db().events.next_id();
    push_event(
        &mut host,
        y,
        s,
        "arc_climax",
        vec![],
        Some(json!({"arc_id": "arc_top"})),
        "Top headline arc climax",
    )?;
    let p_top =
        sim_session::lifecycle::evaluate_observer_auto_pause_readonly(host.db(), &ap, prev2);
    let ru_ev = p_top
        .iter()
        .find(|e| e.trigger_key == "run_until_target_reached")
        .ok_or("top headline arc must trigger watched_and_top Run Until")?;
    assert!(
        ru_ev
            .run_until_reason
            .as_deref()
            .is_some_and(|r| r.contains("arc_top")),
        "unexpected run_until_reason: {:?}",
        ru_ev.run_until_reason
    );

    // Safety cap test: arm `cap=120`, backdate `start_abs_season` by 120 seasons, step 1 season,
    // verify `run_until_target_reached` fires with `120-season safety cap` and auto-disarms.
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "set_run_until".to_owned(),
                target_id: Some("year_n:9999".to_owned()),
                aux_id: Some("120:watched_only".to_owned()),
                flag: Some(true),
                use_treasury_copay: false,
            }
        )?,
        Reply::ActionAck { .. }
    ));
    let cur_abs = i64::from(host.year()) * 4 + i64::from(host.season());
    if let Some(obs) = host.db_mut().world.w_observer_state.as_mut()
        && let Some(Value::Object(ru)) = obs.get_mut("run_until")
    {
        ru.insert("start_abs_season".to_owned(), json!(cur_abs - 120));
    }
    let step_rep = post_cmd(
        &mut host,
        Command::PassSeason {
            observer_only: true,
        },
    )?;
    match step_rep {
        Reply::SeasonReport {
            observer_pause_events,
            ..
        } => {
            let cap_ev = observer_pause_events
                .iter()
                .find(|e| e.trigger_key == "run_until_target_reached")
                .ok_or("expected Run Until safety cap pause event")?;
            assert!(
                cap_ev
                    .run_until_reason
                    .as_deref()
                    .is_some_and(|r| r.contains("120-season safety cap")),
                "unexpected cap reason: {:?}",
                cap_ev.run_until_reason
            );
        }
        other => return Err(format!("expected SeasonReport, got {other:?}").into()),
    }
    let dash_after = query_obs_dashboard(&mut host, "en")?;
    assert!(
        !dash_after.run_until.ok_or("missing run_until")?.active,
        "Run Until must auto-disarm after firing"
    );
    Ok(())
}

/// `T-080` (Part 4): Watchlist auto-refill replacement explanations with heir/rival suggestions on
/// death AND God Mode / Story Seed automatic 2-star actor pinning (with clean checkpoint rollback).
#[test]
fn t080_watchlist_auto_refill_and_god_mode_auto_pin() -> TestRes {
    let mut host = new_host(5083, true, "tan_tu")?;
    let npcs = pick_living_npcs(&host, 5);
    let (watched_pid, heir_pid, rival_pid, decree_pid) = (npcs[0], npcs[1], npcs[2], npcs[3]);
    let (w_s, h_s, r_s, d_s) = (
        watched_pid.to_string(),
        heir_pid.to_string(),
        rival_pid.to_string(),
        decree_pid.to_string(),
    );

    // Wire heir + feud rival onto watched_pid.
    if let Some(hp) = host.db_mut().people.get_mut(heir_pid) {
        hp.parent_id = Some(w_s.clone());
    }
    let abs_s = i64::from(host.year()) * 4 + i64::from(host.season());
    sim_world::ties::ties_ops::set_feud_at(
        host.db_mut(),
        watched_pid,
        rival_pid,
        false,
        0,
        serde_json::json!("blood_feud"),
        abs_s,
    );
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::ObserverWatch {
                watch_kind: "person".to_owned(),
                target_id: w_s.clone(),
                watched: true,
            }
        )?,
        Reply::ActionAck { .. }
    ));

    // Kill watched_pid and tick 1 Observer season to trigger auto-refill.
    let yr = i64::from(host.year());
    let _ = host.db_mut().set_person_alive(watched_pid, false);
    if let Some(wp) = host.db_mut().people.get_mut(watched_pid) {
        wp.death_year = Some(yr);
        wp.death_cause = Some("fallen_in_battle".to_owned());
    }
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::PassSeason {
                observer_only: true
            }
        )?,
        Reply::SeasonReport { .. }
    ));

    let dash = query_obs_dashboard(&mut host, "en")?;
    let refills = dash
        .watchlist_refill_suggestions
        .as_ref()
        .ok_or("missing watchlist_refill_suggestions")?;
    let notice = refills
        .iter()
        .find(|n| n.fallen_person_id == w_s)
        .ok_or("missing refill notice for fallen watched cultivator")?;
    assert!(notice.auto_applied, "heir replacement should auto-apply");
    assert_eq!(notice.replacement_id.as_deref(), Some(h_s.as_str()));
    assert_eq!(notice.replacement_kind.as_deref(), Some("heir"));
    assert!(
        !notice.explanation.is_empty(),
        "refill explanation must be populated"
    );
    assert!(
        notice
            .suggestions
            .iter()
            .any(|c| c.person_id == h_s && c.relation_kind == "heir"),
        "suggestions must include heir"
    );
    assert!(
        notice
            .suggestions
            .iter()
            .any(|c| c.person_id == r_s && c.relation_kind == "rival"),
        "suggestions must include rival"
    );
    // Auto-refilled heir must be watched at 2★ priority.
    let watched_heir = dash
        .watched
        .iter()
        .find(|w| w.target_id == h_s)
        .ok_or("auto-refilled heir missing from watched list")?;
    assert_eq!(watched_heir.star_level, Some(2));

    // God Mode decree & Story Seed auto-pin their target actors cleanly at 2★ priority.
    assert!(matches!(
        post_cmd(&mut host, Command::EnableSandboxMode)?,
        Reply::ActionAck { .. }
    ));
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::GodModeOp {
                op: "grant_stones".to_owned(),
                target_id: Some(d_s.clone()),
                secondary_id: None,
                amount: Some(1_000.0),
                text: None,
                flag: None,
                params: None,
            }
        )?,
        Reply::ActionAck { .. }
    ));
    let dash_decree = query_obs_dashboard(&mut host, "en")?;
    let pinned_decree = dash_decree
        .watched
        .iter()
        .find(|w| w.target_id == d_s)
        .ok_or("GodModeOp target must be auto-pinned")?;
    assert_eq!(pinned_decree.star_level, Some(2));

    // Rolling back the Divine Checkpoint must also roll back the auto-pin cleanly!
    assert!(matches!(
        post_cmd(&mut host, Command::RollbackDivineCheckpoint)?,
        Reply::ActionAck { .. }
    ));
    let dash_rb = query_obs_dashboard(&mut host, "en")?;
    assert!(
        dash_rb.watched.iter().all(|w| w.target_id != d_s),
        "RollbackDivineCheckpoint must revert decree auto-pin"
    );

    // Story Seed `anoint_underdog` auto-pins the anointed actor at 2★ priority.
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::RunStorySeed {
                seed_id: "anoint_underdog".to_owned(),
                target_id: Some(d_s.clone()),
            }
        )?,
        Reply::ActionAck { .. }
    ));
    let dash_seed = query_obs_dashboard(&mut host, "en")?;
    let pinned_seed = dash_seed
        .watched
        .iter()
        .find(|w| w.target_id == d_s)
        .ok_or("RunStorySeed target must be auto-pinned")?;
    assert_eq!(pinned_seed.star_level, Some(2));
    Ok(())
}

/// `T-100`: Clean read-only evolved Observer world allows `Command::BirthIntoEvolvedEra` to spawn
/// a fresh Fated QR1 mortal with full Achievements, Codex, and Karma eligibility; tainted/edited
/// worlds are rejected with explicit error codes.
#[test]
fn t100_birth_into_evolved_era_clean_and_tainted_gates() -> TestRes {
    let mut clean_host = new_host(5100, true, "tan_tu")?;
    // Advance 8 seasons (2 years) cleanly in read-only Observer mode.
    for _ in 0..8 {
        assert!(matches!(
            post_cmd(
                &mut clean_host,
                Command::PassSeason {
                    observer_only: true
                }
            )?,
            Reply::SeasonReport { .. }
        ));
    }
    let evolved_year = clean_host.year();
    assert!(
        evolved_year >= 1202,
        "world should have evolved past Y1200, got Y{evolved_year}"
    );

    // Verify dashboard reports clean eligibility.
    let dash = query_obs_dashboard(&mut clean_host, "en")?;
    assert_eq!(dash.can_birth_into_era, Some(true));
    assert_eq!(dash.birth_into_era_reason, None);

    // Variant A: Sandbox-tainted world is rejected with `sandbox_tainted`.
    let mut sandbox_host = clean_host.clone();
    assert!(matches!(
        post_cmd(&mut sandbox_host, Command::EnableSandboxMode)?,
        Reply::ActionAck { .. }
    ));
    let dash_sb = query_obs_dashboard(&mut sandbox_host, "en")?;
    assert_eq!(dash_sb.can_birth_into_era, Some(false));
    assert_eq!(
        dash_sb.birth_into_era_reason.as_deref(),
        Some("sandbox_tainted")
    );
    assert_err_code(
        post_cmd(
            &mut sandbox_host,
            Command::BirthIntoEvolvedEra {
                name: "BlockedSandbox".to_owned(),
                origin_id: "tan_tu".to_owned(),
                root_id: None,
                playthrough_mode: Some("one_life".to_owned()),
                gender: Some("m".to_owned()),
                fighter_preset: None,
                portrait_key: None,
                tribulation_enabled: Some(true),
            },
        )?,
        "sandbox_tainted",
        "reject sandbox-tainted Observer world",
    )?;

    // Variant B: Cheated world is rejected with `world_tainted`.
    let mut cheated_host = clean_host.clone();
    cheated_host.session_mut().cheated = true;
    assert_err_code(
        post_cmd(
            &mut cheated_host,
            Command::BirthIntoEvolvedEra {
                name: "BlockedCheated".to_owned(),
                origin_id: "tan_tu".to_owned(),
                root_id: None,
                playthrough_mode: Some("one_life".to_owned()),
                gender: None,
                fighter_preset: None,
                portrait_key: None,
                tribulation_enabled: None,
            },
        )?,
        "world_tainted",
        "reject cheated Observer world",
    )?;

    // Variant C: Decree-edited world (without sandbox flag) is rejected with `decree_tainted`.
    let mut decree_host = clean_host.clone();
    decree_host
        .db_mut()
        .world
        .w_observer_state
        .get_or_insert_with(OrdMap::new)
        .insert("decree_count".to_owned(), json!(1));
    assert_err_code(
        post_cmd(
            &mut decree_host,
            Command::BirthIntoEvolvedEra {
                name: "BlockedDecree".to_owned(),
                origin_id: "tan_tu".to_owned(),
                root_id: None,
                playthrough_mode: Some("one_life".to_owned()),
                gender: None,
                fighter_preset: None,
                portrait_key: None,
                tribulation_enabled: None,
            },
        )?,
        "decree_tainted",
        "reject decree-tainted Observer world",
    )?;

    // Variant D: Refuses invalid playthrough_mode (`"sandbox"`).
    assert_err_code(
        post_cmd(
            &mut clean_host,
            Command::BirthIntoEvolvedEra {
                name: "BadMode".to_owned(),
                origin_id: "tan_tu".to_owned(),
                root_id: None,
                playthrough_mode: Some("sandbox".to_owned()),
                gender: None,
                fighter_preset: None,
                portrait_key: None,
                tribulation_enabled: None,
            },
        )?,
        "invalid_playthrough_mode",
        "reject sandbox mode in BirthIntoEvolvedEra",
    )?;

    // Seed pre-existing Karma & account Codex knowledge on the clean world before birthing.
    clean_host.session_mut().karma = 7;
    clean_host
        .session_mut()
        .knowledge
        .insert("recipes".to_owned(), json!({"pill_t0_basic": "known"}));

    // Clean read-only Observer world births a fresh Fated QR1 mortal!
    let rep = post_cmd(
        &mut clean_host,
        Command::BirthIntoEvolvedEra {
            name: "Lâm Hậu Thế".to_owned(),
            origin_id: "tong_mon".to_owned(),
            root_id: Some("balanced".to_owned()),
            playthrough_mode: Some("one_life".to_owned()),
            gender: Some("f".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            tribulation_enabled: Some(true),
        },
    )?;
    assert!(matches!(rep, Reply::ActionAck { .. }), "birth: {rep:?}");
    assert_eq!(
        clean_host.year(),
        evolved_year,
        "world year must stay in the evolved era"
    );
    assert_eq!(clean_host.session().karma, 7, "Karma must be preserved");
    assert!(!clean_host.session().cheated);
    assert_eq!(clean_host.session().playthrough_mode, "one_life");
    assert_eq!(clean_host.session().playthrough_status, "active");

    let pid = clean_host
        .db()
        .ledger
        .player_id()
        .ok_or("missing bound player_id")?;
    let p = clean_host.db().people.get(pid).ok_or("missing person")?;
    assert!(p.alive && p.is_player);
    assert_eq!(p.name, "Lâm Hậu Thế");
    assert_eq!(p.realm_index, 0, "must spawn at QR1 (realm 0)");
    assert_eq!(p.stage, 0);
    assert_eq!(p.level, 1);
    assert_eq!(p.birth_mode.as_deref(), Some("thien_dinh"));
    assert!(
        clean_host.db().ledger_gap().abs() < 1e-5,
        "Formula H ledger gap must stay 0 (got {})",
        clean_host.db().ledger_gap()
    );

    // Full Achievements & Codex eligibility MUST be preserved!
    match query_view(&mut clean_host, ViewReq::CodexState, "en")? {
        Reply::CodexState(codex) => {
            let elig = codex.eligibility.ok_or("missing codex eligibility")?;
            assert!(
                elig.can_earn_normal,
                "can_earn_normal must be true; reasons={:?}",
                elig.reasons
            );
            assert!(
                elig.can_earn_one_life,
                "can_earn_one_life must be true; reasons={:?}",
                elig.reasons
            );
            assert!(
                elig.can_earn_tribulation,
                "can_earn_tribulation must be true; reasons={:?}",
                elig.reasons
            );
            assert!(!elig.cheated);
            assert_eq!(elig.birth_mode, "thien_dinh");
        }
        other => return Err(format!("expected CodexState, got {other:?}").into()),
    }
    assert!(
        sim_session::codex_discovery::can_write_codex(clean_host.session(), clean_host.db()),
        "born mortal must have live Codex writing enabled"
    );

    // Already-embodied player cannot birth again without detaching.
    assert_err_code(
        post_cmd(
            &mut clean_host,
            Command::BirthIntoEvolvedEra {
                name: "SecondTry".to_owned(),
                origin_id: "tan_tu".to_owned(),
                root_id: None,
                playthrough_mode: None,
                gender: None,
                fighter_preset: None,
                portrait_key: None,
                tribulation_enabled: None,
            },
        )?,
        "already_embodied",
        "reject BirthIntoEvolvedEra while embodied",
    )?;
    Ok(())
}

/// `T-102`: Post-death Observer detach auto-pins living children, disciples, Dao Companion,
/// sworn kin, former sect, and known killer with 2-star priority and returns a structured
/// summary toast in the detach `ActionAck`.
#[test]
fn t102_post_death_detach_auto_seeds_watchlist_2star_and_summary() -> TestRes {
    let mut host = new_host(5102, false, "tong_mon")?;
    let player_pid = host.db().ledger.player_id().ok_or("missing player")?;
    let player_s = player_pid.to_string();
    let former_sect_id: SectId = host
        .db()
        .people
        .get(player_pid)
        .and_then(|p| p.parsed_sect_id())
        .or_else(|| host.db().sects.iter().next().map(|(sid, _)| sid))
        .ok_or("missing sect")?;
    let former_sect_s = former_sect_id.to_string();
    if let Some(p) = host.db_mut().people.get_mut(player_pid) {
        p.sect_id = Some(former_sect_s.clone());
    }

    let npcs = pick_living_npcs(&host, 5);
    assert_eq!(npcs.len(), 5);
    let (child, disciple, dao_lu, sworn_kin, killer) =
        (npcs[0], npcs[1], npcs[2], npcs[3], npcs[4]);
    let abs_s = i64::from(host.year()) * 4 + i64::from(host.season());

    // Wire all 5 living relationship categories onto the player before death.
    if let Some(c) = host.db_mut().people.get_mut(child) {
        c.parent_id = Some(player_s.clone());
    }
    if let Some(d) = host.db_mut().people.get_mut(disciple) {
        d.master_id = Some(player_s.clone());
    }
    if let Some(sp) = host.db_mut().people.get_mut(dao_lu) {
        sp.spouse_id = Some(player_s.clone());
    }
    let death_yr = i64::from(host.year());
    if let Some(pl) = host.db_mut().people.get_mut(player_pid) {
        pl.spouse_id = Some(dao_lu.to_string());
        pl.extras.insert(
            "last_death_killer".to_owned(),
            Value::String(killer.to_string()),
        );
        pl.death_year = Some(death_yr);
        pl.death_cause = Some("slain_in_duel".to_owned());
    }
    let _ = add_pinned(host.db_mut(), player_pid, dao_lu, "dao_lu", abs_s);
    let _ = add_pinned(host.db_mut(), player_pid, sworn_kin, "ket_nghia", abs_s);
    host.session_mut()
        .last_death
        .insert("killer".to_owned(), Value::String(killer.to_string()));
    let _ = host.db_mut().set_person_alive(player_pid, false);
    host.session_mut().life_over = true;

    let detach_rep = post_cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    let ack_msg = match detach_rep {
        Reply::ActionAck {
            action, message, ..
        } => {
            assert_eq!(action, "set_observer_mode");
            message
        }
        other => return Err(format!("expected ActionAck on detach, got {other:?}").into()),
    };
    assert!(
        ack_msg.contains("Auto-pinned") && ack_msg.contains("2★"),
        "detach ActionAck must carry structured 2-star auto-pin summary toast, got: {ack_msg}"
    );
    assert!(
        ack_msg.contains("killer")
            && ack_msg.contains("Dao Companion")
            && ack_msg.contains("child")
            && ack_msg.contains("disciple")
            && ack_msg.contains("sworn kin")
            && ack_msg.contains("former sect"),
        "summary toast must cover all seeded categories, got: {ack_msg}"
    );

    let dash = query_obs_dashboard(&mut host, "en")?;
    assert!(dash.observer_mode);
    for (label, target_id) in [
        ("killer", killer.to_string()),
        ("dao_lu", dao_lu.to_string()),
        ("child", child.to_string()),
        ("disciple", disciple.to_string()),
        ("sworn_kin", sworn_kin.to_string()),
        ("former_sect", former_sect_s),
    ] {
        let entry = dash
            .watched
            .iter()
            .find(|w| w.target_id == target_id)
            .ok_or_else(|| format!("missing auto-seeded {label} ({target_id}) in watched"))?;
        assert_eq!(
            entry.star_level,
            Some(2),
            "auto-seeded {label} ({target_id}) must have 2-star priority"
        );
    }
    assert!(
        dash.memorials
            .iter()
            .any(|m| m.id == player_s && m.star_level == 2),
        "deceased player must be archived in memorials with 2-star priority"
    );
    assert!(
        host.db().ledger_gap().abs() < 1e-5,
        "Formula H ledger gap must stay 0 after post-death detach"
    );
    Ok(())
}

// ============================================================================
// Wave 5A Interrogate R7 — Mandatory 1:1 Non-Tautological P0/P1 Regressions
// ============================================================================

fn post_cmd_locale(host: &mut SimHost, command: Command, locale: &str) -> TestRes<Reply> {
    let bytes = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some(locale.to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&bytes))?)
}

#[test]
fn t080_t102_p0_1_observer_sim_hash_invariance_and_locale_purity() -> TestRes {
    // (a) Run Until & refill-dismissal UI ops must be 100% hash-pure on twin Observer worlds.
    let mut a = new_host(7101, true, "tan_tu")?;
    let mut b = new_host(7101, true, "tan_tu")?;
    assert_eq!(a.sim_hash(), b.sim_hash());

    for (op, target_id, aux_id, flag) in [
        (
            "set_run_until",
            Some("next_watched_event"),
            Some("120:watched_and_top"),
            Some(true),
        ),
        ("set_run_until_cap", None, Some("400"), None),
        ("clear_run_until", None, None, None),
        ("dismiss_watchlist_refill", Some("p999999"), None, None),
    ] {
        let rep = post_cmd(
            &mut b,
            Command::WorldMiscOp {
                op: op.to_owned(),
                target_id: target_id.map(str::to_owned),
                aux_id: aux_id.map(str::to_owned),
                flag,
                use_treasury_copay: false,
            },
        )?;
        assert!(matches!(rep, Reply::ActionAck { .. }), "{op}: {rep:?}");
        assert_eq!(
            b.sim_hash(),
            a.sim_hash(),
            "ADR-0017: '{op}' must not perturb sim_hash"
        );
    }

    // (b) Watched-NPC death + auto_refill_fallen_watched_tick on off-stride season must stay hash-pure.
    let _ = a.step_with_observer(true, "cultivate", None);
    let _ = b.step_with_observer(true, "cultivate", None);
    assert_eq!(a.sim_hash(), b.sim_hash());
    let npcs = pick_living_npcs(&a, 2);
    assert_eq!(npcs.len(), 2);
    let (w, h) = (npcs[0], npcs[1]);
    let (w_s, h_s) = (w.to_string(), h.to_string());
    assert!(matches!(
        post_cmd(
            &mut b,
            Command::ObserverWatch {
                watch_kind: "person".to_owned(),
                target_id: w_s.clone(),
                watched: true,
            }
        )?,
        Reply::ActionAck { .. }
    ));
    for host in [&mut a, &mut b] {
        if let Some(hp) = host.db_mut().people.get_mut(h) {
            hp.parent_id = Some(w_s.clone());
        }
        let yr = i64::from(host.year());
        if let Some(wp) = host.db_mut().people.get_mut(w) {
            wp.death_year = Some(yr);
            wp.death_cause = Some("slain".to_owned());
        }
        let _ = host.db_mut().set_person_alive(w, false);
    }
    let _ = a.step_with_observer(true, "cultivate", None);
    let _ = b.step_with_observer(true, "cultivate", None);
    let dash_b = query_obs_dashboard(&mut b, "en")?;
    assert!(
        dash_b.watched.iter().any(|x| x.target_id == h_s),
        "b must have auto-refilled living heir {h_s}"
    );
    assert_eq!(
        b.sim_hash(),
        a.sim_hash(),
        "ADR-0017: watched-death auto-refill notices must not perturb sim_hash"
    );

    // (c) Post-death detach under EN / VI / ZH must produce identical sim_hash (ADR-0007).
    let setup_dead_mortal = |seed: u64| -> TestRes<SimHost> {
        let mut h = new_host(seed, false, "tong_mon")?;
        let pid = h.db().ledger.player_id().ok_or("missing player")?;
        let pid_s = pid.to_string();
        let others = pick_living_npcs(&h, 2);
        let (child, killer) = (others[0], others[1]);
        if let Some(c) = h.db_mut().people.get_mut(child) {
            c.parent_id = Some(pid_s);
        }
        let yr = i64::from(h.year());
        if let Some(pl) = h.db_mut().people.get_mut(pid) {
            pl.death_year = Some(yr);
            pl.death_cause = Some("slain".to_owned());
            pl.extras.insert(
                "last_death_killer".to_owned(),
                Value::String(killer.to_string()),
            );
        }
        h.session_mut()
            .last_death
            .insert("killer".to_owned(), Value::String(killer.to_string()));
        let _ = h.db_mut().set_person_alive(pid, false);
        h.session_mut().life_over = true;
        Ok(h)
    };

    let mut m_en = setup_dead_mortal(7102)?;
    let mut m_vi = setup_dead_mortal(7102)?;
    let mut m_zh = setup_dead_mortal(7102)?;
    for (host, loc) in [(&mut m_en, "en"), (&mut m_vi, "vi"), (&mut m_zh, "zh_CN")] {
        let rep = post_cmd_locale(
            host,
            Command::SetObserverMode {
                enabled: true,
                detach: true,
            },
            loc,
        )?;
        assert!(matches!(rep, Reply::ActionAck { .. }), "{loc}: {rep:?}");
    }
    assert_eq!(
        m_en.sim_hash(),
        m_vi.sim_hash(),
        "EN vs VI SetObserverMode hash"
    );
    assert_eq!(
        m_en.sim_hash(),
        m_zh.sim_hash(),
        "EN vs ZH SetObserverMode hash"
    );

    // Repeat with EndPlaythrough { retire_peacefully: false } across EN / VI / ZH.
    let mut e_en = setup_dead_mortal(7103)?;
    let mut e_vi = setup_dead_mortal(7103)?;
    let mut e_zh = setup_dead_mortal(7103)?;
    for (host, loc) in [(&mut e_en, "en"), (&mut e_vi, "vi"), (&mut e_zh, "zh_CN")] {
        let sp = sim_api::SettingsPatch {
            locale: Some(loc.to_owned()),
            ..sim_api::SettingsPatch::default()
        };
        let _ = post_cmd(host, Command::UpdateSettings { settings: sp })?;
        let rep = post_cmd_locale(
            host,
            Command::EndPlaythrough {
                retire_peacefully: false,
            },
            loc,
        )?;
        assert!(matches!(rep, Reply::ActionAck { .. }), "{loc}: {rep:?}");
    }
    let sum_en = e_en
        .db()
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("last_post_death_seed")?.get("summary")?.as_str())
        .unwrap_or("")
        .to_owned();
    let sum_vi = e_vi
        .db()
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("last_post_death_seed")?.get("summary")?.as_str())
        .unwrap_or("")
        .to_owned();
    let sum_zh = e_zh
        .db()
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("last_post_death_seed")?.get("summary")?.as_str())
        .unwrap_or("")
        .to_owned();
    assert_ne!(
        sum_en, sum_vi,
        "localized summaries must differ across locales"
    );
    assert_ne!(
        sum_en, sum_zh,
        "localized summaries must differ across locales"
    );
    assert_eq!(
        e_en.sim_hash(),
        e_vi.sim_hash(),
        "EN vs VI EndPlaythrough hash"
    );
    assert_eq!(
        e_en.sim_hash(),
        e_zh.sim_hash(),
        "EN vs ZH EndPlaythrough hash"
    );
    Ok(())
}

#[test]
fn t100_p0_2_birth_into_evolved_era_rejects_prior_lives_custom_birth_rebirth_and_storyteller_taint()
-> TestRes {
    let assert_refused = |host: &mut SimHost, expected_code: &str, label: &str| -> TestRes {
        let dash = query_obs_dashboard(host, "en")?;
        assert_eq!(
            dash.can_birth_into_era,
            Some(false),
            "{label}: dashboard can_birth_into_era must be false"
        );
        assert_eq!(
            dash.birth_into_era_reason.as_deref(),
            Some(expected_code),
            "{label}: dashboard birth_into_era_reason mismatch"
        );
        let rep = post_cmd(
            host,
            Command::BirthIntoEvolvedEra {
                name: "BlockedChild".to_owned(),
                origin_id: "tan_tu".to_owned(),
                root_id: None,
                playthrough_mode: Some("one_life".to_owned()),
                gender: Some("m".to_owned()),
                fighter_preset: None,
                portrait_key: None,
                tribulation_enabled: Some(true),
            },
        )?;
        match rep {
            Reply::Error { error } => assert_eq!(
                error.code, expected_code,
                "{label}: expected error code {expected_code}"
            ),
            other => return Err(format!("{label}: expected Error, got {other:?}").into()),
        }
        Ok(())
    };

    // (1) one_life dead + SetObserverMode { detach: true } -> prior_mortal_life.
    {
        let mut h = new_host(7201, false, "tan_tu")?;
        let pid = h.db().ledger.player_id().ok_or("missing player")?;
        let _ = h.db_mut().set_person_alive(pid, false);
        h.session_mut().life_over = true;
        assert!(matches!(
            post_cmd(
                &mut h,
                Command::SetObserverMode {
                    enabled: true,
                    detach: true,
                }
            )?,
            Reply::ActionAck { .. }
        ));
        assert_refused(&mut h, "prior_mortal_life", "dead one_life detach")?;
    }

    // (2) one_life dead + EndPlaythrough { retire_peacefully: false } -> prior_mortal_life.
    {
        let mut h = new_host(7202, false, "tan_tu")?;
        let pid = h.db().ledger.player_id().ok_or("missing player")?;
        let _ = h.db_mut().set_person_alive(pid, false);
        h.session_mut().life_over = true;
        assert!(matches!(
            post_cmd(
                &mut h,
                Command::EndPlaythrough {
                    retire_peacefully: false,
                }
            )?,
            Reply::ActionAck { .. }
        ));
        assert_refused(&mut h, "prior_mortal_life", "dead one_life EndPlaythrough")?;
    }

    // (3) tu_dinh Custom Birth + living detach -> prior_mortal_life.
    {
        let mut h = SimHost::new(7203);
        h.attach_game_data(shared_gd()?);
        let mut talents = std::collections::BTreeMap::new();
        talents.insert("ngo_tinh".to_owned(), 80.0);
        let rep = post_cmd(
            &mut h,
            Command::NewGame {
                seed: U64Str::from_u64(7203),
                name: "CustomMortal".to_owned(),
                origin_id: "tan_tu".to_owned(),
                root_id: "balanced".to_owned(),
                observer_start: false,
                storyteller_preset: "standard".to_owned(),
                playthrough_mode: Some("one_life".to_owned()),
                birth_mode: Some("tu_dinh".to_owned()),
                tribulation_enabled: Some(true),
                gender: Some("m".to_owned()),
                fighter_preset: None,
                portrait_key: None,
                custom_talents: Some(Box::new(talents)),
                custom_purities: None,
                custom_variants: None,
                starting_sect_id: None,
            },
        )?;
        assert!(matches!(rep, Reply::WorldSummary(_)));
        h.session_mut().pending_perk_offer.clear();
        assert!(matches!(
            post_cmd(
                &mut h,
                Command::SetObserverMode {
                    enabled: true,
                    detach: true,
                }
            )?,
            Reply::ActionAck { .. }
        ));
        assert_refused(&mut h, "prior_mortal_life", "tu_dinh living detach")?;
    }

    // (4) Clean Observer -> 1st BirthIntoEvolvedEra succeeds -> detach -> 2nd refused.
    {
        let mut h = new_host(7204, true, "tan_tu")?;
        let first = post_cmd(
            &mut h,
            Command::BirthIntoEvolvedEra {
                name: "FirstEraChild".to_owned(),
                origin_id: "tan_tu".to_owned(),
                root_id: None,
                playthrough_mode: Some("one_life".to_owned()),
                gender: Some("f".to_owned()),
                fighter_preset: None,
                portrait_key: None,
                tribulation_enabled: Some(true),
            },
        )?;
        assert!(matches!(first, Reply::ActionAck { .. }), "first: {first:?}");
        h.session_mut().pending_perk_offer.clear();
        assert!(matches!(
            post_cmd(
                &mut h,
                Command::SetObserverMode {
                    enabled: true,
                    detach: true,
                }
            )?,
            Reply::ActionAck { .. }
        ));
        assert_refused(&mut h, "prior_mortal_life", "repeated BirthIntoEvolvedEra")?;
    }

    // (5) Observer storyteller overrides + cleared-override anti-laundering -> storyteller_tainted.
    {
        let mut h = new_host(7205, true, "tan_tu")?;
        let mut ov = std::collections::BTreeMap::new();
        ov.insert("breakthrough_mult".to_owned(), "2.0".to_owned());
        assert!(matches!(
            post_cmd(
                &mut h,
                Command::SetStorytellerRules {
                    preset: "standard".to_owned(),
                    overrides: ov,
                }
            )?,
            Reply::ActionAck { .. }
        ));
        assert_refused(
            &mut h,
            "storyteller_tainted",
            "active storyteller overrides",
        )?;
        // Attempt laundering by resetting overrides to empty `{}`.
        assert!(matches!(
            post_cmd(
                &mut h,
                Command::SetStorytellerRules {
                    preset: "standard".to_owned(),
                    overrides: std::collections::BTreeMap::new(),
                }
            )?,
            Reply::ActionAck { .. }
        ));
        assert_refused(
            &mut h,
            "storyteller_tainted",
            "cleared storyteller overrides anti-laundering",
        )?;
    }

    // (6) death_reloaded = true -> world_tainted.
    {
        let mut h = new_host(7206, true, "tan_tu")?;
        h.session_mut().death_reloaded = true;
        assert_refused(&mut h, "world_tainted", "death_reloaded observer")?;
    }
    Ok(())
}

#[test]
fn t102_p0_3_end_playthrough_syncs_w_observer_state_auto_pause_refill_and_save_load() -> TestRes {
    let mut host = new_host(7301, false, "tong_mon")?;
    let player_pid = host.db().ledger.player_id().ok_or("missing player")?;
    let player_s = player_pid.to_string();
    let former_sect_s = host
        .db()
        .people
        .get(player_pid)
        .and_then(|p| p.sect_id.clone())
        .ok_or("tong_mon player should have a sect")?;
    let npcs = pick_living_npcs(&host, 9);
    assert_eq!(npcs.len(), 9);
    let (child, gc, disciple, dao_lu, sworn_kin, killer, ascended_child, ended_sp, divorced_sp) = (
        npcs[0], npcs[1], npcs[2], npcs[3], npcs[4], npcs[5], npcs[6], npcs[7], npcs[8],
    );
    let abs_s = i64::from(host.year()) * 4 + i64::from(host.season());

    if let Some(c) = host.db_mut().people.get_mut(child) {
        c.parent_id = Some(player_s.clone());
    }
    if let Some(g) = host.db_mut().people.get_mut(gc) {
        g.parent_id = Some(child.to_string());
    }
    if let Some(d) = host.db_mut().people.get_mut(disciple) {
        d.master_id = Some(player_s.clone());
    }
    if let Some(sp) = host.db_mut().people.get_mut(dao_lu) {
        sp.spouse_id = Some(player_s.clone());
    }
    // P2-1 negatives: ascended child, ended dao_lu pin, divorced past_spouses entry.
    if let Some(ac) = host.db_mut().people.get_mut(ascended_child) {
        ac.parent_id = Some(player_s.clone());
        ac.extras.insert("ascended".to_owned(), Value::Bool(true));
    }
    let _ = add_pinned(host.db_mut(), player_pid, dao_lu, "dao_lu", abs_s);
    let _ = add_pinned(host.db_mut(), player_pid, sworn_kin, "ket_nghia", abs_s);
    let _ = add_pinned(host.db_mut(), player_pid, ended_sp, "dao_lu", abs_s);
    let ended_sp_s = ended_sp.to_string();
    let ended_tids: Vec<_> = host.db().ties_by_person(player_pid).to_vec();
    for tid in ended_tids {
        if let Some(rec) = host.db_mut().ties.get_mut(tid)
            && (rec.a == ended_sp_s || rec.b == ended_sp_s)
            && let Some(Value::Object(pin)) = rec.pin.as_mut()
        {
            pin.insert("dao_lu".to_owned(), json!({"ended": true}));
        }
    }
    let yr = i64::from(host.year());
    if let Some(pl) = host.db_mut().people.get_mut(player_pid) {
        pl.spouse_id = Some(dao_lu.to_string());
        pl.past_spouses
            .push(json!({"id": divorced_sp.to_string(), "reason": "divorce"}));
        pl.death_year = Some(yr);
        pl.death_cause = Some("slain".to_owned());
        pl.extras.insert(
            "last_death_killer".to_owned(),
            Value::String(killer.to_string()),
        );
    }
    host.session_mut()
        .last_death
        .insert("killer".to_owned(), Value::String(killer.to_string()));
    let _ = host.db_mut().set_person_alive(player_pid, false);
    host.session_mut().life_over = true;

    let rep = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: false,
        },
    )?;
    assert!(matches!(rep, Reply::ActionAck { .. }), "end: {rep:?}");

    // (1) w_observer_state persisted watched_targets, watchlist_npcs, and watchlist_sects.
    let obs = host
        .db()
        .world
        .w_observer_state
        .as_ref()
        .ok_or("missing w_observer_state")?;
    let wt = obs
        .get("watched_targets")
        .and_then(Value::as_object)
        .ok_or("missing w_observer_state.watched_targets")?;
    assert_eq!(
        wt.get(&former_sect_s).and_then(Value::as_str),
        Some("sect"),
        "former_sect must be persisted in w_observer_state.watched_targets"
    );
    let sects_arr = obs
        .get("watchlist_sects")
        .and_then(Value::as_array)
        .ok_or("missing watchlist_sects")?;
    assert!(
        sects_arr
            .iter()
            .any(|v| v.as_str() == Some(former_sect_s.as_str())),
        "former_sect must be in watchlist_sects"
    );
    let npcs_arr = obs
        .get("watchlist_npcs")
        .and_then(Value::as_array)
        .ok_or("missing watchlist_npcs")?;
    assert!(
        npcs_arr
            .iter()
            .any(|v| v.as_str() == Some(child.to_string().as_str())),
        "child must be in watchlist_npcs"
    );
    // (5) P2-1 negatives excluded.
    for neg in [ascended_child, ended_sp, divorced_sp] {
        assert!(
            !wt.contains_key(&neg.to_string()),
            "P2-1 negative {neg} must NOT be auto-pinned"
        );
    }

    // (2) Pushing sect_war on former_sect triggers watched_sect_war_or_treaty (2★ VIP).
    let prev_max = host.db().events.next_id();
    let cur_y = i64::from(host.year());
    let cur_s = i64::from(host.season());
    let _ = push_event(
        &mut host,
        cur_y,
        cur_s,
        "sect_war",
        vec![],
        Some(json!({"a_sect": former_sect_s, "b_sect": "s99"})),
        "Former sect war erupts.",
    )?;
    let pauses = sim_session::lifecycle::evaluate_observer_auto_pause_readonly(
        host.db(),
        &host.session().frontend.observer_auto_pause,
        prev_max,
    );
    let sw = pauses
        .iter()
        .find(|e| e.trigger_key == "watched_sect_war_or_treaty")
        .ok_or("former_sect war must trigger watched_sect_war_or_treaty")?;
    assert_eq!(sw.vip_priority, Some(true));

    // (3) Killing child + stepping 1 Observer season creates a refill notice naming grandchild.
    let child_s = child.to_string();
    let gc_s = gc.to_string();
    if let Some(c) = host.db_mut().people.get_mut(child) {
        c.death_year = Some(cur_y);
        c.death_cause = Some("slain".to_owned());
    }
    let _ = host.db_mut().set_person_alive(child, false);
    let _ = host.step_with_observer(true, "cultivate", None);
    let dash = query_obs_dashboard(&mut host, "en")?;
    let child_notice = dash
        .watchlist_refill_suggestions
        .as_deref()
        .unwrap_or(&[])
        .iter()
        .find(|n| n.fallen_person_id == child_s)
        .ok_or("EndPlaythrough-seeded child death must trigger refill notice")?;
    assert!(
        child_notice.suggestions.iter().any(|c| c.person_id == gc_s),
        "child refill notice must suggest grandchild {gc_s}"
    );

    // (4) SaveSnapshot + LoadTtd2 preserves former_sect at 2★.
    let b64 = match post_cmd(&mut host, Command::SaveSnapshot)? {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot, got {other:?}").into()),
    };
    let mut loaded = SimHost::new(1);
    loaded.attach_game_data(shared_gd()?);
    let lrep = post_cmd(&mut loaded, Command::LoadTtd2 { base64_bytes: b64 })?;
    assert!(matches!(lrep, Reply::WorldSummary(_)), "load: {lrep:?}");
    let ldash = query_obs_dashboard(&mut loaded, "en")?;
    let sec_entry = ldash
        .watched
        .iter()
        .find(|w| w.target_id == former_sect_s)
        .ok_or("Save/Load must preserve former_sect in ObserverDashboard.watched")?;
    assert_eq!(sec_entry.star_level, Some(2));

    // (5b) Separate fallen-sect + unknown-killer case excluded.
    let mut host2 = new_host(7302, false, "tong_mon")?;
    let p2 = host2.db().ledger.player_id().ok_or("missing player")?;
    let s2_str = host2
        .db()
        .people
        .get(p2)
        .and_then(|p| p.sect_id.clone())
        .ok_or("missing sect")?;
    let s2_id: SectId = s2_str.parse()?;
    if let Some(sec) = host2.db_mut().sects.get_mut(s2_id) {
        sec.status = Some("fallen".to_owned());
        sec.fell_year = Some(1200);
    }
    let unk_killer = pick_living_npcs(&host2, 1)[0];
    host2
        .session_mut()
        .last_death
        .insert("killer".to_owned(), Value::String(unk_killer.to_string()));
    host2
        .session_mut()
        .last_death
        .insert("known".to_owned(), Value::Bool(false));
    let _ = host2.db_mut().set_person_alive(p2, false);
    host2.session_mut().life_over = true;
    assert!(matches!(
        post_cmd(
            &mut host2,
            Command::EndPlaythrough {
                retire_peacefully: false,
            }
        )?,
        Reply::ActionAck { .. }
    ));
    let d2 = query_obs_dashboard(&mut host2, "en")?;
    assert!(
        !d2.watched.iter().any(|w| w.target_id == s2_str),
        "fallen former_sect must NOT be auto-pinned"
    );
    assert!(
        !d2.watched
            .iter()
            .any(|w| w.target_id == unk_killer.to_string()),
        "unknown killer (last_death.known=false) must NOT be auto-pinned"
    );
    Ok(())
}

#[test]
fn t080_p1_1_auto_refill_syncs_host_watched_targets_prevents_clobber_and_enforces_32_cap() -> TestRes
{
    let mut host = new_host(7401, true, "tan_tu")?;
    let npcs = pick_living_npcs(&host, 34);
    assert_eq!(npcs.len(), 34);
    let dead_pid = npcs[0];
    let dead_s = dead_pid.to_string();
    let heir_pid = npcs[32];
    let heir_s = heir_pid.to_string();
    let extra_pid = npcs[33];
    let extra_s = extra_pid.to_string();

    if let Some(hp) = host.db_mut().people.get_mut(heir_pid) {
        hp.parent_id = Some(dead_s.clone());
    }
    for &pid in &npcs[0..32] {
        let rep = post_cmd(
            &mut host,
            Command::ObserverWatch {
                watch_kind: "person".to_owned(),
                target_id: pid.to_string(),
                watched: true,
            },
        )?;
        assert!(
            matches!(rep, Reply::ActionAck { .. }),
            "watch {pid}: {rep:?}"
        );
    }

    // Kill npcs[0] and step 1 Observer season -> heir npcs[32] is auto-refilled (32 living).
    let yr = i64::from(host.year());
    if let Some(p) = host.db_mut().people.get_mut(dead_pid) {
        p.death_year = Some(yr);
        p.death_cause = Some("slain".to_owned());
    }
    let _ = host.db_mut().set_person_alive(dead_pid, false);
    let _ = host.step_with_observer(true, "cultivate", None);

    // (1) Attempting to watch npcs[33] must fail with watchlist_full (32 living cap).
    let full_rep = post_cmd(
        &mut host,
        Command::ObserverWatch {
            watch_kind: "person".to_owned(),
            target_id: extra_s.clone(),
            watched: true,
        },
    )?;
    assert!(
        matches!(full_rep, Reply::Error { ref error } if error.code == "watchlist_full"),
        "expected watchlist_full at 32 living watched after refill, got: {full_rep:?}"
    );

    // (2) Unwatch npcs[1], watch npcs[33] -> heir must NOT be clobbered & corpse stays evicted.
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::ObserverWatch {
                watch_kind: "person".to_owned(),
                target_id: npcs[1].to_string(),
                watched: false,
            }
        )?,
        Reply::ActionAck { .. }
    ));
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::ObserverWatch {
                watch_kind: "person".to_owned(),
                target_id: extra_s,
                watched: true,
            }
        )?,
        Reply::ActionAck { .. }
    ));
    let obs = host
        .db()
        .world
        .w_observer_state
        .as_ref()
        .ok_or("missing w_observer_state")?;
    let wt = obs
        .get("watched_targets")
        .and_then(Value::as_object)
        .ok_or("missing watched_targets")?;
    assert!(
        wt.contains_key(&heir_s),
        "auto-refilled heir {heir_s} must NOT be clobbered by subsequent ObserverWatch"
    );
    assert!(
        !wt.contains_key(&dead_s),
        "memorialized corpse {dead_s} must be evicted from watched_targets"
    );
    assert!(
        obs.get("memorials")
            .and_then(Value::as_array)
            .is_some_and(|a| a
                .iter()
                .any(|v| v.get("person_id").and_then(Value::as_str) == Some(dead_s.as_str()))),
        "evicted corpse {dead_s} must remain in memorials"
    );

    // (3) NIT-1: shatter_sect in sandbox must NOT auto-pin the fallen sect.
    let mut sb = new_host(7402, true, "tan_tu")?;
    sb.session_mut().playthrough_mode = "sandbox".to_owned();
    let sid = sb
        .db()
        .sects
        .iter()
        .find(|(_, s)| s.status.as_deref() != Some("fallen") && s.fell_year.is_none())
        .map(|(id, _)| id)
        .ok_or("missing active sect")?;
    let sid_s = sid.to_string();
    let sh_rep = post_cmd(
        &mut sb,
        Command::GodModeOp {
            op: "shatter_sect".to_owned(),
            target_id: Some(sid_s.clone()),
            secondary_id: None,
            amount: None,
            text: None,
            flag: None,
            params: None,
        },
    )?;
    assert!(
        matches!(sh_rep, Reply::ActionAck { .. }),
        "shatter: {sh_rep:?}"
    );
    let sb_dash = query_obs_dashboard(&mut sb, "en")?;
    assert!(
        !sb_dash.watched.iter().any(|w| w.target_id == sid_s),
        "shatter_sect must NOT auto-pin fallen sect {sid_s}"
    );
    Ok(())
}

#[test]
fn t100_p1_2_birth_into_evolved_era_origin_parity_starter_gear_and_mortal_fow_scrub() -> TestRes {
    let make_evolved_observer = |seed: u64| -> TestRes<SimHost> {
        let mut h = new_host(seed, true, "tan_tu")?;
        for _ in 0..4 {
            let _ = h.step_with_observer(true, "cultivate", None);
        }
        h.session_mut()
            .knowledge
            .insert("recipes".to_owned(), json!({"pill_t0_basic": "known"}));
        h.session_mut().knowledge.insert(
            "known".to_owned(),
            json!({
                "recipe:pill_t0_basic": true,
                "l99999": true,
                "place:l99998": true
            }),
        );
        h.session_mut().knowledge.insert(
            "seen".to_owned(),
            json!({
                "l99997": true,
                "place:l99996": true
            }),
        );
        Ok(h)
    };

    // (1) Unknown origin_id refused with invalid_origin.
    {
        let mut h = make_evolved_observer(7501)?;
        let bad = post_cmd(
            &mut h,
            Command::BirthIntoEvolvedEra {
                name: "BadOrigin".to_owned(),
                origin_id: "bogus_origin".to_owned(),
                root_id: None,
                playthrough_mode: Some("one_life".to_owned()),
                gender: Some("m".to_owned()),
                fighter_preset: None,
                portrait_key: None,
                tribulation_enabled: Some(true),
            },
        )?;
        assert!(
            matches!(bad, Reply::Error { ref error } if error.code == "invalid_origin"),
            "unknown origin_id must return invalid_origin, got: {bad:?}"
        );
    }

    // (2) tong_mon parity: huyen (tier 1) manual, 65 LT, 1 planted herb @ 0.0, 2 talismans, FoW scrub.
    {
        let mut h = make_evolved_observer(7502)?;
        let rep = post_cmd(
            &mut h,
            Command::BirthIntoEvolvedEra {
                name: "SectChild".to_owned(),
                origin_id: "tong_mon".to_owned(),
                root_id: None,
                playthrough_mode: Some("one_life".to_owned()),
                gender: Some("m".to_owned()),
                fighter_preset: None,
                portrait_key: None,
                tribulation_enabled: Some(true),
            },
        )?;
        assert!(matches!(rep, Reply::ActionAck { .. }), "tong_mon: {rep:?}");
        let pid = h.db().ledger.player_id().ok_or("missing player")?;
        let pid_s = pid.to_string();
        let p = h.db().people.get(pid).ok_or("missing person")?;
        assert_eq!(
            p.extras
                .get("origin_cong_phap_tier")
                .and_then(Value::as_str),
            Some("huyen")
        );
        let cp_tier = h
            .db()
            .items
            .iter()
            .find(|(_, it)| {
                it.owner_id.as_deref() == Some(pid_s.as_str())
                    && it.kind.as_deref() == Some("cong_phap")
            })
            .and_then(|(_, it)| it.tier);
        assert_eq!(
            cp_tier,
            Some(1),
            "tong_mon starter cong_phap must be tier 1 (huyen)"
        );
        assert!(
            (h.db().ledger.balance(&sim_state::Holder::Player) - 65.0).abs() < 1e-6,
            "tong_mon must start with 65 LT"
        );
        let herbs: Vec<_> = h
            .db()
            .items
            .iter()
            .filter(|(_, it)| {
                it.owner_id.as_deref() == Some(pid_s.as_str()) && it.kind.as_deref() == Some("herb")
            })
            .map(|(_, it)| (it.template_id.clone(), it.age, it.plot.clone()))
            .collect();
        assert_eq!(herbs.len(), 1, "tong_mon starts with 1 planted herb");
        assert_eq!(herbs[0].0.as_deref(), Some("ngung_khi_thao"));
        assert_eq!(herbs[0].1, Some(0.0));
        assert!(herbs[0].2.is_some());
        let tal_qty: f64 = h
            .db()
            .items
            .iter()
            .filter(|(_, it)| {
                it.owner_id.as_deref() == Some(pid_s.as_str())
                    && it.kind.as_deref() == Some("talisman")
                    && it.tier == Some(0)
            })
            .map(|(_, it)| it.qty.unwrap_or(0.0))
            .sum();
        assert!(
            (tal_qty - 2.0).abs() < 1e-6,
            "must grant 2 starter tier-0 talismans"
        );

        // Local place keys scrubbed while Codex entries stay intact.
        let known = h
            .session()
            .knowledge
            .get("known")
            .and_then(Value::as_object)
            .ok_or("known")?;
        let seen = h
            .session()
            .knowledge
            .get("seen")
            .and_then(Value::as_object)
            .ok_or("seen")?;
        for k in ["l99999", "place:l99998"] {
            assert!(
                !known.contains_key(k),
                "local place key {k} must be scrubbed from known"
            );
        }
        for k in ["l99997", "place:l99996"] {
            assert!(
                !seen.contains_key(k),
                "local place key {k} must be scrubbed from seen"
            );
        }
        assert_eq!(known.get("recipe:pill_t0_basic"), Some(&Value::Bool(true)));
        assert_eq!(
            h.session()
                .knowledge
                .get("recipes")
                .and_then(|v| v.get("pill_t0_basic"))
                .and_then(Value::as_str),
            Some("known")
        );
    }

    // (3) gia_toc parity: hoang (tier 0) manual, 120 LT, 3 planted herbs (2x @ 1.0, 1x @ 8.0), 2 talismans.
    {
        let mut h = make_evolved_observer(7503)?;
        let rep = post_cmd(
            &mut h,
            Command::BirthIntoEvolvedEra {
                name: "ClanChild".to_owned(),
                origin_id: "gia_toc".to_owned(),
                root_id: None,
                playthrough_mode: Some("one_life".to_owned()),
                gender: Some("f".to_owned()),
                fighter_preset: None,
                portrait_key: None,
                tribulation_enabled: Some(true),
            },
        )?;
        assert!(matches!(rep, Reply::ActionAck { .. }), "gia_toc: {rep:?}");
        let pid = h.db().ledger.player_id().ok_or("missing player")?;
        let pid_s = pid.to_string();
        let cp_tier = h
            .db()
            .items
            .iter()
            .find(|(_, it)| {
                it.owner_id.as_deref() == Some(pid_s.as_str())
                    && it.kind.as_deref() == Some("cong_phap")
            })
            .and_then(|(_, it)| it.tier);
        assert_eq!(
            cp_tier,
            Some(0),
            "gia_toc starter cong_phap must be tier 0 (hoang)"
        );
        assert!((h.db().ledger.balance(&sim_state::Holder::Player) - 120.0).abs() < 1e-6);
        let mut ngung_cnt = 0;
        let mut sam_cnt = 0;
        for (_, it) in h.db().items.iter() {
            if it.owner_id.as_deref() == Some(pid_s.as_str()) && it.kind.as_deref() == Some("herb")
            {
                match it.template_id.as_deref() {
                    Some("ngung_khi_thao") => {
                        assert_eq!(it.age, Some(1.0));
                        ngung_cnt += 1;
                    }
                    Some("hoang_tinh_sam") => {
                        assert_eq!(it.age, Some(8.0));
                        sam_cnt += 1;
                    }
                    other => return Err(format!("unexpected gia_toc herb {other:?}").into()),
                }
            }
        }
        assert_eq!(
            (ngung_cnt, sam_cnt),
            (2, 1),
            "gia_toc starts with 2x ngung_khi_thao + 1x hoang_tinh_sam"
        );
        let tal_qty: f64 = h
            .db()
            .items
            .iter()
            .filter(|(_, it)| {
                it.owner_id.as_deref() == Some(pid_s.as_str())
                    && it.kind.as_deref() == Some("talisman")
            })
            .map(|(_, it)| it.qty.unwrap_or(0.0))
            .sum();
        assert!((tal_qty - 2.0).abs() < 1e-6);
    }

    // (4) tan_tu vs gia_toc controlled identical-place RNG clone -> tan_tu gets +5 khi_van + 2 herbs + 30 LT.
    {
        let mut h_tan = make_evolved_observer(7504)?;
        let mut h_gia = make_evolved_observer(7504)?;
        let keep_lid = h_tan
            .db()
            .places
            .iter()
            .find(|(_, pl)| pl.hidden != Some(true))
            .map(|(lid, _)| lid)
            .ok_or("missing visible place")?;
        for h in [&mut h_tan, &mut h_gia] {
            let all_lids: Vec<_> = h.db().places.iter().map(|(l, _)| l).collect();
            for lid in all_lids {
                if lid != keep_lid
                    && let Some(pl) = h.db_mut().places.get_mut(lid)
                {
                    pl.hidden = Some(true);
                }
            }
        }
        for (h, orig) in [(&mut h_tan, "tan_tu"), (&mut h_gia, "gia_toc")] {
            let rep = post_cmd(
                h,
                Command::BirthIntoEvolvedEra {
                    name: "RngTwin".to_owned(),
                    origin_id: orig.to_owned(),
                    root_id: None,
                    playthrough_mode: Some("one_life".to_owned()),
                    gender: Some("m".to_owned()),
                    fighter_preset: None,
                    portrait_key: None,
                    tribulation_enabled: Some(true),
                },
            )?;
            assert!(matches!(rep, Reply::ActionAck { .. }));
        }
        let pid_t = h_tan.db().ledger.player_id().ok_or("missing tan_tu")?;
        let pid_g = h_gia.db().ledger.player_id().ok_or("missing gia_toc")?;
        let kv_t = h_tan
            .db()
            .people
            .get(pid_t)
            .and_then(|p| p.thien_phu.as_ref())
            .ok_or("tp")?
            .khi_van;
        let kv_g = h_gia
            .db()
            .people
            .get(pid_g)
            .and_then(|p| p.thien_phu.as_ref())
            .ok_or("tp")?
            .khi_van;
        assert!(
            (kv_t - (kv_g + 5.0).min(100.0)).abs() < 1e-6,
            "tan_tu khi_van ({kv_t}) must equal (gia_toc {kv_g} + 5).min(100)"
        );
        assert!((h_tan.db().ledger.balance(&sim_state::Holder::Player) - 30.0).abs() < 1e-6);
        let tan_s = pid_t.to_string();
        let tan_herbs = h_tan
            .db()
            .items
            .iter()
            .filter(|(_, it)| {
                it.owner_id.as_deref() == Some(tan_s.as_str())
                    && it.kind.as_deref() == Some("herb")
                    && it.template_id.as_deref() == Some("ngung_khi_thao")
            })
            .count();
        assert_eq!(tan_herbs, 2, "tan_tu starts with 2 planted ngung_khi_thao");
    }
    Ok(())
}

#[test]
fn t080_p1_3_run_until_survives_8_event_season_matches_dashboard_ranking_and_world_scope() -> TestRes
{
    // (1) 8-event season survival + real tick disarm.
    {
        let mut host = new_host(7601, true, "tan_tu")?;
        host.session_mut().frontend.observer_auto_pause.preset = "everything".to_owned();
        assert!(matches!(
            post_cmd(
                &mut host,
                Command::WorldMiscOp {
                    op: "set_run_until".to_owned(),
                    target_id: Some("year_n:1200".to_owned()),
                    aux_id: Some("40:watched_and_top".to_owned()),
                    flag: Some(true),
                    use_treasury_copay: false,
                }
            )?,
            Reply::ActionAck { .. }
        ));
        let prev_max = host.db().events.next_id();
        let yr = i64::from(host.year());
        let sn = i64::from(host.season());
        let npcs = pick_living_npcs(&host, 8);
        for &pid in &npcs {
            let ps = pid.to_string();
            let _ = push_event(
                &mut host,
                yr,
                sn,
                "tick_breakthrough",
                vec![&ps],
                Some(json!({"person_id": ps, "to_realm": 4})),
                "Nascent Soul breakthrough!",
            )?;
        }
        let evs = sim_session::lifecycle::evaluate_observer_auto_pause_readonly(
            host.db(),
            &host.session().frontend.observer_auto_pause,
            prev_max,
        );
        assert_eq!(evs.len(), 8, "cap at 8 pause events");
        assert!(
            evs.iter()
                .any(|e| e.trigger_key == "run_until_target_reached"),
            "run_until_target_reached must survive an 8-event season in slot 8"
        );
        // Real observer tick disarms run_until cleanly.
        let out = host.step_with_observer(true, "cultivate", None);
        assert!(
            out.observer_pause_events
                .iter()
                .any(|e| e.trigger_key == "run_until_target_reached"),
            "real tick must emit run_until_target_reached"
        );
        let dash = query_obs_dashboard(&mut host, "en")?;
        assert!(
            !dash.run_until.as_ref().is_some_and(|r| r.active),
            "finish_observer_tick must disarm run_until"
        );
    }

    // (2) Watched-arc ranking parity between ObserverDashboard and top_headline_arc_ids.
    {
        let mut host = new_host(7602, true, "tan_tu")?;
        let mut active_arcs = Vec::new();
        for i in 1..=5 {
            active_arcs.push(json!({
                "arc_id": format!("arc_{i}"),
                "family": "rival_duel",
                "stage": 2,
                "state": "ACTIVE",
                "climax_imminent": true
            }));
        }
        active_arcs.push(json!({
            "arc_id": "arc_6",
            "family": "rival_duel",
            "stage": 1,
            "state": "ACTIVE",
            "climax_imminent": false
        }));
        let mut w_arcs = OrdMap::new();
        w_arcs.insert("active".to_owned(), Value::Array(active_arcs));
        host.db_mut().world.w_npc_arcs = Some(w_arcs);
        assert!(matches!(
            post_cmd(
                &mut host,
                Command::ObserverWatch {
                    watch_kind: "arc".to_owned(),
                    target_id: "arc_6".to_owned(),
                    watched: true,
                }
            )?,
            Reply::ActionAck { .. }
        ));
        let dash = query_obs_dashboard(&mut host, "en")?;
        let headlines = dash.headline_dramas.as_deref().unwrap_or(&[]);
        assert_eq!(headlines.len(), 5);
        assert_eq!(headlines[0].id, "arc_6", "watched arc_6 must rank #1");
        assert!(
            !headlines.iter().any(|h| h.id == "arc_5"),
            "unwatched arc_5 must fall out of top-5"
        );
        assert!(matches!(
            post_cmd(
                &mut host,
                Command::WorldMiscOp {
                    op: "set_run_until".to_owned(),
                    target_id: Some("next_arc_climax".to_owned()),
                    aux_id: Some("40:watched_and_top".to_owned()),
                    flag: Some(true),
                    use_treasury_copay: false,
                }
            )?,
            Reply::ActionAck { .. }
        ));
        let prev = host.db().events.next_id();
        let (yr, sn) = (i64::from(host.year()), i64::from(host.season()));
        let _ = push_event(
            &mut host,
            yr,
            sn,
            "arc_climax",
            vec![],
            Some(json!({"arc_id": "arc_5"})),
            "arc_5 climax",
        )?;
        let evs = sim_session::lifecycle::evaluate_observer_auto_pause_readonly(
            host.db(),
            &host.session().frontend.observer_auto_pause,
            prev,
        );
        assert!(
            !evs.iter()
                .any(|e| e.trigger_key == "run_until_target_reached"),
            "arc_5 is NOT in top-5 headlines once arc_6 is watched"
        );
    }

    // (3) scope == "world" fires on world-level event with 0 watched targets, + P2-2 fixes.
    {
        let mut host = new_host(7603, true, "tan_tu")?;
        assert!(matches!(
            post_cmd(
                &mut host,
                Command::WorldMiscOp {
                    op: "set_run_until".to_owned(),
                    target_id: Some("next_watched_event".to_owned()),
                    aux_id: Some("40:world".to_owned()),
                    flag: Some(true),
                    use_treasury_copay: false,
                }
            )?,
            Reply::ActionAck { .. }
        ));
        let prev = host.db().events.next_id();
        let (yr, sn) = (i64::from(host.year()), i64::from(host.season()));
        let pid_s = pick_living_npcs(&host, 1)[0].to_string();
        let _ = push_event(
            &mut host,
            yr,
            sn,
            "tick_breakthrough",
            vec![&pid_s],
            Some(json!({"person_id": pid_s, "to_realm": 4})),
            "World Nascent Soul ascension!",
        )?;
        let evs = sim_session::lifecycle::evaluate_observer_auto_pause_readonly(
            host.db(),
            &host.session().frontend.observer_auto_pause,
            prev,
        );
        assert!(
            evs.iter()
                .any(|e| e.trigger_key == "run_until_target_reached"),
            "scope='world' must fire on world-level event with 0 watched targets"
        );

        // P2-2a: set_run_until_cap without scope preserves "world".
        assert!(matches!(
            post_cmd(
                &mut host,
                Command::WorldMiscOp {
                    op: "set_run_until_cap".to_owned(),
                    target_id: None,
                    aux_id: Some("120".to_owned()),
                    flag: None,
                    use_treasury_copay: false,
                }
            )?,
            Reply::ActionAck { .. }
        ));
        let dash = query_obs_dashboard(&mut host, "en")?;
        let ru = dash.run_until.ok_or("missing run_until")?;
        assert_eq!(ru.cap_seasons, 120);
        assert_eq!(
            ru.scope, "world",
            "set_run_until_cap must preserve existing scope"
        );

        // P2-2b: 1 watched NPC (2★) + 2 watched sects (2★) stays at Story pacing tier 0 (min_g=4).
        let npc = pick_living_npcs(&host, 1)[0];
        let sects: Vec<_> = host.db().sects.iter().take(2).map(|(id, _)| id).collect();
        assert_eq!(sects.len(), 2);
        assert!(matches!(
            post_cmd(
                &mut host,
                Command::ObserverWatch {
                    watch_kind: "person".to_owned(),
                    target_id: npc.to_string(),
                    watched: true,
                }
            )?,
            Reply::ActionAck { .. }
        ));
        for sid in sects {
            assert!(matches!(
                post_cmd(
                    &mut host,
                    Command::ObserverWatch {
                        watch_kind: "sect".to_owned(),
                        target_id: sid.to_string(),
                        watched: true,
                    }
                )?,
                Reply::ActionAck { .. }
            ));
        }
        host.db_mut()
            .world
            .w_observer_state
            .get_or_insert_with(OrdMap::new)
            .insert("last_auto_pause_season".to_owned(), json!(4800));
        let prev2 = host.db().events.next_id();
        let p_other = pick_living_npcs(&host, 2)[1].to_string();
        // abs_s = 1201 * 4 + 2 = 4806 -> dt = 6 >= 4 (tier 0), < 14 (tier 1).
        let _ = push_event(
            &mut host,
            1201,
            2,
            "tick_breakthrough",
            vec![&p_other],
            Some(json!({"person_id": p_other, "to_realm": 4})),
            "Another world ascension at dt=6",
        )?;
        let evs2 = sim_session::lifecycle::evaluate_observer_auto_pause_readonly(
            host.db(),
            &host.session().frontend.observer_auto_pause,
            prev2,
        );
        assert!(
            evs2.iter()
                .any(|e| e.trigger_key == "world_realm_ascension_hoa_than_plus"),
            "1 NPC + 2 sects must stay at tier 0 (min_g=4), not tier 1 (min_g=14)"
        );
    }
    Ok(())
}

#[test]
fn t080_p1_4_refill_prunes_dead_ascended_candidates_and_localizes_vi_zh_without_english_slugs()
-> TestRes {
    let mut host = new_host(7701, true, "tan_tu")?;
    let npcs = pick_living_npcs(&host, 4);
    assert_eq!(npcs.len(), 4);
    let (w, h, r, d) = (npcs[0], npcs[1], npcs[2], npcs[3]);
    let (w_s, h_s, r_s, d_s) = (w.to_string(), h.to_string(), r.to_string(), d.to_string());
    let abs_s = i64::from(host.year()) * 4 + i64::from(host.season());

    if let Some(hp) = host.db_mut().people.get_mut(h) {
        hp.parent_id = Some(w_s.clone());
    }
    if let Some(dp) = host.db_mut().people.get_mut(d) {
        dp.master_id = Some(w_s.clone());
    }
    sim_world::ties::ties_ops::set_feud_at(
        host.db_mut(),
        w,
        r,
        false,
        0,
        json!("blood_feud"),
        abs_s,
    );
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::ObserverWatch {
                watch_kind: "person".to_owned(),
                target_id: w_s.clone(),
                watched: true,
            }
        )?,
        Reply::ActionAck { .. }
    ));

    let yr = i64::from(host.year());
    if let Some(wp) = host.db_mut().people.get_mut(w) {
        wp.death_year = Some(yr);
        wp.death_cause = Some("slain".to_owned());
    }
    let _ = host.db_mut().set_person_alive(w, false);
    let _ = host.step_with_observer(true, "cultivate", None);

    // Now kill rival r, ascend disciple d, and advance heir h to realm 2.
    let _ = host.db_mut().set_person_alive(r, false);
    if let Some(dp) = host.db_mut().people.get_mut(d) {
        dp.extras.insert("ascended".to_owned(), Value::Bool(true));
    }
    if let Some(hp) = host.db_mut().people.get_mut(h) {
        hp.realm_index = 2;
    }

    for loc in ["en", "vi", "zh_CN"] {
        let dash = query_obs_dashboard(&mut host, loc)?;
        let notice = dash
            .watchlist_refill_suggestions
            .as_deref()
            .unwrap_or(&[])
            .iter()
            .find(|n| n.fallen_person_id == w_s)
            .ok_or_else(|| format!("missing refill notice in {loc}"))?;
        assert!(
            !notice.suggestions.iter().any(|c| c.person_id == r_s),
            "{loc}: dead rival {r_s} must be pruned from suggestions"
        );
        assert!(
            !notice.suggestions.iter().any(|c| c.person_id == d_s),
            "{loc}: ascended disciple {d_s} must be pruned from suggestions"
        );
        let hc = notice
            .suggestions
            .iter()
            .find(|c| c.person_id == h_s)
            .ok_or_else(|| format!("{loc}: living heir {h_s} must remain in suggestions"))?;
        assert_eq!(
            hc.realm_index, 2,
            "{loc}: heir realm_index must refresh live"
        );

        if loc == "vi" {
            for slug in [
                "(heir)",
                "(rival)",
                "(killer)",
                "(disciple)",
                "(dao_lu)",
                "(sect_peer)",
            ] {
                assert!(
                    !notice.explanation.contains(slug),
                    "VI explanation must not contain raw English slug {slug}: {}",
                    notice.explanation
                );
            }
            assert!(
                !hc.reason.contains("Living heir") && hc.reason.contains("Hậu duệ"),
                "VI heir reason must be localized, got: {}",
                hc.reason
            );
        } else if loc == "zh_CN" {
            for slug in [
                "（heir）",
                "(heir)",
                "（rival）",
                "(rival)",
                "（disciple）",
                "(disciple)",
                "（killer）",
                "（dao_lu）",
                "（sect_peer）",
            ] {
                assert!(
                    !notice.explanation.contains(slug),
                    "ZH explanation must not contain raw English slug {slug}: {}",
                    notice.explanation
                );
            }
            assert!(
                hc.reason.contains("子嗣"),
                "ZH heir reason must be Chinese, got: {}",
                hc.reason
            );
        }
    }
    Ok(())
}
