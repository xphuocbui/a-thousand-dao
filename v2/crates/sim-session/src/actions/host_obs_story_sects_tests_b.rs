//! Wave 13 Stage S2 Sub-Lane 5A mandatory regression tests (Part B: 8 tests).
//! Covers `RC5A-P1-10`, `RC5A-P1-12`, `RC5A-P1-13`, `RC5A-P1-21`,
//! `RC5A-P1-22`, `RC5A-P1-24`, `[CONTRACT-SYNC] IC-06`, `[CONTRACT-SYNC] IC-16`.

use std::collections::BTreeMap;

use serde_json::{Value, json};
use sim_api::{Command, FrontendBlock, OutlinerPinDto, Reply};
use sim_core::{IdKey, PersonId, SectId, TieId};
use sim_data::{PersonRecord, QuestRecord, SectRecord, StandingRecord, TieRecord};

use super::host_obs_story_sects_tests::{load_gd, make_host_with_player, send_cmd};
use crate::host::SimHost;

#[test]
fn sect_learn_manual_standing_gate_and_tier3_pricing() {
    let gd = load_gd();
    let (mut host, pid, _) = make_host_with_player(gd.clone(), 500.0);
    // Find a Tier-3 (Thiên Giai) Cong Phap taught by any sect in sects_teaching.cong_phap.
    let (sect_key, manual_id, req_rank, req_elem) = gd
        .sects_teaching
        .cong_phap
        .iter()
        .find_map(|(skey, list)| {
            list.iter().find_map(|entry| {
                let id = entry.get("id").and_then(sim_data::DataVal::as_str)?;
                let cp = gd.items_cong_phap.templates.get_by_key(id)?;
                if cp.tier == 3
                    && entry.get("contribution").is_none()
                    && entry.get("contrib_cost").is_none()
                {
                    let rank = entry
                        .get("rank")
                        .and_then(sim_data::DataVal::as_str)
                        .unwrap_or("truong_lao")
                        .to_owned();
                    let elem = cp
                        .names
                        .as_list()
                        .and_then(|l| l.first())
                        .and_then(sim_data::DataVal::as_str)
                        .unwrap_or("kim")
                        .to_owned();
                    Some((skey.clone(), id.to_owned(), rank, elem))
                } else {
                    None
                }
            })
        })
        .expect("tier-3 taught cong_phap exists");

    let sid = SectId::from_raw(1).expect("s1");
    host.db_mut().upsert_sect(
        sid,
        SectRecord {
            id: "s1".to_owned(),
            key: sect_key,
            name: "Great Sect".to_owned(),
            status: Some("active".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    let _ = host.db_mut().set_person_sect(pid, Some(sid));
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sect_rank = Some(req_rank);
        p.linh_can = Some(json!({"elements": { req_elem: 80.0 }, "variants": {}}));
    }
    let st_key = sim_world::sects::members::standing_key(sid, pid);
    // Standing 5.0 is below truong_lao/tong_chu standing_by_rank (40.0/60.0) -> MUST reject!
    host.db_mut().standing.insert(
        st_key.clone(),
        StandingRecord {
            id: st_key.clone(),
            standing: 5.0,
            contribution: 10_000.0,
            ..StandingRecord::default()
        },
    );
    let rep_st = send_cmd(
        &mut host,
        Command::SectLearnManual {
            manual_id: manual_id.clone(),
        },
    );
    assert!(
        matches!(rep_st, Reply::Error { ref error } if error.code == "insufficient_standing"),
        "expected insufficient_standing, got {rep_st:?}"
    );

    // Raise standing to 80.0 but give only 1500 contrib -> MUST reject (Tier-3 costs 4800)!
    if let Some(st) = host.db_mut().standing.get_mut(&st_key) {
        st.standing = 80.0;
        st.contribution = 1500.0;
    }
    let rep_cp = send_cmd(
        &mut host,
        Command::SectLearnManual {
            manual_id: manual_id.clone(),
        },
    );
    assert!(
        matches!(rep_cp, Reply::Error { .. }),
        "1500 contrib must not buy Tier-3 manual (costs 4800), got {rep_cp:?}"
    );

    // With 5000 contrib -> succeeds and deducts 4800 contrib!
    if let Some(st) = host.db_mut().standing.get_mut(&st_key) {
        st.contribution = 5000.0;
    }
    let rep_ok = send_cmd(&mut host, Command::SectLearnManual { manual_id });
    assert!(matches!(rep_ok, Reply::ActionAck { .. }), "got {rep_ok:?}");
    let left = host
        .db()
        .standing
        .get(&st_key)
        .map_or(0.0, |s| s.contribution);
    assert!(
        (left - 200.0).abs() < 1e-6,
        "Tier-3 Cong Phap must cost 4800 contrib (left={left})"
    );
}

#[test]
fn set_storyteller_rules_blocks_mortal_bypass_caps_or_marks_cheated() {
    let gd = load_gd();
    let (mut host, _, _) = make_host_with_player(gd, 100.0);
    host.year = 1205;
    let mut ov = BTreeMap::new();
    ov.insert("bypass_caps".to_owned(), "true".to_owned());
    let rep = send_cmd(
        &mut host,
        Command::SetStorytellerRules {
            preset: "standard".to_owned(),
            overrides: ov,
        },
    );
    assert!(
        matches!(rep, Reply::Error { ref error } if error.code == "forbidden_in_mortal"),
        "bypass_caps=true must be blocked in mortal mode, got {rep:?}"
    );

    // Non-bypass mid-run dial mutation in mortal mode marks cheated = true.
    let mut ov2 = BTreeMap::new();
    ov2.insert("crisis_freq_mult".to_owned(), "0.5".to_owned());
    let rep2 = send_cmd(
        &mut host,
        Command::SetStorytellerRules {
            preset: "standard".to_owned(),
            overrides: ov2,
        },
    );
    assert!(matches!(rep2, Reply::ActionAck { .. }), "got {rep2:?}");
    assert!(
        host.session().cheated,
        "mid-run mortal storyteller mutation must mark cheated = true"
    );
}

#[test]
fn challenge_head_error_keeps_sim_hash_coherent() {
    let gd = load_gd();
    let (mut host, pid, _) = make_host_with_player(gd, 500.0);
    let head_pid = PersonId::from_raw(2).expect("p2");
    host.db_mut().upsert_person(
        head_pid,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Sect Head".to_owned(),
            alive: true,
            realm_index: 4,
            power: Some(999_999.0),
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("tong_chu".to_owned()),
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    let sid = SectId::from_raw(1).expect("s1");
    host.db_mut().upsert_sect(
        sid,
        SectRecord {
            id: "s1".to_owned(),
            key: "thien_xu".to_owned(),
            name: "Thiên Xu Tông".to_owned(),
            kind: Some("minor".to_owned()),
            status: Some("active".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            leader_id: Some("p2".to_owned()),
            ..SectRecord::default()
        },
    );
    let _ = host.db_mut().set_person_sect(pid, Some(sid));
    let _ = host.db_mut().set_person_sect(head_pid, Some(sid));
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sect_rank = Some("truong_lao".to_owned());
        p.realm_index = 2;
        p.power = Some(10.0);
    }
    let st_key = sim_world::sects::members::standing_key(sid, pid);
    host.db_mut().standing.insert(
        st_key,
        StandingRecord {
            id: "s1:p1".to_owned(),
            standing: 80.0,
            contribution: 2000.0,
            ..StandingRecord::default()
        },
    );
    host.recompute_sim_hash();
    let h_before = host.sim_hash();
    let rep = send_cmd(
        &mut host,
        Command::ChallengeSectHead {
            sect_id: Some("s1".to_owned()),
        },
    );
    assert!(
        matches!(rep, Reply::Error { .. }),
        "expected lost_challenge Err, got {rep:?}"
    );
    let h_after_cmd = host.sim_hash();
    host.recompute_sim_hash();
    assert_eq!(
        h_after_cmd,
        host.sim_hash(),
        "cached sim_hash must match fresh recompute even after Reply::Error"
    );
    assert_ne!(h_before, h_after_cmd, "state mutated on lost challenge");
}

#[test]
fn observer_watch_pin_persists_ttd2_and_whitelists_kinds() {
    let gd = load_gd();
    let (mut host, _, _) = make_host_with_player(gd.clone(), 100.0);
    let npc = PersonId::from_raw(2).expect("p2");
    host.db_mut().upsert_person(
        npc,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Watched NPC".to_owned(),
            alive: true,
            ..PersonRecord::default()
        },
    );
    host.db_mut()
        .world
        .w_world_ledgers
        .get_or_insert_with(Default::default)
        .insert("replays".to_owned(), json!([{"id": "rep_1"}]));

    // Reject arbitrary unvalidated watch_kind.
    let bad = send_cmd(
        &mut host,
        Command::ObserverWatch {
            watch_kind: "bogus_kind".to_owned(),
            target_id: "p2".to_owned(),
            watched: true,
        },
    );
    assert!(
        matches!(bad, Reply::Error { ref error } if error.code == "invalid_watch_kind"),
        "expected invalid_watch_kind, got {bad:?}"
    );

    assert!(matches!(
        send_cmd(
            &mut host,
            Command::ObserverWatch {
                watch_kind: "npc".to_owned(),
                target_id: "p2".to_owned(),
                watched: true,
            }
        ),
        Reply::ActionAck { .. }
    ));
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::ObserverPinReplay {
                replay_id: "rep_1".to_owned(),
                pinned: true,
            }
        ),
        Reply::ActionAck { .. }
    ));
    let h_saved = host.sim_hash();
    let Reply::SaveSnapshot { ttd2_base64, .. } = send_cmd(&mut host, Command::SaveSnapshot) else {
        panic!("expected SaveSnapshot");
    };
    let mut reloaded = SimHost::new(55);
    reloaded.attach_game_data(gd);
    let Reply::WorldSummary(ws) = send_cmd(
        &mut reloaded,
        Command::LoadTtd2 {
            base64_bytes: ttd2_base64,
        },
    ) else {
        panic!("expected WorldSummary");
    };
    assert_eq!(
        reloaded.watched_targets.get("p2").map(String::as_str),
        Some("person")
    );
    assert!(reloaded.pinned_replays.iter().any(|r| r == "rep_1"));
    assert_eq!(ws.sim_hash.to_u64(), Ok(h_saved));
}

#[test]
fn succeed_life_increments_fated_continue_generation() {
    let gd = load_gd();
    let (mut host, pid, _) = make_host_with_player(gd, 200.0);
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().karma = 1000;
    host.session_mut().fated_continue_generation = 1;

    for (heir_raw, expected_gen) in [(2_u32, 2_i64), (3_u32, 3_i64)] {
        let cur_pid = host
            .session()
            .player_id
            .parse::<PersonId>()
            .expect("current pid");
        let heir = PersonId::from_raw(heir_raw).expect("heir id");
        host.db_mut().upsert_person(
            heir,
            PersonRecord {
                id: heir.to_string(),
                name: format!("Heir {heir_raw}"),
                alive: true,
                age: 18.0,
                realm_index: 0,
                parent_id: Some(cur_pid.to_string()),
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
        let _ = host.db_mut().set_person_alive(cur_pid, false);
        host.session_mut().life_over = true;
        host.session_mut().playthrough_status = "succession".to_owned();
        let rep = send_cmd(
            &mut host,
            Command::SucceedLife {
                heir_id: Some(heir.to_string()),
                inherit_abode: None,
                reattune_abode: None,
                priority_item_ids: None,
                extra_perks: None,
                rebirth_name: None,
                rebirth_gender: None,
                rebirth_birth_mode: None,
                rebirth_origin_id: None,
                rebirth_custom_talents: None,
                rebirth_custom_purities: None,
                rebirth_custom_variants: None,
            },
        );
        assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");
        assert_eq!(host.session().fated_continue_generation, expected_gen);
        // Clear pending perk offer from heir succession before next life death.
        host.session_mut().pending_perk_offer.clear();
    }
    let _ = pid;
}

#[test]
fn frontend_quiet_preset_preserves_overrides_and_empty_pin_clear() {
    let mut host = SimHost::new(42);
    // 1) "quiet" preset with explicit watched_milestone: true MUST stay true, and "2x" -> "1x".
    let mut fe = FrontendBlock::default();
    fe.observer_auto_pause.preset = "quiet".to_owned();
    fe.observer_auto_pause.watched_milestone = true;
    fe.observer_auto_pause.era_shift = false;
    fe.observer_last_run_speed = "2x".to_owned();
    fe.outliner_pins = vec!["p100".to_owned()];
    fe.outliner_pins_structured = vec![OutlinerPinDto {
        kind: "person".to_owned(),
        id: "p100".to_owned(),
    }];
    let Reply::FrontendState { frontend: fe1 } =
        send_cmd(&mut host, Command::UpdateFrontend { frontend: fe })
    else {
        panic!("expected FrontendState");
    };
    assert_eq!(fe1.observer_auto_pause.preset, "quiet");
    assert!(fe1.observer_auto_pause.watched_milestone);
    assert!(!fe1.observer_auto_pause.era_shift);
    assert_eq!(fe1.observer_last_run_speed, "1x");
    assert_eq!(fe1.outliner_pins, vec!["p100".to_owned()]);

    // 2) Clearing flat outliner_pins to [] while stale outliner_pins_structured still holds p100
    // MUST clear both without resurrecting p100!
    let mut fe_clear = fe1;
    fe_clear.outliner_pins.clear();
    let Reply::FrontendState { frontend: fe2 } =
        send_cmd(&mut host, Command::UpdateFrontend { frontend: fe_clear })
    else {
        panic!("expected FrontendState");
    };
    assert!(fe2.outliner_pins.is_empty(), "pin must not resurrect");
    assert!(fe2.outliner_pins_structured.is_empty());
}

#[test]
fn co_reside_disable_calls_separate_dao_lu_and_clears_home() {
    let gd = load_gd();
    let (mut host, pid, _) = make_host_with_player(gd, 100.0);
    let sp = PersonId::from_raw(2).expect("p2");
    host.db_mut().upsert_person(
        sp,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Spouse".to_owned(),
            alive: true,
            location_id: Some("l1".to_owned()),
            spouse_id: Some("p1".to_owned()),
            ..PersonRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.spouse_id = Some("p2".to_owned());
    }
    let tid = TieId::from_raw(1).expect("t1");
    host.db_mut().upsert_tie(
        tid,
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            pin: Some(json!({"dao_lu": true})),
            ..TieRecord::default()
        },
    );

    assert!(matches!(
        send_cmd(
            &mut host,
            Command::CoResideDaoLu {
                target_id: "p2".to_owned(),
                enable: true,
            }
        ),
        Reply::ActionAck { .. }
    ));
    let sp_rec = host.db().people.get(sp).expect("spouse");
    assert_eq!(
        sp_rec
            .extras
            .get("co_residing_with")
            .and_then(Value::as_str),
        Some("p1")
    );
    assert_eq!(sp_rec.home_id.as_deref(), Some("l1"));

    assert!(matches!(
        send_cmd(
            &mut host,
            Command::CoResideDaoLu {
                target_id: "p2".to_owned(),
                enable: false,
            }
        ),
        Reply::ActionAck { .. }
    ));
    let sp_after = host.db().people.get(sp).expect("spouse after separate");
    assert!(sp_after.extras.get("co_residing_with").is_none());
    assert_ne!(sp_after.extras.get("co_residing"), Some(&Value::Bool(true)));
    assert_eq!(sp_after.home_id, None);
}

#[test]
fn quest_action_event_stage_triggers_stamped_pending_event() {
    let gd = load_gd();
    let (mut host, _, _) = make_host_with_player(gd, 100.0);
    for qid in ["q1", "q2"] {
        let mut fields = sim_core::OrdMap::new();
        fields.insert("id".to_owned(), json!(qid));
        fields.insert("player_id".to_owned(), json!("p1"));
        fields.insert("status".to_owned(), json!("active"));
        fields.insert("stage".to_owned(), json!(0));
        fields.insert("total_stages".to_owned(), json!(2));
        fields.insert("deadline_season".to_owned(), json!(99_999));
        fields.insert(
            "stages".to_owned(),
            json!([
                {"kind": "event", "place_id": "l1", "title": format!("Stage {qid}")},
                {"kind": "deliver", "place_id": "l1"}
            ]),
        );
        host.db_mut().quests.insert(
            qid.to_owned(),
            QuestRecord {
                id: qid.to_owned(),
                fields,
            },
        );
    }

    let rep = send_cmd(
        &mut host,
        Command::QuestAction {
            quest_id: "q1".to_owned(),
            action: "event".to_owned(),
        },
    );
    assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");
    assert_eq!(
        host.session()
            .pending_event
            .get("quest_id")
            .and_then(Value::as_str),
        Some("q1")
    );
    let ev_id = host
        .session()
        .pending_event
        .get("id")
        .or_else(|| host.session().pending_event.get("event_id"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let res = send_cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: ev_id,
            choice_id: "choice_0".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
    );
    assert!(matches!(res, Reply::ActionAck { .. }), "got {res:?}");
    assert_eq!(
        host.db()
            .quests
            .get("q1")
            .and_then(|q| q.fields.get("stage"))
            .and_then(Value::as_u64),
        Some(1),
        "resolving stamped event must advance q1"
    );
    assert_eq!(
        host.db()
            .quests
            .get("q2")
            .and_then(|q| q.fields.get("stage"))
            .and_then(Value::as_u64),
        Some(0),
        "unrelated event-stage quest q2 must not advance"
    );
}

#[test]
fn wave27r_travel_talismans_clear_when_untoggled_and_retreat_wake_six_keys() {
    let gd = load_gd();
    let (mut host, pid, _) = make_host_with_player(gd, 500.0);
    // Toggle travel talismans on, then untoggle via empty vec -> must clear stale booleans.
    host.apply_turn_verb_travel_opts(
        Some("safest"),
        Some(&["suc_dia".to_owned(), "an_than".to_owned()]),
    );
    let p_on = host.db().people.get(pid).expect("player");
    assert_eq!(
        p_on.extras
            .get("travel_route_posture")
            .and_then(Value::as_str),
        Some("safest")
    );
    assert_eq!(
        p_on.extras
            .get("utility_talisman:travel")
            .and_then(Value::as_bool),
        Some(true)
    );
    assert_eq!(
        p_on.extras
            .get("utility_talisman:conceal")
            .and_then(Value::as_bool),
        Some(true)
    );
    host.apply_turn_verb_travel_opts(Some("fastest"), Some(&[]));
    let p_off = host.db().people.get(pid).expect("player");
    assert!(!p_off.extras.contains_key("utility_talisman:travel"));
    assert!(!p_off.extras.contains_key("utility_talisman:conceal"));

    // All 6 granular retreat wake keys persist and surface on WorldSummaryView.
    let rep = send_cmd(
        &mut host,
        Command::SetRetreatWakePrefs {
            wake_on_event: false,
            wake_on_season_cap: true,
            max_seasons: 12,
            wake_quest_deadline: Some(false),
            wake_heart_demon: Some(false),
            wake_watched_auction: Some(false),
            wake_upkeep_shortfall: Some(false),
            wake_open_secret_realm: Some(false),
            wake_ripe_herb: Some(true),
        },
    );
    assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");
    let ws = host.world_summary();
    assert!(
        ws.retreat_wake_on_event,
        "ripe_herb=true must keep wake_on_event active"
    );
    assert_eq!(ws.retreat_wake_ripe_herb, Some(true));
    assert_eq!(ws.retreat_wake_quest_deadline, Some(false));
    assert_eq!(ws.retreat_wake_heart_demon, Some(false));
    assert_eq!(ws.retreat_wake_watched_auction, Some(false));
    assert_eq!(ws.retreat_wake_upkeep_shortfall, Some(false));
    assert_eq!(ws.retreat_wake_open_secret_realm, Some(false));
}

#[test]
fn wave27r_watch_auction_lot_star_and_session_watch_align() {
    let gd = load_gd();
    let (mut host, _, _) = make_host_with_player(gd, 500.0);
    let aid = sim_core::AuctionId::from_u32(1).expect("aid");
    host.db_mut().auctions.insert(
        aid,
        sim_data::AuctionRecord {
            id: "c1".to_owned(),
            place_id: "l1".to_owned(),
            place_name: "Test Hall".to_owned(),
            status: "announced".to_owned(),
            year: 1,
            season: 0,
            lots: vec![json!({"lot_id": "lot_1", "name": "Jade Sword", "reserve": 100.0})],
            ..sim_data::AuctionRecord::default()
        },
    );
    // Star lot_1 -> must appear watched in AuctionDetailView without flipping session_watched.
    let rep = send_cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "watch_auction".to_owned(),
            auction_id: "c1".to_owned(),
            lot_id: Some("lot_1".to_owned()),
            bid_lt: None,
            watch: Some(true),
        },
    );
    assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");
    let view = match host.dispatch_view(sim_api::ViewReq::AuctionDetail {
        auction_id: Some("c1".to_owned()),
    }) {
        Reply::AuctionDetail(v) => v,
        other => panic!("expected AuctionDetail, got {other:?}"),
    };
    assert!(!view.session_watched);
    assert!(
        view.lots[0].watched,
        "lot_1 must be watched via Array/Object unified store"
    );

    // Watch session (lot_id: None) -> must set session_watched via observer_watch.
    let rep2 = send_cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "watch_auction".to_owned(),
            auction_id: "c1".to_owned(),
            lot_id: None,
            bid_lt: None,
            watch: Some(true),
        },
    );
    assert!(matches!(rep2, Reply::ActionAck { .. }), "got {rep2:?}");
    let view2 = match host.dispatch_view(sim_api::ViewReq::AuctionDetail {
        auction_id: Some("c1".to_owned()),
    }) {
        Reply::AuctionDetail(v) => v,
        other => panic!("expected AuctionDetail, got {other:?}"),
    };
    assert!(view2.session_watched);
}

#[test]
fn wave27r_gp_owner_vs_visitor_pass_and_debug_stage_and_quest_decline() {
    let gd = load_gd();
    let (mut host, pid, _) = make_host_with_player(gd, 500.0);
    host.db_mut().provinces.insert(
        sim_core::ProvinceId::from_u32(1).expect("v1"),
        sim_data::ProvinceRecord {
            id: "v1".to_owned(),
            name: "Test Province".to_owned(),
            region_id: "r1".to_owned(),
            places: vec!["l1".to_owned()],
            ..sim_data::ProvinceRecord::default()
        },
    );
    // 1) Visitor personal pass toggle on a GP owned by someone else.
    host.db_mut().great_projects.insert(
        "l1".to_owned(),
        sim_data::GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            province_id: "v1".to_owned(),
            kind: "dan_lo".to_owned(),
            stage: 2,
            standing_state: "intact".to_owned(),
            work_phase: "idle".to_owned(),
            owner_player_id: Some("p99".to_owned()),
            ..sim_data::GreatProjectRecord::default()
        },
    );
    // Visitor cannot toggle public_access.
    let rep_pub = send_cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: "l1".to_owned(),
            action: "toggle_public_access:false".to_owned(),
            amount_lt: 0.0,
        },
    );
    assert!(matches!(rep_pub, Reply::Error { ref error } if error.code == "forbidden"));
    // Visitor CAN toggle their own personal pass when GP is complete and open (`RC-W5AR5-05`),
    // while incomplete monuments (`stage: 2 < max_stages: 3`) are refused with `monument_incomplete`.
    if let Some(gp) = host.db_mut().great_projects.get_mut("l1") {
        gp.owner_player_id = None;
    }
    let rep_inc = send_cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: "l1".to_owned(),
            action: "toggle_pass:true".to_owned(),
            amount_lt: 0.0,
        },
    );
    assert!(matches!(rep_inc, Reply::Error { ref error } if error.code == "monument_incomplete"));
    if let Some(gp) = host.db_mut().great_projects.get_mut("l1") {
        gp.stage = 3;
    }
    let rep_pass = send_cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: "l1".to_owned(),
            action: "toggle_pass:true".to_owned(),
            amount_lt: 0.0,
        },
    );
    assert!(
        matches!(rep_pass, Reply::ActionAck { .. }),
        "got {rep_pass:?}"
    );
    let pv = match host.dispatch_view(sim_api::ViewReq::ProvinceDetail {
        province_id: "v1".to_owned(),
    }) {
        Reply::ProvinceDetail(v) => v,
        other => panic!("expected ProvinceDetail, got {other:?}"),
    };
    assert!(
        pv.great_projects
            .iter()
            .any(|g| g.place_id == "l1" && g.player_pass_active),
        "visitor personal pass must reflect player_pass_active == true"
    );

    // 2) Debug console advance_realm parses stage from args.text.
    let _ = send_cmd(&mut host, Command::EnableSandboxMode);
    let rep_gm = send_cmd(
        &mut host,
        Command::GodModeOp {
            op: "advance_realm".to_owned(),
            target_id: Some(pid.to_string()),
            secondary_id: None,
            amount: Some(2.0),
            text: Some("late".to_owned()),
            flag: None,
            params: None,
        },
    );
    assert!(matches!(rep_gm, Reply::ActionAck { .. }), "got {rep_gm:?}");
    let p_after = host.db().people.get(pid).expect("player");
    assert_eq!(p_after.realm_index, 2);
    assert_eq!(p_after.stage, 2);

    // 3) Quests decline filters board_offers and NEVER abandons an active quest.
    host.db_mut().quest_boards.insert(
        "l1".to_owned(),
        sim_data::QuestBoardRecord {
            place_id: "l1".to_owned(),
            slots: vec![json!({"id": "offer_42", "title": "Herb Run", "reward_lt": 50.0})],
            ..sim_data::QuestBoardRecord::default()
        },
    );
    let mut active_fields = sim_core::OrdMap::new();
    active_fields.insert("id".to_owned(), json!("q_active"));
    active_fields.insert("player_id".to_owned(), json!(pid.to_string()));
    active_fields.insert("status".to_owned(), json!("active"));
    host.db_mut().quests.insert(
        "q_active".to_owned(),
        QuestRecord {
            id: "q_active".to_owned(),
            fields: active_fields,
        },
    );
    let rep_dec = send_cmd(
        &mut host,
        Command::QuestAction {
            quest_id: "offer_42".to_owned(),
            action: "decline".to_owned(),
        },
    );
    assert!(
        matches!(rep_dec, Reply::ActionAck { .. }),
        "got {rep_dec:?}"
    );
    let qv = match host.dispatch_view(sim_api::ViewReq::QuestsState) {
        Reply::QuestsState(v) => v,
        other => panic!("expected QuestsState, got {other:?}"),
    };
    assert!(
        !qv.board_offers.iter().any(|o| o.offer_id == "offer_42"),
        "declined offer must be filtered out of QuestsView.board_offers"
    );
    let rep_act_dec = send_cmd(
        &mut host,
        Command::QuestAction {
            quest_id: "q_active".to_owned(),
            action: "decline".to_owned(),
        },
    );
    assert!(
        matches!(rep_act_dec, Reply::Error { ref error } if error.code == "quest_already_active"),
        "decline must NEVER abandon an active quest, got {rep_act_dec:?}"
    );
    assert_eq!(
        host.db()
            .quests
            .get("q_active")
            .and_then(|q| q.fields.get("status"))
            .and_then(Value::as_str),
        Some("active")
    );
    // Declining a non-existent quest/offer must fail with `quest_not_found` (v1 `quest_service.gd:470-477`).
    let rep_missing = send_cmd(
        &mut host,
        Command::QuestAction {
            quest_id: "q_missing".to_owned(),
            action: "decline".to_owned(),
        },
    );
    assert!(
        matches!(rep_missing, Reply::Error { ref error } if error.code == "quest_not_found"),
        "declining a missing quest must fail with quest_not_found, got {rep_missing:?}"
    );
    assert!(
        !host
            .db()
            .people
            .get(pid)
            .and_then(|p| p.extras.get("declined_quest_offers"))
            .and_then(Value::as_array)
            .is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some("q_missing"))),
        "missing quest_id must not pollute declined_quest_offers"
    );
}

#[test]
fn wave27r_succession_reattune_abode_and_rebirth_work_end_to_end() {
    let gd = load_gd();
    let (mut host, pid, _) = make_host_with_player(gd, 5_000.0);
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().karma = 20;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.abode_grade = Some(3);
        p.home_id = Some("l1".to_owned());
    }
    if let Some(pl) = host
        .db_mut()
        .places
        .get_mut(sim_core::PlaceId::from_u32(1).expect("l1"))
    {
        pl.qi = Some(json!({"abode": {"owner": pid.to_string(), "grade": 3, "state": "claimed"}}));
    }
    let heir = PersonId::from_u32(90).expect("heir");
    host.db_mut().upsert_person(
        heir,
        PersonRecord {
            id: heir.to_string(),
            name: "Heir One".to_owned(),
            alive: true,
            age: 20.0,
            realm_index: 0,
            parent_id: Some(pid.to_string()),
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    let _ = host.db_mut().set_person_alive(pid, false);
    host.session_mut().life_over = true;
    host.session_mut().playthrough_status = "succession".to_owned();

    // 1) Re-attune abode on heir succession -> keeps full grade 3 (instead of 2) and burns 200 LT fee.
    let rep = send_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: Some(heir.to_string()),
            inherit_abode: Some(true),
            reattune_abode: Some(true),
            priority_item_ids: None,
            extra_perks: None,
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    );
    assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");
    let hp = host.db().people.get(heir).expect("heir");
    assert_eq!(
        hp.abode_grade,
        Some(3),
        "reattune_abode must preserve full grade 3"
    );
    assert_eq!(
        hp.extras.get("abode_reattuned").and_then(Value::as_bool),
        Some(true)
    );
    assert!(
        !hp.extras.contains_key("abode_reattune_needed"),
        "instant re-attunement must clear pending reattune flag"
    );

    // 2) Die again and test Rebirth with custom talents when heir_id is None!
    host.session_mut().pending_perk_offer.clear();
    let _ = host.db_mut().set_person_alive(heir, false);
    host.session_mut().life_over = true;
    host.session_mut().playthrough_status = "succession".to_owned();
    let mut custom_t = std::collections::BTreeMap::new();
    custom_t.insert("ngo_tinh".to_owned(), 91.0);
    let rep_rb = send_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: None,
            inherit_abode: Some(false),
            reattune_abode: Some(false),
            priority_item_ids: None,
            extra_perks: Some(1),
            rebirth_name: Some("Phoenix Reborn".to_owned()),
            rebirth_gender: Some("f".to_owned()),
            rebirth_birth_mode: Some("tu_dinh".to_owned()),
            rebirth_origin_id: Some("gia_toc".to_owned()),
            rebirth_custom_talents: Some(Box::new(custom_t)),
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    );
    assert!(matches!(rep_rb, Reply::ActionAck { .. }), "got {rep_rb:?}");
    assert!(!host.session().life_over);
    assert_eq!(host.session().playthrough_status, "active");
    let new_pid: PersonId = host.session().player_id.parse().expect("new pid");
    assert_ne!(new_pid, heir);
    let rp = host.db().people.get(new_pid).expect("reborn person");
    assert_eq!(rp.name, "Phoenix Reborn");
    assert_eq!(rp.birth_mode.as_deref(), Some("tu_dinh"));
    assert_eq!(rp.origin.as_deref(), Some("gia_toc"));
    assert_eq!(rp.thien_phu.as_ref().map(|t| t.ngo_tinh), Some(91.0));
}

#[test]
fn wave27r_resolve_event_choice_consumes_check_talisman() {
    let gd = load_gd();
    let (mut host, pid, _) = make_host_with_player(gd, 500.0);
    let tid = sim_core::ItemId::from_u32(77).expect("tid");
    host.db_mut().upsert_item(
        tid,
        sim_data::ItemRecord {
            id: tid.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("talisman".to_owned()),
            template_id: Some("an_than".to_owned()),
            name: Some("Ẩn Thân Phù".to_owned()),
            qty: Some(2.0),
            tier: Some(1),
            ..sim_data::ItemRecord::default()
        },
    );
    let live = sim_story::events::stories::LiveEvent {
        template_id: "ev_test_check".to_owned(),
        root_id: pid.to_string(),
        title: "Hidden Trail".to_owned(),
        text: "Slip past the patrol.".to_owned(),
        choices: vec![sim_story::events::stories::EventChoice {
            id: "choice_0".to_owned(),
            label: "Sneak past".to_owned(),
            check: sim_story::events::stories::EventCheck::Stat {
                stat: "than_hon".to_owned(),
                difficulty: 50.0,
                evade: true,
                evade_kind: "hide".to_owned(),
            },
            on_success: sim_story::events::stories::ChoiceOutcome {
                text: "Slipped away.".to_owned(),
                effects: Vec::new(),
            },
            on_failure: sim_story::events::stories::ChoiceOutcome {
                text: "Spotted.".to_owned(),
                effects: Vec::new(),
            },
            ..sim_story::events::stories::EventChoice::default()
        }],
        ..sim_story::events::stories::LiveEvent::default()
    };
    host.session_mut().pending_event = serde_json::to_value(&live).expect("serialize live event");
    let rep = send_cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "ev_test_check".to_owned(),
            choice_id: "choice_0".to_owned(),
            use_check_talisman: Some(true),
            prep_preset: None,
        },
    );
    assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");
    assert_eq!(
        host.db().items.get(tid).and_then(|it| it.qty),
        Some(1.0),
        "use_check_talisman == true must consume 1 check talisman"
    );
    assert!(
        !host
            .db()
            .people
            .get(pid)
            .expect("player")
            .extras
            .contains_key("utility_talisman:event"),
        "transient utility_talisman:event flag must be cleared after resolution"
    );
}
