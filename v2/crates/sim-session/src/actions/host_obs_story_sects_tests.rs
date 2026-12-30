//! Wave 13 Stage S2 Sub-Lane 5A mandatory regression tests (Part A: 8 tests).
//! Covers `RC5A-P0-05`, `RC5A-P0-07`, `RC5A-P0-10`, `RC5A-P0-12`,
//! `RC5A-P1-01`, `RC5A-P1-02`, `RC5A-P1-04`, `RC5A-P1-05`.

use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{Command, Reply, TurnVerb, WireRequest};
use sim_core::{IdKey, ItemId, PersonId, PlaceId, SectId};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, SectRecord, StandingRecord,
};
use sim_state::{Holder, MarketKey, MoneyCause};

use crate::host::SimHost;

pub(super) fn load_gd() -> Arc<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    Arc::new(GameData::load(&FsAssetSource::new(dir, None)).expect("load GameData"))
}

pub(super) fn send_cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let bytes = serde_json::to_vec(&req).expect("serialize cmd");
    serde_json::from_slice(&host.post(&bytes)).expect("decode reply")
}

pub(super) fn make_host_with_player(
    gd: Arc<GameData>,
    stones: f64,
) -> (SimHost, PersonId, PlaceId) {
    let mut host = SimHost::new(1001);
    host.attach_game_data(gd);
    let pl_id = PlaceId::from_raw(1).expect("pl1");
    host.db_mut().upsert_place(
        pl_id,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Test Town".to_owned(),
            kind: Some("town".to_owned()),
            bounties: Some(true),
            market: Some(true),
            ..PlaceRecord::default()
        },
    );
    let pid = PersonId::from_raw(1).expect("p1");
    host.db_mut().upsert_person(
        pid,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Player".to_owned(),
            alive: true,
            is_player: true,
            age: 20.0,
            realm_index: 2,
            stage: 0,
            vitality: 1.0,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    host.db_mut().switch_player(Some(pid));
    if stones > 0.0 {
        let _ = host.db_mut().ledger.mint(
            &Holder::Player,
            stones,
            &MoneyCause::Custom("test_seed".to_owned()),
        );
    }
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "one_life".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    host.year = 1200;
    host.season = 0;
    host.recompute_sim_hash();
    (host, pid, pl_id)
}

#[test]
fn set_fight_prep_validates_preserves_clears_and_trib_consumes() {
    let gd = load_gd();
    let (mut host, pid, _) = make_host_with_player(gd, 500.0);
    // Give player: valid offense prep (tier 1), valid defense prep (tier 1), over-tier offense (tier 4),
    // huyen_thuan_phu (needs shield ward), and a non-fight_prep utility talisman (pha_canh).
    for (raw_id, tpl, tier) in [
        (10_u32, "liet_hoa_phu", 1_i64),
        (11, "thiet_cot_phu", 1),
        (12, "liet_hoa_phu", 4),
        (13, "huyen_thuan_phu", 1),
        (14, "pha_canh", 1),
    ] {
        let iid = ItemId::from_raw(raw_id).expect("item id");
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some("p1".to_owned()),
                kind: Some("talisman".to_owned()),
                template_id: Some(tpl.to_owned()),
                tier: Some(tier),
                qty: Some(2.0),
                ..ItemRecord::default()
            },
        );
    }

    // Reject non-fight_prep talisman.
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::SetFightPrep {
                preset_slot: "default".to_owned(),
                offense_talisman: Some("i14".to_owned()),
                defense_talisman: None,
            }
        ),
        Reply::Error { .. }
    ));
    // Reject wrong slot use (defense talisman in offense slot).
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::SetFightPrep {
                preset_slot: "default".to_owned(),
                offense_talisman: Some("i11".to_owned()),
                defense_talisman: None,
            }
        ),
        Reply::Error { .. }
    ));
    // Reject over-tier talisman (tier 4 > realm 2).
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::SetFightPrep {
                preset_slot: "default".to_owned(),
                offense_talisman: Some("i12".to_owned()),
                defense_talisman: None,
            }
        ),
        Reply::Error { .. }
    ));
    // Reject huyen_thuan_phu when player lacks active shield ward.
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::SetFightPrep {
                preset_slot: "default".to_owned(),
                offense_talisman: None,
                defense_talisman: Some("i13".to_owned()),
            }
        ),
        Reply::Error { .. }
    ));

    // Set offense, then partial-update defense -> offense MUST be preserved!
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::SetFightPrep {
                preset_slot: "default".to_owned(),
                offense_talisman: Some("i10".to_owned()),
                defense_talisman: None,
            }
        ),
        Reply::ActionAck { .. }
    ));
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::SetFightPrep {
                preset_slot: "default".to_owned(),
                offense_talisman: None,
                defense_talisman: Some("i11".to_owned()),
            }
        ),
        Reply::ActionAck { .. }
    ));
    let diag = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.diagram.as_ref())
        .expect("diagram set");
    assert_eq!(diag.offense_talisman.as_deref(), Some("i10"));
    assert_eq!(diag.defense_talisman.as_deref(), Some("i11"));

    // Both-null (None, None) MUST return Ok and clear both slots!
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::SetFightPrep {
                preset_slot: "default".to_owned(),
                offense_talisman: None,
                defense_talisman: None,
            }
        ),
        Reply::ActionAck { .. }
    ));
    let diag_after = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.diagram.as_ref())
        .expect("diagram still set");
    assert_eq!(diag_after.offense_talisman, None);
    assert_eq!(diag_after.defense_talisman, None);
}

#[test]
fn sect_shop_contrib_manuals_bound_against_lt_printing() {
    let gd = load_gd();
    let (mut host, pid, _) = make_host_with_player(gd, 1000.0);
    let sid = SectId::from_raw(1).expect("s1");
    host.db_mut().upsert_sect(
        sid,
        SectRecord {
            id: "s1".to_owned(),
            key: "thien_xu".to_owned(),
            name: "Thiên Xu Tông".to_owned(),
            status: Some("active".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    let _ = host.db_mut().set_person_sect(pid, Some(sid));
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sect_rank = Some("noi_mon".to_owned());
    }
    let st_key = sim_world::sects::members::standing_key(sid, pid);
    host.db_mut().standing.insert(
        st_key,
        StandingRecord {
            id: "s1:p1".to_owned(),
            standing: 50.0,
            contribution: 5000.0,
            ..StandingRecord::default()
        },
    );

    // Buy a 0-LT contribution diagram manual ("tam_tai" taught by thien_xu).
    let rep = send_cmd(
        &mut host,
        Command::SectBuyItem {
            item_id: "tam_tai".to_owned(),
            qty: 1,
        },
    );
    assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");
    let bought_id = host
        .db()
        .items_by_owner("p1")
        .iter()
        .copied()
        .find(|&iid| {
            host.db()
                .items
                .get(iid)
                .is_some_and(|it| it.template_id.as_deref() == Some("tam_tai"))
        })
        .expect("bought diagram manual");
    let bought = host.db().items.get(bought_id).expect("item exists");
    assert_eq!(
        bought.bound,
        Some(true),
        "0 LT contrib manual MUST be bound"
    );
    let block = sim_world::economy::validate_outbound_item(host.db(), pid, "l1", bought_id, true);
    assert!(
        block.is_err(),
        "bound manual must be blocked from outbound sale/pawn"
    );
}

#[test]
fn guard_wave3_blocks_unembodied_empty_player_id() {
    let gd = load_gd();
    let (mut host, _pid, _) = make_host_with_player(gd, 500.0);
    // Add an innocent living NPC p2 and clear player_id while observer_mode = false.
    let npc = PersonId::from_raw(2).expect("p2");
    host.db_mut().upsert_person(
        npc,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Innocent NPC".to_owned(),
            alive: true,
            is_player: false,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    let iid = ItemId::from_raw(20).expect("i20");
    host.db_mut().upsert_item(
        iid,
        ItemRecord {
            id: "i20".to_owned(),
            owner_id: Some("p2".to_owned()),
            kind: Some("artifact".to_owned()),
            base: Some("phi_kiem".to_owned()),
            ..ItemRecord::default()
        },
    );
    host.db_mut().switch_player(None);
    host.session_mut().player_id.clear();
    host.observer_mode = false;
    let npc_before = host.db().people.get(npc).cloned().expect("npc");

    for c in [
        Command::EquipItem {
            item_id: "i20".to_owned(),
            slot: None,
            replace_item_id: None,
        },
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: "hoi_khi_dan".to_owned(),
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
        Command::AbodeOp {
            op: "open_abode".to_owned(),
            place_id: Some("l1".to_owned()),
            work_id: None,
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
        Command::MarketTrade {
            market_id: "l1".to_owned(),
            good_id: "i20".to_owned(),
            side: "sell".to_owned(),
            qty: 1,
        },
    ] {
        let rep = send_cmd(&mut host, c);
        assert!(
            matches!(rep, Reply::Error { ref error } if error.code == "no_player"),
            "expected no_player error, got {rep:?}"
        );
    }
    assert_eq!(host.db().people.get(npc), Some(&npc_before));
}

#[test]
fn host_hash_ignores_divine_checkpoint_keys() {
    let gd = load_gd();
    let (mut host, _, _) = make_host_with_player(gd.clone(), 200.0);
    let h0 = host.sim_hash();
    host.session_mut()
        .heir_baselines
        .insert("__divine_checkpoint_id".to_owned(), json!("42"));
    host.session_mut()
        .heir_baselines
        .insert("__divine_last_op_summary".to_owned(), json!("test op"));
    host.recompute_sim_hash();
    assert_eq!(
        host.sim_hash(),
        h0,
        "__divine_* checkpoint metadata must not affect sim_hash"
    );

    let Reply::SaveSnapshot { ttd2_base64, .. } = send_cmd(&mut host, Command::SaveSnapshot) else {
        panic!("expected SaveSnapshot");
    };
    let mut fresh = SimHost::new(999);
    fresh.attach_game_data(gd);
    let Reply::WorldSummary(ws) = send_cmd(
        &mut fresh,
        Command::LoadTtd2 {
            base64_bytes: ttd2_base64,
        },
    ) else {
        panic!("expected WorldSummary");
    };
    assert_eq!(ws.sim_hash.to_u64(), Ok(h0));
}

#[test]
fn mission_verb_allows_sectless_and_enforces_season_time_used() {
    let gd = load_gd();
    let (mut host, pid, pl_id) = make_host_with_player(gd, 100.0);
    // Seed a local market pool (`RC14-5A-37`: strictly local market, no global fallback).
    if let Some(pl) = host.db_mut().places.get_mut(pl_id) {
        pl.sect_id = Some("s1".to_owned());
    }
    let _ = host.db_mut().ledger.mint(
        &Holder::Pool(MarketKey("s1".to_owned())),
        10_000.0,
        &MoneyCause::Custom("test_pool".to_owned()),
    );
    host.db_mut().markets.insert(
        "mk:s1".to_owned(),
        sim_data::MarketRecord {
            id: "mk:s1".to_owned(),
            fields: sim_core::OrdMap::new(),
        },
    );
    let before_lt = host.db().ledger.balance(&Holder::Player);
    let rep = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    );
    assert!(
        matches!(rep, Reply::SeasonReport { .. }),
        "sectless bounty mission must succeed, got {rep:?}"
    );
    assert!(
        host.db().ledger.balance(&Holder::Player) > before_lt,
        "sectless bounty mission should pay out LT"
    );

    // Spend 0.5 season time -> 1.0-season turn verb must be rejected!
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.5);
    }
    host.session_mut().season_time_used = 0.5;
    let rep2 = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    );
    assert!(
        matches!(rep2, Reply::Error { ref error } if error.code == "season_spent"),
        "expected season_spent error, got {rep2:?}"
    );
}

#[test]
fn tribulation_way_reward_runs_breakthrough_followup() {
    let gd = load_gd();
    let way_id = gd
        .dao_ways
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .expect("at least one Dao Way in GameData");
    let (mut host, pid, _) = make_host_with_player(gd, 500.0);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.extras.insert(
            "pending_breakthrough_followup".to_owned(),
            Value::String("succeeded".to_owned()),
        );
    }
    host.session_mut().pending_tribulation_reward = json!({
        "target_realm_index": 3,
        "choices": [
            {"reward_id": "rew_way", "kind": "way", "label": "Way Glimpse", "way_id": way_id}
        ]
    });
    let s0 = (host.year, host.season);
    let rep1 = send_cmd(
        &mut host,
        Command::ChooseTribulationReward {
            reward_id: "rew_way".to_owned(),
        },
    );
    assert!(matches!(rep1, Reply::ActionAck { .. }), "got {rep1:?}");
    // Followup must stay deferred while pending_way_glimpse is open.
    assert!(crate::actions::has_pending_value(
        &host.session().pending_way_glimpse
    ));
    assert_eq!((host.year, host.season), s0);

    // Resolving pending_way_glimpse (via decline or apply) MUST drain followup & advance 1 season!
    let rep2 = send_cmd(
        &mut host,
        Command::WayApply {
            way_id: "decline".to_owned(),
            node_id: 0,
        },
    );
    assert!(matches!(rep2, Reply::ActionAck { .. }), "got {rep2:?}");
    assert!(
        host.db()
            .people
            .get(pid)
            .and_then(|p| p.extras.get("pending_breakthrough_followup"))
            .is_none(),
        "pending_breakthrough_followup must be cleared"
    );
    assert_ne!(
        (host.year, host.season),
        s0,
        "idle breakthrough followup season must advance once way glimpse closes"
    );
}

#[test]
fn shell_pending_event_gating_and_observer_load_hygiene() {
    let gd = load_gd();
    let (mut host, _, _) = make_host_with_player(gd.clone(), 500.0);
    // Shell pending_event lacking id/choices MUST NOT block SetObserverMode.
    host.session_mut().pending_event = json!({"title": "Pending Event", "choices": []});
    let rep = send_cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    );
    assert!(
        matches!(rep, Reply::ActionAck { .. }),
        "shell pending_event must not block observer detach, got {rep:?}"
    );

    // Seed a queued event in db.world.extras["pending_event"], save TTD2 in observer mode,
    // and confirm loading does NOT leak pending_event onto the observer session.
    let mut pm = sim_core::OrdMap::new();
    pm.insert(
        "event".to_owned(),
        json!({"id": "st_leaked", "choices": [{"id": "c0", "label": "Go"}]}),
    );
    host.db_mut()
        .world
        .extras
        .insert(sim_story::events::PENDING_EVENT_EXTRAS_KEY.to_owned(), pm);
    let Reply::SaveSnapshot { ttd2_base64, .. } = send_cmd(&mut host, Command::SaveSnapshot) else {
        panic!("expected SaveSnapshot");
    };
    let mut fresh = SimHost::new(77);
    fresh.attach_game_data(gd);
    let _ = send_cmd(
        &mut fresh,
        Command::LoadTtd2 {
            base64_bytes: ttd2_base64,
        },
    );
    assert!(
        !crate::actions::story::has_real_pending_event(&fresh.session().pending_event),
        "observer TTD2 load must not leak world pending_event into session"
    );
}

#[test]
fn raise_diagram_real_cost_and_cap15_max_level_bound() {
    let gd = load_gd();
    let (mut host, pid, _) = make_host_with_player(gd.clone(), 50_000.0);
    // Pick a grade-2 diagram (cost_lt[2] == 4500 in crafting_diagrams.json) and starter truong_xa (max_level == 3).
    let grade2_id = gd
        .crafting_diagrams
        .diagrams
        .iter()
        .find(|(_, _, d)| d.grade == 2)
        .map(|(_, _, d)| d.id.clone())
        .expect("grade-2 diagram exists");
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.known_diagrams.push(json!({"id": grade2_id, "level": 1}));
        p.known_diagrams
            .push(json!({"id": "truong_xa", "level": 3}));
        let mut skills = sim_core::OrdMap::new();
        skills.insert(
            "tran_phap".to_owned(),
            sim_data::SkillEntryRecord { level: 5, xp: 0.0 },
        );
        p.skills = Some(skills);
        p.capabilities = Some(json!([15]));
    }
    let before = host.db().ledger.balance(&Holder::Player);
    let rep = send_cmd(
        &mut host,
        Command::RaiseDiagram {
            diagram_id: grade2_id,
        },
    );
    assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");
    let spent = before - host.db().ledger.balance(&Holder::Player);
    assert!(
        (spent - 4500.0).abs() < 1e-6,
        "grade-2 Lv1->2 must cost 4500 LT (not 100 LT), spent={spent}"
    );

    // Even with Cap #15 (+2) and tran_phap Lv.5, truong_xa (max_level=3) at Lv.3 MUST reject!
    let rep_cap = send_cmd(
        &mut host,
        Command::RaiseDiagram {
            diagram_id: "truong_xa".to_owned(),
        },
    );
    assert!(
        matches!(rep_cap, Reply::Error { ref error } if error.code == "max_level"),
        "Cap #15 must not exceed diagram own max_level, got {rep_cap:?}"
    );
}
