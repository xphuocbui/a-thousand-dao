//! `T-062` (`RC-041`): `QuestSummaryDto.target_place_id` resolves from `stages[stage_idx]`
//! instead of staying stuck on top-level `place_id`.

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{PersonId, PlaceId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{FsAssetSource, GameData, PersonRecord, PlaceRecord, QuestRecord};
use sim_session::SimHost;
use sim_session::views::story::build_quests_state_for_locale;
use sim_state::{Holder, MoneyCause, SessionState, WorldDb};

fn nz(n: u32) -> NonZeroU32 {
    NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN)
}

fn load_gd() -> Result<Arc<GameData>, String> {
    static CELL: OnceLock<Arc<GameData>> = OnceLock::new();
    if let Some(d) = CELL.get() {
        return Ok(d.clone());
    }
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let loaded =
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| e.to_string())?);
    let _ = CELL.set(loaded.clone());
    Ok(loaded)
}

fn send_cmd(host: &mut SimHost, command: Command, locale: &str) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some(locale.to_owned()),
    };
    let bytes = serde_json::to_vec(&req).unwrap_or_default();
    serde_json::from_slice(&host.post(&bytes)).unwrap_or_else(|e| Reply::Error {
        error: sim_api::WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
}

fn mk_host_with_player_and_elder(
    seed: u64,
    player_vit: f64,
    dao_tam: f64,
    purse: f64,
) -> Result<SimHost, String> {
    let g = load_gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g);
    let p1 = PersonId::new(nz(1));
    let p_elder = PersonId::new(nz(2));
    let l1 = PlaceId::new(nz(1));
    let l2 = PlaceId::new(nz(2));

    host.db_mut().upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Ancient Ruin".to_owned(),
            kind: Some("ruin".to_owned()),
            ..PlaceRecord::default()
        },
    );
    host.db_mut().upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Elder Peak".to_owned(),
            kind: Some("great_seat".to_owned()),
            ..PlaceRecord::default()
        },
    );

    let player: PersonRecord = serde_json::from_value(json!({
        "id": "p1", "name": "Lý Thanh Phong", "alive": true, "is_player": true,
        "age": 22.0, "realm_index": 0, "level": 5, "stage": 1, "vitality": player_vit,
        "location_id": "l1", "home_id": "l1",
        "thien_phu": {
            "ngo_tinh": 50.0, "can_cot": 50.0, "than_hon": 50.0,
            "khi_van": 50.0, "dao_tam": dao_tam, "mi_luc": 50.0, "nghi_luc": 50.0
        }
    }))
    .map_err(|e| e.to_string())?;
    let elder: PersonRecord = serde_json::from_value(json!({
        "id": "p2", "name": "Hóa Thần Trưởng Lão", "alive": true, "is_player": false,
        "age": 200.0, "realm_index": 4, "level": 10, "stage": 3, "vitality": 1.0,
        "power": 500000.0, "location_id": "l2", "home_id": "l2",
        "formations": {"tu_linh": 3},
        "thien_phu": {
            "ngo_tinh": 95.0, "can_cot": 95.0, "than_hon": 95.0,
            "khi_van": 95.0, "dao_tam": 95.0, "mi_luc": 95.0, "nghi_luc": 95.0
        }
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(p1, player);
    host.db_mut().upsert_person(p_elder, elder);
    host.db_mut().ledger.set_player_id_raw(Some(p1));
    host.db_mut().rebuild_indices();
    let _ = host
        .db_mut()
        .ledger
        .mint(&Holder::Player, purse, &MoneyCause::Custom("test".into()));
    let _ = host.db_mut().ledger.mint(
        &Holder::Npc(p_elder),
        10_000.0,
        &MoneyCause::Custom("test".into()),
    );
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    Ok(host)
}

fn seed_player_child(host: &mut SimHost) -> Result<PersonId, String> {
    let p_child = PersonId::new(nz(3));
    let child: PersonRecord = serde_json::from_value(json!({
        "id": "p3", "name": "Lý Tiểu Nhi", "alive": true, "is_player": false,
        "age": 18.0, "realm_index": 0, "level": 3, "stage": 1, "vitality": 1.0,
        "parent_id": "p1", "location_id": "l1", "home_id": "l1"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(p_child, child);
    host.db_mut().rebuild_indices();
    Ok(p_child)
}

#[test]
fn t062_quest_summary_resolves_target_place_id_from_active_stage() -> Result<(), String> {
    let mut db = WorldDb::default();
    db.places.insert(
        PlaceId::new(nz(1)),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Origin Town".to_owned(),
            links: vec![PlaceLinkEntry {
                to: "l2".to_owned(),
                seasons: 2.0,
                kind: "road".to_owned(),
                km: 200.0,
            }],
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        PlaceId::new(nz(2)),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Distant Peak".to_owned(),
            links: vec![PlaceLinkEntry {
                to: "l1".to_owned(),
                seasons: 2.0,
                kind: "road".to_owned(),
                km: 200.0,
            }],
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        PlaceId::new(nz(3)),
        PlaceRecord {
            id: "l3".to_owned(),
            name: "NPC Sanctuary".to_owned(),
            ..PlaceRecord::default()
        },
    );
    db.upsert_person(
        PersonId::new(nz(1)),
        PersonRecord {
            id: "p1".to_owned(),
            name: "Player".to_owned(),
            alive: true,
            is_player: true,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        PersonId::new(nz(2)),
        PersonRecord {
            id: "p2".to_owned(),
            name: "Contact".to_owned(),
            alive: true,
            location_id: Some("l3".to_owned()),
            ..PersonRecord::default()
        },
    );

    let mut q = QuestRecord {
        id: "q_stage_loc".to_owned(),
        ..QuestRecord::default()
    };
    q.fields.insert("player_id".to_owned(), json!("p1"));
    q.fields.insert("status".to_owned(), json!("active"));
    q.fields
        .insert("title".to_owned(), json!("Multi-stage Commission"));
    q.fields.insert("place_id".to_owned(), json!("l1"));
    q.fields.insert("stage".to_owned(), json!(0));
    q.fields.insert("total_stages".to_owned(), json!(3));
    q.fields.insert(
        "stages".to_owned(),
        json!([
            {"kind": "visit", "place_id": "l1", "title": "Meet steward at origin"},
            {"kind": "event", "place_id": "l2", "title": "Investigate distant peak"},
            {"kind": "visit", "target_id": "p2", "title": "Report to roaming contact"}
        ]),
    );
    db.quests.insert(q.id.clone(), q);

    let session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };

    // Stage 0 -> l1 (player is on site).
    let v0 = build_quests_state_for_locale(&session, &db, None, "en");
    assert_eq!(v0.active_quests.len(), 1);
    assert_eq!(v0.active_quests[0].target_place_id.as_deref(), Some("l1"));
    assert_eq!(v0.active_quests[0].on_site, Some(true));

    // Stage 1 -> l2 (player is NOT on site; travel_seasons == 2.0).
    db.quests
        .get_mut("q_stage_loc")
        .ok_or_else(|| "missing q".to_owned())?
        .fields
        .insert("stage".to_owned(), json!(1));
    let v1 = build_quests_state_for_locale(&session, &db, None, "en");
    assert_eq!(v1.active_quests[0].target_place_id.as_deref(), Some("l2"));
    assert_eq!(v1.active_quests[0].on_site, Some(false));
    assert_eq!(v1.active_quests[0].travel_seasons, Some(2.0));

    // Stage 2 (no explicit place_id, bound target_id = p2 at l3) -> l3.
    db.quests
        .get_mut("q_stage_loc")
        .ok_or_else(|| "missing q".to_owned())?
        .fields
        .insert("stage".to_owned(), json!(2));
    let v2 = build_quests_state_for_locale(&session, &db, None, "en");
    assert_eq!(v2.active_quests[0].target_place_id.as_deref(), Some("l3"));
    assert_eq!(v2.active_quests[0].on_site, Some(false));
    Ok(())
}

/// `RC-W2D-01` (P0): `qev_arch_ambush` stages must NEVER duel the quest's own friendly issuer
/// (even a Realm-4 elder across the map) and must NEVER frame the issuer as killer on lethal failure.
#[test]
fn t062_rc_w2d_01_ambush_stage_never_duels_or_blames_quest_issuer() -> Result<(), String> {
    let p_elder = PersonId::new(nz(2));
    let seed_quest = |host: &mut SimHost| {
        let mut q = QuestRecord {
            id: "q_ruin_ambush".to_owned(),
            ..QuestRecord::default()
        };
        q.fields.insert("player_id".to_owned(), json!("p1"));
        q.fields.insert("status".to_owned(), json!("active"));
        q.fields
            .insert("template_id".to_owned(), json!("qt_ordinary_ruin_survey"));
        q.fields.insert("kind".to_owned(), json!("ordinary"));
        q.fields
            .insert("title".to_owned(), json!("Khảo sát di tích"));
        q.fields.insert("place_id".to_owned(), json!("l1"));
        q.fields.insert("issuer_id".to_owned(), json!("p2"));
        q.fields.insert("stage".to_owned(), json!(2));
        q.fields.insert("total_stages".to_owned(), json!(4));
        q.fields.insert("realm_index".to_owned(), json!(0));
        q.fields.insert(
            "stages".to_owned(),
            json!([
                {"kind": "visit", "place_id": "l1", "title": "Đến di tích"},
                {"kind": "mission", "place_id": "l1", "title": "Khảo sát ngoài"},
                {
                    "kind": "event",
                    "event_id": "qev_arch_ambush",
                    "place_id": "l1",
                    "title": "Phá giải cơ quan ngoài",
                    "text": "Mở một hộp đá cổ và rút lui an toàn."
                },
                {"kind": "event", "event_id": "qev_arch_ally_aid", "place_id": "l2", "title": "Trình bản đồ"}
            ]),
        );
        host.db_mut().quests.insert(q.id.clone(), q);
    };

    let mut wins = 0usize;
    let mut failing_seed: Option<u64> = None;
    for seed in 1..=30u64 {
        let mut host = mk_host_with_player_and_elder(seed * 97 + 13, 1.0, 50.0, 500.0)?;
        seed_quest(&mut host);

        let r_trig = send_cmd(
            &mut host,
            Command::QuestAction {
                quest_id: "q_ruin_ambush".to_owned(),
                action: "event".to_owned(),
            },
            "en",
        );
        assert!(
            matches!(r_trig, Reply::ActionAck { .. }),
            "trigger failed: {r_trig:?}"
        );
        let pe = host.session().pending_event.clone();
        assert_eq!(
            pe.get("npc_id").and_then(Value::as_str),
            Some(""),
            "qev_arch_ambush must not fall back to friendly issuer_id"
        );
        assert_eq!(
            pe.get("choices")
                .and_then(|c| c.get(0))
                .and_then(|c| c.get("check"))
                .and_then(|c| c.get("enemy_id"))
                .and_then(Value::as_str),
            Some("synthetic"),
            "qev_arch_ambush Choice 0 must use synthetic combat"
        );

        let ev_id = pe
            .get("template_id")
            .or_else(|| pe.get("id"))
            .and_then(Value::as_str)
            .unwrap_or("qev_arch_ambush")
            .to_owned();
        let r_res = send_cmd(
            &mut host,
            Command::ResolveEventChoice {
                event_id: ev_id,
                choice_id: "choice_0".to_owned(),
                prep_preset: None,
                use_check_talisman: None,
            },
            "en",
        );
        assert!(
            matches!(r_res, Reply::ActionAck { .. }),
            "resolve failed: {r_res:?}"
        );

        let elder = host.db().people.get(p_elder).ok_or("elder")?;
        assert!(
            (elder.age - 200.0).abs() < 1e-6,
            "friendly elder must suffer 0 lifespan/age mutation"
        );
        assert!(
            (host.db().ledger.balance(&Holder::Npc(p_elder)) - 10_000.0).abs() < 1e-6,
            "friendly elder must suffer 0 stone/fuel delta"
        );
        assert!(
            elder.fight_meters.is_none(),
            "friendly elder must suffer 0 fight_meters mutation"
        );

        let player_vit_after = host
            .db()
            .people
            .get(PersonId::new(nz(1)))
            .ok_or("p1")?
            .vitality;
        if player_vit_after >= 0.99 {
            wins += 1;
        } else if failing_seed.is_none() {
            failing_seed = Some(seed * 97 + 13);
        }
    }
    assert!(
        wins >= 5,
        "Realm-0 player must win a healthy synthetic ambush fraction (>= 5/30), got {wins}/30"
    );

    // Lethal failure check: verify elder is NEVER framed as killer when ambush failure kills player.
    let fail_seed = failing_seed.ok_or("expected at least 1 failing seed in 30 draws")?;
    let mut lethal_host = mk_host_with_player_and_elder(fail_seed, 0.04, 50.0, 500.0)?;
    let p_child = seed_player_child(&mut lethal_host)?;
    seed_quest(&mut lethal_host);
    let _ = send_cmd(
        &mut lethal_host,
        Command::QuestAction {
            quest_id: "q_ruin_ambush".to_owned(),
            action: "event".to_owned(),
        },
        "en",
    );
    let ev_id = lethal_host
        .session()
        .pending_event
        .get("template_id")
        .or_else(|| lethal_host.session().pending_event.get("id"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let r_lethal = send_cmd(
        &mut lethal_host,
        Command::ResolveEventChoice {
            event_id: ev_id,
            choice_id: "choice_0".to_owned(),
            prep_preset: None,
            use_check_talisman: None,
        },
        "en",
    );
    assert!(
        matches!(r_lethal, Reply::ActionAck { .. }),
        "lethal resolve failed: {r_lethal:?}"
    );
    assert!(
        lethal_host.session().life_over,
        "0.04 vitality - 8% must be lethal"
    );
    let p1_dead = lethal_host
        .db()
        .people
        .get(PersonId::new(nz(1)))
        .ok_or("p1")?;
    assert!(!p1_dead.alive);
    assert!(
        p1_dead.extras.get("last_death_killer").is_none(),
        "friendly quest issuer must never be recorded in last_death_killer: {:?}",
        p1_dead.extras.get("last_death_killer")
    );
    assert!(
        p1_dead.extras.get("killer_id").is_none(),
        "legacy killer_id fallback must remain absent"
    );
    assert!(
        lethal_host.db().tie_by_pair(p_child, p_elder).is_none(),
        "S8b_ties death inheritance must not create a blood feud against innocent quest issuer p2"
    );
    let story_ev = lethal_host
        .db()
        .events
        .iter()
        .find(|(_, ev)| ev.event_type.as_deref() == Some("story"))
        .map(|(_, ev)| ev)
        .ok_or("expected story chronicle row for ambush resolution")?;
    assert!(
        !story_ev.people.iter().any(|v| v.as_str() == Some("p2")),
        "ambush story chronicle must not implicate friendly quest issuer p2: {:?}",
        story_ev.people
    );
    Ok(())
}

/// `RC-W2D-03` (P1): Lethal failure on a quest `"event"` stage must NOT advance the quest,
/// must NOT pay stage rewards, and must NOT log `"quest_completed"` post-mortem.
#[test]
fn t062_rc_w2d_03_lethal_quest_stage_does_not_advance_or_pay_quest() -> Result<(), String> {
    let p_elder = PersonId::new(nz(2));
    let mut lethal_checked = false;
    for seed in 1..=30u64 {
        let mut host = mk_host_with_player_and_elder(seed * 31 + 7, 0.03, 0.0, 100.0)?;
        let p_child = seed_player_child(&mut host)?;
        let mut q = QuestRecord {
            id: "q_lethal_stage".to_owned(),
            ..QuestRecord::default()
        };
        q.fields.insert("player_id".to_owned(), json!("p1"));
        q.fields.insert("status".to_owned(), json!("active"));
        q.fields
            .insert("template_id".to_owned(), json!("qt_errand_herb_gathering"));
        q.fields.insert("kind".to_owned(), json!("errand"));
        q.fields
            .insert("title".to_owned(), json!("Thu hái cẩn trọng"));
        q.fields.insert("place_id".to_owned(), json!("l1"));
        q.fields.insert("issuer_id".to_owned(), json!("p2"));
        q.fields.insert("stage".to_owned(), json!(0));
        q.fields.insert("total_stages".to_owned(), json!(1));
        q.fields.insert("realm_index".to_owned(), json!(0));
        q.fields.insert("stage_pays".to_owned(), json!([500.0]));
        q.fields.insert("reward_stones".to_owned(), json!(500.0));
        q.fields.insert(
            "stages".to_owned(),
            json!([{
                "kind": "event",
                "event_id": "qev_arch_skill_check",
                "place_id": "l1",
                "title": "Thu hái cẩn trọng",
                "text": "Xử lý chướng khí và hái lấy phần thảo dược nguyên vẹn.",
                "rewards": [{"type": "linh_thach", "amount": 500.0}]
            }]),
        );
        host.db_mut().quests.insert(q.id.clone(), q);

        let r_trig = send_cmd(
            &mut host,
            Command::QuestAction {
                quest_id: "q_lethal_stage".to_owned(),
                action: "event".to_owned(),
            },
            "vi",
        );
        assert!(matches!(r_trig, Reply::ActionAck { .. }));
        assert_eq!(
            host.session()
                .pending_event
                .get("npc_id")
                .and_then(Value::as_str),
            Some("p2"),
            "qev_arch_skill_check keeps npc_id=p2 for C0 rel_effect"
        );
        let ev_id = host
            .session()
            .pending_event
            .get("template_id")
            .or_else(|| host.session().pending_event.get("id"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let r_res = send_cmd(
            &mut host,
            Command::ResolveEventChoice {
                event_id: ev_id,
                choice_id: "choice_1".to_owned(),
                prep_preset: None,
                use_check_talisman: None,
            },
            "vi",
        );
        assert!(
            matches!(r_res, Reply::ActionAck { .. }),
            "skill check resolve failed: {r_res:?}"
        );

        if host.session().life_over {
            lethal_checked = true;
            let p1_dead = host.db().people.get(PersonId::new(nz(1))).ok_or("p1")?;
            assert!(!p1_dead.alive);
            // `RC-W2D1R2-02`: lethal self-inflicted skill-check failure must NOT frame the
            // friendly quest issuer `p2` as killer or spawn blood-feud ties for child `p3`.
            assert!(
                p1_dead.extras.get("last_death_killer").is_none(),
                "lethal qev_arch_skill_check must not record friendly issuer p2 as killer: {:?}",
                p1_dead.extras.get("last_death_killer")
            );
            assert!(
                host.db().tie_by_pair(p_child, p_elder).is_none(),
                "S8b_ties must not create a blood feud against innocent quest issuer p2 on qev_arch_skill_check death"
            );
            assert!(
                (host.db().ledger.balance(&Holder::Player) - 100.0).abs() < 1e-6,
                "dying player must receive 0 quest stage reward stones"
            );
            let q_after = host.db().quests.get("q_lethal_stage").ok_or("q")?;
            assert_eq!(
                q_after.fields.get("status").and_then(Value::as_str),
                Some("active"),
                "lethal quest event must not mark quest completed"
            );
            assert_eq!(
                q_after.fields.get("stage").and_then(Value::as_u64),
                Some(0),
                "lethal quest event must not advance stage"
            );
            assert!(
                !host
                    .db()
                    .events
                    .iter()
                    .any(|(_, ev)| ev.event_type.as_deref() == Some("quest_completed")),
                "must not log quest_completed post-mortem"
            );
            // Also verify `RC-W2D-02` zh_CN text_params stamped on qev_ chronicle row.
            assert!(
                host.db().events.iter().any(|(_, ev)| {
                    ev.event_type.as_deref() == Some("story")
                        && ev
                            .text_params
                            .as_ref()
                            .and_then(|tp| tp.get("zh_CN"))
                            .and_then(Value::as_str)
                            .is_some_and(|s| !s.is_empty())
                }),
                "qev_ story chronicle row must include zh_CN text_params"
            );
            break;
        }
    }
    assert!(
        lethal_checked,
        "expected at least one failing dao_tam=0.0 check across 30 seeds"
    );
    Ok(())
}

/// `RC-W2D1R2-02` (P1 positive guard): a real hostile adversary duel on a non-archetype quest
/// stage must STILL record `last_death_killer == Some("p9")` and inherit a blood feud on `(p3, p9)`
/// while leaving innocent quest issuer `p2` untouched.
#[test]
fn t062_rc_w2d1r2_02_hostile_quest_adversary_still_records_killer_and_feud() -> Result<(), String> {
    let p_elder = PersonId::new(nz(2));
    let p_adv = PersonId::new(nz(9));
    let mut host = mk_host_with_player_and_elder(707_062, 0.03, 50.0, 100.0)?;
    let p_child = seed_player_child(&mut host)?;

    let adversary: PersonRecord = serde_json::from_value(json!({
        "id": "p9", "name": "Huyết Sát Ma Tu", "alive": true, "is_player": false,
        "age": 180.0, "realm_index": 4, "level": 10, "stage": 3, "vitality": 1.0,
        "power": 500000.0, "location_id": "l1", "home_id": "l1",
        "thien_phu": {
            "ngo_tinh": 95.0, "can_cot": 95.0, "than_hon": 95.0,
            "khi_van": 95.0, "dao_tam": 95.0, "mi_luc": 95.0, "nghi_luc": 95.0
        }
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(p_adv, adversary);
    host.db_mut().rebuild_indices();

    let mut q = QuestRecord {
        id: "q_hostile_duel".to_owned(),
        ..QuestRecord::default()
    };
    q.fields.insert("player_id".to_owned(), json!("p1"));
    q.fields.insert("status".to_owned(), json!("active"));
    q.fields.insert("kind".to_owned(), json!("major"));
    q.fields.insert("place_id".to_owned(), json!("l1"));
    q.fields.insert("issuer_id".to_owned(), json!("p2"));
    q.fields.insert("stage".to_owned(), json!(0));
    q.fields.insert("total_stages".to_owned(), json!(1));
    q.fields.insert(
        "stages".to_owned(),
        json!([{
            "kind": "event",
            "event_id": "ev_hostile_quest_duel",
            "target_id": "p9",
            "place_id": "l1",
            "title": "Diệt trừ ma tu"
        }]),
    );
    host.db_mut().quests.insert(q.id.clone(), q);

    let live = sim_story::events::stories::LiveEvent {
        template_id: "ev_hostile_quest_duel".to_owned(),
        title: "Diệt trừ ma tu".to_owned(),
        text: "Ma tu ra tay sát hại.".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p9".to_owned(),
        place_id: "l1".to_owned(),
        source: "quest".to_owned(),
        source_domain: "quests".to_owned(),
        choices: vec![sim_story::events::stories::EventChoice {
            id: "choice_0".to_owned(),
            label: "Giao chiến".to_owned(),
            orig_idx: 0,
            tags: vec!["combat".to_owned(), "duel".to_owned()],
            check: sim_story::events::stories::EventCheck::Combat {
                enemy_id: "event_npc".to_owned(),
                base_prob: 0.5,
                situation: "foreseen".to_owned(),
                mercy_allowed: false,
                no_heal: false,
            },
            on_success: sim_story::events::stories::ChoiceOutcome {
                text: "Thắng lợi.".to_owned(),
                effects: Vec::new(),
            },
            on_failure: sim_story::events::stories::ChoiceOutcome {
                text: "Trọng thương bất trị.".to_owned(),
                effects: vec![sim_story::events::stories::EventEffect::Custom {
                    effect_type: "khi_huyet_loss_pct".to_owned(),
                    payload: json!({ "amount": 50 }),
                }],
            },
            ..sim_story::events::stories::EventChoice::default()
        }],
        ..sim_story::events::stories::LiveEvent::default()
    };
    let mut pending_val = sim_story::events::live_event_to_pending_json(&live);
    if let Some(obj) = pending_val.as_object_mut() {
        obj.insert("quest_id".to_owned(), json!("q_hostile_duel"));
    }
    host.session_mut().pending_event = pending_val;

    let r_res = send_cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "ev_hostile_quest_duel".to_owned(),
            choice_id: "choice_0".to_owned(),
            prep_preset: None,
            use_check_talisman: None,
        },
        "vi",
    );
    assert!(
        matches!(r_res, Reply::ActionAck { .. }),
        "hostile quest duel resolve failed: {r_res:?}"
    );
    assert!(
        host.session().life_over,
        "Realm-0 player (0.03 vit) losing to Realm-4 adversary must die"
    );
    let p1_dead = host.db().people.get(PersonId::new(nz(1))).ok_or("p1")?;
    assert!(!p1_dead.alive);
    assert_eq!(
        p1_dead
            .extras
            .get("last_death_killer")
            .and_then(Value::as_str),
        Some("p9"),
        "real hostile adversary p9 must be recorded as last_death_killer"
    );
    let feud_tid = host
        .db()
        .tie_by_pair(p_child, p_adv)
        .ok_or("S8b_ties must inherit a blood-feud tie between child p3 and killer p9")?;
    let feud_rec = host.db().ties.get(feud_tid).ok_or("feud tie record")?;
    let child_feud = feud_rec
        .feud
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|m| m.get("p3"))
        .ok_or("expected child p3 feud entry against p9")?;
    assert_eq!(
        child_feud
            .get("cause")
            .and_then(|c| c.get("death"))
            .and_then(|d| d.get("killer"))
            .and_then(Value::as_str),
        Some("p9"),
        "inherited feud must target killer p9: {child_feud:?}"
    );
    assert!(
        host.db().tie_by_pair(p_child, p_elder).is_none(),
        "innocent quest issuer p2 must have zero feud tie with child p3"
    );
    Ok(())
}
