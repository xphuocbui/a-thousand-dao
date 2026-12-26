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
